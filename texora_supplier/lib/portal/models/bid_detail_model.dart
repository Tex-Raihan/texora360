import 'waiting_bid_model.dart';

/// One file the buyer attached to a bid (shown in "Attachments").
class BidAttachment {
  final String name;

  /// Where the file lives. Empty until the API gives us a real link.
  final String url;
  const BidAttachment({required this.name, this.url = ''});
}

/// One category-specific field supplied by the item's original cost sheet.
class BidItemField {
  final String key;
  final String label;
  final String value;
  final String side;

  const BidItemField({
    required this.key,
    required this.label,
    required this.value,
    this.side = '',
  });
}

/// Everything the "Bid Details" page shows for ONE bid.
///
/// [bid] is the row from the Waiting for Bidding list (bid id, buyer,
/// category, quantity, deadline...). The other fields are the item's
/// technical specification.
class BidDetail {
  final WaitingBid bid;

  final String targetPrice; // e.g. '$1.02'

  /// The target as a number; 0 when the bid has none. A bid price above it is
  /// refused.
  final double targetValue;
  final String currency; // e.g. 'USD'

  final String itemDescription;
  final String composition;
  final String countWarp;
  final String countWeft;
  final String fabricConstruction;
  final String gsm;
  final String cuttableWidth;
  final String dyeType;
  final String finishType;

  final String shrinkage;
  final String yarnCount;
  final String um;
  final List<String> testRequirements;
  final List<String> certificates;
  final String paymentTerms;

  /// When the materials are due (7 days before the earliest PCD date); null
  /// when no PCD date is known. Not the bid deadline.
  final DateTime? deliveryDate;
  final String deliveryAddress;
  final String note;

  final List<BidAttachment> attachments;
  final List<BidItemField> itemFields;

  const BidDetail({
    required this.bid,
    required this.targetPrice,
    required this.currency,
    required this.itemDescription,
    required this.composition,
    required this.countWarp,
    required this.countWeft,
    required this.fabricConstruction,
    required this.gsm,
    required this.cuttableWidth,
    required this.dyeType,
    required this.finishType,
    required this.shrinkage,
    required this.yarnCount,
    required this.um,
    required this.testRequirements,
    required this.certificates,
    required this.paymentTerms,
    required this.deliveryDate,
    required this.deliveryAddress,
    required this.note,
    required this.attachments,
    this.itemFields = const [],
    this.targetValue = 0,
  });
}
