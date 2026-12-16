/// One row of the dashboard's "Current Price Bidding Items" table.
class PriceBiddingItem {
  final int eventId;
  final bool accepted;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;

  /// When the bid closes — the countdown runs down to this moment.
  final DateTime deadline;
  final bool paused;
  final int? remainingSeconds;
  final DateTime? pausedAt;

  const PriceBiddingItem({
    required this.bidId,
    this.eventId = 0,
    this.accepted = false,
    this.paused = false,
    this.remainingSeconds,
    this.pausedAt,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.deadline,
  });
}
