import 'order_book_json_helpers.dart';

/// The BaseModel fields backend2/models/base.go embeds into every domain
/// row, including OrderBook (backend2/models/orderbook.go): origin
/// (ouId/ouName/ouGid — who created this row, stamped once by
/// dbmodel.GenericService.Create) + audit trail + optimistic-concurrency
/// (Version) + soft delete (deletedAt). Mirrors
/// lib/model/buyer/buyer_record_meta_model.dart's BuyerRecordMeta, kept as
/// its own copy here rather than shared, matching this codebase's existing
/// per-model-folder convention.
class OrderBookRecordMeta {
  final int id;
  final int ouId;
  final String ouName;
  final int ouGid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final bool visibility;
  final String createdByName;
  final String createdByRole;
  final String updatedByName;
  final String updatedByRole;
  final int version;
  final String changeReason;

  const OrderBookRecordMeta({
    this.id = 0,
    this.ouId = 0,
    this.ouName = '',
    this.ouGid = 0,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.visibility = true,
    this.createdByName = '',
    this.createdByRole = '',
    this.updatedByName = '',
    this.updatedByRole = '',
    this.version = 1,
    this.changeReason = '',
  });

  /// True until the first successful save assigns a real DB id — the
  /// signal a form/list uses to decide POST (create) vs PUT/PATCH (update).
  bool get isNew => id == 0;

  factory OrderBookRecordMeta.fromJson(Map<String, dynamic> json) {
    return OrderBookRecordMeta(
      id: orderBookIntFrom(json['id']),
      ouId: orderBookIntFrom(json['ouId']),
      ouName: json['ouName'] as String? ?? '',
      ouGid: orderBookIntFrom(json['ouGid']),
      createdAt: orderBookParseDateTime(
        json['created_at'] ?? json['createdAt'],
      ),
      updatedAt: orderBookParseDateTime(
        json['updated_at'] ?? json['updatedAt'],
      ),
      deletedAt: orderBookParseDateTime(
        json['deleted_at'] ?? json['deletedAt'],
      ),
      visibility: json['visibility'] as bool? ?? true,
      createdByName:
          json['createdByName'] as String? ?? json['ouName'] as String? ?? '',
      createdByRole: json['createdByRole'] as String? ?? '',
      updatedByName: json['updatedByName'] as String? ?? '',
      updatedByRole: json['updatedByRole'] as String? ?? '',
      version: orderBookIntFrom(json['version'], 1),
      changeReason: json['changeReason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    // ouId/ouName/ouGid are deliberately omitted: they're stamped
    // server-side from the caller's own identity (see
    // dbmodel.GenericService.Create/SetOrigin), so sending them here
    // would be inert at best.
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    if (deletedAt != null) 'deleted_at': deletedAt!.toIso8601String(),
    'visibility': visibility,
    'createdByName': createdByName,
    'createdByRole': createdByRole,
    'updatedByName': updatedByName,
    'updatedByRole': updatedByRole,
    'version': version,
    'changeReason': changeReason,
  };

  OrderBookRecordMeta copyWith({
    int? id,
    int? ouId,
    String? ouName,
    int? ouGid,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? visibility,
    String? createdByName,
    String? createdByRole,
    String? updatedByName,
    String? updatedByRole,
    int? version,
    String? changeReason,
  }) {
    return OrderBookRecordMeta(
      id: id ?? this.id,
      ouId: ouId ?? this.ouId,
      ouName: ouName ?? this.ouName,
      ouGid: ouGid ?? this.ouGid,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      visibility: visibility ?? this.visibility,
      createdByName: createdByName ?? this.createdByName,
      createdByRole: createdByRole ?? this.createdByRole,
      updatedByName: updatedByName ?? this.updatedByName,
      updatedByRole: updatedByRole ?? this.updatedByRole,
      version: version ?? this.version,
      changeReason: changeReason ?? this.changeReason,
    );
  }
}
