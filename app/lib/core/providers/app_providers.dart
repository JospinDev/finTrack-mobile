import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../ledger/ledger_queries.dart';
import '../ledger/ledger_service.dart';
import '../ledger/views.dart';
import '../money/money.dart';

// ─────────────────────────────── Foundations ────────────────────────────────

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final ledgerProvider =
    Provider<LedgerService>((ref) => LedgerService(ref.watch(databaseProvider)));

final queriesProvider =
    Provider<LedgerQueries>((ref) => LedgerQueries(ref.watch(databaseProvider)));

// ──────────────────────────────── Settings ──────────────────────────────────

class AppSettingsState {
  const AppSettingsState({
    this.primaryCurrency = 'BIF',
    this.themeMode = ThemeMode.system,
    this.hideBalancesByDefault = true,
    this.autoLockMinutes = 2,
    this.pinEnabled = false,
    this.biometricsEnabled = false,
    this.onboardingDone = false,
  });

  final String primaryCurrency;
  final ThemeMode themeMode;
  final bool hideBalancesByDefault;
  final int autoLockMinutes;
  final bool pinEnabled;
  final bool biometricsEnabled;
  final bool onboardingDone;

  AppSettingsState copyWith({
    String? primaryCurrency,
    ThemeMode? themeMode,
    bool? hideBalancesByDefault,
    int? autoLockMinutes,
    bool? pinEnabled,
    bool? biometricsEnabled,
    bool? onboardingDone,
  }) =>
      AppSettingsState(
        primaryCurrency: primaryCurrency ?? this.primaryCurrency,
        themeMode: themeMode ?? this.themeMode,
        hideBalancesByDefault:
            hideBalancesByDefault ?? this.hideBalancesByDefault,
        autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
        pinEnabled: pinEnabled ?? this.pinEnabled,
        biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
        onboardingDone: onboardingDone ?? this.onboardingDone,
      );
}

class AppSettingsNotifier extends AsyncNotifier<AppSettingsState> {
  AppDatabase get _db => ref.read(databaseProvider);

  @override
  Future<AppSettingsState> build() async {
    final rows = await _db.select(_db.appSettings).get();
    final map = {for (final r in rows) r.key: r.value};
    return AppSettingsState(
      primaryCurrency: map['primaryCurrency'] ?? 'BIF',
      themeMode: switch (map['themeMode']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      hideBalancesByDefault: map['hideBalancesByDefault'] != 'false',
      autoLockMinutes: int.tryParse(map['autoLockMinutes'] ?? '2') ?? 2,
      pinEnabled: map['pinEnabled'] == 'true',
      biometricsEnabled: map['biometricsEnabled'] == 'true',
      onboardingDone: map['onboardingDone'] == 'true',
    );
  }

  Future<void> _write(String key, String? value) async {
    await _db.setSetting(key, value);
    ref.invalidateSelf();
  }

  Future<void> setPrimaryCurrency(String code) =>
      _write('primaryCurrency', code);

  Future<void> setThemeMode(ThemeMode mode) => _write('themeMode', mode.name);

  Future<void> setHideBalances(bool v) =>
      _write('hideBalancesByDefault', '$v');

  Future<void> setAutoLockMinutes(int m) => _write('autoLockMinutes', '$m');

  Future<void> setPinEnabled(bool v) => _write('pinEnabled', '$v');

  Future<void> setBiometricsEnabled(bool v) =>
      _write('biometricsEnabled', '$v');

  Future<void> completeOnboarding() => _write('onboardingDone', 'true');
}

final settingsProvider =
    AsyncNotifierProvider<AppSettingsNotifier, AppSettingsState>(
  AppSettingsNotifier.new,
);

/// Synchronous read with a safe default, so widgets never flash while the
/// settings load.
final settingsValueProvider = Provider<AppSettingsState>(
  (ref) => ref.watch(settingsProvider).value ?? const AppSettingsState(),
);

final primaryCurrencyProvider =
    Provider<String>((ref) => ref.watch(settingsValueProvider).primaryCurrency);

// ─────────────────────── Balance visibility (§2.2) ──────────────────────────

/// Balances start hidden on every launch and reveal only on a tap.
class BalanceVisibility extends Notifier<bool> {
  @override
  bool build() => !ref.watch(settingsValueProvider).hideBalancesByDefault;

