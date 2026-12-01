import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/ledger/ledger_queries.dart';
import 'package:fintrack/core/ledger/ledger_service.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/recurring/recurring_engine.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:flutter_test/flutter_test.dart';

/// The monthly bank fee: configured once, charged on the 1st of every month,
/// recorded in the history — and never charged twice.
void main() {
  late AppDatabase db;
  late RecurringEngine engine;
  late LedgerService ledger;
  late String walletId;

  Money bif(int v) => Money(v, 'BIF');

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    engine = RecurringEngine(db);
    ledger = LedgerService(db);

    final person = Ids.newId();
    await db.into(db.persons).insert(
        PersonsCompanion.insert(id: person, fullName: 'Jospin'));
    walletId = Ids.newId();
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          id: walletId,
          personId: person,
          name: 'BANCOBU',
          walletType: WalletType.bank.name,
          currencyCode: 'BIF',
          initialBalanceMinor: const Value(500000),
          cachedBalanceMinor: const Value(500000),
        ));
  });

  tearDown(() => db.close());

  Future<void> configureFee({int amount = 5000, int day = 1, DateTime? on}) =>
      engine.setWalletFee(
        walletId: walletId,
        walletName: 'BANCOBU',
        currencyCode: 'BIF',
        amount: bif(amount),
        dayOfMonth: day,
        today: on ?? DateTime(2026, 11, 30),
      );

  test('first charge is the next 1st, never today', () async {
    await configureFee(on: DateTime(2026, 11, 30));
    final rule = await engine.walletFeeRule(walletId);
    expect(rule!.nextRunOn, DateTime(2026, 12, 1, 6));

    // Set up on the 1st itself: still next month, not today.
    await db.delete(db.recurringTransactions).go();
    await configureFee(on: DateTime(2026, 12, 1, 9));
    final again = await engine.walletFeeRule(walletId);
    expect(again!.nextRunOn, DateTime(2027, 1, 1, 6));
  });

  test('charges each missed month once, dated on the 1st', () async {
    await configureFee();

    // App not opened between 30 Nov and 15 Feb: three months are due.
    final report = await engine.runDue(now: DateTime(2027, 2, 15));
    expect(report.count, 3);

    expect((await ledger.balanceOf(walletId)).minor, 500000 - 3 * 5000);

    final txs = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.transactionDate)]))
        .get();
    expect(txs.map((t) => t.transactionDate), [
      DateTime(2026, 12, 1, 6),
      DateTime(2027, 1, 1, 6),
      DateTime(2027, 2, 1, 6),
    ]);
    expect(txs.every((t) => t.transactionType == TxType.fee.name), isTrue);
    expect(txs.every((t) => t.recurringId != null), isTrue);
  });

  test('running again never charges the same month twice', () async {
    await configureFee();
    final now = DateTime(2027, 1, 10);

    await engine.runDue(now: now);
    await engine.runDue(now: now);
    await engine.runDue(now: now);

    expect(await db.select(db.transactions).get(), hasLength(2));
    expect((await ledger.balanceOf(walletId)).minor, 490000);
  });

  test('concurrent runs (start-up + resume) still charge once', () async {
    await configureFee();
    final now = DateTime(2027, 1, 10);

    await Future.wait([
      engine.runDue(now: now),
      engine.runDue(now: now),
      RecurringEngine(db).runDue(now: now), // a second engine instance
    ]);

    expect(await db.select(db.transactions).get(), hasLength(2));
  });

  test('counts as a fee in reports, not as an expense', () async {
    await configureFee();
    await engine.runDue(now: DateTime(2026, 12, 5));

    final stats = await LedgerQueries(db)
        .watchPeriodStats(
          currencyCode: 'BIF',
          from: DateTime(2026, 12, 1),
          to: DateTime(2027, 1, 1),
        )
        .first;
    expect(stats.fees.minor, 5000);
    expect(stats.expense.minor, 0);
  });

  test('a new amount applies to future months only', () async {
    await configureFee(amount: 5000);
    await engine.runDue(now: DateTime(2026, 12, 2));

    await configureFee(amount: 7000);
    await engine.runDue(now: DateTime(2027, 1, 2));

    final amounts = (await db.select(db.transactionEntries).get())
        .map((e) => e.amountMinor)
        .toList();
    expect(amounts, [5000, 7000]);
  });

  test('switching the fee off stops the charges', () async {
    await configureFee();
    await engine.setWalletFee(
      walletId: walletId,
      walletName: 'BANCOBU',
      currencyCode: 'BIF',
      amount: null,
    );
    final report = await engine.runDue(now: DateTime(2027, 6, 1));
    expect(report.count, 0);
  });

  test('an archived wallet is no longer charged', () async {
    await configureFee();
    await (db.update(db.wallets)..where((w) => w.id.equals(walletId)))
        .write(const WalletsCompanion(isArchived: Value(true)));

    final report = await engine.runDue(now: DateTime(2027, 3, 1));
    expect(report.count, 0);
    expect((await engine.walletFeeRule(walletId))!.isActive, isFalse);
  });

  test('day 31 is clamped to short months and returns to 31', () {
    var d = DateTime(2027, 1, 31, 6);
    final seen = <DateTime>[];
    for (var i = 0; i < 3; i++) {
      d = RecurringEngine.advance(d, RecurrenceFrequency.monthly,
          dayOfMonth: 31);
      seen.add(d);
    }
    expect(seen, [
      DateTime(2027, 2, 28, 6),
      DateTime(2027, 3, 31, 6),
      DateTime(2027, 4, 30, 6),
    ]);
  });

  test('a manual rule waits for confirmation, then posts once', () async {
    final id = Ids.newId();
    await db.into(db.recurringTransactions).insert(
          RecurringTransactionsCompanion.insert(
            id: id,
            name: 'Loyer',
            transactionType: TxType.expense.name,
            walletId: walletId,
            amountMinor: 150000,
            currencyCode: 'BIF',
            frequency: RecurrenceFrequency.monthly.name,
            nextRunOn: DateTime(2026, 12, 5, 6),
            dayOfMonth: const Value(5),
          ),
        );

    final auto = await engine.runDue(now: DateTime(2026, 12, 6));
    expect(auto.count, 0, reason: 'not autoPost: must wait');

    final due = await engine.dueForConfirmation(now: DateTime(2026, 12, 6));
    expect(due.single.id, id);

    await engine.confirm(id);
    expect((await ledger.balanceOf(walletId)).minor, 350000);
    expect(
      (await engine.dueForConfirmation(now: DateTime(2026, 12, 6))),
      isEmpty,
    );
  });
}
