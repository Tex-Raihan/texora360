import 'package:flutter_test/flutter_test.dart';
import 'package:calculation/src/models/fabric_model.dart';

void main() {
  group('FabricItem', () {
    test('should create FabricItem with correct properties', () {
      // Arrange
      final fabricItem = FabricItem(id: 1, usn: 'FAB001', fabricName: 'Cotton');

      // Act
      final result = fabricItem.usn;

      // Assert

      expect(result, equals('FAB001'));
    });

    test('Test from JSON', () {
      final json = {
        'id': 42,
        'userId': 'u1',
        'visibility': true,
        'usn': 'F42-ABC123',
        'fabricName': 'Cotton',
        'source': 'Kashmir',
        'gsm': '150',
        'fabricTypeOption': 'Woven',
        'count': '40',
        'construction': 'Plain',
        'solidAop': 'Solid',
        'yy': 10,
        'um': 'm',
        'wastage': 5,
        'price': 100,
        'total': 500,
        'totalReq': 105,
        'sumTotalReq': 110,
        'totalProjectedAmount': 125,
        'cost': 100,
        'status': 'Active',
        'totalPiPriceArr': [100, 110, 120],
        'totalPiQtyArr': ['110', '111', '370'],
        'orderNo': [
          ['11'],
          ['12'],
        ],
        'approvedPrice': 250,
      };
      final item = FabricItem().fromJson(json);
      expect(item.id, 42);
      expect(item.usn, 'F42-ABC123');
      expect(item.fabricName, 'Cotton');
      expect(item.yy, 10.0);
      expect(item.yy, isA<double>());
      expect(item.totalPiPriceArr, [100.0, 110.0, 120.0]);
      expect(item.totalPiQtyArr, [110.0, 111.0, 370.0]); // string list parsed
      expect(item.orderNo, [
        ['11'],
        ['12'],
      ]);
      expect(item.approvedPrice, 250.0);
    });
    test('To JSON', () {
      // Arrange
      final item = FabricItem(
        fabricName: 'Cotton',
        source: 'Bangladesh',
        fabricTypeOption: 'Woven',
        gsm: '150',
        count: '40',
        totalPiPriceArr: [100.0, 110.0, 111.0],
        submittedOrderNos: [
          ['11'],
          ['12'],
        ],
      );
      // Act
      final json = item.toJson();
      // Assert
      expect(json['fabricName'], 'Cotton');
      expect(json['source'], 'Bangladesh');
      expect(json['fabricTypeOption'], 'Woven');
      expect(json['gsm'], '150');
      expect(json['count'], '40');
      expect(json['totalPiPriceArr'], [100.0, 110.0, 111.0]);
      expect(json['submittedOrderNos'], [
        ['11'],
        ['12'],
      ]);
    });
    test('Copy with test', () {
      // Arrange
      final item = FabricItem(
        fabricName: 'Cotton',
        source: 'Bangladesh',
        fabricTypeOption: 'Woven',
        gsm: '150',
        count: '40',
        totalPiPriceArr: [100.0, 110.0, 111.0],
        submittedOrderNos: [
          ['11'],
          ['12'],
        ],
      );
      // Act
      final copiedItem = item.copyWith(usn: '1121', fabricName: 'Silk');
      // Assert
      expect(copiedItem.source, 'Bangladesh');
      expect(copiedItem.usn, '1121');
      expect(copiedItem.fabricName, 'Silk');
      expect(copiedItem.gsm, '150');
    });
    test('_parseApprovedPriceToDouble check', () {
      // Arrange
      final json = {
        'id': 42,
        'userId': 'u1',
        'visibility': true,
        'usn': 'F42-ABC123',
        'fabricName': 'Cotton',
        'source': 'Kashmir',
        'gsm': '150',
        'fabricTypeOption': 'Woven',
        'count': '40',
        'construction': 'Plain',
        'solidAop': 'Solid',
        'yy': 10,
        'um': 'm',
        'wastage': 5,
        'price': 100,
        'total': 500,
        'totalReq': 105,
        'sumTotalReq': 110,
        'totalProjectedAmount': 125,
        'cost': 100,
        'status': 'Active',
        'totalPiPriceArr': [100, 110, 120],
        'totalPiQtyArr': ['110', '111', '370'],
        'orderNo': [
          ['11'],
          ['12'],
        ],
        'approvedPrice': 250,
      };
      // Act
      final item = FabricItem().fromJson(json);
      // Assert
      expect(item.approvedPrice, isA<double>());
    });
  });
}
