import 'package:drift/drift.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../money/money.dart';
import '../utils/ids.dart';
import 'ledger_models.dart';

/// The single place where financial state changes.
///
/// Nothing else in the app writes to `transactions`, `transaction_entries` or
/// a wallet's cached balance. Every method here runs inside one SQL
/// transaction so an operation is either fully recorded or not at all
/// (BR-011), and every balance stays derivable from the entries (§13.5).
class LedgerService {
  LedgerService(this.db);

  final AppDatabase db;

  // ───────────────────────────── Posting ──────────────────────────────────

  Future<PostedTx> post(TxDraft draft) => switch (draft) {
        OutflowDraft d => _postOutflow(d),
        InflowDraft d => _postInflow(d),
        TransferDraft d => _postTransfer(d),
        AdjustmentDraft d => _postAdjustment(d),
        FeeDraft d => _postFee(d),
      };

  Future<PostedTx> _postFee(FeeDraft d) async {
    _requirePositive(d.amount, 'Le montant des frais doit être supérieur à zéro.');

    return db.transaction(() async {
      final wallet = await _wallet(d.walletId);
      _requireCurrency(wallet, d.amount, 'montant des frais');

      final txId = Ids.newId();
      final ref = await _uniqueReference(d.date);
      await _insertTransaction(id: txId, reference: ref, draft: d);

      await _insertEntry(
        transactionId: txId,
        walletId: wallet.id,
        type: EntryType.debit,
        kind: EntryKind.fee,
        amount: d.amount,
        position: 0,
        memo: d.description,
      );

      await _refreshCachedBalance(wallet.id);
      await db.logAudit(
        entity: 'transaction',
        entityId: txId,
        action: 'post',
        newValue: 'fee ${d.amount.minor} ${d.amount.currencyCode}'
            '${d.recurringId == null ? '' : ' (automatique)'}',
      );
      return PostedTx(id: txId, reference: ref, type: TxType.fee);
    });
  }

  Future<PostedTx> _postOutflow(OutflowDraft d) async {
    _requirePositive(d.amount, 'Le montant doit être supérieur à zéro.');
    _requireNonNegative(d.fee, 'Les frais ne peuvent pas être négatifs.');

    return db.transaction(() async {
      final wallet = await _wallet(d.walletId);
      _requireCurrency(wallet, d.amount, 'montant');
      if (!d.fee.isZero) _requireCurrency(wallet, d.fee, 'frais');

      final txId = Ids.newId();
      final ref = await _uniqueReference(d.date);

      await _insertTransaction(id: txId, reference: ref, draft: d);

      // Principal debit.
      await _insertEntry(
        transactionId: txId,
        walletId: wallet.id,
        type: EntryType.debit,
        kind: EntryKind.principal,
        amount: d.amount,
        position: 0,
      );

      // Fee as its own movement — never merged into the principal (BR-007).
      if (d.fee.isPositive) {
        await _insertEntry(
          transactionId: txId,
          walletId: wallet.id,
          type: EntryType.debit,
          kind: EntryKind.fee,
          amount: d.fee,
          position: 1,
          memo: 'Frais de transaction',
        );
      }

      await _refreshCachedBalance(wallet.id);
      await db.logAudit(
        entity: 'transaction',
        entityId: txId,
        action: 'post',
        newValue: '${d.type.name} ${d.totalDebit.minor} ${d.amount.currencyCode}',
      );
      return PostedTx(id: txId, reference: ref, type: d.type);
    });
  }

