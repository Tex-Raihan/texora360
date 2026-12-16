import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/pages/dev/uns_pool/bidding_offers_section.dart';

void main() {
  group('waiting-for-bidding P&L display', () {
    test('keeps the Launch Bidding API sign', () {
      const offer = BiddingOffer(id: 1, pnl: 237.81);

      expect(BiddingOffersSection.pnlLabel(offer.pnl), r'+$237.810000');
    });

    test('preserves positive, negative, and zero values', () {
      expect(BiddingOffersSection.pnlLabel(13.06), r'+$13.060000');
      expect(BiddingOffersSection.pnlLabel(-13.06), r'-$13.060000');
      expect(BiddingOffersSection.pnlLabel(0), r'$0.000000');
    });
  });
}
