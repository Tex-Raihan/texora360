import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Order breakdown model test cases', () {
    test('Tesing SizeQtyPair object fromJSON', () {
      // Arrange
      final json = {'size': 'L', 'qty': 20};
      // Act
      final sizeQtyPair = SizeQtyPair.fromJson(json);
      // Assert
      expect(sizeQtyPair.size, 'L');
      expect(sizeQtyPair.qty, 20);
    });
    test('Testing initial fields of OrderBreakdownModel', () {
      // Arrange
      final sizeQtyPair = SizeQtyPair(size: 'M', qty: 10);
      final orderBreakdown = OrderBreakdownModel(
        color: 'Red',
        po: 'PO123',
        qty: 100,
        sizeBreakdown: [sizeQtyPair, sizeQtyPair],
      );
      // Act
      final color = orderBreakdown.color;
      final po = orderBreakdown.po;
      final qty = orderBreakdown.qty;
      final sizeBreakdown = orderBreakdown.sizeBreakdown;
      // Assert
      expect(color, 'Red');
      expect(po, 'PO123');
      expect(qty, 100);
      expect(sizeBreakdown.length, 2);
      expect(sizeBreakdown[0].size, 'M');
      expect(sizeBreakdown[0].qty, 10);
    });
    test('fromJson test', () {
      // Arrange
      final json = {
        'userId': 1,
        'productId': 111,
        'po': 'po123',
        'color': 'red',
        'qty': 100,
        'sizeBreakdown': [
          {'size': 'M', 'qty': 50},
          {'size': 'L', 'qty': 40},
          {'size': 'S', 'qty': 500},
        ],
      };
      // Act
      final orderBreakdown = OrderBreakdownModel().fromJson(json);
      // Assert
      expect(orderBreakdown.userId, '1');
      expect(orderBreakdown.productId, 111);
      expect(orderBreakdown.po, 'po123');
      expect(orderBreakdown.color, 'red');
      expect(orderBreakdown.qty, 100);
      expect(orderBreakdown.sizeBreakdown.length, 3);
      expect(orderBreakdown.sizeBreakdown[2].qty, 500);
      expect(orderBreakdown.sizeBreakdown[1].size, 'L');
    });
  });
}
