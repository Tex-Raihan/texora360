// On line no 211:fromJson() method, itemsubmitdate has the same problem
import 'package:calculation/calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Packing model tests', () {
    test('Testing the object with some fields', () {
      // Arrange
      final packing = PackingModel(
        usn: 'usn123',
        imagePath: 'path/image.png',
        earlierPIQty: 10.5,
      );
      // Act
      final usn = packing.usn;
      final imagePath = packing.imagePath;
      final earlierPIQty = packing.earlierPIQty;
      // Assert
      expect(usn, 'usn123');
      expect(imagePath, 'path/image.png');
      expect(earlierPIQty, 10.5);
    });
    test('Testing the fromJson method', () {
      // Arrange
      final json = {
        'usn': 'usn123',
        'imagePath': 'path/image.png',
        'earlierPIQty': 10.5,
        'itemsubmitdate': '2026-08-15',
      };
      // Act
      final packing = PackingModel().fromJson(json);
      // Assert
      expect(packing.usn, 'usn123');
      expect(packing.imagePath, 'path/image.png');
      expect(packing.earlierPIQty, 10.5);
      expect(packing.itemsubmitdate, '2026-08-15');
    });
  });
}
