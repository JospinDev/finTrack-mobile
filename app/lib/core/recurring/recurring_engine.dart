import 'package:drift/drift.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_service.dart';
import '../money/money.dart';
import '../utils/ids.dart';

/// Runs recurring rules: monthly bank fees, rent, subscriptions, salaries.
///
/// The app is offline-first and Android does not keep it running, so nothing
/// can fire "at midnight on the 1st". Instead the engine catches up every
/// time the app starts or returns to the foreground: each occurrence that has
/// fallen due is posted *dated on its due day*, so the history reads exactly
/// as if it had run on time.
///
/// Two guarantees matter more than anything else here:
///  * **never twice** — posting an occurrence and advancing the rule happen
///    in one SQL transaction, and the rule is re-read inside it, so a crash
///    or a concurrent run cannot charge the same month again;
///  * **never silently lost** — months missed while the phone was off are
///    all caught up, one operation each.
class RecurringEngine {
  RecurringEngine(this.db) : ledger = LedgerService(db);

  final AppDatabase db;
  final LedgerService ledger;

  /// Hard stop for a rule that is wildly behind (e.g. a daily rule after a
  /// year offline). The rest is caught up on the next run.
  static const maxCatchUpPerRun = 60;

  /// Occurrences are stamped early in the morning of their day. Late-night
  /// stamps would be pushed across the date line by time-zone handling.
  static const _hour = 6;

  Future<RecurringRunReport>? _inFlight;

  /// Posts every automatic occurrence due on or before [now].
  Future<RecurringRunReport> runDue({DateTime? now}) {
    // Start-up and resume can fire together; let them share one run.
    return _inFlight ??= _runDue(now ?? DateTime.now())
        .whenComplete(() => _inFlight = null);
  }

  Future<RecurringRunReport> _runDue(DateTime now) async {
    final report = RecurringRunReport();
    final rules = await (db.select(db.recurringTransactions)
          ..where((r) =>
              r.isActive.equals(true) &
              r.autoPost.equals(true) &
              r.nextRunOn.isSmallerOrEqualValue(now)))
        .get();

    for (final rule in rules) {
      var current = rule;
      var guard = 0;
      while (_isDue(current, now) && guard++ < maxCatchUpPerRun) {
        final outcome = await _postOccurrence(current);
        if (outcome == null) break; // processed elsewhere, or deactivated
        report.posted.add(outcome);
        current = await _reload(current.id) ?? current;
        if (!current.isActive) break;
      }
      if (guard >= maxCatchUpPerRun && _isDue(current, now)) {
        report.truncated = true;
      }
    }
    return report;
  }

  /// Manually confirms the next occurrence of a rule that is not automatic.
  Future<PostedTx?> confirm(String ruleId) async {
    final rule = await _reload(ruleId);
    if (rule == null) return null;
    final outcome = await _postOccurrence(rule);
    return outcome?.posted;
  }

  /// Skips the next occurrence without posting anything, leaving a trace.
  Future<void> skip(String ruleId, {String? reason}) async {
    await db.transaction(() async {
      final rule = await _reload(ruleId);
      if (rule == null) return;
      final next = advance(rule.nextRunOn, _freq(rule),
          dayOfMonth: rule.dayOfMonth);
      await _writeAdvance(rule, next, posted: false);
      await db.logAudit(
        entity: 'recurring',
        entityId: rule.id,
        action: 'skip',
        oldValue: rule.nextRunOn.toIso8601String(),
        newValue: next.toIso8601String(),
        reason: reason,
      );
    });
  }

  /// Rules whose next occurrence is due but waits for the user's go-ahead.
  Future<List<RecurringRow>> dueForConfirmation({DateTime? now}) =>
      (db.select(db.recurringTransactions)
            ..where((r) =>
                r.isActive.equals(true) &
                r.autoPost.equals(false) &
                r.nextRunOn.isSmallerOrEqualValue(now ?? DateTime.now()))
            ..orderBy([(r) => OrderingTerm.asc(r.nextRunOn)]))
          .get();

  // ───────────────────────────── Wallet fees ──────────────────────────────

  /// The monthly account fee rule attached to a wallet, if any.
  Future<RecurringRow?> walletFeeRule(String walletId) =>
      (db.select(db.recurringTransactions)
            ..where((r) =>
                r.walletId.equals(walletId) & r.source.equals('walletFee'))
            ..limit(1))
          .getSingleOrNull();

