import 'package:drift/drift.dart' show BooleanExpressionOperators, OrderingTerm;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../analytics/analytics_service.dart';
import '../budgets/budget_service.dart';
import '../database/database.dart';
import '../debts/debt_service.dart';
import '../export/export_service.dart';
import '../insights/insights_engine.dart';
import '../ledger/ledger_queries.dart';
import '../money/money.dart';
import '../recurring/recurring_engine.dart';
import 'app_providers.dart';

// ─────────────────────────────── Services ───────────────────────────────────

/// One engine for the whole app, so concurrent start-up and resume runs share
/// its in-flight guard.
final recurringEngineProvider = Provider<RecurringEngine>(
  (ref) => RecurringEngine(ref.watch(databaseProvider)),
);

final budgetServiceProvider = Provider<BudgetService>(
  (ref) => BudgetService(ref.watch(databaseProvider)),
);

final debtServiceProvider = Provider<DebtService>(
  (ref) => DebtService(ref.watch(databaseProvider)),
);

final analyticsServiceProvider = Provider<AnalyticsService>(
  (ref) => AnalyticsService(ref.watch(databaseProvider)),
);

final exportServiceProvider = Provider<ExportService>(
  (ref) => ExportService(ref.watch(databaseProvider)),
);

final insightsEngineProvider = Provider<InsightsEngine>(
  (ref) => InsightsEngine(ref.watch(databaseProvider)),
);

// ──────────────────────────────── Feeds ─────────────────────────────────────

final budgetsProvider = StreamProvider<List<BudgetView>>(
  (ref) => ref.watch(budgetServiceProvider).watchBudgets(),
);

final debtsProvider = StreamProvider<List<DebtView>>(
  (ref) => ref.watch(debtServiceProvider).watchDebts(),
);

final insightsProvider = StreamProvider<List<Insight>>(
  (ref) => ref
      .watch(insightsEngineProvider)
      .watch(currencyCode: ref.watch(primaryCurrencyProvider)),
);

final recurringRulesProvider = StreamProvider<List<RecurringRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.recurringTransactions)
        ..orderBy([
          (r) => OrderingTerm.desc(r.isActive),
          (r) => OrderingTerm.asc(r.nextRunOn),
        ]))
      .watch();
});

/// The monthly-fee rule of one wallet (shown on its detail screen).
final walletFeeRuleProvider =
    StreamProvider.family<RecurringRow?, String>((ref, walletId) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.recurringTransactions)
        ..where((r) =>
            r.walletId.equals(walletId) & r.source.equals('walletFee')))
      .watchSingleOrNull();
});

final attachmentsProvider =
    StreamProvider.family<List<AttachmentRow>, String>((ref, txId) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.attachments)
        ..where((a) => a.transactionId.equals(txId))
        ..orderBy([(a) => OrderingTerm.asc(a.createdAt)]))
      .watch();
});

// ─────────────────────────────── Analytics ──────────────────────────────────

final netWorthSeriesProvider = FutureProvider<List<NetWorthPoint>>((ref) {
  // Re-run when any balance moves.
  ref.watch(totalsProvider);
  return ref
      .watch(analyticsServiceProvider)
      .netWorthSeries(currencyCode: ref.watch(primaryCurrencyProvider));
});

final weekdaySpendingProvider = FutureProvider<List<Money>>((ref) {
  ref.watch(totalsProvider);
  final now = DateTime.now();
  return ref.watch(analyticsServiceProvider).spendingByWeekday(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: now.subtract(const Duration(days: 90)),
        to: now,
      );
});

final feeCostsProvider = FutureProvider<List<WalletFeeCost>>((ref) {
  ref.watch(totalsProvider);
  final p = Period.of(ref.watch(reportRangeProvider));
  return ref.watch(analyticsServiceProvider).feesByWallet(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});

final topCounterpartiesProvider =
    FutureProvider<List<({String name, Money total, int count})>>((ref) {
  ref.watch(totalsProvider);
  final p = Period.of(ref.watch(reportRangeProvider));
  return ref.watch(analyticsServiceProvider).topCounterparties(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});
