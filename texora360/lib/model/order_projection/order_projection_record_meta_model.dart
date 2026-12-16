import 'order_projection_json_helpers.dart';

/// Audit/origin fields inherited from backend2/models.BaseModel.
class OrderProjectionRecordMeta {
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

  const OrderProjectionRecordMeta({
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

  bool get isNew => id == 0;

  factory OrderProjectionRecordMeta.fromJson(Map<String, dynamic> json) =>
      OrderProjectionRecordMeta(
        id: orderProjectionIntFrom(json['id']),
        ouId: orderProjectionIntFrom(json['ouId']),
        ouName: json['ouName'] as String? ?? '',
        ouGid: orderProjectionIntFrom(json['ouGid']),
        createdAt: orderProjectionParseDateTime(
          json['created_at'] ?? json['createdAt'],
        ),
        updatedAt: orderProjectionParseDateTime(
          json['updated_at'] ?? json['updatedAt'],
        ),
        deletedAt: orderProjectionParseDateTime(
          json['deleted_at'] ?? json['deletedAt'],
        ),
        visibility: json['visibility'] as bool? ?? true,
        createdByName:
            json['createdByName'] as String? ?? json['ouName'] as String? ?? '',
        createdByRole: json['createdByRole'] as String? ?? '',
        updatedByName: json['updatedByName'] as String? ?? '',
        updatedByRole: json['updatedByRole'] as String? ?? '',
        version: orderProjectionIntFrom(json['version'], 1),
        changeReason: json['changeReason'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'id': id,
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

  OrderProjectionRecordMeta copyWith({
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
  }) => OrderProjectionRecordMeta(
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
