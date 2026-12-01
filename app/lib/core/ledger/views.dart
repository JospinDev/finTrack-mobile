import 'package:flutter/material.dart';

import '../database/database.dart';
import '../database/enums.dart';
import '../money/money.dart';
import '../theme/app_colors.dart';

/// A wallet with everything the UI needs to render it in one object.
class WalletView {
  const WalletView({
    required this.row,
    required this.owner,
    required this.balance,
    required this.identifiers,
  });

  final WalletRow row;
  final PersonRow owner;
  final Money balance;
  final List<WalletIdentifierRow> identifiers;

  String get id => row.id;
  String get name => row.name;
  WalletType get type => WalletType.parse(row.walletType);
  WalletPalette get palette => FinColors.paletteById(row.paletteId);
  Money get initialBalance =>
      Money(row.initialBalanceMinor, row.currencyCode);

  WalletIdentifierRow? get primaryIdentifier => identifiers.isEmpty
      ? null
      : identifiers.firstWhere((i) => i.isPrimary,
          orElse: () => identifiers.first);

  String? get holderName => primaryIdentifier?.accountHolderName;

  IconData get icon => _iconFromName(row.iconName) ?? type.icon;

  /// Masked for list views; full value only on explicit request (§3.3).
  static String maskIdentifier(String value) {
    final clean = value.trim();
    if (clean.length <= 4) return '••••';
    final tail = clean.substring(clean.length - 3);
    final head = clean.length > 7 ? clean.substring(0, 4) : '';
    return head.isEmpty
        ? '•••• $tail'
        : '$head •••• $tail';
  }
}

/// A posted operation together with its movements, resolved for display.
class TxView {
  const TxView({
    required this.row,
    required this.entries,
    required this.walletsById,
    this.category,
  });

  final TransactionRow row;
  final List<EntryRow> entries;
  final Map<String, WalletRow> walletsById;
  final CategoryRow? category;

  String get id => row.id;
  TxType get type => TxType.parse(row.transactionType);
  TxStatus get status => TxStatus.parse(row.status);
  bool get isVoided => status == TxStatus.voided;
  DateTime get date => row.transactionDate;

  List<EntryRow> get principals =>
      entries.where((e) => EntryKind.parse(e.entryKind) == EntryKind.principal)
          .toList();

  List<EntryRow> get feeEntries =>
      entries.where((e) => EntryKind.parse(e.entryKind) == EntryKind.fee)
          .toList();

  /// Fees of this operation, kept apart from the principal (BR-007).
  Money get fee {
    if (feeEntries.isEmpty) {
      return Money.zero(entries.isEmpty ? 'BIF' : entries.first.currencyCode);
    }
    return feeEntries
        .map((e) => Money(e.amountMinor, e.currencyCode))
        .reduce((a, b) => a + b);
  }

  /// True when a recurring rule posted this operation on its own.
  bool get isAutomatic => row.recurringId != null;

  /// The headline amount: what the user thinks of as "the amount".
  Money get principalAmount {
    final p = principals;
    // A pure fee (monthly account charge) has no principal: the fee *is*
    // the amount.
    if (p.isEmpty) return entries.isEmpty ? Money.zero('BIF') : fee;
    if (type == TxType.transfer) {
      final out = p.firstWhere(
        (e) => EntryType.parse(e.entryType) == EntryType.debit,
        orElse: () => p.first,
      );
      return Money(out.amountMinor, out.currencyCode);
    }
    return Money(p.first.amountMinor, p.first.currencyCode);
  }

  /// For a transfer, what actually landed on the other side.
  Money? get receivedAmount {
    if (type != TxType.transfer) return null;
    final inEntry = principals.firstWhere(
      (e) => EntryType.parse(e.entryType) == EntryType.credit,
      orElse: () => principals.first,
    );
    return Money(inEntry.amountMinor, inEntry.currencyCode);
  }

