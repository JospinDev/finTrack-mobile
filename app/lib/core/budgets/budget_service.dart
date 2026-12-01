import 'package:drift/drift.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../money/money.dart';
import '../utils/ids.dart';

/// Budgets and their alerts (§11.2).
///
/// A budget with categories tracks principal spending in those categories. A
/// budget with *no* category is a global spending cap, and there it counts
/// fees too — the user means "everything that leaves my wallets", and a cap
/// that ignored withdrawal fees would under-report the real outflow.
class BudgetService {
  BudgetService(this.db);

  final AppDatabase db;

  static const _outflowTypes = "('expense','withdrawal','externalTransfer')";

  /// Re-emits whenever a budget, its categories or any operation changes.
  Stream<List<BudgetView>> watchBudgets({DateTime? now}) => db
      .customSelect(
        'SELECT COUNT(*) AS c FROM budgets',
        readsFrom: {
          db.budgets,
          db.budgetCategories,
          db.transactionEntries,
          db.transactions,
        },
      )
      .watch()
      .asyncMap((_) => computeAll(now: now ?? DateTime.now()));

  Future<List<BudgetView>> computeAll({required DateTime now}) async {
    final budgets = await (db.select(db.budgets)
          ..where((b) => b.isActive.equals(true))
          ..orderBy([(b) => OrderingTerm.asc(b.name)]))
        .get();
    if (budgets.isEmpty) return const [];

    final links = await db.select(db.budgetCategories).get();
    final categories = await db.select(db.categories).get();
    final catById = {for (final c in categories) c.id: c};

    return [
      for (final b in budgets)
        await _compute(
          b,
          [
            for (final l in links.where((l) => l.budgetId == b.id))
              if (catById[l.categoryId] != null) catById[l.categoryId]!,
          ],
          now,
        ),
    ];
  }

  Future<BudgetView> _compute(
    BudgetRow b,
    List<CategoryRow> cats,
    DateTime now,
  ) async {
    final (start, end) =
        periodFor(BudgetPeriod.parse(b.periodType), now, anchor: b.startsOn);

    final String filter;
    final vars = <Variable>[
      Variable.withString(b.currencyCode),
      Variable.withDateTime(start),
      Variable.withDateTime(end),
      Variable<String>(b.personId),
    ];

    if (cats.isEmpty) {
      filter = "(e.entry_kind = 'fee' OR (e.entry_kind = 'principal' "
          'AND t.transaction_type IN $_outflowTypes))';
    } else {
      final placeholders = [
        for (var i = 0; i < cats.length; i++) '?${i + 5}',
      ].join(', ');
      filter = "e.entry_kind = 'principal' "
          'AND t.transaction_type IN $_outflowTypes '
          'AND t.category_id IN ($placeholders)';
      vars.addAll(cats.map((c) => Variable.withString(c.id)));
    }

    final row = await db.customSelect(
      '''
      SELECT COALESCE(SUM(e.amount_minor), 0) AS spent
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.entry_type = 'debit'
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2
        AND t.transaction_date <  ?3
        AND (?4 IS NULL OR w.person_id = ?4)
        AND $filter
      ''',
      variables: vars,
      readsFrom: {db.transactionEntries, db.transactions, db.wallets},
    ).getSingle();

    return BudgetView(
      row: b,
      categories: cats,
      spent: Money(row.read<int>('spent'), b.currencyCode),
      periodStart: start,
      periodEnd: end,
      now: now,
    );
  }

