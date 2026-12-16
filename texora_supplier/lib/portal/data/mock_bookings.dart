import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';

// Mock bookings. The Order (Booking) List and its details page read real
// rows from /supplier-portal/bookings/list; these remain only for screens
// that are still mock-driven (PO List, PI pages, the "Item and Bidding
// Information" popup) until they are wired to the backend too.

final List<BookingRow> bookingMockData = _mockBookings();

BookingRow? findBooking(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final b in bookingMockData) {
    if (b.bookingId == id) return b;
  }
  return null;
}

List<BookingRow> _mockBookings() {
  const buyers = [
    'American Eagle', 'Nike', 'Adidas', 'Puma', 'Under Armour', 'Reebok',
    'New Balance', 'Asics', 'Saucony', 'Mizuno', 'Salomon', 'Columbia',
    'North Face', 'H&M', 'Zara',
  ];
  const categories = [
    'Fabric', 'Leather', 'Cotton', 'Wool', 'Polyester', 'Nylon', 'Canvas',
    'Rayon', 'Acrylic', 'Viscose', 'Spandex', 'Silk', 'Lyocell', 'Bamboo',
    'Linen',
  ];
  const items = [
    'Non-Woven Interlining', 'Synthetic Leather', 'Organic Cotton',
    'Merino Wool', 'Recycled Polyester', 'Ballistic Nylon',
    'Heavyweight Canvas', 'Viscose Rayon', 'Soft Acrylic', 'Eco Viscose',
    'Sustainable Spandex', 'Organic Silk', 'Tencel Lyocell',
    'Bamboo Viscose', 'Organic Linen',
  ];

  return List.generate(100, (i) {
    final booked = DateTime(2026, 11, 11, 9, 0).add(
      Duration(days: i, minutes: i * 37),
    );
    return BookingRow(
      sl: i + 1,
      bookingId: 'BKN-${2464317 + i}',
      bidId: 'BID-${(i + 1).toString().padLeft(3, '0')}',
      buyer: buyers[i % buyers.length],
      category: categories[i % categories.length],
      itemName: items[i % items.length],
      factory: i % 4 == 1 ? 'PABL' : 'GEAL',
      bookingDate: booked,
      quantity: (2300 + (i * 937) % 9000).toDouble(),
      unit: 'PCs',
      requiredDate: booked.add(const Duration(days: 6)),
      approved: i % 4 != 2,
      style: 'AFG-LW CK${80 + i % 20}',
      garmentPo: '${10 + i}',
      unitPrice: 0.15 + (i % 6) * 0.02,
    );
  });
}
