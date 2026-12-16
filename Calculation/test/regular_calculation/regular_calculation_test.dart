import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('calculateProductionday test cases', () {
    test('Normal flow: valid inputs produce expected production', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
     
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 288);
    });

    test('reqSMV is zero returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 0.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      // Act
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('workhrsDay is zero returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: 0.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      // Act
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('Machine and helper both zero returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 0.0,
        helper: 0.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      // Act
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('TargetEff is zero returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 0.0);
      
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('Negative reqSMV returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: -30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      // Act
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('Negative workhrsDay returns 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: -9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      // Act
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 0);
    });

    test('Very low efficiency (1%) produces low production', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 1.0);
    
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 4);
    });

    test('High efficiency (100%) produces high production', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 100.0);
     
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 360);
    });

    test('Fractional production rounds correctly', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 10.0,
        helper: 5.0,
        reqSMV: 25.0,
        workhrsDay: 8.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 75.0);
    
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 216);
    });

    test('Very high manpower with high efficiency', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 100.0,
        helper: 50.0,
        reqSMV: 10.0,
        workhrsDay: 12.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 90.0);
      // Act: target = (60/10)*150*12 = 10800, prod = (10800*90)/100 = 9720
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 9720);
    });

    test('Negative machine but positive helper uses manpower correctly', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: -5.0,
        helper: 10.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
      
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 72);
    });

    test('Edge case: very small positive reqSMV', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 15.0,
        helper: 5.0,
        reqSMV: 0.1,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 80.0);
    
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 86400);
    });

    test('Rounding down: 0.4 rounds to 0', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 1.0,
        helper: 0.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 6.7);
      
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 1);
    });

    test('Rounding up: 0.6 rounds to 1', () {
      // Arrange
      final regularCalculation = RegularCalculation();
      final feasibility = FeasibilityModel(
        machine: 1.0,
        helper: 0.0,
        reqSMV: 30.0,
        workhrsDay: 9.0,
      );
      final subModel = FeasibilitySubModel(TargetEff: 10.0);
     
      int productionDay = regularCalculation.calculateProductionday(
        feasibility,
        subModel,
      );
      // Assert
      expect(productionDay, 2);
    });
  });
}
