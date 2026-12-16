/// One supplier's bid on an item (a row of "Suppliers Biddings for This Item").
class SupplierBidding {
  final String supplierName;
  final String country;

  /// 1 = best price.
  final int rank;
  final double bidPrice;
  final double totalValue;

  /// The lowest bid: shows the green "Lowest Bid" badge.
  final bool isLowest;

  /// The logged-in supplier's own bid: shows "Your Bid" and the action buttons.
  final bool isMine;

  const SupplierBidding({
    required this.supplierName,
    required this.country,
    required this.rank,
    required this.bidPrice,
    required this.totalValue,
    this.isLowest = false,
    this.isMine = false,
  });
}

/// The buyer company shown in the top-left card.
class ActiveBidCompany {
  final String name;
  final String address;
  final DateTime postedOn;

  const ActiveBidCompany({
    required this.name,
    required this.address,
    required this.postedOn,
  });
}
