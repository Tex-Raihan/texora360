import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';

void main() {
  group('AwardedBidRow savings', () {
    AwardedBidRow row(double csValue, double bidValue) =>
        AwardedBidRow.fromJson({
          'eventId': 1,
          'bidId': 'BE-0001',
          'totalCsValue': csValue,
          'totalBidValue': bidValue,
          // Legacy backend value is deliberately absolute and must be ignored.
          'totalSavedValue': (csValue - bidValue).abs(),
        });

    test('reports an under-budget award as a positive saving', () {
      expect(row(100, 80).totalSavedValue, 20);
    });

    test('reports an over-budget award as a negative loss', () {
      expect(row(100, 125).totalSavedValue, -25);
    });
  });
}