  WalletRow? get sourceWallet {
    final debit = entries
        .where((e) => EntryType.parse(e.entryType) == EntryType.debit)
        .firstOrNull;
    // An inflow has no debit side, so fall back to the wallet it credited.
    final e = debit ?? entries.firstOrNull;
    return e == null ? null : walletsById[e.walletId];
  }

  WalletRow? get destinationWallet {
    final credit = entries
        .where((e) => EntryType.parse(e.entryType) == EntryType.credit)
        .firstOrNull;
    return credit == null ? null : walletsById[credit.walletId];
  }

  /// The net effect on one wallet: credits minus debits, fees included.
  Money netFor(String walletId) {
    final mine = entries.where((e) => e.walletId == walletId);
    if (mine.isEmpty) {
      return Money.zero(walletsById[walletId]?.currencyCode ?? 'BIF');
    }
    var total = 0;
    for (final e in mine) {
      total += EntryType.parse(e.entryType).sign * e.amountMinor;
    }
    return Money(total, mine.first.currencyCode);
  }

  String get title {
    final d = row.description?.trim();
    if (d != null && d.isNotEmpty) return d;
    if (type == TxType.transfer) {
      final from = sourceWallet?.name ?? '?';
      final to = destinationWallet?.name ?? '?';
      return '$from → $to';
    }
    return category?.name ?? type.label;
  }

  String get subtitle {
    final parts = <String>[];
    if (type != TxType.transfer && category != null) parts.add(category!.name);
    final w = type == TxType.income || type == TxType.deposit
        ? destinationWallet
        : sourceWallet;
    if (w != null) parts.add(w.name);
    if (row.counterparty != null && row.counterparty!.isNotEmpty) {
      parts.add(row.counterparty!);
    }
    return parts.join(' · ');
  }
}

/// Per-wallet breakdown shown on the wallet detail screen (§3.5).
class WalletStats {
  const WalletStats({
    required this.initial,
    required this.income,
    required this.expense,
    required this.fees,
    required this.transferIn,
    required this.transferOut,
    required this.current,
    required this.txCount,
  });

  final Money initial;
  final Money income;
  final Money expense;
  final Money fees;
  final Money transferIn;
  final Money transferOut;
  final Money current;
  final int txCount;

  factory WalletStats.empty(String code) => WalletStats(
        initial: Money.zero(code),
        income: Money.zero(code),
        expense: Money.zero(code),
        fees: Money.zero(code),
        transferIn: Money.zero(code),
        transferOut: Money.zero(code),
        current: Money.zero(code),
        txCount: 0,
      );
}

/// Aggregates for one period and one currency, used by the dashboard and the
/// reports module. Transfers are deliberately excluded from income/expense
/// (BR-008) and fees are their own line (decision 4).
class PeriodStats {
  const PeriodStats({
    required this.currencyCode,
    required this.income,
    required this.expense,
    required this.fees,
    required this.transferVolume,
    required this.txCount,
  });

  final String currencyCode;
  final Money income;
  final Money expense;
  final Money fees;
  final Money transferVolume;
  final int txCount;

  factory PeriodStats.empty(String code) => PeriodStats(
        currencyCode: code,
        income: Money.zero(code),
        expense: Money.zero(code),
        fees: Money.zero(code),
        transferVolume: Money.zero(code),
        txCount: 0,
      );

  /// Expenses plus the fees they cost — the real outflow.
  Money get totalOutflow => expense + fees;
  Money get net => income - totalOutflow;

  /// Share of income that was spent; null when there was no income.
  double? get spendRatio =>
      income.isZero ? null : totalOutflow.minor / income.minor;
}

class CategorySlice {
  const CategorySlice({
    required this.categoryId,
    required this.name,
    required this.amount,
    required this.color,
    required this.txCount,
  });

  final String? categoryId;
  final String name;
  final Money amount;
  final Color color;
  final int txCount;
}

