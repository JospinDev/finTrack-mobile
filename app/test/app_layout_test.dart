import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/app_router.dart';
import 'package:fintrack/core/budgets/budget_service.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/debts/debt_service.dart';
import 'package:fintrack/core/ledger/ledger_models.dart';
import 'package:fintrack/core/ledger/ledger_service.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/providers/app_providers.dart';
import 'package:fintrack/core/recurring/recurring_engine.dart';
import 'package:fintrack/core/security/security_service.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:fintrack/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// No PIN, no biometrics, no platform channels.
class _NoLockSecurity extends SecurityService {
  @override
  Future<bool> hasPin() async => false;

  @override
  Future<BiometricStatus> biometricStatus() async =>
      BiometricStatus.notEnrolled;
}

Money bif(int v) => Money(v, 'BIF');

/// Fills the database the way a real user's would look after a few weeks:
/// long names, three currencies, fees, a budget over its alert threshold, a
/// debt, a monthly bank fee and a recurring rule waiting for confirmation.
Future<String> seed(AppDatabase db) async {
  final me = (await db.select(db.persons).get()).firstWhere((p) => p.isSelf);
  final brother = Ids.newId();
  await db.into(db.persons).insert(PersonsCompanion.insert(
        id: brother,
        fullName: 'Jean-Baptiste Ndayishimiye',
        relation: const Value('Mon frère'),
      ));

  Future<String> wallet(String name, WalletType type, String currency,
      int initial, String person,
      {String? purpose, String? phone, String palette = 'ocean'}) async {
    final id = Ids.newId();
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          id: id,
          personId: person,
          name: name,
          walletType: type.name,
          currencyCode: currency,
          providerName: const Value('BANCOBU'),
          initialBalanceMinor: Value(initial),
          cachedBalanceMinor: Value(initial),
          purpose: Value(purpose),
          paletteId: Value(palette),
        ));
    if (phone != null) {
      await db.into(db.walletIdentifiers).insert(WalletIdentifiersCompanion.insert(
            id: Ids.newId(),
            walletId: id,
            identifierType: IdentifierType.phone.name,
            identifierValue: phone,
            accountHolderName: const Value('Jospin Hakizimana Nkurunziza'),
            isPrimary: const Value(true),
          ));
    }
    return id;
  }

  final bank = await wallet(
    'Compte courant principal BANCOBU très long',
    WalletType.bank, 'BIF', 12850000, me.id,
    purpose: 'Épargne familiale et dépenses de la maison', phone: '+257 79 12 34 56',
  );
  final eco = await wallet('EcoCash', WalletType.mobileMoney, 'BIF', 850000,
      me.id, phone: '+257 68 98 76 54', palette: 'violet');
  await wallet('Dollars', WalletType.cash, 'USD', 25000, me.id, palette: 'emerald');
  await wallet('Lumicash famille', WalletType.mobileMoney, 'BIF', 500000, brother,
      palette: 'sunset');

  final cats = await db.select(db.categories).get();
  String cat(String name) => cats.firstWhere((c) => c.name == name).id;

  final ledger = LedgerService(db);
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day.clamp(1, 28), 10);

  await ledger.post(InflowDraft(
    walletId: bank, amount: bif(1450000), fee: bif(0), type: TxType.income,
    date: day, categoryId: cat('Salaire'), description: 'Salaire du mois',
  ));
  await ledger.post(OutflowDraft(
    walletId: eco, amount: bif(100000), fee: bif(2000), type: TxType.withdrawal,
    date: day, description: 'Retrait agent Rohero pour courses de la semaine',
    counterparty: 'Agent EcoCash Rohero',
  ));
  for (var i = 0; i < 8; i++) {
    await ledger.post(OutflowDraft(
      walletId: bank, amount: bif(45000 + i * 7000), fee: bif(i.isEven ? 500 : 0),
      type: TxType.expense, date: day.subtract(Duration(days: i * 3)),
      categoryId: cat(i.isEven ? 'Alimentation' : 'Transport'),
      counterparty: i.isEven ? 'Marché central' : 'Taxi-moto',
    ));
  }
  await ledger.post(TransferDraft(
    fromWalletId: bank, toWalletId: eco, amountSent: bif(200000),
    amountReceived: bif(200000), fee: bif(1500), date: day,
  ));

  await BudgetService(db).save(
    name: 'Courses et transport du mois',
    amount: bif(300000),
    period: BudgetPeriod.monthly,
    categoryIds: const [],
  );

  await db.into(db.savingsGoals).insert(SavingsGoalsCompanion.insert(
        id: Ids.newId(),
        name: 'Acheter un ordinateur portable',
        targetMinor: 1500000,
        currencyCode: 'BIF',
        manualSavedMinor: const Value(600000),
        deadline: Value(now.add(const Duration(days: 180))),
      ));

  await DebtService(db).create(
    personId: brother,
    personName: 'Jean-Baptiste Ndayishimiye',
    direction: DebtDirection.owedToMe,
    amount: bif(250000),
    openedOn: day,
    dueOn: now.add(const Duration(days: 3)),
    walletId: eco,
  );

  await RecurringEngine(db).setWalletFee(
    walletId: bank,
    walletName: 'BANCOBU',
    currencyCode: 'BIF',
    amount: bif(5000),
  );
  await db.into(db.recurringTransactions).insert(
        RecurringTransactionsCompanion.insert(
          id: Ids.newId(),
          name: 'Loyer de la maison',
          transactionType: TxType.expense.name,
          walletId: bank,
          amountMinor: 150000,
          currencyCode: 'BIF',
          frequency: RecurrenceFrequency.monthly.name,
          nextRunOn: now.subtract(const Duration(days: 1)),
        ),
      );
  return bank;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    Intl.defaultLocale = 'fr';
  });

  Future<AppDatabase> boot(WidgetTester tester) async {
    // Galaxy A13: 1080 x 2408 physical px at ~2.6 dpr.
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    // Continuous decorative motion (floating icons) is skipped, exactly as
    // for users who turned on "reduce motion".
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    FlutterSecureStorage.setMockInitialValues({});

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          securityServiceProvider.overrideWithValue(_NoLockSecurity()),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  Future<void> shutdown(WidgetTester tester, AppDatabase db) async {
    appRouter.go('/dashboard');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  }

  /// Regression test for the "blank screen, nav bar in the middle" bug: a
  /// `Center` inside the bottom bar expanded to the full height the Scaffold
  /// offers that slot, so the bar covered the screen and the body got 0 px.
  testWidgets('bottom bar stays at the bottom and the dashboard is visible',
      (tester) async {
    final db = await boot(tester);
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    final navLabel = tester.getCenter(find.text('Accueil'));
    expect(navLabel.dy, greaterThan(screenHeight * 0.85),
        reason: 'Nav bar drifted up to y=${navLabel.dy} of $screenHeight');

    final barBox = tester.getRect(
      find.ancestor(of: find.text('Accueil'), matching: find.byType(Row)).first,
    );
    expect(barBox.height, lessThan(120),
        reason: 'Nav bar is ${barBox.height}px tall');

    expect(find.text('Mon patrimoine'), findsOneWidget);
    expect(tester.getCenter(find.text('Mon patrimoine')).dy,
        lessThan(screenHeight * 0.5));

    await shutdown(tester, db);
  });

  testWidgets('every screen renders real data without overflow or crash',
      (tester) async {
    final db = await boot(tester);
    final bank = await seed(db);
    await tester.pumpAndSettle();

    Future<void> visit(String route) async {
      appRouter.go(route);
      await tester.pumpAndSettle();
      final error = tester.takeException();
      expect(error, isNull,
          reason: 'Screen $route failed:\n'
              '${error is FlutterError ? error.toStringDeep() : error}');
    }

    // Reveal amounts too: masked and revealed layouts differ in width.
    for (final reveal in [false, true]) {
      if (reveal) {
        appRouter.go('/dashboard');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Afficher les montants').first);
        await tester.pumpAndSettle();
      }
      for (final route in [
        '/dashboard',
        '/wallets',
        '/reports',
        '/profile',
        '/wallets/$bank',
        '/wallets/$bank/edit',
        '/persons',
        '/history',
        '/goals',
        '/budgets',
        '/debts',
        '/recurring',
        '/assistant',
        '/analytics',
        '/backup',
        '/security',
        '/settings',
        '/audit',
        '/tx/new?type=expense',
        '/tx/new?type=transfer',
      ]) {
        await visit(route);
      }
    }

    // The centre "+" sheet — the screen that overflowed on the phone.
    appRouter.go('/dashboard');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Quick actions sheet');
    expect(find.text('Dette / prêt'), findsOneWidget);

    await shutdown(tester, db);
  });
}