  Future<PostedTx> _postInflow(InflowDraft d) async {
    _requirePositive(d.amount, 'Le montant doit être supérieur à zéro.');
    _requireNonNegative(d.fee, 'Les frais ne peuvent pas être négatifs.');
    if (d.fee >= d.amount) {
      throw const LedgerException(
        'Les frais ne peuvent pas atteindre le montant reçu.',
        field: 'fee',
      );
    }

    return db.transaction(() async {
      final wallet = await _wallet(d.walletId);
      _requireCurrency(wallet, d.amount, 'montant');

      final txId = Ids.newId();
      final ref = await _uniqueReference(d.date);

      await _insertTransaction(id: txId, reference: ref, draft: d);

      await _insertEntry(
        transactionId: txId,
        walletId: wallet.id,
        type: EntryType.credit,
        kind: EntryKind.principal,
        amount: d.amount,
        position: 0,
      );

      if (d.fee.isPositive) {
        await _insertEntry(
          transactionId: txId,
          walletId: wallet.id,
          type: EntryType.debit,
          kind: EntryKind.fee,
          amount: d.fee,
          position: 1,
          memo: 'Frais prélevés sur l’encaissement',
        );
      }

      await _refreshCachedBalance(wallet.id);
      await db.logAudit(
        entity: 'transaction',
        entityId: txId,
        action: 'post',
        newValue: '${d.type.name} +${d.netCredit.minor} ${d.amount.currencyCode}',
      );
      return PostedTx(id: txId, reference: ref, type: d.type);
    });
  }

  Future<PostedTx> _postTransfer(TransferDraft d) async {
    if (d.fromWalletId == d.toWalletId) {
      throw const LedgerException(
        'La source et la destination doivent être différentes.',
        field: 'toWallet',
      );
    }
    _requirePositive(d.amountSent, 'Le montant à transférer doit être supérieur à zéro.');
    _requirePositive(d.amountReceived, 'Le montant reçu doit être supérieur à zéro.');
    _requireNonNegative(d.fee, 'Les frais ne peuvent pas être négatifs.');

    return db.transaction(() async {
      final from = await _wallet(d.fromWalletId);
      final to = await _wallet(d.toWalletId);

      _requireCurrency(from, d.amountSent, 'montant envoyé');
      _requireCurrency(to, d.amountReceived, 'montant reçu');
      if (!d.fee.isZero) _requireCurrency(from, d.fee, 'frais');

      if (d.isCrossCurrency && (d.exchangeRate == null || d.exchangeRate! <= 0)) {
        // BR-009.
        throw const LedgerException(
          'Un transfert entre deux devises exige un taux de conversion.',
          field: 'rate',
        );
      }

      final txId = Ids.newId();
      final ref = await _uniqueReference(d.date);

      await _insertTransaction(id: txId, reference: ref, draft: d);

      // Debit source, credit destination, fee on the source side. The three
      // movements live in one transaction and are validated together (§4.4).
      await _insertEntry(
        transactionId: txId,
        walletId: from.id,
        type: EntryType.debit,
        kind: EntryKind.principal,
        amount: d.amountSent,
        position: 0,
        rate: d.exchangeRate,
        memo: 'Vers ${to.name}',
      );
      await _insertEntry(
        transactionId: txId,
        walletId: to.id,
        type: EntryType.credit,
        kind: EntryKind.principal,
        amount: d.amountReceived,
        position: 1,
        rate: d.exchangeRate,
        memo: 'Depuis ${from.name}',
      );
      if (d.fee.isPositive) {
        await _insertEntry(
          transactionId: txId,
          walletId: from.id,
          type: EntryType.debit,
          kind: EntryKind.fee,
          amount: d.fee,
          position: 2,
          memo: 'Frais de transfert',
        );
      }

      if (d.isCrossCurrency) {
        await _recordRate(
          base: d.amountSent.currencyCode,
          quote: d.amountReceived.currencyCode,
          rate: d.exchangeRate!,
          asOf: d.date,
          source: 'transfert $ref',
        );
      }

      await _refreshCachedBalance(from.id);
      await _refreshCachedBalance(to.id);
      await db.logAudit(
        entity: 'transaction',
        entityId: txId,
        action: 'post',
        newValue:
            'transfer ${d.amountSent.minor}${d.amountSent.currencyCode} -> ${d.amountReceived.minor}${d.amountReceived.currencyCode}',
      );
      return PostedTx(id: txId, reference: ref, type: TxType.transfer);
    });
  }

