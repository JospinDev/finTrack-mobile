import 'package:drift/drift.dart';


import '../database/database.dart';
import '../database/enums.dart';
import '../money/money.dart';
import '../money/money_format.dart';
import '../theme/app_colors.dart';
import 'views.dart';

/// Read-side of the ledger. Everything here is a reactive Drift stream so the
/// whole UI updates the moment an operation is posted — no manual refresh.
class LedgerQueries {
  LedgerQueries(this.db);

  final AppDatabase db;

  // ───────────────────────────── Persons ──────────────────────────────────

  Stream<List<PersonRow>> watchPersons({bool includeArchived = false}) {
    final q = db.select(db.persons);
    if (!includeArchived) q.where((p) => p.isArchived.equals(false));
    q.orderBy([
      (p) => OrderingTerm.desc(p.isSelf),
      (p) => OrderingTerm.asc(p.sortOrder),
      (p) => OrderingTerm.asc(p.fullName),
    ]);
    return q.watch();
  }

  Future<PersonRow?> selfPerson() => (db.select(db.persons)
        ..where((p) => p.isSelf.equals(true))
        ..limit(1))
      .getSingleOrNull();

  Stream<List<PersonView>> watchPersonViews() =>
      watchWalletViews(includeArchived: true).asyncMap((wallets) async {
        final people = await watchPersons(includeArchived: true).first;
        return [
          for (final p in people)
            () {
              final mine =
                  wallets.where((w) => w.row.personId == p.id).toList();
              final bag = MoneyBag();
              for (final w in mine) {
                if (!w.row.isArchived) bag.add(w.balance);
              }
              return PersonView(row: p, wallets: mine, totals: bag);
            }(),
        ];
      });

  // ───────────────────────────── Wallets ──────────────────────────────────

  Stream<List<WalletView>> watchWalletViews({bool includeArchived = false}) {
    final query = db.select(db.wallets).join([
      innerJoin(db.persons, db.persons.id.equalsExp(db.wallets.personId)),
    ]);
    if (!includeArchived) {
      query.where(db.wallets.isArchived.equals(false));
    }
    query.orderBy([
      OrderingTerm.asc(db.wallets.sortOrder),
      OrderingTerm.desc(db.wallets.cachedBalanceMinor),
    ]);

    return query.watch().asyncMap((rows) async {
      final ids = rows.map((r) => r.readTable(db.wallets).id).toList();
      final identifiers = ids.isEmpty
          ? <WalletIdentifierRow>[]
          : await (db.select(db.walletIdentifiers)
                ..where((i) => i.walletId.isIn(ids))
                ..orderBy([(i) => OrderingTerm.desc(i.isPrimary)]))
              .get();

      return [
        for (final r in rows)
          () {
            final w = r.readTable(db.wallets);
            return WalletView(
              row: w,
              owner: r.readTable(db.persons),
              balance: Money(w.cachedBalanceMinor, w.currencyCode),
              identifiers:
                  identifiers.where((i) => i.walletId == w.id).toList(),
            );
          }(),
      ];
    });
  }

  Stream<WalletView?> watchWallet(String walletId) =>
      watchWalletViews(includeArchived: true).map(
        (list) => list.where((w) => w.id == walletId).firstOrNull,
      );

  /// Full breakdown for one wallet (§3.5). Computed in SQL so it stays fast
  /// on an entry-level Android device even with thousands of operations.
  Stream<WalletStats> watchWalletStats(String walletId) {
    return db
        .customSelect(
          '''
      SELECT
        w.initial_balance_minor AS initial,
        w.currency_code         AS code,
        w.cached_balance_minor  AS current,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='credit'
                           AND t.transaction_type IN ('income','deposit','receive','refund')
                     THEN e.amount_minor END), 0) AS income,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type IN ('expense','withdrawal','externalTransfer')
                     THEN e.amount_minor END), 0) AS expense,
        COALESCE(SUM(CASE WHEN e.entry_kind='fee' THEN e.amount_minor END), 0) AS fees,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='credit'
                           AND t.transaction_type='transfer'
                     THEN e.amount_minor END), 0) AS transfer_in,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type='transfer'
                     THEN e.amount_minor END), 0) AS transfer_out,
        COUNT(DISTINCT t.id) AS tx_count
      FROM wallets w
      LEFT JOIN transaction_entries e ON e.wallet_id = w.id
      LEFT JOIN transactions t
             ON t.id = e.transaction_id AND t.status = 'posted'
      WHERE w.id = ?1
      GROUP BY w.id
      ''',
          variables: [Variable.withString(walletId)],
          readsFrom: {db.wallets, db.transactionEntries, db.transactions},
        )
        .watchSingleOrNull()
        .map((row) {
      if (row == null) return WalletStats.empty('BIF');
      final code = row.read<String>('code');
      Money m(String col) => Money(row.read<int>(col), code);
      return WalletStats(
        initial: m('initial'),
        income: m('income'),
        expense: m('expense'),
        fees: m('fees'),
        transferIn: m('transfer_in'),
        transferOut: m('transfer_out'),
        current: m('current'),
        txCount: row.read<int>('tx_count'),
      );
    });
  }

