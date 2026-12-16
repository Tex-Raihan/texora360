// Models for the Price Quotation Details page (and its popups).
//
// Prefixed with "Quotation" so they do not clash with the existing
// PriceQuotationRow / PriceQuotationApproval models.

/// One supplier's quote for a bid (a row of the quotes table).
class QuotationSupplierQuote {
  final int supplierId;
  final int rank;
  final String supplier;
  final bool isLive; // false = offline quote
  final String? addedBy; // who added an offline quote
  final double price;
  final double pnl; // negative = saving (green), positive = loss (red)
  final int pnlPercent;
  final double rating;
  final int comments;

  const QuotationSupplierQuote({
    this.supplierId = 0,
    required this.rank,
    required this.supplier,
    required this.isLive,
    this.addedBy,
    required this.price,
    required this.pnl,
    required this.pnlPercent,
    required this.rating,
    required this.comments,
  });
}

/// Everything shown on the details page for one bid.
class QuotationBid {
  final String bidId;
  final double csPrice;
  final double totalCsValue;
  final double pnl;
  final double pnlPercent;
  final String startDate;
  final String endDate;
  final String itemName;
  final String itemCategory;
  final String description;
  final String source;
  final String totalQty;
  final String csNumberCovered;
  final List<QuotationSupplierQuote> quotes;

  const QuotationBid({
    required this.bidId,
    required this.csPrice,
    required this.totalCsValue,
    required this.pnl,
    required this.pnlPercent,
    required this.startDate,
    required this.endDate,
    required this.itemName,
    required this.itemCategory,
    required this.description,
    required this.source,
    required this.totalQty,
    required this.csNumberCovered,
    required this.quotes,
  });
}

/// One row of the "CS Number Covered" popup.
class QuotationCsItem {
  final int itemId;
  final String csNumber;
  final String usn;
  final String itemName;
  final String buyer;
  final String requiredQty;
  final double csPricePerPc;
  final double totalCsValue;

  const QuotationCsItem({
     this.itemId = 0,
    required this.csNumber,
    required this.usn,
    required this.itemName,
    required this.buyer,
    required this.requiredQty,
    required this.csPricePerPc,
    required this.totalCsValue,
  });
}

/// Header + rows of the "CS Number Covered" popup.
class QuotationCsGroup {
  final String groupId;
  final String gross;
  final String itemName;
  final String sourceType;
  final List<QuotationCsItem> items;

  const QuotationCsGroup({
    required this.groupId,
    required this.gross,
    required this.itemName,
    required this.sourceType,
    required this.items,
  });
}

/// Starting values of the Re-Bid popup.
class QuotationRebidInfo {
  /// Null = the field starts empty.
  final double? targetPrice;
  final String currency;
  final int biddingDays;
  final String biddingLink;

  /// Suppliers invited to the re-bid (the CEO can remove some).
  final List<QuotationSupplierQuote> invitedSuppliers;

  const QuotationRebidInfo({
    this.targetPrice,
    this.currency = 'USD',
    required this.biddingDays,
    required this.biddingLink,
    required this.invitedSuppliers,
  });
}

/// What the Re-Bid popup hands back when "Launch Re-bid" is pressed.
class QuotationRebidRequest {
  final String bidId;
  final double? targetPrice;
  final String currency;
  final int biddingDays;
  final DateTime deadline;
  final List<String> supplierNames;
  final String note;

  const QuotationRebidRequest({
    required this.bidId,
    required this.targetPrice,
    required this.currency,
    required this.biddingDays,
    required this.deadline,
    required this.supplierNames,
    required this.note,
  });
}
