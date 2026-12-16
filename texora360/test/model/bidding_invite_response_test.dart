import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';

void main() {
  group('BiddingInvite response status', () {
    test('distinguishes no response, accepted, declined, and bid', () {
      expect(const BiddingInvite().responseStatus, 'No response');
      expect(
        BiddingInvite(acceptedAt: DateTime(2026)).responseStatus,
        'Accepted – no bid',
      );
      expect(
        BiddingInvite(optedOutAt: DateTime(2026)).responseStatus,
        'Opted out / declined',
      );
      expect(const BiddingInvite(hasBid: true).responseStatus, 'Bid received');
    });

    test('reads supplier response fields from the API', () {
      final invite = BiddingInvite.fromJson({
        'acceptedAt': '2026-11-20T10:00:00Z',
        'optedOutAt': '2026-11-21T10:00:00Z',
        'optOutReason': 'Capacity unavailable',
      });

      expect(invite.acceptedAt, isNotNull);
      expect(invite.optedOutAt, isNotNull);
      expect(invite.optOutReason, 'Capacity unavailable');
      expect(invite.responseStatus, 'Opted out / declined');
    });
  });
}
