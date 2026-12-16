import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Feasibility model test', () {
    test('Feasibility model object fields test', () {
      // Arrange
      final feasibilityModel = FeasibilityModel(
        dollarRate: 110.0,
        buyer: 'Buyer A',
        style: 'Western',
        userId: 'user123',
      );
      // Act
      double dollarRate = feasibilityModel.dollarRate;
      String? userId = feasibilityModel.userId;
      // Assert
      expect(dollarRate, 110.0);
      expect(userId, 'user123');
    });
    test('fromJSON test', () {
      // Arrange
      final json = {
        'id': 1,
        'userId': 'user123',
        'dollarRate': 110.0,
        'buyer': 'Buyer A',
      };
      // Act
      final feasibilityModel = FeasibilityModel().fromJson(json);
      // Assert
      expect(feasibilityModel.id, 1);
      expect(feasibilityModel.userId, 'user123');
      expect(feasibilityModel.dollarRate, 110.0);
      expect(feasibilityModel.buyer, 'Buyer A');
    });
    test('toJSON test', () {
      // Arrange
      final feasibilityModel = FeasibilityModel(
        dollarRate: 110.0,
        buyer: 'Buyer A',
        style: 'Western',
        userId: 'user123',
      );
      // Act
      final json = feasibilityModel.toJson();
      // Assert
      expect(json['buyer'], 'Buyer A');
      expect(json['style'], 'Western');
      // expect(json['userId'], 'user123');
    });

    test('copyWith test', () {
      // Arrange
      final feasibilityModel = FeasibilityModel(
        dollarRate: 110.0,
        buyer: 'Buyer A',
        style: 'Western',
        userId: 'user123',
      );
      // Act
      final copiedModel = feasibilityModel.copyWith(
        workhrsDay: 9.0,
        dollarRate: 120.0,
      );
      // Assert
      expect(copiedModel.workhrsDay, 9.0);
      expect(copiedModel.dollarRate, 120.0);
      expect(copiedModel.buyer, 'Buyer A');
    });
  });
}
