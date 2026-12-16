import 'buyer_json_helpers.dart';

/// The BaseModel fields backend2/models/base.go embeds into Buyer and every
/// child grid row: origin (ouId/ouName/ouGid — who created this row, an
/// immutable snapshot stamped once by dbmodel.GenericService.Create; was a
/// single `userId` uuid field until backend2's Phase 2 rework replaced it
/// with these three, matched here) + audit trail + optimistic-concurrency
/// (Version) + soft delete (deletedAt). Every other model in this folder
/// holds one of these instead of repeating the fields itself.
class BuyerRecordMeta {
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

  const BuyerRecordMeta({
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
  /// signal a grid/form uses to decide POST (create) vs PUT/PATCH (update).
  bool get isNew => id == 0;

  factory BuyerRecordMeta.fromJson(Map<String, dynamic> json) {
    return BuyerRecordMeta(
      id: buyerIntFrom(json['id']),
      ouId: buyerIntFrom(json['ouId']),
      ouName: json['ouName'] as String? ?? '',
      ouGid: buyerIntFrom(json['ouGid']),
      createdAt: buyerParseDateTime(json['created_at']),
      updatedAt: buyerParseDateTime(json['updated_at']),
      deletedAt: buyerParseDateTime(json['deleted_at']),
      visibility: json['visibility'] as bool? ?? true,
      createdByName: json['createdByName'] as String? ?? '',
      createdByRole: json['createdByRole'] as String? ?? '',
      updatedByName: json['updatedByName'] as String? ?? '',
      updatedByRole: json['updatedByRole'] as String? ?? '',
      version: buyerIntFrom(json['version'], 1),
      changeReason: json['changeReason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        // ouId/ouName/ouGid are deliberately omitted: they're stamped
        // server-side from the caller's own identity (see
        // dbmodel.GenericService.Create/SetOrigin) precisely so a request
        // body can never spoof who created a row — sending them here would
        // be inert at best.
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

  BuyerRecordMeta copyWith({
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
    return BuyerRecordMeta(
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
