/// Currency registry.
///
/// `decimalDigits` drives the minor-unit scale: BIF has none (1 BIF = 1 minor
/// unit), USD has two (1 USD = 100 minor units). Everything in the financial
/// engine works in minor units so no floating point ever touches a balance.
class CurrencyInfo {
  const CurrencyInfo({
    required this.code,
    required this.name,
    required this.symbol,
    required this.decimalDigits,
    this.symbolBefore = false,
  });

  final String code;
  final String name;
  final String symbol;
  final int decimalDigits;
  final bool symbolBefore;

  int get scale => switch (decimalDigits) {
        0 => 1,
        1 => 10,
        2 => 100,
        3 => 1000,
        _ => 100,
      };
}

class Currencies {
  const Currencies._();

  static const bif = CurrencyInfo(
    code: 'BIF',
    name: 'Franc burundais',
    symbol: 'BIF',
    decimalDigits: 0,
  );

  static const all = <CurrencyInfo>[
    bif,
    CurrencyInfo(
      code: 'USD',
      name: 'Dollar américain',
      symbol: r'$',
      decimalDigits: 2,
      symbolBefore: true,
    ),
    CurrencyInfo(
      code: 'EUR',
      name: 'Euro',
      symbol: '€',
      decimalDigits: 2,
    ),
    CurrencyInfo(
      code: 'CDF',
      name: 'Franc congolais',
      symbol: 'FC',
      decimalDigits: 2,
    ),
    CurrencyInfo(
      code: 'RWF',
      name: 'Franc rwandais',
      symbol: 'RF',
      decimalDigits: 0,
    ),
    CurrencyInfo(
      code: 'TZS',
      name: 'Shilling tanzanien',
      symbol: 'TSh',
      decimalDigits: 2,
    ),
    CurrencyInfo(
      code: 'KES',
      name: 'Shilling kényan',
      symbol: 'KSh',
      decimalDigits: 2,
    ),
    CurrencyInfo(
      code: 'UGX',
      name: 'Shilling ougandais',
      symbol: 'USh',
      decimalDigits: 0,
    ),
    CurrencyInfo(
      code: 'GBP',
      name: 'Livre sterling',
      symbol: '£',
      decimalDigits: 2,
      symbolBefore: true,
    ),
  ];

  static CurrencyInfo of(String code) => all.firstWhere(
        (c) => c.code == code.toUpperCase(),
        orElse: () => CurrencyInfo(
          code: code.toUpperCase(),
          name: code.toUpperCase(),
          symbol: code.toUpperCase(),
          decimalDigits: 2,
        ),
      );
}
