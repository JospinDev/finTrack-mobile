import 'package:drift/drift.dart';

/// Every table in the model of section 13 of the spec.
///
/// Conventions:
///  * ids are TEXT uuid v4 so backups merge without collisions;
///  * every money column is an INTEGER count of minor units (never a double);
///  * timestamps are stored as DateTime (Drift maps them to unix seconds);
///  * nothing financial is hard-deleted — rows carry archive/void flags.

mixin _Stamped on Table {
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('PersonRow')
class Persons extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get fullName => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().nullable()();
  TextColumn get photoPath => text().nullable()();
  TextColumn get relation => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get colorId => text().withDefault(const Constant('teal'))();

  /// Exactly one person is the app owner; their money is "my wealth".
  BoolColumn get isSelf => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CurrencyRow')
class CurrencyPrefs extends Table {
  TextColumn get code => text().withLength(min: 3, max: 3)();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {code};
}

@DataClassName('WalletRow')
class Wallets extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get personId => text().references(Persons, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get walletType => text()();

  /// Free-text operator name: Lumicash, EcoCash, BANCOBU, ...
  TextColumn get providerName => text().nullable()();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  /// BR-004 — the opening balance the current balance is derived from.
  IntColumn get initialBalanceMinor =>
      integer().withDefault(const Constant(0))();

  TextColumn get paletteId => text().withDefault(const Constant('ocean'))();
  TextColumn get iconName => text().nullable()();
  TextColumn get imagePath => text().nullable()();
  TextColumn get purpose => text().nullable()();
  TextColumn get description => text().nullable()();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  BoolColumn get excludeFromTotal =>
      boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Performance cache only. Always recomputable from entries (section 13.5).
  IntColumn get cachedBalanceMinor =>
      integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WalletIdentifierRow')
class WalletIdentifiers extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get walletId =>
      text().references(Wallets, #id, onDelete: KeyAction.cascade)();
  TextColumn get identifierType => text()();
  TextColumn get identifierValue => text()();
  TextColumn get accountHolderName => text().nullable()();
  TextColumn get label => text().nullable()();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get kind => text()();
  TextColumn get iconName => text().nullable()();
  TextColumn get colorHex => text().nullable()();
  TextColumn get parentId => text().nullable()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TransactionRow')
class Transactions extends Table with _Stamped {
  TextColumn get id => text()();

  /// Human readable, unique — guards against the double-posting risk in §20.
  TextColumn get reference => text().unique()();
  TextColumn get transactionType => text()();
  TextColumn get status => text()();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get description => text().nullable()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get notes => text().nullable()();

  /// Who the money came from / went to, and where (operator, agent, shop).
  TextColumn get counterparty => text().nullable()();
  TextColumn get location => text().nullable()();

  /// "Why did I withdraw this" / "what did I do with it" (§4.1).
  TextColumn get reason => text().nullable()();
  TextColumn get useOfFunds => text().nullable()();

  TextColumn get goalId => text().nullable()();
  TextColumn get debtId => text().nullable()();

  /// Set when the operation was generated by a recurring rule (v2), so the
  /// history can say "prélevé automatiquement" instead of looking manual.
  TextColumn get recurringId => text().nullable()();

  /// Set on a reversal row, pointing at the operation it cancels (BR-010).
  TextColumn get reversesTransactionId => text().nullable()();
  DateTimeColumn get voidedAt => dateTime().nullable()();
  TextColumn get voidReason => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Double-entry movements. A transfer always produces at least one debit and
/// one credit, and fees are their own entries (BR-007, BR-011).
@DataClassName('EntryRow')
class TransactionEntries extends Table {
  TextColumn get id => text()();
  TextColumn get transactionId =>
      text().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get walletId => text().references(Wallets, #id)();
  TextColumn get entryType => text()();
  TextColumn get entryKind => text().withDefault(const Constant('principal'))();
  IntColumn get amountMinor => integer()();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  /// BR-009 — the dated rate actually applied on a cross-currency transfer.
  RealColumn get exchangeRate => real().nullable()();
  TextColumn get memo => text().nullable()();
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AttachmentRow')
class Attachments extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get transactionId =>
      text().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get filePath => text()();
  TextColumn get mimeType => text().nullable()();
  TextColumn get caption => text().nullable()();
  IntColumn get sizeBytes => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GoalRow')
class SavingsGoals extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  IntColumn get targetMinor => integer()();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  /// Manual progress for goals not bound to a dedicated wallet.
  IntColumn get manualSavedMinor => integer().withDefault(const Constant(0))();
  TextColumn get walletId => text().nullable().references(Wallets, #id)();
  TextColumn get personId => text().nullable().references(Persons, #id)();
  DateTimeColumn get deadline => dateTime().nullable()();
  TextColumn get paletteId => text().withDefault(const Constant('emerald'))();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GoalContributionRow')
class GoalContributions extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get goalId =>
      text().references(SavingsGoals, #id, onDelete: KeyAction.cascade)();
  TextColumn get transactionId => text().nullable()();
  IntColumn get amountMinor => integer()();
  DateTimeColumn get contributedAt => dateTime()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BudgetRow')
class Budgets extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get periodType => text().withDefault(const Constant('monthly'))();
  IntColumn get amountMinor => integer()();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();
  DateTimeColumn get startsOn => dateTime()();
  TextColumn get personId => text().nullable()();
  BoolColumn get notifyAt70 => boolean().withDefault(const Constant(true))();
  BoolColumn get notifyAt90 => boolean().withDefault(const Constant(true))();
  BoolColumn get notifyAt100 => boolean().withDefault(const Constant(true))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  // ── v2: remembers the last alert shown, so crossing 70 % warns once per
  // period instead of on every single expense afterwards.
  IntColumn get lastAlertLevel => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastAlertPeriodStart => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BudgetCategoryRow')
class BudgetCategories extends Table {
  TextColumn get budgetId =>
      text().references(Budgets, #id, onDelete: KeyAction.cascade)();
  TextColumn get categoryId => text().references(Categories, #id)();

  @override
  Set<Column> get primaryKey => {budgetId, categoryId};
}

@DataClassName('DebtRow')
class Debts extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get personId => text().references(Persons, #id)();
  TextColumn get direction => text()();
  IntColumn get principalMinor => integer()();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();
  TextColumn get walletId => text().nullable().references(Wallets, #id)();
  DateTimeColumn get openedOn => dateTime()();
  DateTimeColumn get dueOn => dateTime().nullable()();
  TextColumn get description => text().nullable()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('DebtPaymentRow')
class DebtPayments extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get debtId =>
      text().references(Debts, #id, onDelete: KeyAction.cascade)();
  IntColumn get amountMinor => integer()();
  DateTimeColumn get paidOn => dateTime()();
  TextColumn get transactionId => text().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RecurringRow')
class RecurringTransactions extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get transactionType => text()();
  TextColumn get walletId => text().references(Wallets, #id)();
  TextColumn get destinationWalletId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  IntColumn get amountMinor => integer()();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();
  TextColumn get frequency => text()();
  DateTimeColumn get nextRunOn => dateTime()();
  DateTimeColumn get endsOn => dateTime().nullable()();
  TextColumn get description => text().nullable()();
  BoolColumn get autoPost => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  // ── v2 ──────────────────────────────────────────────────────────────────

  /// 'custom' for rules the user created, 'walletFee' for the monthly
  /// account fee configured on a bank wallet.
  TextColumn get source => text().withDefault(const Constant('custom'))();

  /// The intended day for monthly rules. Kept apart from [nextRunOn] so a
  /// rule set on the 31st returns to the 31st after a short month.
  IntColumn get dayOfMonth => integer().nullable()();
  DateTimeColumn get lastRunOn => dateTime().nullable()();
  IntColumn get occurrences => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// BR-009 / §20 — rates are dated and historised, never guessed.
@DataClassName('ExchangeRateRow')
class ExchangeRates extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get baseCode => text().withLength(min: 3, max: 3)();
  TextColumn get quoteCode => text().withLength(min: 3, max: 3)();
  RealColumn get rate => real()();
  DateTimeColumn get asOf => dateTime()();
  TextColumn get source => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BalanceSnapshotRow')
class BalanceSnapshots extends Table with _Stamped {
  TextColumn get id => text()();
  TextColumn get walletId =>
      text().references(Wallets, #id, onDelete: KeyAction.cascade)();
  IntColumn get balanceMinor => integer()();

  /// What the operator actually showed, for the reconciliation feature (§11.6).
  IntColumn get declaredBalanceMinor => integer().nullable()();
  DateTimeColumn get asOf => dateTime()();
  TextColumn get reason => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// BR-018 — every mutation of financial data leaves a trace.
@DataClassName('AuditLogRow')
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get action => text()();
  TextColumn get oldValue => text().nullable()();
  TextColumn get newValue => text().nullable()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BackupHistoryRow')
class BackupHistories extends Table {
  TextColumn get id => text()();
  TextColumn get fileName => text()();
  TextColumn get remoteFileId => text().nullable()();
  IntColumn get sizeBytes => integer().nullable()();
  TextColumn get checksum => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get destination => text().withDefault(const Constant('drive'))();
  TextColumn get appVersion => text().nullable()();
  IntColumn get schemaVersion => integer().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text().nullable()();

  @override
  Set<Column> get primaryKey => {key};
}