  Future<PostedTx> _postAdjustment(AdjustmentDraft d) async {
    if (d.delta.isZero) {
      throw const LedgerException('L’écart à corriger est nul.');
    }
    return db.transaction(() async {
      final wallet = await _wallet(d.walletId);
      _requireCurrency(wallet, d.delta, 'écart');

      final txId = Ids.newId();
      final ref = await _uniqueReference(d.date);
      await _insertTransaction(id: txId, reference: ref, draft: d);

      await _insertEntry(
        transactionId: txId,
        walletId: wallet.id,
        type: d.delta.isPositive ? EntryType.credit : EntryType.debit,
        kind: EntryKind.principal,
        amount: d.delta.abs,
        position: 0,
        memo: d.reason,
      );

      // Keep the declared figure so the reconciliation history is auditable.
      final newBalance = await _computeBalance(wallet.id);
      await db.into(db.balanceSnapshots).insert(
            BalanceSnapshotsCompanion.insert(
              id: Ids.newId(),
              walletId: wallet.id,
              balanceMinor: newBalance,
              declaredBalanceMinor: Value(newBalance),
              asOf: d.date,
              reason: Value(d.reason),
            ),
          );

      await _refreshCachedBalance(wallet.id);
      await db.logAudit(
        entity: 'transaction',
        entityId: txId,
        action: 'adjust',
        newValue: '${d.delta.minor} ${d.delta.currencyCode}',
        reason: d.reason,
      );
      return PostedTx(id: txId, reference: ref, type: TxType.adjustment);
    });
  }

  // ──────────────────────── Voiding and reversal ──────────────────────────

  /// BR-010/BR-012: marks an operation void so it stops feeding balances,
  /// while the row and its entries stay on file with a reason.
  Future<void> voidTransaction(String transactionId, String reason) async {
    if (reason.trim().isEmpty) {
      throw const LedgerException(
        'Un motif est obligatoire pour annuler une opération.',
        field: 'reason',
      );
    }
    await db.transaction(() async {
      final tx = await _transaction(transactionId);
      if (tx.status == TxStatus.voided.name) {
        throw const LedgerException('Cette opération est déjà annulée.');
      }
      final walletIds = await _walletIdsOf(transactionId);

      await (db.update(db.transactions)..where((t) => t.id.equals(transactionId)))
          .write(
        TransactionsCompanion(
          status: Value(TxStatus.voided.name),
          voidedAt: Value(DateTime.now()),
          voidReason: Value(reason.trim()),
          updatedAt: Value(DateTime.now()),
        ),
      );

      for (final id in walletIds) {
        await _refreshCachedBalance(id);
      }
      await db.logAudit(
        entity: 'transaction',
        entityId: transactionId,
        action: 'void',
        oldValue: tx.status,
        newValue: TxStatus.voided.name,
        reason: reason.trim(),
      );
    });
  }

