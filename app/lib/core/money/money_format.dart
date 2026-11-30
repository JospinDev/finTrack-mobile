import 'package:intl/intl.dart';

import 'currency.dart';
import 'money.dart';

/// Formatting rules for money across the app.
///
/// Amounts always use a narrow no-break space as the group separator so
/// `1 850 000 BIF` reads the way it is written in Burundi, and digits are laid
/// out with tabular figures in the widgets that render them.
class MoneyFormat {
  const MoneyFormat._();

  static const _group = ' '; // narrow no-break space
  static const masked = '••••••••';

  static String amount(Money m, {bool withCode = true, bool signed = false}) {
    final info = m.currency;
    final nf = NumberFormat.decimalPatternDigits(
      locale: 'fr',
      decimalDigits: info.decimalDigits,
    );
    final body = nf
        .format(m.minor.abs() / info.scale)
        .replaceAll(' ', _group)
        .replaceAll(' ', _group);

    final sign = signed && !m.isZero ? (m.isNegative ? '- ' : '+ ') : (m.isNegative ? '- ' : '');
    final unit = withCode ? ' ${info.symbol}' : '';
    return info.symbolBefore && withCode
        ? '$sign${info.symbol}$body'
        : '$sign$body$unit';
  }

  /// Compact form for chart axes and dense tiles: `1,8 M`, `450 k`.
  static String compact(Money m, {bool withCode = false}) {
    final v = m.asDouble.abs();
    final info = m.currency;
    String body;
    if (v >= 1e9) {
      body = '${_trim(v / 1e9)} Md';
    } else if (v >= 1e6) {
      body = '${_trim(v / 1e6)} M';
    } else if (v >= 1e4) {
      body = '${_trim(v / 1e3)} k';
    } else {
      body = NumberFormat.decimalPatternDigits(
        locale: 'fr',
        decimalDigits: info.decimalDigits,
      ).format(v).replaceAll(' ', _group);
    }
    final sign = m.isNegative ? '-' : '';
    return withCode ? '$sign$body ${info.symbol}' : '$sign$body';
  }

  static String _trim(double v) {
    final s = v.toStringAsFixed(v >= 100 ? 0 : 1);
    return s.endsWith('.0')
        ? s.substring(0, s.length - 2)
        : s.replaceAll('.', ',');
  }

  /// Hides the value but keeps the currency so layouts do not jump.
  static String hidden(String currencyCode) =>
      '$masked ${Currencies.of(currencyCode).symbol}';

  static String percent(double ratio, {int digits = 0}) =>
      NumberFormat.decimalPercentPattern(locale: 'fr', decimalDigits: digits)
          .format(ratio)
          .replaceAll(' ', ' ');

  /// Input hint showing the expected precision for a currency.
  static String inputHint(String currencyCode) {
    final info = Currencies.of(currencyCode);
    return info.decimalDigits == 0 ? '0' : '0,${'0' * info.decimalDigits}';
  }
}

class DateFmt {
  const DateFmt._();

  static String dayMonth(DateTime d) => DateFormat('d MMM', 'fr').format(d);
  static String full(DateTime d) => DateFormat('d MMMM y', 'fr').format(d);
  static String withTime(DateTime d) =>
      DateFormat("d MMM y 'à' HH:mm", 'fr').format(d);
  static String monthYear(DateTime d) => DateFormat('MMMM y', 'fr').format(d);
  static String monthShort(DateTime d) => DateFormat('MMM', 'fr').format(d);
  static String weekday(DateTime d) => DateFormat('EEE', 'fr').format(d);

  /// Human relative label used in transaction lists.
  static String relative(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return "Aujourd'hui";
    if (diff == 1) return 'Hier';
    if (diff > 1 && diff < 7) return DateFormat('EEEE', 'fr').format(d);
    if (diff == -1) return 'Demain';
    return d.year == now.year ? dayMonth(d) : full(d);
  }
}
