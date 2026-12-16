import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Set model test suites', () {
    test('Testing the object with some fields', () {
      // Arrange
      final setModel = SetModel(
        itemName: 'Sample Item',
        setSMV: 10.5,
        setMC: 5.0,
      );
      // Act
      String itemName = setModel.itemName;
      double setSMV = setModel.setSMV;
      double setMC = setModel.setMC;
      // Assert
      expect(itemName, 'Sample Item');
      expect(setSMV, 10.5);
      expect(setMC, 5.0);
    });
    test('fromJSON test', () {
      // Arrange
      final json = {
        'userId': 'user123',
        'itemName': 'Sample Item',
        'targetCM': 15.5,
        'reqCM': 15.6,
      };
      // Act
      final setModel = SetModel().fromJson(json);

      // Assert

      expect(setModel.userId, 'user123');
      expect(setModel.itemName, 'Sample Item');
      expect(setModel.targetCM, 15.5);
      expect(setModel.reqCM, 15.6);
    });
    test('resetID function test', () {
      // Arrange
      final setModel = SetModel(
        itemName: 'Sample Item',
        setSMV: 10.5,
        setMC: 5.0,
      );
      // Act
      setModel.resetId();
      // Assert
      expect(setModel.itemName, 'Sample Item');
    });
  });
}
