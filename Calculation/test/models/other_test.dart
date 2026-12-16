// in fromJson() method, the itemsubmitdate field has the same problem...
import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Order model test cases', () {
    test('Testing initial fields of OrderModel', () {
      // Arrange
      final other = OtherChargeModel(
        price: 100,
        field14: '14',
        totalPiPriceArr: [105.6, 99.9, 45.5],
      );
      // Act
      final price = other.price;
      final field14 = other.field14;
      final totalPiPriceArr = other.totalPiPriceArr;
      // Assert
      expect(price, 100);
      expect(field14, '14');
      expect(totalPiPriceArr.length, 3);
      expect(totalPiPriceArr[1], 99.9);
    });
    test('Testing fromJson', () {
      // Arrange
      final json = {
        'price': 100,
        'field14': '14',
        'itemsubmitdate': '2026-08-15',
        'totalPiPriceArr': [105.6, 99.9, 45.5],
      };
      // Act
      final other = OtherChargeModel().fromJson(json);
      // Assert
      expect(other.price, 100);
      expect(other.field14, '14');
      expect(other.totalPiPriceArr.length, 3);
      expect(other.totalPiPriceArr[1], 99.9);
    });
  });
}