  /// Creates, updates or switches off a wallet's monthly fee.
  ///
  /// Changing the amount only affects future months: what was already
  /// charged stays in the history untouched.
  Future<void> setWalletFee({
    required String walletId,
    required String walletName,
    required String currencyCode,
    Money? amount,
    int dayOfMonth = 1,
    String? categoryId,
    DateTime? today,
  }) async {
    final existing = await walletFeeRule(walletId);
    final now = today ?? DateTime.now();

    if (amount == null || !amount.isPositive) {
      if (existing != null && existing.isActive) {
        await (db.update(db.recurringTransactions)
              ..where((r) => r.id.equals(existing.id)))
            .write(RecurringTransactionsCompanion(
          isActive: const Value(false),
          updatedAt: Value(now),
        ));
        await db.logAudit(
          entity: 'recurring',
          entityId: existing.id,
          action: 'disable',
          oldValue: '${existing.amountMinor} $currencyCode',
        );
      }
      return;
    }

    final day = dayOfMonth.clamp(1, 31);
    final name = 'Frais de tenue de compte · $walletName';

    if (existing == null) {
      final id = Ids.newId();
      await db.into(db.recurringTransactions).insert(
            RecurringTransactionsCompanion.insert(
              id: id,
              name: name,
              transactionType: TxType.fee.name,
              walletId: walletId,
              categoryId: Value(categoryId),
              amountMinor: amount.minor,
              currencyCode: currencyCode,
              frequency: RecurrenceFrequency.monthly.name,
              // Never back-charge: the first occurrence is strictly after
              // today, so setting it up on the 1st does not bill twice.
              nextRunOn: nextMonthlyAfter(now, day),
              dayOfMonth: Value(day),
              autoPost: const Value(true),
              source: const Value('walletFee'),
              description: const Value('Prélèvement mensuel automatique'),
            ),
          );
      await db.logAudit(
        entity: 'recurring',
        entityId: id,
        action: 'create',
        newValue: '${amount.minor} $currencyCode le $day',
      );
      return;
    }

    final dayChanged = existing.dayOfMonth != day;
    final reactivated = !existing.isActive;
    await (db.update(db.recurringTransactions)
          ..where((r) => r.id.equals(existing.id)))
        .write(RecurringTransactionsCompanion(
      name: Value(name),
      amountMinor: Value(amount.minor),
      dayOfMonth: Value(day),
      categoryId: Value(categoryId ?? existing.categoryId),
      isActive: const Value(true),
      // Moving the day or switching a fee back on restarts the schedule
      // from today, so no month is charged for a period it was off.
      nextRunOn: dayChanged || reactivated
          ? Value(nextMonthlyAfter(now, day))
          : const Value.absent(),
      updatedAt: Value(now),
    ));
    await db.logAudit(
      entity: 'recurring',
      entityId: existing.id,
      action: 'edit',
      oldValue: '${existing.amountMinor} le ${existing.dayOfMonth}',
      newValue: '${amount.minor} le $day',
    );
  }

  // ─────────────────────────────── Dates ──────────────────────────────────

  /// The next occurrence after [from] for a given frequency.
  static DateTime advance(
    DateTime from,
    RecurrenceFrequency frequency, {
    int? dayOfMonth,
  }) {
    DateTime atHour(DateTime d) => DateTime(d.year, d.month, d.day, _hour);
    return switch (frequency) {
      RecurrenceFrequency.daily => atHour(from.add(const Duration(days: 1))),
      RecurrenceFrequency.weekly => atHour(from.add(const Duration(days: 7))),
      RecurrenceFrequency.monthly =>
        _monthDay(from.year, from.month + 1, dayOfMonth ?? from.day),
      RecurrenceFrequency.quarterly =>
        _monthDay(from.year, from.month + 3, dayOfMonth ?? from.day),
      RecurrenceFrequency.yearly =>
        _monthDay(from.year + 1, from.month, dayOfMonth ?? from.day),
    };
  }

  /// First monthly occurrence on [day] strictly after [now]'s date.
  static DateTime nextMonthlyAfter(DateTime now, int day) {
    final thisMonth = _monthDay(now.year, now.month, day);
    final today = DateTime(now.year, now.month, now.day);
    final candidateDay =
        DateTime(thisMonth.year, thisMonth.month, thisMonth.day);
    return candidateDay.isAfter(today)
        ? thisMonth
        : _monthDay(now.year, now.month + 1, day);
  }

  /// [day] of the given month, clamped to the month's length: a rule on the
  /// 31st lands on the 30th in November and back on the 31st in December.
  static DateTime _monthDay(int year, int month, int day) {
    final normalized = DateTime(year, month, 1);
    final lastDay =
        DateTime(normalized.year, normalized.month + 1, 0).day;
    return DateTime(
        normalized.year, normalized.month, day.clamp(1, lastDay), _hour);
  }

  // ───────────────────────────── Internals ────────────────────────────────