class SeriesPoint {
  const SeriesPoint({
    required this.label,
    required this.start,
    required this.income,
    required this.expense,
    required this.fees,
  });

  final String label;
  final DateTime start;
  final Money income;
  final Money expense;
  final Money fees;
}

class GoalView {
  const GoalView({
    required this.row,
    required this.saved,
    this.wallet,
    this.owner,
  });

  final GoalRow row;
  final Money saved;
  final WalletRow? wallet;
  final PersonRow? owner;

  Money get target => Money(row.targetMinor, row.currencyCode);
  Money get remaining {
    final r = target - saved;
    return r.isNegative ? Money.zero(row.currencyCode) : r;
  }

  double get progress =>
      row.targetMinor == 0 ? 0 : (saved.minor / row.targetMinor).clamp(0.0, 1.0);

  GoalStatus get status =>
      progress >= 1 ? GoalStatus.reached : GoalStatus.parse(row.status);
  GoalPriority get priority => GoalPriority.parse(row.priority);
  WalletPalette get palette => FinColors.paletteById(row.paletteId);

  int? get daysLeft => row.deadline?.difference(DateTime.now()).inDays;

  /// Answers the spec's question: "how much per month to get there in time?"
  Money? get monthlyEffort {
    final d = row.deadline;
    if (d == null) return null;
    final months = (d.difference(DateTime.now()).inDays / 30.44).ceil();
    if (months <= 0) return remaining;
    return Money((remaining.minor / months).ceil(), row.currencyCode);
  }
}

/// Money held by one person, split per currency so nothing is ever mixed
/// (decision 5 of the spec).
class PersonView {
  const PersonView({
    required this.row,
    required this.wallets,
    required this.totals,
  });

  final PersonRow row;
  final List<WalletView> wallets;
  final MoneyBag totals;

  String get id => row.id;
  int get walletCount => wallets.length;
}

IconData? _iconFromName(String? name) => _icons[name];

/// Icon registry. A fixed map keeps tree-shaking of the icon font working,
/// which `IconData(codePoint)` lookups would defeat.
const _icons = <String, IconData>{
  'wallet': Icons.wallet_rounded,
  'smartphone': Icons.smartphone_rounded,
  'account_balance': Icons.account_balance_rounded,
  'payments': Icons.payments_rounded,
  'savings': Icons.savings_rounded,
  'credit_card': Icons.credit_card_rounded,
  'group': Icons.group_rounded,
  'restaurant': Icons.restaurant_rounded,
  'directions_bus': Icons.directions_bus_rounded,
  'health_and_safety': Icons.health_and_safety_rounded,
  'school': Icons.school_rounded,
  'home': Icons.home_rounded,
  'wifi': Icons.wifi_rounded,
  'family_restroom': Icons.family_restroom_rounded,
  'sports_esports': Icons.sports_esports_rounded,
  'checkroom': Icons.checkroom_rounded,
  'receipt_long': Icons.receipt_long_rounded,
  'trending_up': Icons.trending_up_rounded,
  'storefront': Icons.storefront_rounded,
  'work': Icons.work_rounded,
  'card_giftcard': Icons.card_giftcard_rounded,
  'replay': Icons.replay_rounded,
  'more_horiz': Icons.more_horiz_rounded,
  'phone': Icons.phone_rounded,
  'star': Icons.star_rounded,
  'flight': Icons.flight_rounded,
  'computer': Icons.computer_rounded,
  'two_wheeler': Icons.two_wheeler_rounded,
  'house_siding': Icons.house_siding_rounded,
};

const iconRegistry = _icons;

IconData iconByName(String? name, {IconData fallback = Icons.wallet_rounded}) =>
    _iconFromName(name) ?? fallback;

Color? colorFromHex(String? hex) {
  if (hex == null) return null;
  final s = hex.replaceFirst('#', '');
  final v = int.tryParse(s, radix: 16);
  if (v == null) return null;
  return Color(s.length == 6 ? 0xFF000000 | v : v);
}
