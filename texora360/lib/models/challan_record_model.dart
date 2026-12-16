/// One size's quantity + variance figure in a [ChallanRecord] row, e.g.
/// "1200" shown with a "(300)" variance alongside it.
class ChallanQty {
  final int qty;
  final int variance;

  const ChallanQty(this.qty, this.variance);
}

/// One row of the "Challan Records" table: a challan number, its S/M/L/XL
/// quantities (shared by both the Delivery and Receive columns, since both
/// groups show identical figures per challan in the source design), and the
/// attached file's extension.
class ChallanRecord {
  final String challanNumber;
  final List<ChallanQty> sizeQty;
  final String fileExtension;

  const ChallanRecord({
    required this.challanNumber,
    required this.sizeQty,
    required this.fileExtension,
  });
}