  bool _isDue(RecurringRow r, DateTime now) =>
      r.isActive &&
      !r.nextRunOn.isAfter(now) &&
      (r.endsOn == null || !r.nextRunOn.isAfter(r.endsOn!));

  Future<RecurringRow?> _reload(String id) =>
      (db.select(db.recurringTransactions)..where((r) => r.id.equals(id)))
          .getSingleOrNull();

  RecurrenceFrequency _freq(RecurringRow r) =>
      RecurrenceFrequency.parse(r.frequency);

  /// Posts one occurrence and advances the rule, atomically.
  Future<RecurringOutcome?> _postOccurrence(RecurringRow snapshot) async {
    try {
      return await db.transaction(() async {
        // Re-read inside the transaction: if another run already advanced
        // this rule, its nextRunOn no longer matches and we post nothing.
        final rule = await _reload(snapshot.id);
        if (rule == null ||
            !rule.isActive ||
            rule.nextRunOn != snapshot.nextRunOn) {
          return null;
        }

        final wallet = await (db.select(db.wallets)
              ..where((w) => w.id.equals(rule.walletId)))
            .getSingleOrNull();
        if (wallet == null || wallet.isArchived) {
          // An archived wallet is no longer charged; the rule pauses rather
          // than failing every time the app opens.
          await (db.update(db.recurringTransactions)
                ..where((r) => r.id.equals(rule.id)))
              .write(const RecurringTransactionsCompanion(
                  isActive: Value(false)));
          return null;
        }

        final dueOn = rule.nextRunOn;
        final posted = await ledger.post(_draftFor(rule, dueOn));
        final next = advance(dueOn, _freq(rule), dayOfMonth: rule.dayOfMonth);
        await _writeAdvance(rule, next, posted: true, ranOn: dueOn);

        return RecurringOutcome(
          rule: rule,
          posted: posted,
          dueOn: dueOn,
          amount: Money(rule.amountMinor + rule.feeMinor, rule.currencyCode),
        );
      });
    } on LedgerException catch (e) {
      // A rule that cannot post (e.g. a wallet that changed currency) must
      // not block the others; it stays due and is reported.
      await db.logAudit(
        entity: 'recurring',
        entityId: snapshot.id,
        action: 'failed',
        reason: e.message,
      );
      return null;
    }
  }

  Future<void> _writeAdvance(
    RecurringRow rule,
    DateTime next, {
    required bool posted,
    DateTime? ranOn,
  }) async {
    final ended = rule.endsOn != null && next.isAfter(rule.endsOn!);
    await (db.update(db.recurringTransactions)
          ..where((r) => r.id.equals(rule.id)))
        .write(RecurringTransactionsCompanion(
      nextRunOn: Value(next),
      lastRunOn: posted ? Value(ranOn ?? rule.nextRunOn) : const Value.absent(),
      occurrences:
          posted ? Value(rule.occurrences + 1) : const Value.absent(),
      isActive: ended ? const Value(false) : const Value.absent(),
      updatedAt: Value(DateTime.now()),
    ));
  }

  TxDraft _draftFor(RecurringRow r, DateTime date) {
    final amount = Money(r.amountMinor, r.currencyCode);
    final fee = Money(r.feeMinor, r.currencyCode);
    final type = TxType.parse(r.transactionType);

    return switch (type) {
      TxType.fee => FeeDraft(
          walletId: r.walletId,
          amount: amount,
          date: date,
          description: r.name,
          categoryId: r.categoryId,
          recurringId: r.id,
        ),
      TxType.transfer => TransferDraft(
          fromWalletId: r.walletId,
          toWalletId: r.destinationWalletId!,
          amountSent: amount,
          amountReceived: amount,
          fee: fee,
          date: date,
          description: r.name,
          recurringId: r.id,
        ),
      _ when type.isInflow => InflowDraft(
          walletId: r.walletId,
          amount: amount,
          fee: fee,
          type: type,
          date: date,
          description: r.name,
          categoryId: r.categoryId,
          recurringId: r.id,
        ),
      _ => OutflowDraft(
          walletId: r.walletId,
          amount: amount,
          fee: fee,
          type: type,
          date: date,
          description: r.name,
          categoryId: r.categoryId,
          recurringId: r.id,
        ),
    };
  }
}

class RecurringOutcome {
  const RecurringOutcome({
    required this.rule,
    required this.posted,
    required this.dueOn,
    required this.amount,
  });

  final RecurringRow rule;
  final PostedTx posted;
  final DateTime dueOn;
  final Money amount;
}

class RecurringRunReport {
  final posted = <RecurringOutcome>[];
  bool truncated = false;

  bool get isEmpty => posted.isEmpty;
  int get count => posted.length;
}
