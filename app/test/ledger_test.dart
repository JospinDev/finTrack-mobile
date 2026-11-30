import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/ledger/ledger_models.dart';
import 'package:fintrack/core/ledger/ledger_queries.dart';
import 'package:fintrack/core/ledger/ledger_service.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:flutter_test/flutter_test.dart';

/// The validation table of section 17 of the spec, as executable tests.
void main() {
  late AppDatabase db;
  late LedgerService ledger;
  late LedgerQueries queries;
  late String personId;

  /// BIF has no minor unit, so 1 BIF == 1 minor unit throughout.
  Money bif(int amount) => Money(amount, 'BIF');

  Future<String> makeWallet({
    required String name,
    int initial = 0,
    String currency = 'BIF',
  }) async {
    final id = Ids.newId();
    await db.into(db.wallets).insert(
          WalletsCompanion.insert(
            id: id,
            personId: personId,
            name: name,
            walletType: WalletType.mobileMoney.name,
            currencyCode: currency,
            initialBalanceMinor: Value(initial),
            cachedBalanceMinor: Value(initial),
          ),
        );
    return id;
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    ledger = LedgerService(db);
    queries = LedgerQueries(db);

    personId = Ids.newId();
    await db.into(db.persons).insert(
          PersonsCompanion.insert(
            id: personId,
            fullName: 'Jospin',
            isSelf: const Value(true),
          ),
        );
  });

  tearDown(() => db.close());

  group('Money', () {
    test('refuses to add different currencies', () {
      expect(
        () => bif(1000) + Money(10, 'USD'),
        throwsA(isA<CurrencyMismatchError>()),
      );
    });

    test('parses grouped and decimal input per currency scale', () {
      expect(Money.tryParse('1 850 000', 'BIF')!.minor, 1850000);
      expect(Money.tryParse('1.850.000', 'BIF')!.minor, 1850000);
      expect(Money.tryParse('12,50', 'USD')!.minor, 1250);
      // BIF has no decimals: the value rounds to whole units.
      expect(Money.tryParse('12,50', 'BIF')!.minor, 13);
    });

    test('keeps currencies separate in a bag', () {
      final bag = MoneyBag()
        ..add(bif(500000))
        ..add(Money(20000, 'USD'))
        ..add(bif(100000));
      expect(bag.currencyCount, 2);
      expect(bag.of('BIF').minor, 600000);
      expect(bag.of('USD').minor, 20000);
    });

    test('reports currencies it cannot convert instead of dropping them', () {
      final bag = MoneyBag()
        ..add(bif(500000))
        ..add(Money(20000, 'USD'));
      final result = bag.convertedTo('BIF', (from, to) => null);
      expect(result.missing, ['USD']);
      expect(result.total.minor, 500000);
    });
  });

  group('expenses and fees (BR-005, BR-007)', () {
    test('withdrawal of 100 000 with 2 000 fee debits 102 000', () async {
      final wallet = await makeWallet(name: 'EcoCash', initial: 500000);

      await ledger.post(
        OutflowDraft(
          walletId: wallet,
          amount: bif(100000),
          fee: bif(2000),
          type: TxType.withdrawal,
          date: DateTime.now(),
        ),
      );

      expect((await ledger.balanceOf(wallet)).minor, 398000);

      final stats = await queries.watchWalletStats(wallet).first;
      // The fee is reported apart from the principal, not merged into it.
      expect(stats.expense.minor, 100000);
      expect(stats.fees.minor, 2000);
    });

    test('expense without fee debits only the amount', () async {
      final wallet = await makeWallet(name: 'Cash', initial: 50000);
      await ledger.post(
        OutflowDraft(
          walletId: wallet,
          amount: bif(20000),
          fee: bif(0),
          type: TxType.expense,
          date: DateTime.now(),
        ),
      );
      expect((await ledger.balanceOf(wallet)).minor, 30000);
      final stats = await queries.watchWalletStats(wallet).first;
      expect(stats.fees.minor, 0);
    });

    test('rejects a zero or negative amount', () async {
      final wallet = await makeWallet(name: 'Cash');
      expect(
        () => ledger.post(OutflowDraft(
          walletId: wallet,
          amount: bif(0),
          fee: bif(0),
          type: TxType.expense,
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );
    });

    test('rejects an amount in the wrong currency (BR-003)', () async {
      final wallet = await makeWallet(name: 'Banque', currency: 'USD');
      expect(
        () => ledger.post(OutflowDraft(
          walletId: wallet,
          amount: bif(1000),
          fee: bif(0),
          type: TxType.expense,
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );
    });
  });

  group('income (BR-006)', () {
    test('credits the wallet and nets off a fee', () async {
      final wallet = await makeWallet(name: 'Lumicash');
      await ledger.post(
        InflowDraft(
          walletId: wallet,
          amount: bif(450000),
          fee: bif(500),
          type: TxType.income,
          date: DateTime.now(),
        ),
      );
      expect((await ledger.balanceOf(wallet)).minor, 449500);

      final stats = await queries.watchWalletStats(wallet).first;
      // Gross income stays visible; the fee is its own figure.
      expect(stats.income.minor, 450000);
      expect(stats.fees.minor, 500);
    });

    test('refuses a fee that swallows the whole amount', () async {
      final wallet = await makeWallet(name: 'Lumicash');
      expect(
        () => ledger.post(InflowDraft(
          walletId: wallet,
          amount: bif(1000),
          fee: bif(1000),
          type: TxType.income,
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );
    });
  });

  group('transfers (BR-008, BR-009, BR-011)', () {
    test('50 000 with 1 000 fee debits 51 000 and credits 50 000', () async {
      final from = await makeWallet(name: 'EcoCash', initial: 200000);
      final to = await makeWallet(name: 'Lumicash', initial: 10000);

      await ledger.post(
        TransferDraft(
          fromWalletId: from,
          toWalletId: to,
          amountSent: bif(50000),
          amountReceived: bif(50000),
          fee: bif(1000),
          date: DateTime.now(),
        ),
      );

      expect((await ledger.balanceOf(from)).minor, 149000);
      expect((await ledger.balanceOf(to)).minor, 60000);
    });

    test('is counted as neither income nor expense', () async {
      final from = await makeWallet(name: 'A', initial: 100000);
      final to = await makeWallet(name: 'B');

      await ledger.post(
        TransferDraft(
          fromWalletId: from,
          toWalletId: to,
          amountSent: bif(40000),
          amountReceived: bif(40000),
          fee: bif(0),
          date: DateTime.now(),
        ),
      );

      final now = DateTime.now();
      final stats = await queries
          .watchPeriodStats(
            currencyCode: 'BIF',
            from: DateTime(now.year, now.month, 1),
            to: DateTime(now.year, now.month + 1, 1),
          )
          .first;

      expect(stats.income.minor, 0);
      expect(stats.expense.minor, 0);
      expect(stats.transferVolume.minor, 40000);
    });

    test('refuses a transfer to the same wallet', () async {
      final w = await makeWallet(name: 'A', initial: 1000);
      expect(
        () => ledger.post(TransferDraft(
          fromWalletId: w,
          toWalletId: w,
          amountSent: bif(100),
          amountReceived: bif(100),
          fee: bif(0),
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );
    });

    test('refuses a cross-currency transfer without a rate', () async {
      final from = await makeWallet(name: 'BIF', initial: 1000000);
      final to = await makeWallet(name: 'USD', currency: 'USD');

      expect(
        () => ledger.post(TransferDraft(
          fromWalletId: from,
          toWalletId: to,
          amountSent: bif(290000),
          amountReceived: Money(10000, 'USD'),
          fee: bif(0),
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );
    });

    test('records the dated rate of a cross-currency transfer', () async {
      final from = await makeWallet(name: 'BIF', initial: 1000000);
      final to = await makeWallet(name: 'USD', currency: 'USD');

      await ledger.post(
        TransferDraft(
          fromWalletId: from,
          toWalletId: to,
          amountSent: bif(290000),
          amountReceived: Money(10000, 'USD'),
          fee: bif(0),
          date: DateTime.now(),
          exchangeRate: 0.000345,
        ),
      );

      expect((await ledger.balanceOf(from)).minor, 710000);
      expect((await ledger.balanceOf(to)).minor, 10000);

      final rate = await queries.latestRate('BIF', 'USD');
      expect(rate, isNotNull);
      expect(rate!.rate, closeTo(0.000345, 1e-9));
    });

    test('leaves both balances untouched when the post fails', () async {
      final from = await makeWallet(name: 'A', initial: 100000);
      final to = await makeWallet(name: 'B', initial: 5000);

      // A fee in the wrong currency must abort the whole operation.
      await expectLater(
        ledger.post(TransferDraft(
          fromWalletId: from,
          toWalletId: to,
          amountSent: bif(10000),
          amountReceived: bif(10000),
          fee: Money(100, 'USD'),
          date: DateTime.now(),
        )),
        throwsA(isA<LedgerException>()),
      );

      expect((await ledger.balanceOf(from)).minor, 100000);
      expect((await ledger.balanceOf(to)).minor, 5000);
      expect((await db.select(db.transactions).get()), isEmpty);
    });
  });

  group('voiding and reversal (BR-010, BR-012)', () {
    test('a voided operation stops counting but stays on file', () async {
      final wallet = await makeWallet(name: 'EcoCash', initial: 100000);
      final posted = await ledger.post(
        OutflowDraft(
          walletId: wallet,
          amount: bif(30000),
          fee: bif(1000),
          type: TxType.expense,
          date: DateTime.now(),
        ),
      );
      expect((await ledger.balanceOf(wallet)).minor, 69000);

      await ledger.voidTransaction(posted.id, 'Erreur de saisie');

      expect((await ledger.balanceOf(wallet)).minor, 100000);
      final rows = await db.select(db.transactions).get();
      expect(rows, hasLength(1));
      expect(rows.single.status, TxStatus.voided.name);
      expect(rows.single.voidReason, 'Erreur de saisie');
    });

    test('requires a reason to void', () async {
      final wallet = await makeWallet(name: 'A', initial: 1000);
      final posted = await ledger.post(OutflowDraft(
        walletId: wallet,
        amount: bif(100),
        fee: bif(0),
        type: TxType.expense,
        date: DateTime.now(),
      ));
      expect(
        () => ledger.voidTransaction(posted.id, '   '),
        throwsA(isA<LedgerException>()),
      );
    });

    test('a reversal posts the opposite and keeps both operations', () async {
      final wallet = await makeWallet(name: 'EcoCash', initial: 100000);
      final posted = await ledger.post(
        OutflowDraft(
          walletId: wallet,
          amount: bif(25000),
          fee: bif(500),
          type: TxType.expense,
          date: DateTime.now(),
        ),
      );

      await ledger.reverseTransaction(posted.id, 'Remboursement obtenu');

      expect((await ledger.balanceOf(wallet)).minor, 100000);
      expect((await db.select(db.transactions).get()), hasLength(2));
    });
  });

  group('balance integrity (§13.5)', () {
    test('balance = initial + credits - debits', () async {
      final wallet = await makeWallet(name: 'Banque', initial: 1000000);

      await ledger.post(InflowDraft(
        walletId: wallet,
        amount: bif(450000),
        fee: bif(0),
        type: TxType.income,
        date: DateTime.now(),
      ));
      await ledger.post(OutflowDraft(
        walletId: wallet,
        amount: bif(120000),
        fee: bif(3000),
        type: TxType.expense,
        date: DateTime.now(),
      ));

      expect((await ledger.balanceOf(wallet)).minor, 1327000);
    });

    test('a corrupted cache is repaired by a recompute', () async {
      final wallet = await makeWallet(name: 'A', initial: 10000);
      await ledger.post(OutflowDraft(
        walletId: wallet,
        amount: bif(2500),
        fee: bif(0),
        type: TxType.expense,
        date: DateTime.now(),
      ));

      // Simulate a bad cache, as a crashed migration or a restore might.
      await (db.update(db.wallets)..where((w) => w.id.equals(wallet)))
          .write(const WalletsCompanion(cachedBalanceMinor: Value(999999)));

      final changed = await ledger.recomputeAllBalances();
      expect(changed, 1);

      final row = await (db.select(db.wallets)
            ..where((w) => w.id.equals(wallet)))
          .getSingle();
      expect(row.cachedBalanceMinor, 7500);
    });

    test('references are unique across operations', () async {
      final wallet = await makeWallet(name: 'A', initial: 1000000);
      final refs = <String>{};
      for (var i = 0; i < 25; i++) {
        final p = await ledger.post(OutflowDraft(
          walletId: wallet,
          amount: bif(10),
          fee: bif(0),
          type: TxType.expense,
          date: DateTime.now(),
        ));
        refs.add(p.reference);
      }
      expect(refs, hasLength(25));
    });
  });

  group('reconciliation (§11.6)', () {
    test('posts the gap as a traceable correction, with a snapshot', () async {
      final wallet = await makeWallet(name: 'EcoCash', initial: 100000);

      // The operator says 97 500; the app computes 100 000.
      await ledger.post(
        AdjustmentDraft(
          walletId: wallet,
          delta: bif(-2500),
          date: DateTime.now(),
          reason: 'Frais non enregistrés',
        ),
      );

      expect((await ledger.balanceOf(wallet)).minor, 97500);

      final snapshots = await db.select(db.balanceSnapshots).get();
      expect(snapshots, hasLength(1));
      expect(snapshots.single.balanceMinor, 97500);

      final audit = await db.select(db.auditLogs).get();
      expect(audit.any((a) => a.action == 'adjust'), isTrue);
    });

    test('refuses a zero adjustment', () async {
      final wallet = await makeWallet(name: 'A', initial: 1000);
      expect(
        () => ledger.post(AdjustmentDraft(
          walletId: wallet,
          delta: bif(0),
          date: DateTime.now(),
          reason: 'rien',
        )),
        throwsA(isA<LedgerException>()),
      );
    });
  });

  group('multi-person totals (BR-016)', () {
    test('keeps each owner\'s money identifiable', () async {
      final brother = Ids.newId();
      await db.into(db.persons).insert(
            PersonsCompanion.insert(id: brother, fullName: 'Mon frère'),
          );

      await makeWallet(name: 'Mon EcoCash', initial: 350000);
      await db.into(db.wallets).insert(
            WalletsCompanion.insert(
              id: Ids.newId(),
              personId: brother,
              name: 'Lumicash famille',
              walletType: WalletType.mobileMoney.name,
              currencyCode: 'BIF',
              initialBalanceMinor: const Value(500000),
              cachedBalanceMinor: const Value(500000),
            ),
          );

      final mine = await queries.watchTotals(onlyMine: true).first;
      final all = await queries.watchTotals().first;

      expect(mine.of('BIF').minor, 350000);
      expect(all.of('BIF').minor, 850000);
    });
  });

  group('persistence', () {
    test('audit log records every posting', () async {
      final wallet = await makeWallet(name: 'A', initial: 1000);
      await ledger.post(OutflowDraft(
        walletId: wallet,
        amount: bif(100),
        fee: bif(0),
        type: TxType.expense,
        date: DateTime.now(),
      ));
      final audit = await db.select(db.auditLogs).get();
      expect(audit.where((a) => a.action == 'post'), hasLength(1));
    });
  });
}
