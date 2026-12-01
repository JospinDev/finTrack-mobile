import '../database/enums.dart';
import '../money/money.dart';

/// A request to post one logical financial operation.
///
/// Drafts are the only way the UI talks to the ledger: the engine turns a
/// draft into a balanced set of double-entry movements inside a single SQL
/// transaction (BR-011).
sealed class TxDraft {
  const TxDraft({
    required this.date,
    this.description,
    this.categoryId,
    this.notes,
    this.counterparty,
    this.location,
    this.reason,
    this.useOfFunds,
    this.goalId,
    this.debtId,
    this.recurringId,
  });

  final DateTime date;
  final String? description;
  final String? categoryId;
  final String? notes;
  final String? counterparty;
  final String? location;
  final String? reason;
  final String? useOfFunds;
  final String? goalId;
  final String? debtId;

  /// The recurring rule that produced this operation, if any.
  final String? recurringId;

  TxType get type;
}

/// Money leaving a wallet: expense, withdrawal or outgoing external transfer.
///
/// [fee] is kept apart from [amount] so reports can answer "what did my
/// transactions actually cost me" (BR-007). Total debit = amount + fee.
class OutflowDraft extends TxDraft {
  const OutflowDraft({
    required this.walletId,
    required this.amount,
    required this.fee,
    required this.type,
    required super.date,
    super.description,
    super.categoryId,
    super.notes,
    super.counterparty,
    super.location,
    super.reason,
    super.useOfFunds,
    super.goalId,
    super.debtId,
    super.recurringId,
  });

  final String walletId;
  final Money amount;
  final Money fee;

  @override
  final TxType type;

  Money get totalDebit => amount + fee;
}

/// Money entering a wallet: income, deposit, money received, refund.
///
/// A fee here is deducted from what lands in the wallet, so the net credit is
/// amount - fee while the gross income stays visible in reports.
class InflowDraft extends TxDraft {
  const InflowDraft({
    required this.walletId,
    required this.amount,
    required this.fee,
    required this.type,
    required super.date,
    super.description,
    super.categoryId,
    super.notes,
    super.counterparty,
    super.location,
    super.reason,
    super.useOfFunds,
    super.goalId,
    super.debtId,
    super.recurringId,
  });

  final String walletId;
  final Money amount;
  final Money fee;

  @override
  final TxType type;

  Money get netCredit => amount - fee;
}

/// An internal transfer between two of the user's own wallets.
///
/// BR-008: never counted as global income or expense. The source is debited
/// [amountSent] + [fee]; the destination is credited [amountReceived], which
/// differs from [amountSent] only on a cross-currency move (BR-009).
class TransferDraft extends TxDraft {
  const TransferDraft({
    required this.fromWalletId,
    required this.toWalletId,
    required this.amountSent,
    required this.amountReceived,
    required this.fee,
    required super.date,
    this.exchangeRate,
    super.description,
    super.notes,
    super.counterparty,
    super.location,
    super.reason,
    super.goalId,
    super.recurringId,
  });

  final String fromWalletId;
  final String toWalletId;
  final Money amountSent;
  final Money amountReceived;
  final Money fee;
  final double? exchangeRate;

  @override
  TxType get type => TxType.transfer;

  bool get isCrossCurrency =>
      amountSent.currencyCode != amountReceived.currencyCode;

  Money get totalDebit => amountSent + fee;
}

/// Brings a wallet in line with the balance the operator actually shows.
///
/// Implements the reconciliation feature (§11.6) without ever letting the user
/// overwrite a balance by hand: the gap is posted as a traceable movement.
class AdjustmentDraft extends TxDraft {
  const AdjustmentDraft({
    required this.walletId,
    required this.delta,
    required super.date,
    required String super.reason,
    super.description,
    super.notes,
  });

  final String walletId;

  /// Signed: positive credits the wallet, negative debits it.
  final Money delta;

  @override
  TxType get type => TxType.adjustment;
}

/// A fee with no principal amount: monthly account maintenance, card fee,
/// SMS alert subscription… The whole amount is a fee entry, so it lands in
/// the "Frais" totals and never in "Dépenses" (BR-007).
class FeeDraft extends TxDraft {
  const FeeDraft({
    required this.walletId,
    required this.amount,
    required super.date,
    super.description,
    super.categoryId,
    super.notes,
    super.counterparty,
    super.recurringId,
  });

  final String walletId;
  final Money amount;

  @override
  TxType get type => TxType.fee;
}

/// Result of a successful post.
class PostedTx {
  const PostedTx({
    required this.id,
    required this.reference,
    required this.type,
  });

  final String id;
  final String reference;
  final TxType type;
}

/// Raised when a draft cannot be posted. Carries a message meant to be shown
/// to the user directly.
class LedgerException implements Exception {
  const LedgerException(this.message, {this.field});
  final String message;
  final String? field;

  @override
  String toString() => message;
}
