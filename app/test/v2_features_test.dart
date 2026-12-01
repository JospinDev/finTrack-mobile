import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/budgets/budget_service.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/debts/debt_service.dart';
import 'package:fintrack/core/ledger/ledger_models.dart';
import 'package:fintrack/core/ledger/ledger_queries.dart';
import 'package:fintrack/core/ledger/ledger_service.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerService ledger;
  late String me;
  late String brother;
  late String wallet;
  late String foodCat;

  Money bif(int v) => Money(v, 'BIF');
  final now = DateTime(2026, 12, 15, 12);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    ledger = LedgerService(db);
    me = Ids.newId();
    brother = Ids.newId();
    await db.into(db.persons).insert(
        PersonsCompanion.insert(id: me, fullName: 'Moi', isSelf: const Value(true)));
    await db.into(db.persons).insert(
        PersonsCompanion.insert(id: brother, fullName: 'Mon frère'));
    wallet = Ids.newId();
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          id: wallet,
          personId: me,
          name: 'EcoCash',
          walletType: WalletType.mobileMoney.name,
          currencyCode: 'BIF',
          initialBalanceMinor: const Value(1000000),
          cachedBalanceMinor: const Value(1000000),
        ));
    foodCat = Ids.newId();
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        id: foodCat, name: 'Alimentation', kind: CategoryKind.expense.name));
  });

  tearDown(() => db.close());

  Future<void> spend(int amount, {int fee = 0, String? category, DateTime? on}) =>
      ledger.post(OutflowDraft(
        walletId: wallet,
        amount: bif(amount),
        fee: bif(fee),
        type: TxType.expense,
        date: on ?? DateTime(2026, 12, 10),
        categoryId: category,
      ));

  group('budgets', () {
    test('a category budget counts principal only, in its categories', () async {
      final service = BudgetService(db);
      await service.save(
        name: 'Courses',
        amount: bif(100000),
        period: BudgetPeriod.monthly,
        categoryIds: [foodCat],
      );
      await spend(40000, fee: 1000, category: foodCat);
      await spend(99999); // uncategorised: outside this budget

      final view = (await service.computeAll(now: now)).single;
      expect(view.spent.minor, 40000);
    });

    test('a global budget includes fees, the real outflow', () async {
      final service = BudgetService(db);
      await service.save(
        name: 'Total',
        amount: bif(100000),
        period: BudgetPeriod.monthly,
        categoryIds: const [],
      );
      await spend(40000, fee: 2000);

      final view = (await service.computeAll(now: now)).single;
      expect(view.spent.minor, 42000);
    });

    test('each threshold alerts once per period', () async {
      final service = BudgetService(db);
      await service.save(
        name: 'Courses',
        amount: bif(100000),
        period: BudgetPeriod.monthly,
        categoryIds: [foodCat],
      );

      await spend(72000, category: foodCat);
      var alerts = await service.evaluateAlerts(now: now);
      expect(alerts.single.level, 1);

      await spend(1000, category: foodCat);
      alerts = await service.evaluateAlerts(now: now);
      expect(alerts, isEmpty, reason: 'still 70 %: no repeat');

      await spend(20000, category: foodCat);
      alerts = await service.evaluateAlerts(now: now);
      expect(alerts.single.level, 2);

      await spend(10000, category: foodCat);
      alerts = await service.evaluateAlerts(now: now);
      expect(alerts.single.level, 3);
    });

    test('a new month resets the alerts', () async {
      final service = BudgetService(db);
      await service.save(
        name: 'Courses',
        amount: bif(100000),
        period: BudgetPeriod.monthly,
        categoryIds: [foodCat],
      );
      await spend(80000, category: foodCat);
      await service.evaluateAlerts(now: now);

      await spend(75000, category: foodCat, on: DateTime(2027, 1, 5));
      final alerts = await service.evaluateAlerts(now: DateTime(2027, 1, 6));
      expect(alerts.single.level, 1);
    });

    test('daily allowance and projection', () async {
      final service = BudgetService(db);
      await service.save(
        name: 'Total',
        amount: bif(310000),
        period: BudgetPeriod.monthly,
        categoryIds: const [],
      );
      await spend(140000);

      // 15 Dec: 14 days elapsed of 31, 17 left.
      final v = (await service.computeAll(now: now)).single;
      expect(v.daysLeft, 17);
      expect(v.dailyAllowance!.minor, (170000 / 17).floor());
      expect(v.projected.minor, (140000 / 14 * 31).round());
    });
  });

  group('debts', () {
    test('lending moves money out but is not an expense', () async {
      final service = DebtService(db);
      await service.create(
        personId: brother,
        personName: 'Mon frère',
        direction: DebtDirection.owedToMe,
        amount: bif(200000),
        openedOn: DateTime(2026, 12, 1),
        walletId: wallet,
      );

      expect((await ledger.balanceOf(wallet)).minor, 800000);

      final stats = await LedgerQueries(db)
          .watchPeriodStats(
            currencyCode: 'BIF',
            from: DateTime(2026, 12, 1),
            to: DateTime(2027, 1, 1),
          )
          .first;
      expect(stats.expense.minor, 0);
      expect(stats.income.minor, 0);
    });

    test('repayments bring money back and settle the debt', () async {
      final service = DebtService(db);
      await service.create(
        personId: brother,
        personName: 'Mon frère',
        direction: DebtDirection.owedToMe,
        amount: bif(200000),
        openedOn: DateTime(2026, 12, 1),
        walletId: wallet,
      );

      var debt = (await service.watchDebts().first).single;
      await service.recordPayment(
        debt: debt,
        amount: bif(150000),
        paidOn: DateTime(2026, 12, 10),
        walletId: wallet,
      );
      debt = (await service.watchDebts().first).single;
      expect(debt.remaining.minor, 50000);
      expect(debt.isSettled, isFalse);

      await service.recordPayment(
        debt: debt,
        amount: bif(50000),
        paidOn: DateTime(2026, 12, 12),
        walletId: wallet,
      );
      debt = (await service.watchDebts().first).single;
      expect(debt.isSettled, isTrue);
      expect((await ledger.balanceOf(wallet)).minor, 1000000);
    });

    test('refuses a repayment larger than what is owed', () async {
      final service = DebtService(db);
      await service.create(
        personId: brother,
        personName: 'Mon frère',
        direction: DebtDirection.iOwe,
        amount: bif(50000),
        openedOn: DateTime(2026, 12, 1),
      );
      final debt = (await service.watchDebts().first).single;
      expect(
        () => service.recordPayment(
          debt: debt,
          amount: bif(60000),
          paidOn: DateTime(2026, 12, 2),
        ),
        throwsA(isA<LedgerException>()),
      );
    });
  });

  group('fee-only operations', () {
    test('show the fee as their headline amount', () async {
      await ledger.post(FeeDraft(
        walletId: wallet,
        amount: bif(3500),
        date: DateTime(2026, 12, 1),
        description: 'Frais SMS',
      ));
      final tx = (await LedgerQueries(db).watchTransactions().first).single;
      expect(tx.principalAmount.minor, 3500);
      expect(tx.fee.minor, 3500);
      expect((await ledger.balanceOf(wallet)).minor, 996500);
    });
  });
}