  /// Net worth split per currency — never a single blended number (BR-016).
  Stream<MoneyBag> watchTotals({String? personId, bool onlyMine = false}) {
    final query = db.select(db.wallets).join([
      innerJoin(db.persons, db.persons.id.equalsExp(db.wallets.personId)),
    ])
      ..where(db.wallets.isArchived.equals(false) &
          db.wallets.excludeFromTotal.equals(false));
    if (personId != null) {
      query.where(db.wallets.personId.equals(personId));
    }
    if (onlyMine) {
      query.where(db.persons.isSelf.equals(true));
    }
    return query.watch().map((rows) {
      final bag = MoneyBag();
      for (final r in rows) {
        final w = r.readTable(db.wallets);
        bag.add(Money(w.cachedBalanceMinor, w.currencyCode));
      }
      return bag;
    });
  }

  // ─────────────────────────── Transactions ───────────────────────────────

  Stream<List<TxView>> watchTransactions({
    String? walletId,
    String? personId,
    String? categoryId,
    Set<TxType>? types,
    DateTime? from,
    DateTime? to,
    String? search,
    bool includeVoided = true,
    int limit = 300,
  }) {
    final q = db.select(db.transactions);
    if (!includeVoided) {
      q.where((t) => t.status.equals(TxStatus.posted.name));
    }
    if (from != null) {
      q.where((t) => t.transactionDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      q.where((t) => t.transactionDate.isSmallerThanValue(to));
    }
    if (categoryId != null) {
      q.where((t) => t.categoryId.equals(categoryId));
    }
    if (types != null && types.isNotEmpty) {
      q.where((t) => t.transactionType.isIn(types.map((e) => e.name).toList()));
    }
    q.orderBy([
      (t) => OrderingTerm.desc(t.transactionDate),
      (t) => OrderingTerm.desc(t.createdAt),
    ]);
    q.limit(limit);

    return q.watch().asyncMap((txRows) async {
      if (txRows.isEmpty) return <TxView>[];
      final ids = txRows.map((t) => t.id).toList();

      final entries = await (db.select(db.transactionEntries)
            ..where((e) => e.transactionId.isIn(ids))
            ..orderBy([(e) => OrderingTerm.asc(e.position)]))
          .get();
      final wallets = await db.select(db.wallets).get();
      final cats = await db.select(db.categories).get();

      final walletsById = {for (final w in wallets) w.id: w};
      final catsById = {for (final c in cats) c.id: c};
      final entriesByTx = <String, List<EntryRow>>{};
      for (final e in entries) {
        (entriesByTx[e.transactionId] ??= []).add(e);
      }

      var views = [
        for (final t in txRows)
          TxView(
            row: t,
            entries: entriesByTx[t.id] ?? const [],
            walletsById: walletsById,
            category: t.categoryId == null ? null : catsById[t.categoryId],
          ),
      ];

      if (walletId != null) {
        views = views
            .where((v) => v.entries.any((e) => e.walletId == walletId))
            .toList();
      }
      if (personId != null) {
        views = views
            .where((v) => v.entries.any(
                (e) => walletsById[e.walletId]?.personId == personId))
            .toList();
      }
      final needle = search?.trim().toLowerCase();
      if (needle != null && needle.isNotEmpty) {
        views = views.where((v) {
          final hay = [
            v.row.description,
            v.row.notes,
            v.row.counterparty,
            v.row.reference,
            v.row.location,
            v.category?.name,
            v.sourceWallet?.name,
            v.destinationWallet?.name,
          ].whereType<String>().join(' ').toLowerCase();
          return hay.contains(needle);
        }).toList();
      }
      return views;
    });
  }

  Stream<TxView?> watchTransaction(String id) =>
      watchTransactions(limit: 1000).map(
        (list) => list.where((t) => t.id == id).firstOrNull,
      );

  // ───────────────────────────── Statistics ───────────────────────────────

  /// Period aggregate for one currency. Fees are summed separately and
  /// transfers are excluded from income/expense per BR-008.
  Stream<PeriodStats> watchPeriodStats({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
    String? personId,
  }) {
    return db
        .customSelect(
          '''
      SELECT
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='credit'
                           AND t.transaction_type IN ('income','deposit','receive','refund')
                     THEN e.amount_minor END), 0) AS income,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type IN ('expense','withdrawal','externalTransfer')
                     THEN e.amount_minor END), 0) AS expense,
        COALESCE(SUM(CASE WHEN e.entry_kind='fee' THEN e.amount_minor END), 0) AS fees,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type='transfer'
                     THEN e.amount_minor END), 0) AS transfers,
        COUNT(DISTINCT t.id) AS tx_count
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2
        AND t.transaction_date <  ?3
        AND (?4 IS NULL OR w.person_id = ?4)
      ''',
          variables: [
            Variable.withString(currencyCode),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            Variable<String>(personId),
          ],
          readsFrom: {db.transactionEntries, db.transactions, db.wallets},
        )
        .watchSingleOrNull()
        .map((row) {
      if (row == null) return PeriodStats.empty(currencyCode);
      Money m(String col) => Money(row.read<int>(col), currencyCode);
      return PeriodStats(
        currencyCode: currencyCode,
        income: m('income'),
        expense: m('expense'),
        fees: m('fees'),
        transferVolume: m('transfers'),
        txCount: row.read<int>('tx_count'),
      );
    });
  }

  /// Spending split by category for the donut chart.
  Stream<List<CategorySlice>> watchCategoryBreakdown({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
    CategoryKind kind = CategoryKind.expense,
    String? personId,
  }) {
    final entryType = kind == CategoryKind.expense ? 'debit' : 'credit';
    final txTypes = kind == CategoryKind.expense
        ? "('expense','withdrawal','externalTransfer')"
        : "('income','deposit','receive','refund')";

    return db
        .customSelect(
          '''
      SELECT
        t.category_id            AS cid,
        COALESCE(c.name, 'Sans catégorie') AS cname,
        c.color_hex              AS chex,
        SUM(e.amount_minor)      AS total,
        COUNT(DISTINCT t.id)     AS tx_count
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.status = 'posted'
        AND e.entry_kind = 'principal'
        AND e.entry_type = '$entryType'
        AND t.transaction_type IN $txTypes
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2
        AND t.transaction_date <  ?3
        AND (?4 IS NULL OR w.person_id = ?4)
      GROUP BY t.category_id
      ORDER BY total DESC
      ''',
          variables: [
            Variable.withString(currencyCode),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            Variable<String>(personId),
          ],
          readsFrom: {
            db.transactionEntries,
            db.transactions,
            db.wallets,
            db.categories,
          },
        )
        .watch()
        .map((rows) {
      return [
        for (var i = 0; i < rows.length; i++)
          CategorySlice(
            categoryId: rows[i].read<String?>('cid'),
            name: rows[i].read<String>('cname'),
            amount: Money(rows[i].read<int>('total'), currencyCode),
            color: colorFromHex(rows[i].read<String?>('chex')) ??
                FinColors.categorical[i % FinColors.categorical.length],
            txCount: rows[i].read<int>('tx_count'),
          ),
      ];
    });
  }

  /// Monthly income/expense/fee series for the trend chart and the
  /// month-over-month comparison of §8.2.
  Stream<List<SeriesPoint>> watchMonthlySeries({
    required String currencyCode,
    required int months,
    String? personId,
  }) {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month - (months - 1), 1);
    final to = DateTime(now.year, now.month + 1, 1);

    return db
        .customSelect(
          '''
      SELECT
        strftime('%Y-%m', t.transaction_date, 'unixepoch', 'localtime') AS ym,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='credit'
                           AND t.transaction_type IN ('income','deposit','receive','refund')
                     THEN e.amount_minor END), 0) AS income,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type IN ('expense','withdrawal','externalTransfer')
                     THEN e.amount_minor END), 0) AS expense,
        COALESCE(SUM(CASE WHEN e.entry_kind='fee' THEN e.amount_minor END), 0) AS fees
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2
        AND t.transaction_date <  ?3
        AND (?4 IS NULL OR w.person_id = ?4)
      GROUP BY ym
      ''',
          variables: [
            Variable.withString(currencyCode),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            Variable<String>(personId),
          ],
          readsFrom: {db.transactionEntries, db.transactions, db.wallets},
        )
        .watch()
        .map((rows) {
      final byMonth = {
        for (final r in rows)
          r.read<String>('ym'): (
            income: r.read<int>('income'),
            expense: r.read<int>('expense'),
            fees: r.read<int>('fees'),
          ),
      };
      return [
        for (var i = 0; i < months; i++)
          () {
            final start = DateTime(now.year, now.month - (months - 1 - i), 1);
            final key =
                '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}';
            final v = byMonth[key];
            return SeriesPoint(
              label: DateFmt.monthShort(start),
              start: start,
              income: Money(v?.income ?? 0, currencyCode),
              expense: Money(v?.expense ?? 0, currencyCode),
              fees: Money(v?.fees ?? 0, currencyCode),
            );
          }(),
      ];
    });
  }

