// target and ceoComment fields are nullable in the fromJSON method, which throws error
import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Miscallenous model test cases', () {
    test('Testing initial fields', () {
      // Arrange
      final miscellaneous = MiscellaneousModel(itemType: 'Cotton', price: 259);
      // Act
      String itemType = miscellaneous.itemType;
      double price = miscellaneous.price;
      // Assert
      expect(itemType, 'Cotton');
      expect(price, 259.0);
    });
    test('fromJSON test', () {
      // Arrange
      final json = {
        'itemType': 'Cotton',
        'price': 259.0,
        'target': '100k',
        'ceoComment': 'Awesome',
      };
      // Act
      final miscellaneous = MiscellaneousModel().fromJson(json);
      // Assert
      expect(miscellaneous.itemType, 'Cotton');
      expect(miscellaneous.price, 259.0);
    });
    test('toJSON test', () {
      // Arrange
      final miscellaneous = MiscellaneousModel(
        itemType: 'Cotton',
        price: 259.0,
      );
      // Act
      final json = miscellaneous.toJson();
      // Assert
      expect(json['itemType'], 'Cotton');
      expect(json['price'], 259.0);
    });
    test('copyWith test', () {
      // Arrange
      final miscellaneous = MiscellaneousModel(
        itemType: 'Cotton',
        price: 259.0,
      );
      // Act
      final copiedModel = miscellaneous.copyWith(
        totalPiValueArr: [1, 2, 3],
        itemType: 'Silk',
      );
      // Assert
      expect(copiedModel.itemType, 'Silk');
      expect(copiedModel.totalPiValueArr, [1, 2, 3]);
      expect(copiedModel.price, 259.0);
    });
    test('test parseOrderNo method', () {
      // Arrange
      final json = {
        
        'totalPiQtyArr': [101.0, 200, 304.56],
        'target': '100k',
        'ceoComment': 'Awesome',
        'orderNo': [
          ['1'],
          ['2'],
        ],
      };
      // Act
      final miscellaneous = MiscellaneousModel().fromJson(json);
      // Assert
      expect(miscellaneous.orderNo, [
        ['1'],
        ['2'],
      ]);
      expect(miscellaneous.totalPiQtyArr, [101.0, 200, 304.56]);
    });
  });
}
