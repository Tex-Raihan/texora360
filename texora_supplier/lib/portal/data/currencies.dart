/// One currency in the dropdown: the country's flag, the short code, the name.
class Currency {
  /// Two-letter country code, used to draw the flag (US, BD, JP...).
  final String countryCode;

  /// Short form shown to the user (USD, BDT, JPY...).
  final String code;

  final String name;

  const Currency(this.countryCode, this.code, this.name);

  /// Turns 'US' into the 🇺🇸 flag.
  /// Every letter A-Z has a matching "flag letter" symbol in Unicode.
  /// Two of those side by side are drawn by the system as one flag.
  String get flag => String.fromCharCodes(
    countryCode.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41),
  );
}

const List<Currency> kCurrencies = [
  Currency('US', 'USD', 'US Dollar'),
  Currency('EU', 'EUR', 'Euro'),
  Currency('GB', 'GBP', 'British Pound'),
  Currency('BD', 'BDT', 'Bangladeshi Taka'),
  Currency('IN', 'INR', 'Indian Rupee'),
  Currency('PK', 'PKR', 'Pakistani Rupee'),
  Currency('LK', 'LKR', 'Sri Lankan Rupee'),
  Currency('NP', 'NPR', 'Nepalese Rupee'),
  Currency('CN', 'CNY', 'Chinese Yuan'),
  Currency('HK', 'HKD', 'Hong Kong Dollar'),
  Currency('JP', 'JPY', 'Japanese Yen'),
  Currency('KR', 'KRW', 'South Korean Won'),
  Currency('TW', 'TWD', 'Taiwan Dollar'),
  Currency('SG', 'SGD', 'Singapore Dollar'),
  Currency('MY', 'MYR', 'Malaysian Ringgit'),
  Currency('TH', 'THB', 'Thai Baht'),
  Currency('VN', 'VND', 'Vietnamese Dong'),
  Currency('ID', 'IDR', 'Indonesian Rupiah'),
  Currency('PH', 'PHP', 'Philippine Peso'),
  Currency('KH', 'KHR', 'Cambodian Riel'),
  Currency('MM', 'MMK', 'Myanmar Kyat'),
  Currency('AU', 'AUD', 'Australian Dollar'),
  Currency('NZ', 'NZD', 'New Zealand Dollar'),
  Currency('CA', 'CAD', 'Canadian Dollar'),
  Currency('MX', 'MXN', 'Mexican Peso'),
  Currency('BR', 'BRL', 'Brazilian Real'),
  Currency('AR', 'ARS', 'Argentine Peso'),
  Currency('CL', 'CLP', 'Chilean Peso'),
  Currency('CO', 'COP', 'Colombian Peso'),
  Currency('PE', 'PEN', 'Peruvian Sol'),
  Currency('CH', 'CHF', 'Swiss Franc'),
  Currency('SE', 'SEK', 'Swedish Krona'),
  Currency('NO', 'NOK', 'Norwegian Krone'),
  Currency('DK', 'DKK', 'Danish Krone'),
  Currency('PL', 'PLN', 'Polish Zloty'),
  Currency('CZ', 'CZK', 'Czech Koruna'),
  Currency('HU', 'HUF', 'Hungarian Forint'),
  Currency('RO', 'RON', 'Romanian Leu'),
  Currency('BG', 'BGN', 'Bulgarian Lev'),
  Currency('TR', 'TRY', 'Turkish Lira'),
  Currency('RU', 'RUB', 'Russian Ruble'),
  Currency('UA', 'UAH', 'Ukrainian Hryvnia'),
  Currency('AE', 'AED', 'UAE Dirham'),
  Currency('SA', 'SAR', 'Saudi Riyal'),
  Currency('QA', 'QAR', 'Qatari Riyal'),
  Currency('KW', 'KWD', 'Kuwaiti Dinar'),
  Currency('BH', 'BHD', 'Bahraini Dinar'),
  Currency('OM', 'OMR', 'Omani Rial'),
  Currency('JO', 'JOD', 'Jordanian Dinar'),
  Currency('IL', 'ILS', 'Israeli Shekel'),
  Currency('EG', 'EGP', 'Egyptian Pound'),
  Currency('ZA', 'ZAR', 'South African Rand'),
  Currency('NG', 'NGN', 'Nigerian Naira'),
  Currency('KE', 'KES', 'Kenyan Shilling'),
  Currency('ET', 'ETB', 'Ethiopian Birr'),
  Currency('GH', 'GHS', 'Ghanaian Cedi'),
  Currency('MA', 'MAD', 'Moroccan Dirham'),
  Currency('TN', 'TND', 'Tunisian Dinar'),
  Currency('DZ', 'DZD', 'Algerian Dinar'),
];
