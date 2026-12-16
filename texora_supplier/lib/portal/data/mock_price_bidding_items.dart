import 'package:texora_supplier/portal/models/price_bidding_item_model.dart';

// Sample data until the bidding invitations API is connected. Deadlines are
// relative to now so the countdown always has time left to show.
DateTime _in({int days = 0, int hours = 0, int minutes = 0, int seconds = 0}) =>
    DateTime.now().add(
      Duration(days: days, hours: hours, minutes: minutes, seconds: seconds),
    );

final List<PriceBiddingItem> mockPriceBiddingItems = [
  PriceBiddingItem(
    bidId: 'BID-001',
    buyer: 'American Eagle',
    category: 'Fabric',
    itemName: 'Non-Woven Interlining',
    deadline: _in(days: 8, hours: 22, minutes: 30, seconds: 59),
  ),
  PriceBiddingItem(
    bidId: 'BID-002',
    buyer: 'Nike',
    category: 'Material',
    itemName: 'Cotton Fabric',
    deadline: _in(days: 10, hours: 15, minutes: 45, seconds: 30),
  ),
  PriceBiddingItem(
    bidId: 'BID-003',
    buyer: 'Adidas',
    category: 'Material',
    itemName: 'Polyester Blend',
    deadline: _in(days: 12, hours: 10, minutes: 20, seconds: 45),
  ),
  PriceBiddingItem(
    bidId: 'BID-004',
    buyer: 'Under Armour',
    category: 'Fabric',
    itemName: 'Nylon',
    deadline: _in(days: 7, hours: 18, minutes: 25, seconds: 50),
  ),
  PriceBiddingItem(
    bidId: 'BID-005',
    buyer: 'Puma',
    category: 'Material',
    itemName: 'Recycled Fabric',
    deadline: _in(days: 9, hours: 12, minutes: 35, seconds: 40),
  ),
];