  /// Daily series for the last [days] days — the sparkline on the dashboard.
  Stream<List<SeriesPoint>> watchDailySeries({
    required String currencyCode,
    int days = 14,
    String? personId,
  }) {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days - 1));
    final to = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));

    return db
        .customSelect(
          '''
      SELECT
        date(t.transaction_date, 'unixepoch', 'localtime') AS d,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='credit'
                           AND t.transaction_type IN ('income','deposit','receive','refund')
                     THEN e.amount_minor END), 0) AS income,
        COALESCE(SUM(CASE WHEN e.entry_kind='principal' AND e.entry_type='debit'
                           AND t.transaction_type IN ('expense','withdrawal','externalTransfer')
                     THEN e.amount_minor END), 0) AS expense,
        COALESCE(SUM(CASE WHEN e.entry_kind='fee' THEN e.amount_minor END), 0) AS fees
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2
        AND t.transaction_date <  ?3
        AND (?4 IS NULL OR w.person_id = ?4)
      GROUP BY d
      ''',
          variables: [
            Variable.withString(currencyCode),
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            Variable<String>(personId),
          ],
          readsFrom: {db.transactionEntries, db.transactions, db.wallets},
        )
        .watch()
        .map((rows) {
      final byDay = {
        for (final r in rows)
          r.read<String>('d'): (
            income: r.read<int>('income'),
            expense: r.read<int>('expense'),
            fees: r.read<int>('fees'),
          ),
      };
      return [
        for (var i = 0; i < days; i++)
          () {
            final day = from.add(Duration(days: i));
            final key = '${day.year.toString().padLeft(4, '0')}-'
                '${day.month.toString().padLeft(2, '0')}-'
                '${day.day.toString().padLeft(2, '0')}';
            final v = byDay[key];
            return SeriesPoint(
              label: DateFmt.weekday(day),
              start: day,
              income: Money(v?.income ?? 0, currencyCode),
              expense: Money(v?.expense ?? 0, currencyCode),
              fees: Money(v?.fees ?? 0, currencyCode),
            );
          }(),
      ];
    });
  }

  /// Wallets ranked by number of operations — "portefeuilles les plus
  /// utilisés" on the dashboard (§2.3).
  Stream<List<({WalletRow wallet, int count})>> watchMostUsedWallets({
    int limit = 4,
  }) =>
      db
          .customSelect(
            '''
      SELECT e.wallet_id AS wid, COUNT(DISTINCT t.id) AS c
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      WHERE t.status = 'posted'
      GROUP BY e.wallet_id
      ORDER BY c DESC
      LIMIT ?1
      ''',
            variables: [Variable.withInt(limit)],
            readsFrom: {db.transactionEntries, db.transactions},
          )
          .watch()
          .asyncMap((rows) async {
        final wallets = await db.select(db.wallets).get();
        final byId = {for (final w in wallets) w.id: w};
        return [
          for (final r in rows)
            if (byId[r.read<String>('wid')] != null)
              (wallet: byId[r.read<String>('wid')]!, count: r.read<int>('c')),
        ];
      });

  // ───────────────────────────── Categories ───────────────────────────────

  Stream<List<CategoryRow>> watchCategories(CategoryKind kind) =>
      (db.select(db.categories)
            ..where((c) =>
                c.kind.equals(kind.name) & c.isArchived.equals(false))
            ..orderBy([
              (c) => OrderingTerm.asc(c.sortOrder),
              (c) => OrderingTerm.asc(c.name),
            ]))
          .watch();

  // ───────────────────────────────  Goals  ─────────────────────────────────

  Stream<List<GoalView>> watchGoals({bool includeArchived = false}) {
    final q = db.select(db.savingsGoals);
    if (!includeArchived) {
      q.where((g) => g.status.isNotValue(GoalStatus.archived.name));
    }
    q.orderBy([
      (g) => OrderingTerm.asc(g.status),
      (g) => OrderingTerm.desc(g.priority),
      (g) => OrderingTerm.asc(g.deadline),
    ]);

    return q.watch().asyncMap((goals) async {
      if (goals.isEmpty) return <GoalView>[];
      final wallets = await db.select(db.wallets).get();
      final people = await db.select(db.persons).get();
      final contributions = await db.select(db.goalContributions).get();
      final walletsById = {for (final w in wallets) w.id: w};
      final peopleById = {for (final p in people) p.id: p};

      return [
        for (final g in goals)
          () {
            final contributed = contributions
                .where((c) => c.goalId == g.id)
                .fold(0, (s, c) => s + c.amountMinor);
            // A goal bound to a wallet tracks that wallet's live balance;
            // otherwise it tracks explicit contributions plus manual entry.
            final saved = g.walletId != null && walletsById[g.walletId] != null
                ? walletsById[g.walletId]!.cachedBalanceMinor
                : g.manualSavedMinor + contributed;
            return GoalView(
              row: g,
              saved: Money(saved < 0 ? 0 : saved, g.currencyCode),
              wallet: g.walletId == null ? null : walletsById[g.walletId],
              owner: g.personId == null ? null : peopleById[g.personId],
            );
          }(),
      ];
    });
  }

  // ─────────────────────────── Exchange rates ─────────────────────────────

  /// Latest dated rate for a pair, trying the inverse before giving up.
  Future<({double rate, DateTime asOf})?> latestRate(
    String from,
    String to,
  ) async {
    if (from == to) return (rate: 1.0, asOf: DateTime.now());
    final direct = await (db.select(db.exchangeRates)
          ..where((r) => r.baseCode.equals(from) & r.quoteCode.equals(to))
          ..orderBy([(r) => OrderingTerm.desc(r.asOf)])
          ..limit(1))
        .getSingleOrNull();
    if (direct != null) return (rate: direct.rate, asOf: direct.asOf);

    final inverse = await (db.select(db.exchangeRates)
          ..where((r) => r.baseCode.equals(to) & r.quoteCode.equals(from))
          ..orderBy([(r) => OrderingTerm.desc(r.asOf)])
          ..limit(1))
        .getSingleOrNull();
    if (inverse != null && inverse.rate != 0) {
      return (rate: 1 / inverse.rate, asOf: inverse.asOf);
    }
    return null;
  }

  Stream<List<ExchangeRateRow>> watchRates() => (db.select(db.exchangeRates)
        ..orderBy([(r) => OrderingTerm.desc(r.asOf)])
        ..limit(100))
      .watch();

  Stream<List<AuditLogRow>> watchAuditLog({int limit = 200}) =>
      (db.select(db.auditLogs)
            ..orderBy([(a) => OrderingTerm.desc(a.createdAt)])
            ..limit(limit))
          .watch();
}