  /// Posts the mirror image of an operation instead of erasing it — the
  /// corrective-entry approach the spec asks for in §10.3.
  Future<PostedTx> reverseTransaction(
    String transactionId,
    String reason,
  ) async {
    return db.transaction(() async {
      final original = await _transaction(transactionId);
      if (original.status != TxStatus.posted.name) {
        throw const LedgerException(
          'Seule une opération validée peut être contre-passée.',
        );
      }
      final entries = await (db.select(db.transactionEntries)
            ..where((e) => e.transactionId.equals(transactionId)))
          .get();

      final newId = Ids.newId();
      final now = DateTime.now();
      final ref = await _uniqueReference(now);

      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: newId,
              reference: ref,
              transactionType: TxType.reversal.name,
              status: TxStatus.posted.name,
              categoryId: Value(original.categoryId),
              description: Value(
                'Contre-passation de ${original.reference}',
              ),
              transactionDate: now,
              notes: Value(reason),
              reason: Value(reason),
              reversesTransactionId: Value(transactionId),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      // Flip every movement: a debit becomes a credit and vice versa.
      for (var i = 0; i < entries.length; i++) {
        final e = entries[i];
        await db.into(db.transactionEntries).insert(
              TransactionEntriesCompanion.insert(
                id: Ids.newId(),
                transactionId: newId,
                walletId: e.walletId,
                entryType: EntryType.parse(e.entryType) == EntryType.debit
                    ? EntryType.credit.name
                    : EntryType.debit.name,
                entryKind: Value(e.entryKind),
                amountMinor: e.amountMinor,
                currencyCode: e.currencyCode,
                exchangeRate: Value(e.exchangeRate),
                memo: Value('Contre-passation'),
                position: Value(i),
              ),
            );
      }

      for (final id in entries.map((e) => e.walletId).toSet()) {
        await _refreshCachedBalance(id);
      }
      await db.logAudit(
        entity: 'transaction',
        entityId: transactionId,
        action: 'reverse',
        newValue: newId,
        reason: reason,
      );
      return PostedTx(id: newId, reference: ref, type: TxType.reversal);
    });
  }

  /// Edits only the descriptive fields of a posted operation. Amounts are
  /// never edited in place — they go through a reversal (BR-010, BR-018).
  Future<void> editMetadata({
    required String transactionId,
    String? description,
    String? categoryId,
    String? notes,
    String? counterparty,
    String? location,
    DateTime? date,
    String? reason,
  }) async {
    await db.transaction(() async {
      final before = await _transaction(transactionId);
      await (db.update(db.transactions)..where((t) => t.id.equals(transactionId)))
          .write(
        TransactionsCompanion(
          description: Value(description ?? before.description),
          categoryId: Value(categoryId ?? before.categoryId),
          notes: Value(notes ?? before.notes),
          counterparty: Value(counterparty ?? before.counterparty),
          location: Value(location ?? before.location),
          transactionDate: Value(date ?? before.transactionDate),
          updatedAt: Value(DateTime.now()),
        ),
      );
      await db.logAudit(
        entity: 'transaction',
        entityId: transactionId,
        action: 'edit',
        oldValue: before.description,
        newValue: description,
        reason: reason,
      );
    });
  }

  // ───────────────────────────── Balances ─────────────────────────────────

