import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/utility/order_costing_checks.dart';

void main() {
  group('orderFobCheck', () {
    test('rejects zero and accepts a positive value', () {
      expect(orderFobCheck('0').$1, isTrue);
      expect(orderFobCheck('4.50').$1, isFalse);
    });
  });

  group('orderSmvCheck', () {
    test('rejects zero and accepts a positive value', () {
      expect(orderSmvCheck('0').$1, isTrue);
      expect(orderSmvCheck('8.25').$1, isFalse);
    });
  });

  group('orderCmCheck', () {
    test('rejects zero and CM equal to or above FOB', () {
      expect(orderCmCheck('0', '4.50').$1, isTrue);
      expect(orderCmCheck('4.50', '4.50').$1, isTrue);
      expect(orderCmCheck('4.51', '4.50').$1, isTrue);
    });

    test('accepts positive CM below FOB', () {
      expect(orderCmCheck('4.49', '4.50').$1, isFalse);
    });
  });
}