  /// Checks every budget and returns the alerts that are *new* for this
  /// period. Each threshold fires once per period: crossing 70 % warns, the
  /// next ten expenses do not warn again until 90 % is crossed.
  Future<List<BudgetAlert>> evaluateAlerts({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final views = await computeAll(now: at);
    final alerts = <BudgetAlert>[];

    for (final v in views) {
      final samePeriod = v.row.lastAlertPeriodStart != null &&
          v.row.lastAlertPeriodStart!.isAtSameMomentAs(v.periodStart);
      final previous = samePeriod ? v.row.lastAlertLevel : 0;
      final level = v.alertLevel;

      if (level > previous) {
        alerts.add(BudgetAlert(view: v, level: level));
      }
      if (level != previous || !samePeriod) {
        await (db.update(db.budgets)..where((b) => b.id.equals(v.row.id)))
            .write(BudgetsCompanion(
          lastAlertLevel: Value(level),
          lastAlertPeriodStart: Value(v.periodStart),
        ));
      }
    }
    return alerts;
  }

  Future<String> save({
    String? id,
    required String name,
    required Money amount,
    required BudgetPeriod period,
    required List<String> categoryIds,
    String? personId,
    bool notifyAt70 = true,
    bool notifyAt90 = true,
    bool notifyAt100 = true,
  }) async {
    final budgetId = id ?? Ids.newId();
    final now = DateTime.now();
    await db.transaction(() async {
      if (id == null) {
        await db.into(db.budgets).insert(BudgetsCompanion.insert(
              id: budgetId,
              name: name,
              periodType: Value(period.name),
              amountMinor: amount.minor,
              currencyCode: amount.currencyCode,
              startsOn: DateTime(now.year, now.month, 1),
              personId: Value(personId),
              notifyAt70: Value(notifyAt70),
              notifyAt90: Value(notifyAt90),
              notifyAt100: Value(notifyAt100),
            ));
      } else {
        await (db.update(db.budgets)..where((b) => b.id.equals(id))).write(
          BudgetsCompanion(
            name: Value(name),
            periodType: Value(period.name),
            amountMinor: Value(amount.minor),
            personId: Value(personId),
            notifyAt70: Value(notifyAt70),
            notifyAt90: Value(notifyAt90),
            notifyAt100: Value(notifyAt100),
            // A new limit deserves fresh alerts.
            lastAlertLevel: const Value(0),
            updatedAt: Value(now),
          ),
        );
        await (db.delete(db.budgetCategories)
              ..where((l) => l.budgetId.equals(id)))
            .go();
      }
      for (final c in categoryIds) {
        await db.into(db.budgetCategories).insert(
            BudgetCategoriesCompanion.insert(budgetId: budgetId, categoryId: c));
      }
      await db.logAudit(
        entity: 'budget',
        entityId: budgetId,
        action: id == null ? 'create' : 'edit',
        newValue: '$name ${amount.minor} ${amount.currencyCode}',
      );
    });
    return budgetId;
  }

  Future<void> archive(String id) async {
    await (db.update(db.budgets)..where((b) => b.id.equals(id)))
        .write(const BudgetsCompanion(isActive: Value(false)));
    await db.logAudit(entity: 'budget', entityId: id, action: 'archive');
  }

  /// The period that contains [now]. Weeks start on Monday, as in Burundi.
  static (DateTime, DateTime) periodFor(
    BudgetPeriod period,
    DateTime now, {
    DateTime? anchor,
  }) {
    switch (period) {
      case BudgetPeriod.weekly:
        final start = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday - 1));
        return (start, start.add(const Duration(days: 7)));
      case BudgetPeriod.monthly:
        return (
          DateTime(now.year, now.month, 1),
          DateTime(now.year, now.month + 1, 1),
        );
      case BudgetPeriod.yearly:
        return (DateTime(now.year, 1, 1), DateTime(now.year + 1, 1, 1));
    }
  }
}

class BudgetView {
  const BudgetView({
    required this.row,
    required this.categories,
    required this.spent,
    required this.periodStart,
    required this.periodEnd,
    required this.now,
  });

  final BudgetRow row;
  final List<CategoryRow> categories;
  final Money spent;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime now;

  Money get limit => Money(row.amountMinor, row.currencyCode);
  Money get remaining => limit - spent;
  bool get isGlobal => categories.isEmpty;
  BudgetPeriod get period => BudgetPeriod.parse(row.periodType);

  double get ratio => row.amountMinor == 0 ? 0 : spent.minor / row.amountMinor;

  /// 0 none, 1 = 70 %, 2 = 90 %, 3 = exceeded — honouring which thresholds
  /// the user switched on.
  int get alertLevel {
    if (ratio >= 1.0 && row.notifyAt100) return 3;
    if (ratio >= 0.9 && row.notifyAt90) return 2;
    if (ratio >= 0.7 && row.notifyAt70) return 1;
    return 0;
  }

  int get daysTotal => periodEnd.difference(periodStart).inDays;

  int get daysLeft {
    final today = DateTime(now.year, now.month, now.day);
    return periodEnd.difference(today).inDays.clamp(0, daysTotal);
  }

  double get elapsedShare =>
      daysTotal == 0 ? 1 : ((daysTotal - daysLeft) / daysTotal).clamp(0, 1);

  /// What can still be spent per remaining day without overshooting.
  Money? get dailyAllowance {
    if (daysLeft <= 0 || remaining.isNegative) return null;
    return Money((remaining.minor / daysLeft).floor(), row.currencyCode);
  }

  /// Spend at the end of the period if the current pace continues.
  Money get projected {
    final elapsed = daysTotal - daysLeft;
    if (elapsed <= 0) return spent;
    return Money((spent.minor / elapsed * daysTotal).round(), row.currencyCode);
  }

  /// Spending faster than time is passing.
  bool get aheadOfPace => ratio > elapsedShare + 0.1 && ratio < 1;
}

class BudgetAlert {
  const BudgetAlert({required this.view, required this.level});
  final BudgetView view;
  final int level;

  String get headline => switch (level) {
        3 => 'Budget dépassé',
        2 => '90 % du budget atteint',
        _ => '70 % du budget atteint',
      };
}
