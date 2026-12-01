import 'package:drift/drift.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_service.dart';
import '../money/money.dart';
import '../utils/ids.dart';

/// Debts and receivables (§11.5).
///
/// Lending and borrowing move money between people; they do not make anyone
/// richer or poorer. So when a debt is tied to a wallet, the money movement
/// is posted as `debtOut` / `debtIn`, which change wallet balances but are
/// excluded from income and expense reports — exactly like an internal
/// transfer (BR-008 applied to debts).
class DebtService {
  DebtService(this.db) : ledger = LedgerService(db);

  final AppDatabase db;
  final LedgerService ledger;

  Stream<List<DebtView>> watchDebts() => db
      .customSelect(
        'SELECT COUNT(*) AS c FROM debts',
        readsFrom: {db.debts, db.debtPayments, db.persons},
      )
      .watch()
      .asyncMap((_) => _all());

  Future<List<DebtView>> _all() async {
    final debts = await (db.select(db.debts)
          ..orderBy([
            (d) => OrderingTerm.asc(d.isSettled),
            (d) => OrderingTerm.asc(d.dueOn),
          ]))
        .get();
    if (debts.isEmpty) return const [];
    final payments = await (db.select(db.debtPayments)
          ..orderBy([(p) => OrderingTerm.desc(p.paidOn)]))
        .get();
    final people = await db.select(db.persons).get();
    final byId = {for (final p in people) p.id: p};

    return [
      for (final d in debts)
        if (byId[d.personId] != null)
          DebtView(
            row: d,
            person: byId[d.personId]!,
            payments: payments.where((p) => p.debtId == d.id).toList(),
          ),
    ];
  }

  /// Records a new debt. With [walletId], the money is also moved: lending
  /// takes it out of the wallet, borrowing puts it in.
  Future<String> create({
    required String personId,
    required String personName,
    required DebtDirection direction,
    required Money amount,
    required DateTime openedOn,
    DateTime? dueOn,
    String? description,
    String? walletId,
  }) async {
    if (!amount.isPositive) {
      throw const LedgerException('Le montant doit être supérieur à zéro.');
    }
    final id = Ids.newId();

    await db.transaction(() async {
      await db.into(db.debts).insert(DebtsCompanion.insert(
            id: id,
            personId: personId,
            direction: direction.name,
            principalMinor: amount.minor,
            currencyCode: amount.currencyCode,
            walletId: Value(walletId),
            openedOn: openedOn,
            dueOn: Value(dueOn),
            description: Value(description),
          ));

      if (walletId != null) {
        final lending = direction == DebtDirection.owedToMe;
        await ledger.post(lending
            ? OutflowDraft(
                walletId: walletId,
                amount: amount,
                fee: Money.zero(amount.currencyCode),
                type: TxType.debtOut,
                date: openedOn,
                description: 'Prêt à $personName',
                counterparty: personName,
                debtId: id,
              )
            : InflowDraft(
                walletId: walletId,
                amount: amount,
                fee: Money.zero(amount.currencyCode),
                type: TxType.debtIn,
                date: openedOn,
                description: 'Emprunt auprès de $personName',
                counterparty: personName,
                debtId: id,
              ));
      }

      await db.logAudit(
        entity: 'debt',
        entityId: id,
        action: 'create',
        newValue: '${direction.name} ${amount.minor} ${amount.currencyCode}',
      );
    });
    return id;
  }

  /// Records a repayment, optionally moving the money in a wallet. A payment
  /// larger than what is left is refused rather than silently capped.
  Future<void> recordPayment({
    required DebtView debt,
    required Money amount,
    required DateTime paidOn,
    String? walletId,
    String? note,
  }) async {
    if (!amount.isPositive) {
      throw const LedgerException('Le montant doit être supérieur à zéro.');
    }
    if (amount > debt.remaining) {
      throw LedgerException(
        'Il ne reste que ${debt.remaining.minor} ${debt.row.currencyCode} '
        'à rembourser.',
        field: 'amount',
      );
    }

    await db.transaction(() async {
      String? txId;
      if (walletId != null) {
        // Repayment flows the other way from the original loan.
        final iReceive = debt.direction == DebtDirection.owedToMe;
        final posted = await ledger.post(iReceive
            ? InflowDraft(
                walletId: walletId,
                amount: amount,
                fee: Money.zero(amount.currencyCode),
                type: TxType.debtIn,
                date: paidOn,
                description: 'Remboursement de ${debt.person.fullName}',
                counterparty: debt.person.fullName,
                debtId: debt.row.id,
                notes: note,
              )
            : OutflowDraft(
                walletId: walletId,
                amount: amount,
                fee: Money.zero(amount.currencyCode),
                type: TxType.debtOut,
                date: paidOn,
                description: 'Remboursement à ${debt.person.fullName}',
                counterparty: debt.person.fullName,
                debtId: debt.row.id,
                notes: note,
              ));
        txId = posted.id;
      }

      await db.into(db.debtPayments).insert(DebtPaymentsCompanion.insert(
            id: Ids.newId(),
            debtId: debt.row.id,
            amountMinor: amount.minor,
            paidOn: paidOn,
            transactionId: Value(txId),
            note: Value(note),
          ));

      final settled = (debt.remaining - amount).isZero;
      if (settled) {
        await (db.update(db.debts)..where((d) => d.id.equals(debt.row.id)))
            .write(DebtsCompanion(
          isSettled: const Value(true),
          updatedAt: Value(DateTime.now()),
        ));
      }

      await db.logAudit(
        entity: 'debt',
        entityId: debt.row.id,
        action: settled ? 'settle' : 'payment',
        newValue: '${amount.minor} ${amount.currencyCode}',
      );
    });
  }
}

class DebtView {
  const DebtView({
    required this.row,
    required this.person,
    required this.payments,
  });

  final DebtRow row;
  final PersonRow person;
  final List<DebtPaymentRow> payments;

  DebtDirection get direction => DebtDirection.parse(row.direction);
  Money get principal => Money(row.principalMinor, row.currencyCode);

  Money get paid => Money(
        payments.fold(0, (s, p) => s + p.amountMinor),
        row.currencyCode,
      );

  Money get remaining {
    final r = principal - paid;
    return r.isNegative ? Money.zero(row.currencyCode) : r;
  }

  double get progress =>
      row.principalMinor == 0 ? 1 : (paid.minor / row.principalMinor).clamp(0, 1);

  bool get isSettled => row.isSettled || remaining.isZero;

  int? get daysLeft => row.dueOn == null
      ? null
      : DateTime(row.dueOn!.year, row.dueOn!.month, row.dueOn!.day)
          .difference(DateTime(
              DateTime.now().year, DateTime.now().month, DateTime.now().day))
          .inDays;

  bool get isOverdue => !isSettled && daysLeft != null && daysLeft! < 0;
}
