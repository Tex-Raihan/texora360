// #1918: a buyer's nominated items change history, and the open bids and
// issued PIs a change flagged for review (backend2
// GET /buyers/:id/nomination-changes and /buyers/:id/nomination-reviews).

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

int? _intOrNull(Object? v) => v is num ? v.toInt() : null;

String _str(Object? v) => v is String ? v : '';

DateTime? _date(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

/// What happened to a nominated item.
const nominationChangeAdded = 'added';
const nominationChangeChanged = 'changed';
const nominationChangeRemoved = 'removed';

/// Where a nomination change was made.
const nominationViaBuyer = 'buyer';
const nominationViaSupplier = 'supplier';

/// What a review flag points at.
const nominationReviewBid = 'bid';
const nominationReviewPI = 'pi';

/// One change to one of a buyer's nominated items.
class BuyerNominationChange {
  final int id;
  final DateTime? createdAt;
  final int nominationId;

  /// [nominationChangeAdded], [nominationChangeChanged] or
  /// [nominationChangeRemoved].
  final String action;

  /// [nominationViaBuyer] or [nominationViaSupplier].
  final String via;

  final int? oldSupplierId;
  final String oldSupplierName;
  final String oldItemCategory;
  final String oldBrand;
  final String oldValidityDate;

  final int? newSupplierId;
  final String newSupplierName;
  final String newItemCategory;
  final String newBrand;
  final String newValidityDate;

  final String changedByName;
  final String changedByRole;

  /// The day (YYYY-MM-DD) the change took effect: new lines take it from
  /// then on.
  final String effectiveDate;

  const BuyerNominationChange({
    required this.id,
    this.createdAt,
    this.nominationId = 0,
    this.action = '',
    this.via = '',
    this.oldSupplierId,
    this.oldSupplierName = '',
    this.oldItemCategory = '',
    this.oldBrand = '',
    this.oldValidityDate = '',
    this.newSupplierId,
    this.newSupplierName = '',
    this.newItemCategory = '',
    this.newBrand = '',
    this.newValidityDate = '',
    this.changedByName = '',
    this.changedByRole = '',
    this.effectiveDate = '',
  });

  factory BuyerNominationChange.fromJson(Map<String, dynamic> json) =>
      BuyerNominationChange(
        id: _int(json['id']),
        createdAt: _date(json['createdAt']),
        nominationId: _int(json['nominationId']),
        action: _str(json['action']),
        via: _str(json['via']),
        oldSupplierId: _intOrNull(json['oldSupplierId']),
        oldSupplierName: _str(json['oldSupplierName']),
        oldItemCategory: _str(json['oldItemCategory']),
        oldBrand: _str(json['oldBrand']),
        oldValidityDate: _str(json['oldValidityDate']),
        newSupplierId: _intOrNull(json['newSupplierId']),
        newSupplierName: _str(json['newSupplierName']),
        newItemCategory: _str(json['newItemCategory']),
        newBrand: _str(json['newBrand']),
        newValidityDate: _str(json['newValidityDate']),
        changedByName: _str(json['changedByName']),
        changedByRole: _str(json['changedByRole']),
        effectiveDate: _str(json['effectiveDate']),
      );

  /// The Item / process the change is about: the new one, or the old one
  /// for a removed row.
  String get itemCategory =>
      newItemCategory.isNotEmpty ? newItemCategory : oldItemCategory;
}

/// An open bid or an issued PI on a line a changed or removed nomination
/// had given its supplier to. Open until someone reviews it.
class NominationReviewFlag {
  final int id;
  final DateTime? createdAt;
  final int changeId;

  /// [nominationReviewBid] or [nominationReviewPI].
  final String kind;

  final int? biddingEventId;
  final String bidCode;
  final String bidStatus;
  final int? piId;
  final String piNumber;
  final String piSupplierName;

  final int itemId;
  final String usn;
  final String itemName;
  final String csNumber;

  final DateTime? reviewedAt;
  final String reviewedByName;
  final String reviewedByRole;
  final String reviewNote;

  /// The change that raised the flag.
  final BuyerNominationChange? change;

  const NominationReviewFlag({
    required this.id,
    this.createdAt,
    this.changeId = 0,
    this.kind = '',
    this.biddingEventId,
    this.bidCode = '',
    this.bidStatus = '',
    this.piId,
    this.piNumber = '',
    this.piSupplierName = '',
    this.itemId = 0,
    this.usn = '',
    this.itemName = '',
    this.csNumber = '',
    this.reviewedAt,
    this.reviewedByName = '',
    this.reviewedByRole = '',
    this.reviewNote = '',
    this.change,
  });

  factory NominationReviewFlag.fromJson(Map<String, dynamic> json) =>
      NominationReviewFlag(
        id: _int(json['id']),
        createdAt: _date(json['createdAt']),
        changeId: _int(json['changeId']),
        kind: _str(json['kind']),
        biddingEventId: _intOrNull(json['biddingEventId']),
        bidCode: _str(json['bidCode']),
        bidStatus: _str(json['bidStatus']),
        piId: _intOrNull(json['piId']),
        piNumber: _str(json['piNumber']),
        piSupplierName: _str(json['piSupplierName']),
        itemId: _int(json['itemId']),
        usn: _str(json['usn']),
        itemName: _str(json['itemName']),
        csNumber: _str(json['csNumber']),
        reviewedAt: _date(json['reviewedAt']),
        reviewedByName: _str(json['reviewedByName']),
        reviewedByRole: _str(json['reviewedByRole']),
        reviewNote: _str(json['reviewNote']),
        change: json['change'] is Map<String, dynamic>
            ? BuyerNominationChange.fromJson(
                json['change'] as Map<String, dynamic>,
              )
            : null,
      );

  bool get isOpen => reviewedAt == null;

  /// The bid's code or the PI's number.
  String get reference => kind == nominationReviewPI ? piNumber : bidCode;
}
