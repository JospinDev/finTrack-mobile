import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';

import '../money/currency.dart';
import '../utils/ids.dart';
import 'enums.dart';
import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Persons,
    CurrencyPrefs,
    Wallets,
    WalletIdentifiers,
    Categories,
    Transactions,
    TransactionEntries,
    Attachments,
    SavingsGoals,
    GoalContributions,
    Budgets,
    BudgetCategories,
    Debts,
    DebtPayments,
    RecurringTransactions,
    ExchangeRates,
    BalanceSnapshots,
    AuditLogs,
    BackupHistories,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  AppDatabase.forTesting(super.e);

  /// Referential integrity is enforced by `PRAGMA foreign_keys = ON` in
  /// [migration]'s `beforeOpen`, not here.
  static QueryExecutor _open() => driftDatabase(name: 'fintrack');

  /// Section 21.9 of the spec: migrations are planned from v1.
  ///
  /// v2 — recurring rules (wallet monthly fees), budget alert memory,
  ///      link from an operation to the rule that generated it.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          if (details.wasCreated) {
            await _seed();
          }
        },
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          debugPrint('FinTrack: migration $from -> $to');
          // Each step only adds nullable or defaulted columns, so existing
          // rows stay valid and no data is rewritten.
          if (from < 2) {
            await m.addColumn(transactions, transactions.recurringId);
            await m.addColumn(
                recurringTransactions, recurringTransactions.source);
            await m.addColumn(
                recurringTransactions, recurringTransactions.dayOfMonth);
            await m.addColumn(
                recurringTransactions, recurringTransactions.lastRunOn);
            await m.addColumn(
                recurringTransactions, recurringTransactions.occurrences);
            await m.addColumn(budgets, budgets.lastAlertLevel);
            await m.addColumn(budgets, budgets.lastAlertPeriodStart);
          }
        },
      );

  // ───────────────────────────── Seeding ──────────────────────────────────

  Future<void> _seed() async {
    await transaction(() async {
      final now = DateTime.now();

      await into(persons).insert(
        PersonsCompanion.insert(
          id: Ids.newId(),
          fullName: 'Moi-même',
          relation: const Value('Propriétaire de l’application'),
          colorId: const Value('teal'),
          isSelf: const Value(true),
          sortOrder: const Value(0),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );

      for (var i = 0; i < Currencies.all.length; i++) {
        final c = Currencies.all[i];
        await into(currencyPrefs).insert(
          CurrencyPrefsCompanion.insert(
            code: c.code,
            isEnabled: Value(i < 4),
            sortOrder: Value(i),
          ),
        );
      }

      await batch((b) {
        b.insertAll(categories, [
          ..._seedCategories(CategoryKind.expense, const [
            ('Alimentation', 'restaurant', '#F59E0B'),
            ('Transport', 'directions_bus', '#0EA5E9'),
            ('Santé', 'health_and_safety', '#E11D48'),
            ('Éducation', 'school', '#6366F1'),
            ('Logement', 'home', '#8B5CF6'),
            ('Communication', 'wifi', '#14B8A6'),
            ('Famille', 'family_restroom', '#EC4899'),
            ('Loisirs', 'sports_esports', '#22C55E'),
            ('Vêtements', 'checkroom', '#CA8A04'),
            ('Factures', 'receipt_long', '#64748B'),
            ('Investissement', 'trending_up', '#0F766E'),
            ('Frais bancaires', 'account_balance', '#D97706'),
            ('Autres dépenses', 'more_horiz', '#94A3B8'),
          ]),
          ..._seedCategories(CategoryKind.income, const [
            ('Salaire', 'payments', '#16A34A'),
            ('Commerce', 'storefront', '#0EA5E9'),
            ('Freelance', 'work', '#6366F1'),
            ('Cadeau', 'card_giftcard', '#EC4899'),
            ('Investissement', 'savings', '#14B8A6'),
            ('Remboursement', 'replay', '#F59E0B'),
            ('Autres revenus', 'more_horiz', '#94A3B8'),
          ]),
        ]);
      });

      await batch((b) {
        b.insertAll(appSettings, const [
          SettingRow(key: 'primaryCurrency', value: 'BIF'),
          SettingRow(key: 'locale', value: 'fr'),
          SettingRow(key: 'themeMode', value: 'system'),
          SettingRow(key: 'hideBalancesByDefault', value: 'true'),
          SettingRow(key: 'autoLockMinutes', value: '2'),
          SettingRow(key: 'onboardingDone', value: 'false'),
        ]);
      });
    });
  }

  List<CategoriesCompanion> _seedCategories(
    CategoryKind kind,
    List<(String, String, String)> defs,
  ) {
    final now = DateTime.now();
    return [
      for (var i = 0; i < defs.length; i++)
        CategoriesCompanion.insert(
          id: Ids.newId(),
          name: defs[i].$1,
          kind: kind.name,
          iconName: Value(defs[i].$2),
          colorHex: Value(defs[i].$3),
          isSystem: const Value(true),
          sortOrder: Value(i),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
    ];
  }

  // ─────────────────────────── Shared helpers ─────────────────────────────

  Future<String?> settingValue(String key) async {
    final row = await (select(appSettings)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Stream<String?> watchSetting(String key) =>
      (select(appSettings)..where((t) => t.key.equals(key)))
          .watchSingleOrNull()
          .map((r) => r?.value);

  Future<void> setSetting(String key, String? value) =>
      into(appSettings).insertOnConflictUpdate(
        SettingRow(key: key, value: value),
      );

  Future<void> logAudit({
    required String entity,
    required String entityId,
    required String action,
    String? oldValue,
    String? newValue,
    String? reason,
  }) =>
      into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: Ids.newId(),
          entity: entity,
          entityId: entityId,
          action: action,
          oldValue: Value(oldValue),
          newValue: Value(newValue),
          reason: Value(reason),
        ),
      );
}
