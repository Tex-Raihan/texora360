import 'package:texora_supplier/portal/models/active_bid_model.dart';
import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora_supplier/portal/models/supplier_bidding_model.dart';
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'mock_active_bids.dart';
import 'mock_bid_details.dart';

/// Finds the Active Bidding list row for [bidId], or null if there is none.
ActiveBid? findActiveBid(String? bidId) {
  if (bidId == null) return null;
  for (final bid in mockActiveBids) {
    if (bid.bidId == bidId) return bid;
  }
  return null;
}

/// Item specification for the page. We reuse the demo specification from the
/// waiting-bid details by wrapping the active bid into a WaitingBid.
/// TODO: replace with the active-bid details API.
BidDetail mockActiveBidDetailFor(ActiveBid bid) {
  return mockBidDetailFor(
    WaitingBid(
      bidId: bid.bidId,
      buyer: bid.buyer,
      category: bid.category,
      itemName: bid.itemName,
      quantity: bid.quantity,
      unit: bid.unit,
      startAt: DateTime.now(),
      endAt: bid.deadline,
      deadline: bid.deadline,
      invitedSuppliers: bid.responseSuppliers,
    ),
  );
}

final mockActiveBidCompany = ActiveBidCompany(
  name: 'GoodEarth Apparel Limited',
  address: '8th Floor, Liberty Tower, Mymensingh Rd, Dhaka 1230',
  postedOn: DateTime(2026, 7, 5),
);

// Sample rows until the API is connected.
const List<SupplierBidding> mockSupplierBiddings = [
  SupplierBidding(
    supplierName: 'NextGen Fabrics Corp.',
    country: 'Bangladesh',
    rank: 1,
    bidPrice: 1.56,
    totalValue: 3500,
    isLowest: true,
  ),
  SupplierBidding(
    supplierName: 'EcoTech Solutions',
    country: 'India',
    rank: 2,
    bidPrice: 2.45,
    totalValue: 4800,
  ),
  SupplierBidding(
    supplierName: 'Green Energy Co.',
    country: 'Germany',
    rank: 3,
    bidPrice: 3.20,
    totalValue: 6200,
    isMine: true,
  ),
  SupplierBidding(
    supplierName: 'Sustainable Woodworks',
    country: 'Canada',
    rank: 4,
    bidPrice: 5.75,
    totalValue: 2000,
  ),
  SupplierBidding(
    supplierName: 'Solar Innovations',
    country: 'USA',
    rank: 5,
    bidPrice: 4.50,
    totalValue: 3000,
  ),
  SupplierBidding(
    supplierName: 'Oceanic Technologies',
    country: 'Australia',
    rank: 6,
    bidPrice: 6.10,
    totalValue: 7500,
  ),
  SupplierBidding(
    supplierName: 'Urban Mobility Solutions',
    country: 'UK',
    rank: 7,
    bidPrice: 3.75,
    totalValue: 5000,
  ),
  SupplierBidding(
    supplierName: 'Smart Agriculture Inc.',
    country: 'Brazil',
    rank: 8,
    bidPrice: 2.90,
    totalValue: 1250,
  ),
  SupplierBidding(
    supplierName: 'Circular Economy Partners',
    country: 'Netherlands',
    rank: 9,
    bidPrice: 4.00,
    totalValue: 5600,
  ),
  SupplierBidding(
    supplierName: 'Waste Management Solutions',
    country: 'Italy',
    rank: 10,
    bidPrice: 3.50,
    totalValue: 4100,
  ),
  SupplierBidding(
    supplierName: 'Renewable Tech Group',
    country: 'Sweden',
    rank: 11,
    bidPrice: 4.25,
    totalValue: 5300,
  ),
  SupplierBidding(
    supplierName: 'Biofuels International',
    country: 'Argentina',
    rank: 12,
    bidPrice: 5.00,
    totalValue: 6900,
  ),
  SupplierBidding(
    supplierName: 'AI Robotics Ltd.',
    country: 'Japan',
    rank: 13,
    bidPrice: 7.20,
    totalValue: 8200,
  ),
  SupplierBidding(
    supplierName: 'Hydro Power Tech',
    country: 'Norway',
    rank: 14,
    bidPrice: 4.80,
    totalValue: 3300,
  ),
  SupplierBidding(
    supplierName: 'Smart Grid Innovations',
    country: 'Singapore',
    rank: 15,
    bidPrice: 6.30,
    totalValue: 7700,
  ),
];
