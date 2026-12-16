import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/utility/colour_swatch.dart';

void main() {
  test('names from a buyer PO sheet get a real swatch, not grey', () {
    for (final name in [
      'LAVENDER',
      'LAVENDE R', // the REDTAPE PDF wraps "LAVENDER" onto two lines
      'PINK',
      'Yellow',
      'GREEN',
      'BLUE',
      'Navy Blue',
      'Off-White',
      'Lt Pink Stripe',
      'Dk. Grey Melange',
      'MAROON',
      'Olive',
    ]) {
      expect(colourSwatchFor(name), isNot(unknownSwatch), reason: name);
    }
  });

  test('exact names, hex codes and light/dark words', () {
    expect(colourSwatchFor('pink'), colourSwatchFor('PINK'));
    expect(colourSwatchFor('Navy Blue'), colourSwatchFor('NAVY'));
    expect(colourSwatchFor('#FF0000'), const Color(0xFFFF0000));
    expect(colourSwatchFor('Light Pink'), isNot(colourSwatchFor('Pink')));
    expect(colourSwatchFor('Dark Green'), isNot(colourSwatchFor('Green')));
  });

  test('names with no colour in them stay grey', () {
    expect(colourSwatchFor('MULTI'), unknownSwatch);
    expect(colourSwatchFor(''), unknownSwatch);
    expect(colourSwatchFor('700'), unknownSwatch);
  });
}
