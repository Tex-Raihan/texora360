import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'mock_waiting_bids.dart';

/// Finds the list row for [bidId], or null when there is no such bid.
WaitingBid? findWaitingBid(String? bidId) {
  if (bidId == null) return null;
  for (final bid in mockWaitingBids) {
    if (bid.bidId == bidId) return bid;
  }
  return null;
}

/// Sample details until the bid-details API is connected.
/// The list row decides buyer / category / item / qty / deadline;
/// the technical specification below is the same demo data for every bid.
BidDetail mockBidDetailFor(WaitingBid bid) {
  return BidDetail(
    bid: bid,
    targetPrice: '\$1.02',
    currency: 'USD',
    itemDescription: 'Denim Types | Rigid Denim',
    composition: 'Polyester',
    countWarp: 'WARP: 60S, WEFT: 50S',
    countWeft: '60',
    fabricConstruction: 'EPI: 120, PPI: 80',
    gsm: 'Before 170 | After 180',
    cuttableWidth: '58"',
    dyeType: 'Fiber Dye',
    finishType: 'Mechanical',
    shrinkage: 'Length: 75 cm, Width: 40 cm',
    yarnCount: 'WARP: 40S, WEFT: 40S',
    um: 'Yard',
    testRequirements: const ['Zipper', 'Trims', 'Fabric'],
    certificates: const ['OEKO-TEX', 'ISO 9001', 'BSCI', 'SEDEX'],
    paymentTerms: 'LC 90 Days',
    deliveryDate: DateTime(2026, 7, 7),
    deliveryAddress: '8th Floor, Liberty Tower, Mymensingh Rd, Dhaka 1230',
    note:
        "Lorem Ipsum has been the industry's standard dummy text ever since the 1500s.",
    attachments: const [
      BidAttachment(name: 'Buyer Manual.pdf'),
      BidAttachment(name: 'Test Requirement.pdf'),
      BidAttachment(name: 'Certificate.pdf'),
    ],
  );
}
