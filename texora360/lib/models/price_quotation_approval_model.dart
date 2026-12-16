/// A supplier row in the price quotation approval table.
class PriceQuotationApprovalModel {
  final String rank;
  final bool oas;
  final String supplierName;
  final String source;
  final String bidPrice;
  final String budgetPrice;
  final String negotiatedPrice;
  final String approvedPrice;
  final String approvedValue;
  final String pnl;
  final String pnlPercentage;
  final String offerDate;
  final String rating;
  final bool hasComment;
  final int inviteId;
  final int itemId;
  final String collectedBy;

  const PriceQuotationApprovalModel({
    required this.rank,
    required this.oas,
    required this.supplierName,
    required this.source,
    required this.bidPrice,
    this.budgetPrice = '-',
    required this.negotiatedPrice,
    required this.approvedPrice,
    required this.approvedValue,
    required this.pnl,
    required this.pnlPercentage,
    required this.offerDate,
    required this.rating,
    required this.hasComment,
    this.inviteId = 0,
    this.itemId = 0,
    this.collectedBy = '-',
  });
}
