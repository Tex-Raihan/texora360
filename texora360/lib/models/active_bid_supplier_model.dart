class ActiveBidSupplier {
  const ActiveBidSupplier({
    required this.rank,
    required this.supplierName,
    required this.bidPrice,
    required this.totalBidValue,
    required this.budgetDifference,
    this.hasUnreadComments = true,
    this.offline = false,
    this.addedBy,
  });

  final int rank;
  final String supplierName;
  final double bidPrice;
  final double totalBidValue;
  final double budgetDifference;
  final bool hasUnreadComments;

  /// Offers the buyer keyed in through "Add Supplier" rather than the supplier
  /// bidding on the portal; [addedBy] is who keyed it in.
  final bool offline;
  final String? addedBy;

  String get quoteTypeLabel => offline ? 'Offline' : 'Live Bid';
  String? get quoteTypeDetail =>
      offline && addedBy != null ? 'Add by $addedBy' : null;

  String get bidPriceLabel => bidPrice.toStringAsFixed(2);
  String get totalBidValueLabel => '\$${_amount(totalBidValue)}';
  String get budgetDifferenceLabel =>
      '${budgetDifference < 0 ? '-' : '+'}\$${_amount(budgetDifference.abs())}';

  static String _amount(double value) {
    final parts = value.toStringAsFixed(2).split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '$whole.${parts[1]}';
  }
}