/// Helper: start/end of common reporting periods.
class Period {
  const Period(this.from, this.to, this.label);
  final DateTime from;
  final DateTime to;
  final String label;

  static Period monthOf(DateTime d) => Period(
        DateTime(d.year, d.month, 1),
        DateTime(d.year, d.month + 1, 1),
        DateFmt.monthYear(d),
      );

  static Period thisMonth() => monthOf(DateTime.now());

  static Period previousMonth() {
    final now = DateTime.now();
    return monthOf(DateTime(now.year, now.month - 1, 1));
  }

  static Period today() {
    final n = DateTime.now();
    final start = DateTime(n.year, n.month, n.day);
    return Period(start, start.add(const Duration(days: 1)), "Aujourd'hui");
  }

  static Period thisWeek() {
    final n = DateTime.now();
    final start = DateTime(n.year, n.month, n.day)
        .subtract(Duration(days: n.weekday - 1));
    return Period(start, start.add(const Duration(days: 7)), 'Cette semaine');
  }

  static Period thisYear() {
    final n = DateTime.now();
    return Period(DateTime(n.year, 1, 1), DateTime(n.year + 1, 1, 1), '${n.year}');
  }

  static Period everything() =>
      Period(DateTime(2000), DateTime(2100), 'Depuis le début');

  static Period of(ReportRange r) => switch (r) {
        ReportRange.day => today(),
        ReportRange.week => thisWeek(),
        ReportRange.month => thisMonth(),
        ReportRange.year => thisYear(),
        ReportRange.all => everything(),
      };
}
