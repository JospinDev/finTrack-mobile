import 'currency.dart';

/// An exact amount of money: integer minor units plus its currency.
///
/// Implements BR-003/BR-016 and decision 6 of the spec: two [Money] values of
/// different currencies can never be added. Attempting it throws rather than
/// silently producing a wrong total.
class Money implements Comparable<Money> {
  const Money(this.minor, this.currencyCode);

  const Money.zero(this.currencyCode) : minor = 0;

  final int minor;
  final String currencyCode;

  CurrencyInfo get currency => Currencies.of(currencyCode);

  bool get isZero => minor == 0;
  bool get isNegative => minor < 0;
  bool get isPositive => minor > 0;

  /// Decimal representation — for display and charts only, never for storage.
  double get asDouble => minor / currency.scale;

  Money operator +(Money other) =>
      Money(minor + _checked(other).minor, currencyCode);

  Money operator -(Money other) =>
      Money(minor - _checked(other).minor, currencyCode);

  Money operator -() => Money(-minor, currencyCode);

  Money get abs => Money(minor.abs(), currencyCode);

  Money scaled(num factor) =>
      Money((minor * factor).round(), currencyCode);

  /// Ratio against another amount of the same currency; 0 when [other] is zero.
  double ratioTo(Money other) =>
      _checked(other).minor == 0 ? 0 : minor / other.minor;

  Money _checked(Money other) {
    if (other.currencyCode != currencyCode) {
      throw CurrencyMismatchError(currencyCode, other.currencyCode);
    }
    return other;
  }

  /// Converts using a dated rate. Rounds half-away-from-zero at the target
  /// currency's scale, which is the behaviour mobile money operators use.
  Money convertTo(String targetCode, double rate) {
    final target = Currencies.of(targetCode);
    final value = asDouble * rate;
    final sign = value.isNegative ? -1 : 1;
    return Money(
      sign * (value.abs() * target.scale).round(),
      target.code,
    );
  }

  /// Parses user input such as `1 850 000` or `12,50` into minor units.
  static Money? tryParse(String raw, String currencyCode) {
    final info = Currencies.of(currencyCode);
    var s = raw.trim().replaceAll(RegExp(r'[\s  ]'), '');
    if (s.isEmpty) return null;
    s = s.replaceAll(',', '.');
    // Strip thousands separators written as dots (e.g. 1.850.000).
    final dots = RegExp(r'\.').allMatches(s).length;
    if (dots > 1) s = s.replaceAll('.', '');
    final value = double.tryParse(s);
    if (value == null) return null;
    final sign = value.isNegative ? -1 : 1;
    return Money(sign * (value.abs() * info.scale).round(), info.code);
  }

  @override
  int compareTo(Money other) => minor.compareTo(_checked(other).minor);

  bool operator <(Money other) => compareTo(other) < 0;
  bool operator <=(Money other) => compareTo(other) <= 0;
  bool operator >(Money other) => compareTo(other) > 0;
  bool operator >=(Money other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.minor == minor &&
      other.currencyCode == currencyCode;

  @override
  int get hashCode => Object.hash(minor, currencyCode);

  @override
  String toString() => '$minor ${currencyCode}m';
}

class CurrencyMismatchError extends Error {
  CurrencyMismatchError(this.a, this.b);
  final String a;
  final String b;

  @override
  String toString() =>
      'Impossible d\'additionner des devises differentes: $a et $b';
}

/// A set of balances kept separate per currency — what the dashboard shows
/// when no reference currency conversion is requested.
class MoneyBag {
  MoneyBag([Map<String, int>? initial])
      : _byCurrency = {...?initial};

  final Map<String, int> _byCurrency;

  void add(Money m) =>
      _byCurrency[m.currencyCode] = (_byCurrency[m.currencyCode] ?? 0) + m.minor;

  void addAll(Iterable<Money> items) => items.forEach(add);

  bool get isEmpty => _byCurrency.values.every((v) => v == 0);
  int get currencyCount => entries.length;

  Money of(String code) => Money(_byCurrency[code] ?? 0, code);

  /// Sorted by descending absolute value so the dominant currency leads.
  List<Money> get entries {
    final list = _byCurrency.entries
        .where((e) => e.value != 0)
        .map((e) => Money(e.value, e.key))
        .toList()
      ..sort((a, b) => b.minor.abs().compareTo(a.minor.abs()));
    return list;
  }

  /// Converts every currency into [target] using [rates] (quote per 1 unit of
  /// the source currency). Currencies without a rate are reported in
  /// [missing] so the UI can disclose that the total is incomplete.
  ({Money total, List<String> missing}) convertedTo(
    String target,
    double? Function(String from, String to)? rateLookup,
  ) {
    var total = Money.zero(target);
    final missing = <String>[];
    for (final m in entries) {
      if (m.currencyCode == target) {
        total += m;
        continue;
      }
      final rate = rateLookup?.call(m.currencyCode, target);
      if (rate == null || rate <= 0) {
        missing.add(m.currencyCode);
        continue;
      }
      total += m.convertTo(target, rate);
    }
    return (total: total, missing: missing);
  }
}
