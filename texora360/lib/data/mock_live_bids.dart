import '../models/live_bid_model.dart';

// Sample data until the live bidding API is connected.
const _items = [
  'Learning to build apps with Flutter is a rewarding journey that rewards patience and steady practice',
  'Cotton Blend',
  'Silk Satin',
  'Wool Blend',
  'Denim',
  'Linen',
  'Chiffon',
  'Rayon',
  'Nylon',
  'Modal',
  'Velvet',
  'Corduroy',
  'Fleece',
  'Taffeta',
  'Bamboo',
  'Hemp',
  'Spandex',
  'Polyester',
  'Satin',
  'Canvas',
  'Georgette',
  'Brocade',
  'Organza',
  'Tulle',
  'Silk Crepe',
];

const _launchers = [
  'Joybordhan',
  'Textile Corp',
  'Fashion House',
  'Cozy Fabrics',
  'Denim Kings',
  'Naturally Linen',
  'Elegance Textiles',
  'Trendy Fabrics',
  'Synthetic Solutions',
  'Soft Touch Fabrics',
  'Luxurious Textiles',
  'Classic Fabrics',
  'Warmth Fabrics',
  'Glitzy Textiles',
  'Eco Fabrics',
  'Sustainable Textiles',
  'Flexi Fabrics',
  'Endurance Fabrics',
  'Shiny Textiles',
  'Sturdy Fabrics',
  'Flowy Textiles',
  'Ornate Fabrics',
  'Transparent Textiles',
  'Lace Textiles',
  'Chic Textiles',
];

final List<LiveBid> mockLiveBids = List.unmodifiable(
  List.generate(125, (index) {
    final startDate = DateTime(2026, 4, 11 + index);
    return LiveBid(
      serial: index + 1,
      quotationNumber: 'PQ-${1548736 + index}',
      item: _items[index % _items.length],
      category: index.isEven ? 'Fabric' : 'Material',
      launchedBy: _launchers[index % _launchers.length],
      startDate: startDate,
      completeDate: startDate.add(const Duration(days: 4)),
    );
  }),
);