  void toggle() => state = !state;
  void hide() => state = false;
}

final balanceVisibleProvider =
    NotifierProvider<BalanceVisibility, bool>(BalanceVisibility.new);

// ──────────────────────────────── Data feeds ────────────────────────────────

final personsProvider = StreamProvider<List<PersonRow>>(
  (ref) => ref.watch(queriesProvider).watchPersons(),
);

final personViewsProvider = StreamProvider<List<PersonView>>(
  (ref) => ref.watch(queriesProvider).watchPersonViews(),
);

final walletsProvider = StreamProvider<List<WalletView>>(
  (ref) => ref.watch(queriesProvider).watchWalletViews(),
);

final allWalletsProvider = StreamProvider<List<WalletView>>(
  (ref) => ref.watch(queriesProvider).watchWalletViews(includeArchived: true),
);

final walletProvider = StreamProvider.family<WalletView?, String>(
  (ref, id) => ref.watch(queriesProvider).watchWallet(id),
);

final walletStatsProvider = StreamProvider.family<WalletStats, String>(
  (ref, id) => ref.watch(queriesProvider).watchWalletStats(id),
);

final totalsProvider = StreamProvider<MoneyBag>(
  (ref) => ref.watch(queriesProvider).watchTotals(),
);

final myTotalsProvider = StreamProvider<MoneyBag>(
  (ref) => ref.watch(queriesProvider).watchTotals(onlyMine: true),
);

final recentTransactionsProvider = StreamProvider<List<TxView>>(
  (ref) => ref.watch(queriesProvider).watchTransactions(limit: 12),
);

final transactionProvider = StreamProvider.family<TxView?, String>(
  (ref, id) => ref.watch(queriesProvider).watchTransaction(id),
);

final expenseCategoriesProvider = StreamProvider<List<CategoryRow>>(
  (ref) => ref.watch(queriesProvider).watchCategories(CategoryKind.expense),
);

final incomeCategoriesProvider = StreamProvider<List<CategoryRow>>(
  (ref) => ref.watch(queriesProvider).watchCategories(CategoryKind.income),
);

final goalsProvider = StreamProvider<List<GoalView>>(
  (ref) => ref.watch(queriesProvider).watchGoals(),
);

final mostUsedWalletsProvider =
    StreamProvider<List<({WalletRow wallet, int count})>>(
  (ref) => ref.watch(queriesProvider).watchMostUsedWallets(),
);

final auditLogProvider = StreamProvider<List<AuditLogRow>>(
  (ref) => ref.watch(queriesProvider).watchAuditLog(),
);

// ───────────────────────────────── Stats ────────────────────────────────────

final thisMonthStatsProvider = StreamProvider<PeriodStats>((ref) {
  final p = Period.thisMonth();
  return ref.watch(queriesProvider).watchPeriodStats(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});

final lastMonthStatsProvider = StreamProvider<PeriodStats>((ref) {
  final p = Period.previousMonth();
  return ref.watch(queriesProvider).watchPeriodStats(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});

final dailySeriesProvider = StreamProvider<List<SeriesPoint>>(
  (ref) => ref.watch(queriesProvider).watchDailySeries(
        currencyCode: ref.watch(primaryCurrencyProvider),
      ),
);

final monthlySeriesProvider = StreamProvider<List<SeriesPoint>>(
  (ref) => ref.watch(queriesProvider).watchMonthlySeries(
        currencyCode: ref.watch(primaryCurrencyProvider),
        months: 6,
      ),
);

/// Reports screen state: the selected range drives every query below it.
class ReportRangeNotifier extends Notifier<ReportRange> {
  @override
  ReportRange build() => ReportRange.month;
  void set(ReportRange r) => state = r;
}

final reportRangeProvider =
    NotifierProvider<ReportRangeNotifier, ReportRange>(ReportRangeNotifier.new);

final reportStatsProvider = StreamProvider<PeriodStats>((ref) {
  final p = Period.of(ref.watch(reportRangeProvider));
  return ref.watch(queriesProvider).watchPeriodStats(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});

final reportExpenseBreakdownProvider =
    StreamProvider<List<CategorySlice>>((ref) {
  final p = Period.of(ref.watch(reportRangeProvider));
  return ref.watch(queriesProvider).watchCategoryBreakdown(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
      );
});

final reportIncomeBreakdownProvider =
    StreamProvider<List<CategorySlice>>((ref) {
  final p = Period.of(ref.watch(reportRangeProvider));
  return ref.watch(queriesProvider).watchCategoryBreakdown(
        currencyCode: ref.watch(primaryCurrencyProvider),
        from: p.from,
        to: p.to,
        kind: CategoryKind.income,
      );
});

/// Transaction history filters.
class TxFilter {
  const TxFilter({
    this.search = '',
    this.types = const {},
    this.walletId,
    this.personId,
    this.range = ReportRange.all,
  });

  final String search;
  final Set<TxType> types;
  final String? walletId;
  final String? personId;
  final ReportRange range;

  TxFilter copyWith({
    String? search,
    Set<TxType>? types,
    String? walletId,
    String? personId,
    ReportRange? range,
    bool clearWallet = false,
    bool clearPerson = false,
  }) =>
      TxFilter(
        search: search ?? this.search,
        types: types ?? this.types,
        walletId: clearWallet ? null : (walletId ?? this.walletId),
        personId: clearPerson ? null : (personId ?? this.personId),
        range: range ?? this.range,
      );

  bool get isActive =>
      search.isNotEmpty ||
      types.isNotEmpty ||
      walletId != null ||
      personId != null ||
      range != ReportRange.all;
}

class TxFilterNotifier extends Notifier<TxFilter> {
  @override
  TxFilter build() => const TxFilter();

  void setSearch(String s) => state = state.copyWith(search: s);
  void setRange(ReportRange r) => state = state.copyWith(range: r);
  void setWallet(String? id) => state = id == null
      ? state.copyWith(clearWallet: true)
      : state.copyWith(walletId: id);
  void setPerson(String? id) => state = id == null
      ? state.copyWith(clearPerson: true)
      : state.copyWith(personId: id);

  void toggleType(TxType t) {
    final next = {...state.types};
    next.contains(t) ? next.remove(t) : next.add(t);
    state = state.copyWith(types: next);
  }

  void reset() => state = const TxFilter();
}

final txFilterProvider =
    NotifierProvider<TxFilterNotifier, TxFilter>(TxFilterNotifier.new);

final filteredTransactionsProvider = StreamProvider<List<TxView>>((ref) {
  final f = ref.watch(txFilterProvider);
  final p = Period.of(f.range);
  return ref.watch(queriesProvider).watchTransactions(
        search: f.search,
        types: f.types,
        walletId: f.walletId,
        personId: f.personId,
        from: f.range == ReportRange.all ? null : p.from,
        to: f.range == ReportRange.all ? null : p.to,
        limit: 500,
      );
});

/// Transactions of one wallet, for the wallet detail screen.
final walletTransactionsProvider =
    StreamProvider.family<List<TxView>, String>(
  (ref, walletId) => ref
      .watch(queriesProvider)
      .watchTransactions(walletId: walletId, limit: 200),
);

final personTransactionsProvider =
    StreamProvider.family<List<TxView>, String>(
  (ref, personId) => ref
      .watch(queriesProvider)
      .watchTransactions(personId: personId, limit: 200),
);
