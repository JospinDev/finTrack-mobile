import 'package:drift/drift.dart';

import '../database/database.dart';
import '../money/money.dart';
import '../money/money_format.dart';

/// Advanced analytics (V3 of §19). Read-only, computed from the ledger in SQL
/// so it stays fast on an entry-level phone.
class AnalyticsService {
  AnalyticsService(this.db);

  final AppDatabase db;

  static const _outflow = "('expense','withdrawal','externalTransfer')";

  /// Month-end net worth for the last [months] months, in one currency.
  ///
  /// Rebuilt from the ledger rather than from snapshots: each point is the
  /// sum of opening balances of wallets that existed by then, plus every
  /// posted movement up to that month's end. Archived wallets still count for
  /// the months they were active, so the curve does not jump when one is
  /// archived. Wallets excluded from the total are left out throughout.
  Future<List<NetWorthPoint>> netWorthSeries({
    required String currencyCode,
    int months = 12,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final first = DateTime(at.year, at.month - (months - 1), 1);

    final flows = await db.customSelect(
      '''
      SELECT strftime('%Y-%m', t.transaction_date, 'unixepoch', 'localtime') AS ym,
             SUM(CASE WHEN e.entry_type = 'credit' THEN e.amount_minor
                      ELSE -e.amount_minor END) AS net
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.currency_code = ?1
        AND w.exclude_from_total = 0
      GROUP BY ym
      ''',
      variables: [Variable.withString(currencyCode)],
      readsFrom: {db.transactionEntries, db.transactions, db.wallets},
    ).get();

    final openings = await db.customSelect(
      '''
      SELECT strftime('%Y-%m', created_at, 'unixepoch', 'localtime') AS ym,
             SUM(initial_balance_minor) AS opening
      FROM wallets
      WHERE currency_code = ?1 AND exclude_from_total = 0
      GROUP BY ym
      ''',
      variables: [Variable.withString(currencyCode)],
      readsFrom: {db.wallets},
    ).get();

    final delta = <String, int>{};
    for (final r in flows) {
      delta.update(r.read<String>('ym'), (v) => v + r.read<int>('net'),
          ifAbsent: () => r.read<int>('net'));
    }
    for (final r in openings) {
      delta.update(r.read<String>('ym'), (v) => v + r.read<int>('opening'),
          ifAbsent: () => r.read<int>('opening'));
    }

    // Everything before the window collapses into a starting balance.
    final firstKey = _key(first);
    var running = 0;
    for (final e in delta.entries) {
      if (e.key.compareTo(firstKey) < 0) running += e.value;
    }

    return [
      for (var i = 0; i < months; i++)
        () {
          final month = DateTime(first.year, first.month + i, 1);
          running += delta[_key(month)] ?? 0;
          return NetWorthPoint(
            month: month,
            label: DateFmt.monthShort(month),
            value: Money(running, currencyCode),
          );
        }(),
    ];
  }

  /// Spending per weekday (Monday first) over a window.
  Future<List<Money>> spendingByWeekday({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await db.customSelect(
      '''
      SELECT CAST(strftime('%w', t.transaction_date, 'unixepoch', 'localtime') AS INTEGER) AS dow,
             SUM(e.amount_minor) AS total
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      WHERE t.status = 'posted'
        AND e.entry_type = 'debit'
        AND e.entry_kind = 'principal'
        AND t.transaction_type IN $_outflow
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2 AND t.transaction_date < ?3
      GROUP BY dow
      ''',
      variables: [
        Variable.withString(currencyCode),
        Variable.withDateTime(from),
        Variable.withDateTime(to),
      ],
      readsFrom: {db.transactionEntries, db.transactions},
    ).get();

    // SQLite numbers Sunday 0; the app shows Monday first.
    final bySqlite = {for (final r in rows) r.read<int>('dow'): r.read<int>('total')};
    return [
      for (final d in const [1, 2, 3, 4, 5, 6, 0])
        Money(bySqlite[d] ?? 0, currencyCode),
    ];
  }

  /// What each wallet's fees cost, and how heavy they are relative to the
  /// money moved — the figure that reveals an expensive withdrawal habit.
  Future<List<WalletFeeCost>> feesByWallet({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await db.customSelect(
      '''
      SELECT w.id AS wid, w.name AS wname, w.palette_id AS palette,
             SUM(CASE WHEN e.entry_kind = 'fee' THEN e.amount_minor ELSE 0 END) AS fees,
             SUM(CASE WHEN e.entry_kind = 'principal' AND e.entry_type = 'debit'
                      THEN e.amount_minor ELSE 0 END) AS moved,
             COUNT(DISTINCT CASE WHEN e.entry_kind = 'fee' THEN t.id END) AS fee_ops
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      JOIN wallets w      ON w.id = e.wallet_id
      WHERE t.status = 'posted'
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2 AND t.transaction_date < ?3
      GROUP BY w.id
      HAVING fees > 0
      ORDER BY fees DESC
      ''',
      variables: [
        Variable.withString(currencyCode),
        Variable.withDateTime(from),
        Variable.withDateTime(to),
      ],
      readsFrom: {db.transactionEntries, db.transactions, db.wallets},
    ).get();

    return [
      for (final r in rows)
        WalletFeeCost(
          walletId: r.read<String>('wid'),
          walletName: r.read<String>('wname'),
          paletteId: r.read<String>('palette'),
          fees: Money(r.read<int>('fees'), currencyCode),
          moved: Money(r.read<int>('moved'), currencyCode),
          operations: r.read<int>('fee_ops'),
        ),
    ];
  }

  /// Who receives the most money (shops, people, operators).
  Future<List<({String name, Money total, int count})>> topCounterparties({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
    int limit = 5,
  }) async {
    final rows = await db.customSelect(
      '''
      SELECT TRIM(t.counterparty) AS who, SUM(e.amount_minor) AS total,
             COUNT(DISTINCT t.id) AS c
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      WHERE t.status = 'posted'
        AND e.entry_type = 'debit' AND e.entry_kind = 'principal'
        AND t.transaction_type IN $_outflow
        AND t.counterparty IS NOT NULL AND TRIM(t.counterparty) <> ''
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2 AND t.transaction_date < ?3
      GROUP BY LOWER(TRIM(t.counterparty))
      ORDER BY total DESC
      LIMIT ?4
      ''',
      variables: [
        Variable.withString(currencyCode),
        Variable.withDateTime(from),
        Variable.withDateTime(to),
        Variable.withInt(limit),
      ],
      readsFrom: {db.transactionEntries, db.transactions},
    ).get();
    return [
      for (final r in rows)
        (
          name: r.read<String>('who'),
          total: Money(r.read<int>('total'), currencyCode),
          count: r.read<int>('c'),
        ),
    ];
  }

  /// Principal amounts of individual expenses — for outlier detection.
  Future<List<({String id, String title, Money amount, DateTime date})>>
      expenseAmounts({
    required String currencyCode,
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await db.customSelect(
      '''
      SELECT t.id AS id,
             COALESCE(NULLIF(TRIM(t.description), ''), c.name, 'Dépense') AS title,
             t.transaction_date AS d,
             SUM(e.amount_minor) AS amount
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.status = 'posted'
        AND e.entry_type = 'debit' AND e.entry_kind = 'principal'
        AND t.transaction_type IN $_outflow
        AND e.currency_code = ?1
        AND t.transaction_date >= ?2 AND t.transaction_date < ?3
      GROUP BY t.id
      ''',
      variables: [
        Variable.withString(currencyCode),
        Variable.withDateTime(from),
        Variable.withDateTime(to),
      ],
      readsFrom: {db.transactionEntries, db.transactions, db.categories},
    ).get();
    return [
      for (final r in rows)
        (
          id: r.read<String>('id'),
          title: r.read<String>('title'),
          amount: Money(r.read<int>('amount'), currencyCode),
          date: DateTime.fromMillisecondsSinceEpoch(r.read<int>('d') * 1000),
        ),
    ];
  }

  /// Wallets holding money that has not moved for [idleDays].
  Future<List<({WalletRow wallet, DateTime? lastMove})>> idleWallets({
    int idleDays = 60,
    DateTime? now,
  }) async {
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: idleDays));
    final rows = await db.customSelect(
      '''
      SELECT w.id AS wid, MAX(t.transaction_date) AS last_move
      FROM wallets w
      LEFT JOIN transaction_entries e ON e.wallet_id = w.id
      LEFT JOIN transactions t ON t.id = e.transaction_id AND t.status = 'posted'
      WHERE w.is_archived = 0 AND w.cached_balance_minor > 0
        AND w.created_at < ?1
      GROUP BY w.id
      HAVING last_move IS NULL OR last_move < ?1
      ''',
      variables: [Variable.withDateTime(cutoff)],
      readsFrom: {db.wallets, db.transactionEntries, db.transactions},
    ).get();
    if (rows.isEmpty) return const [];
    final wallets = await db.select(db.wallets).get();
    final byId = {for (final w in wallets) w.id: w};
    return [
      for (final r in rows)
        if (byId[r.read<String>('wid')] != null)
          (
            wallet: byId[r.read<String>('wid')]!,
            lastMove: r.read<int?>('last_move') == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    r.read<int>('last_move') * 1000),
          ),
    ];
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
}

class NetWorthPoint {
  const NetWorthPoint({
    required this.month,
    required this.label,
    required this.value,
  });
  final DateTime month;
  final String label;
  final Money value;
}

class WalletFeeCost {
  const WalletFeeCost({
    required this.walletId,
    required this.walletName,
    required this.paletteId,
    required this.fees,
    required this.moved,
    required this.operations,
  });

  final String walletId;
  final String walletName;
  final String paletteId;
  final Money fees;
  final Money moved;
  final int operations;

  /// Fees as a share of the money that left the wallet.
  double get rate => moved.isZero ? 0 : fees.minor / moved.minor;

  Money get averagePerOperation => operations == 0
      ? Money.zero(fees.currencyCode)
      : Money((fees.minor / operations).round(), fees.currencyCode);
}