  /// BR-012 and §13.5: balance = initial + credits - debits over posted
  /// entries only. This is the authoritative computation; the cached column
  /// is just a mirror of it.
  Future<int> _computeBalance(String walletId) async {
    final wallet = await _wallet(walletId);
    final rows = await db.customSelect(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN e.entry_type = 'credit' THEN e.amount_minor ELSE 0 END), 0) AS credits,
        COALESCE(SUM(CASE WHEN e.entry_type = 'debit'  THEN e.amount_minor ELSE 0 END), 0) AS debits
      FROM transaction_entries e
      JOIN transactions t ON t.id = e.transaction_id
      WHERE e.wallet_id = ?1 AND t.status = 'posted'
      ''',
      variables: [Variable.withString(walletId)],
      readsFrom: {db.transactionEntries, db.transactions},
    ).getSingle();

    final credits = rows.read<int>('credits');
    final debits = rows.read<int>('debits');
    return wallet.initialBalanceMinor + credits - debits;
  }

  Future<void> _refreshCachedBalance(String walletId) async {
    final value = await _computeBalance(walletId);
    await (db.update(db.wallets)..where((w) => w.id.equals(walletId))).write(
      WalletsCompanion(
        cachedBalanceMinor: Value(value),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Recomputes every cached balance from scratch. Run after a restore, or
  /// from the settings screen when the user wants to be certain.
  Future<int> recomputeAllBalances() async {
    final all = await db.select(db.wallets).get();
    var changed = 0;
    await db.transaction(() async {
      for (final w in all) {
        final value = await _computeBalance(w.id);
        if (value != w.cachedBalanceMinor) changed++;
        await (db.update(db.wallets)..where((t) => t.id.equals(w.id))).write(
          WalletsCompanion(cachedBalanceMinor: Value(value)),
        );
      }
    });
    return changed;
  }

  Future<Money> balanceOf(String walletId) async {
    final w = await _wallet(walletId);
    return Money(await _computeBalance(walletId), w.currencyCode);
  }

  // ───────────────────────────── Internals ────────────────────────────────

  Future<WalletRow> _wallet(String id) async {
    final w = await (db.select(db.wallets)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (w == null) {
      throw const LedgerException('Portefeuille introuvable.');
    }
    return w;
  }

  Future<TransactionRow> _transaction(String id) async {
    final t = await (db.select(db.transactions)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (t == null) {
      throw const LedgerException('Opération introuvable.');
    }
    return t;
  }

  Future<List<String>> _walletIdsOf(String transactionId) async {
    final rows = await (db.select(db.transactionEntries)
          ..where((e) => e.transactionId.equals(transactionId)))
        .get();
    return rows.map((e) => e.walletId).toSet().toList();
  }

  Future<void> _insertTransaction({
    required String id,
    required String reference,
    required TxDraft draft,
  }) async {
    final now = DateTime.now();
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: id,
            reference: reference,
            transactionType: draft.type.name,
            status: TxStatus.posted.name,
            categoryId: Value(draft.categoryId),
            description: Value(draft.description),
            transactionDate: draft.date,
            notes: Value(draft.notes),
            counterparty: Value(draft.counterparty),
            location: Value(draft.location),
            reason: Value(draft.reason),
            useOfFunds: Value(draft.useOfFunds),
            goalId: Value(draft.goalId),
            debtId: Value(draft.debtId),
            recurringId: Value(draft.recurringId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> _insertEntry({
    required String transactionId,
    required String walletId,
    required EntryType type,
    required EntryKind kind,
    required Money amount,
    required int position,
    double? rate,
    String? memo,
  }) async {
    await db.into(db.transactionEntries).insert(
          TransactionEntriesCompanion.insert(
            id: Ids.newId(),
            transactionId: transactionId,
            walletId: walletId,
            entryType: type.name,
            entryKind: Value(kind.name),
            amountMinor: amount.minor,
            currencyCode: amount.currencyCode,
            exchangeRate: Value(rate),
            memo: Value(memo),
            position: Value(position),
          ),
        );
  }

  /// References are unique by construction, but a retry loop makes the
  /// guarantee explicit rather than relying on luck.
  Future<String> _uniqueReference(DateTime at) async {
    for (var i = 0; i < 6; i++) {
      final candidate = Ids.reference(at: at);
      final exists = await (db.select(db.transactions)
            ..where((t) => t.reference.equals(candidate))
            ..limit(1))
          .getSingleOrNull();
      if (exists == null) return candidate;
    }
    throw const LedgerException(
      'Impossible de générer une référence unique.',
    );
  }

  Future<void> _recordRate({
    required String base,
    required String quote,
    required double rate,
    required DateTime asOf,
    String? source,
  }) =>
      db.into(db.exchangeRates).insert(
            ExchangeRatesCompanion.insert(
              id: Ids.newId(),
              baseCode: base,
              quoteCode: quote,
              rate: rate,
              asOf: asOf,
              source: Value(source),
            ),
          );

  void _requirePositive(Money m, String message) {
    if (!m.isPositive) throw LedgerException(message, field: 'amount');
  }

  void _requireNonNegative(Money m, String message) {
    if (m.isNegative) throw LedgerException(message, field: 'fee');
  }

  void _requireCurrency(WalletRow w, Money m, String what) {
    // BR-003: a wallet has exactly one reference currency.
    if (m.currencyCode != w.currencyCode) {
      throw LedgerException(
        'Le $what est en ${m.currencyCode} alors que ${w.name} est en ${w.currencyCode}.',
        field: 'currency',
      );
    }
  }
}
