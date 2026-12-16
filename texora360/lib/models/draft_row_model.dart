/// A single row of Draft List data: an in-progress order file saved from
/// one of the "Add Order" flows (New Order, Repeat Order, Dev to convert
/// costing) or from Add PO.
class DraftRow {
  final String fileId;
  final String fileName;
  final String buyer;
  final String style;
  final String factory;
  final String fob;
  final String smv;
  final String cm;

  const DraftRow({
    required this.fileId,
    required this.fileName,
    required this.buyer,
    required this.style,
    required this.factory,
    required this.fob,
    required this.smv,
    required this.cm,
  });
}
