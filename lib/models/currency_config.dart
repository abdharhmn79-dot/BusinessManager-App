class CurrencyConfig {
  final String code;
  final String name;
  final String symbol;
  final String flag;
  final int decimalDigits;

  const CurrencyConfig({
    required this.code,
    required this.name,
    required this.symbol,
    required this.flag,
    this.decimalDigits = 2,
  });

  static const List<CurrencyConfig> supported = [
    CurrencyConfig(
      code: 'YER',
      name: 'ريال يمني',
      symbol: 'ر.ي',
      flag: '🇾🇪',
      decimalDigits: 0,
    ),
    CurrencyConfig(
      code: 'SAR',
      name: 'ريال سعودي',
      symbol: 'ر.س',
      flag: '🇸🇦',
      decimalDigits: 2,
    ),
    CurrencyConfig(
      code: 'USD',
      name: 'دولار أمريكي',
      symbol: '\$',
      flag: '🇺🇸',
      decimalDigits: 2,
    ),
    CurrencyConfig(
      code: 'EGP',
      name: 'جنيه مصري',
      symbol: 'ج.م',
      flag: '🇪🇬',
      decimalDigits: 2,
    ),
  ];

  static CurrencyConfig byCode(String code) {
    return supported.firstWhere(
      (c) => c.code.toUpperCase() == code.toUpperCase(),
      orElse: () => supported.first,
    );
  }
}
