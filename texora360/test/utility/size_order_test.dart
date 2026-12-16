import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/utility/size_order.dart';

void main() {
  test('keeps extracted order and appends existing sizes not in the sheet', () {
    expect(
      mergeExtractedSizesInOrder(
        ['28 XS', '30 XS', '32 XS', '28 S'],
        ['34 XS', '30 XS'],
      ),
      ['28 XS', '30 XS', '32 XS', '28 S', '34 XS'],
    );
  });
}
