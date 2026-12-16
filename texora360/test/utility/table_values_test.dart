import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/utility/table_values.dart';

// B4: column values sort like Excel — numbers by value, dates by date, text
// naturally, blanks last — and a filter offers only the values the other
// filters leave.

void main() {
  test('numbers sort by value, not as text', () {
    expect(sortTableValues(['1031', '12', '1200', '130', '150', '2000']), [
      '12',
      '130',
      '150',
      '1031',
      '1200',
      '2000',
    ]);
    expect(sortTableValues([r'$10.00', r'$1.3400', r'$0.0600']), [
      r'$0.0600',
      r'$1.3400',
      r'$10.00',
    ]);
    expect(sortTableValues(['494.4000 Dozen (DZ)', '359.9232', '0.0000 PCS']), [
      '0.0000 PCS',
      '359.9232',
      '494.4000 Dozen (DZ)',
    ]);
    expect(sortTableValues(['1,200', '950', 'USD 1,000.50']), [
      '950',
      'USD 1,000.50',
      '1,200',
    ]);
    expect(sortTableValues(['25%', '5%', '100%']), ['5%', '25%', '100%']);
  });

  test('dates sort by date', () {
    expect(sortTableValues(['27/11/2026', '3/12/2025', '01/01/2026']), [
      '3/12/2025',
      '01/01/2026',
      '27/11/2026',
    ]);
    expect(sortTableValues(['5 Dec 2026', '27 Nov 2026', '1 Jan 2026']), [
      '1 Jan 2026',
      '27 Nov 2026',
      '5 Dec 2026',
    ]);
    expect(sortTableValues(['2026-11-27', '2025-12-31']), [
      '2025-12-31',
      '2026-11-27',
    ]);
  });

  test('codes and text sort naturally; blanks last; numbers first', () {
    expect(sortTableValues(['G26-48', 'G26-5', 'g26-10']), [
      'G26-5',
      'g26-10',
      'G26-48',
    ]);
    expect(sortTableValues(['Beta', '', 'alpha', '7']), [
      '7',
      'alpha',
      'Beta',
      '',
    ]);
    // A code with a number inside is text, not a number.
    expect(compareTableValues('T48-FXXN74ZB', '5'), greaterThan(0));
  });

  test('cascading values skip the column\'s own filter only', () {
    final rows = [('a@x', 'Approved'), ('b@x', 'Approved'), ('c@x', 'Pending')];
    String valueOf((String, String) r, int c) => c == 0 ? r.$1 : r.$2;
    final filters = {
      0: {'a@x', 'b@x'},
      1: {'Approved'},
    };
    // Status: only from the 2 emails picked.
    expect(
      cascadingValues(
        rows: rows,
        activeFilters: filters,
        valueOf: valueOf,
        column: 1,
      ),
      ['Approved'],
    );
    // Email: its own filter doesn't narrow itself; Status does.
    expect(
      cascadingValues(
        rows: rows,
        activeFilters: filters,
        valueOf: valueOf,
        column: 0,
      ),
      ['a@x', 'b@x'],
    );
  });
}
