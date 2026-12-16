import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Trim model test suites', () {
    test('Testing the object with some fields', () {
      // Arrange
      final tremModel = TremItem(
        item: 'Sample item',
        description: 'Sample description',
        yy: 100,
        ceosendBackDate: '2026-08-15',
      );
      // Act
      String item = tremModel.item;
      String description = tremModel.description;
      double yy = tremModel.yy;
      String ceosendBackData = tremModel.ceosendBackDate;
      // Assert
      expect(item, 'Sample item');
      expect(description, 'Sample description');
      expect(yy, 100);
      expect(ceosendBackData, '2026-08-15');
    });
    test('Testing the formJSON method', () {
      // Arrange
      final json = {
        'item': 'Sample item',
        // 'itemsubmitdate': '2026-08-15',
        'totalPiPriceArr': [100.4, 99.6, 88.5],
      };
      // Act
      final tremModel = TremItem().fromJson(json);
      // Assert
      expect(tremModel.item, 'Sample item');
      expect(tremModel.totalPiPriceArr.length, 3);
      expect(tremModel.totalPiPriceArr[1], 99.6);
    });
  });
}
