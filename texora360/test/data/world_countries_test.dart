import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/data/buyer_form_options.dart';
import 'package:texora360/data/world_countries.dart';

void main() {
  test('the buyer form offers every country and region once', () {
    expect(buyerCountries, hasLength(250));
    expect(worldCountryCodes.values.toSet(), hasLength(250));
    expect(
      buyerCountries,
      containsAll(['Bangladesh', 'India', 'Japan', 'United States']),
    );
    expect(buyerRegions.toSet(), hasLength(buyerRegions.length));
    // Offered before, so saved on buyers.
    expect(
      buyerRegions,
      containsAll([
        'North America',
        'Europe',
        'Asia Pacific',
        'Middle East',
        'Africa',
        'Latin America',
      ]),
    );
  });

  test('short names from earlier versions become the full name', () {
    expect(canonicalCountryName(' USA '), 'United States');
    expect(canonicalCountryName('UK'), 'United Kingdom');
    expect(canonicalCountryName('UAE'), 'United Arab Emirates');
    expect(canonicalCountryName('india'), 'India');
    expect(canonicalCountryName('Somewhere'), 'Somewhere');
  });

  test('flags come from the country code', () {
    expect(countryFlagEmoji('Bangladesh'), '🇧🇩');
    expect(countryFlagEmoji('UK'), '🇬🇧');
    expect(countryFlagEmoji('Somewhere'), isNull);
  });

  test('a country gives its region', () {
    expect(regionOfCountry('India'), 'South Asia');
    expect(regionOfCountry('USA'), 'North America');
    expect(regionOfCountry('Germany'), 'Western Europe');
    expect(regionOfCountry('Antarctica'), isNull);
    expect(regionOfCountry('Somewhere'), isNull);
    final without = [
      for (final country in buyerCountries)
        if (!buyerRegions.contains(regionOfCountry(country))) country,
    ];
    expect(without, [
      'Antarctica',
      'Bouvet Island',
      'French Southern Territories',
      'Heard and McDonald Islands',
    ]);
  });
}
