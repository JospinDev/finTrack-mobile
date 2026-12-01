import 'package:flutter/material.dart';

/// Where money physically lives.
enum WalletType {
  mobileMoney('Mobile Money', Icons.smartphone_rounded),
  bank('Compte bancaire', Icons.account_balance_rounded),
  cash('Argent liquide', Icons.payments_rounded),
  savings('Compte d’épargne', Icons.savings_rounded),
  card('Carte', Icons.credit_card_rounded),
  thirdParty('Compte d’un tiers', Icons.group_rounded),
  other('Autre source', Icons.wallet_rounded);

  const WalletType(this.label, this.icon);
  final String label;
  final IconData icon;

  static WalletType parse(String v) =>
      WalletType.values.firstWhere((e) => e.name == v,
          orElse: () => WalletType.other);
}

/// The nine operation kinds required by module 3 of the spec.
enum TxType {
  expense('Dépense', Icons.arrow_outward_rounded),
  income('Revenu', Icons.south_west_rounded),
  transfer('Transfert interne', Icons.swap_horiz_rounded),
  withdrawal('Retrait', Icons.upload_rounded),
  deposit('Dépôt', Icons.download_rounded),
  externalTransfer('Transfert externe', Icons.send_rounded),
  receive('Argent reçu', Icons.call_received_rounded),
  refund('Remboursement', Icons.replay_rounded),
  adjustment('Correction de solde', Icons.tune_rounded),
  reversal('Contre-passation', Icons.undo_rounded),

  /// A fee with no principal: monthly account maintenance, card fee… (v2).
  fee('Frais', Icons.bolt_rounded),

  /// Money leaving for a loan I grant, or to repay a debt I owe (v2).
  /// Like a transfer, it moves wealth rather than spending it, so it is
  /// excluded from expense totals.
  debtOut('Prêt / remboursement versé', Icons.north_east_rounded),

  /// Money arriving from a loan I take, or a repayment I receive (v2).
  debtIn('Emprunt / remboursement reçu', Icons.south_west_rounded);

  const TxType(this.label, this.icon);
  final String label;
  final IconData icon;

  static TxType parse(String v) =>
      TxType.values.firstWhere((e) => e.name == v, orElse: () => TxType.expense);

  /// BR-008: internal transfers are neither global income nor global expense.
  bool get affectsGlobalWealth => this != TxType.transfer;

  /// Cash leaves the wallet (drives the sign shown in lists).
  bool get isOutflow =>
      this == TxType.expense ||
      this == TxType.withdrawal ||
      this == TxType.externalTransfer ||
      this == TxType.fee ||
      this == TxType.debtOut;

  /// Cash enters the wallet (drives the sign shown in lists).
  bool get isInflow =>
      this == TxType.income ||
      this == TxType.deposit ||
      this == TxType.receive ||
      this == TxType.refund ||
      this == TxType.debtIn;

  /// Debt movements change where money sits, not how much was earned or
  /// spent, so reports leave them out of income and expense.
  bool get isDebtMovement => this == TxType.debtOut || this == TxType.debtIn;
}

/// BR-010/BR-012: a posted operation is never deleted; it is voided or
/// reversed, and voided entries never feed a balance.
enum TxStatus {
  posted('Validée'),
  pending('En attente'),
  voided('Annulée');

  const TxStatus(this.label);
  final String label;

  static TxStatus parse(String v) => TxStatus.values
      .firstWhere((e) => e.name == v, orElse: () => TxStatus.posted);
}

enum EntryType {
  debit,
  credit;

  static EntryType parse(String v) =>
      v == 'credit' ? EntryType.credit : EntryType.debit;

  int get sign => this == EntryType.credit ? 1 : -1;
}

/// Separating principal from fee is BR-007 and decision 4 of the spec: fees
/// must never be blended into expense reporting.
enum EntryKind {
  principal,
  fee;

  static EntryKind parse(String v) =>
      v == 'fee' ? EntryKind.fee : EntryKind.principal;
}

enum CategoryKind {
  expense('Dépense'),
  income('Revenu');

  const CategoryKind(this.label);
  final String label;

  static CategoryKind parse(String v) =>
      v == 'income' ? CategoryKind.income : CategoryKind.expense;
}

enum IdentifierType {
  phone('Numéro de téléphone', Icons.phone_rounded),
  bankAccount('Numéro de compte', Icons.account_balance_rounded),
  iban('IBAN', Icons.account_balance_rounded),
  cardNumber('Numéro de carte', Icons.credit_card_rounded),
  reference('Référence', Icons.tag_rounded);

  const IdentifierType(this.label, this.icon);
  final String label;
  final IconData icon;

  static IdentifierType parse(String v) => IdentifierType.values
      .firstWhere((e) => e.name == v, orElse: () => IdentifierType.reference);
}

enum GoalPriority {
  low('Faible'),
  medium('Moyenne'),
  high('Élevée');

  const GoalPriority(this.label);
  final String label;

  static GoalPriority parse(String v) => GoalPriority.values
      .firstWhere((e) => e.name == v, orElse: () => GoalPriority.medium);
}

enum GoalStatus {
  active('En cours'),
  reached('Atteint'),
  paused('Suspendu'),
  archived('Archivé');

  const GoalStatus(this.label);
  final String label;

  static GoalStatus parse(String v) => GoalStatus.values
      .firstWhere((e) => e.name == v, orElse: () => GoalStatus.active);
}

enum DebtDirection {
  owedToMe('On me doit'),
  iOwe('Je dois');

  const DebtDirection(this.label);
  final String label;

  static DebtDirection parse(String v) =>
      v == 'iOwe' ? DebtDirection.iOwe : DebtDirection.owedToMe;
}

enum BudgetPeriod {
  weekly('Hebdomadaire'),
  monthly('Mensuel'),
  yearly('Annuel');

  const BudgetPeriod(this.label);
  final String label;

  static BudgetPeriod parse(String v) => BudgetPeriod.values
      .firstWhere((e) => e.name == v, orElse: () => BudgetPeriod.monthly);
}

enum RecurrenceFrequency {
  daily('Quotidien'),
  weekly('Hebdomadaire'),
  monthly('Mensuel'),
  quarterly('Trimestriel'),
  yearly('Annuel');

  const RecurrenceFrequency(this.label);
  final String label;

  static RecurrenceFrequency parse(String v) => RecurrenceFrequency.values
      .firstWhere((e) => e.name == v, orElse: () => RecurrenceFrequency.monthly);
}

enum ReportRange {
  day('Jour'),
  week('Semaine'),
  month('Mois'),
  year('Année'),
  all('Tout');

  const ReportRange(this.label);
  final String label;
}
