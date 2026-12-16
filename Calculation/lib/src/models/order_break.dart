import 'dart:convert';

import '../core/base_model.dart';

class SizeQtyPair {
  String size;
  int qty;

  SizeQtyPair({required this.size, required this.qty});

  factory SizeQtyPair.fromJson(Map<String, dynamic> json) {
    return SizeQtyPair(
      size: json['size'] ?? '',
      qty: json['qty'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'size': size,
      'qty': qty,
    };
  }
}

class OrderBreakdownModel extends BaseModel<OrderBreakdownModel> {
  @override
  String get modelKey => 'OrderBreak';

  @override
  String get apiEndpoint => 'order_break';

  int? productId;
  String? po;
  String? color;
  int? qty;
  List<SizeQtyPair> sizeBreakdown;
  String? pcdDate;
  String? destination;
  String? shipmentDate;
  final String imagePO;
  final String uploadeSales;
  final String status;

  OrderBreakdownModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'order_break',
    this.productId,
    this.po,
    this.color,
    this.sizeBreakdown = const [],
    this.qty,
    this.pcdDate,
    this.destination,
    this.shipmentDate,
    this.imagePO = '',
    this.uploadeSales = '',
    this.status = '',
  });

  @override
  OrderBreakdownModel fromJson(Map<String, dynamic> json) {
    List<SizeQtyPair> breakdown = [];
    if (json['sizeBreakdown'] != null) {
      if (json['sizeBreakdown'] is String && (json['sizeBreakdown'] as String).isNotEmpty) {
        final decoded = jsonDecode(json['sizeBreakdown']);
        breakdown = (decoded as List).map((e) => SizeQtyPair.fromJson(e)).toList();
      } else if (json['sizeBreakdown'] is List) {
        breakdown = (json['sizeBreakdown'] as List)
            .map((e) => SizeQtyPair.fromJson(e))
            .toList();
      }
    }

    return OrderBreakdownModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? ''),
      userId: (json['userId'] ?? json['user_id'] ?? '').toString(),
      visibility: json['visibility'] ?? true,
      createdAt: json['created_at'] != null && json['created_at'] != ''
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      productId: json['productId'] is int
          ? json['productId']
          : int.tryParse(json['productId']?.toString() ?? ''),
      po: json['po'] ?? '',
      color: json['color'] ?? '',
      qty: json['qty'] is int
          ? json['qty']
          : int.tryParse(json['qty']?.toString() ?? '0') ?? 0,
      sizeBreakdown: breakdown,
      pcdDate: json['pcdDate'] ?? '',
      destination: json['destination'] ?? '',
      shipmentDate: json['shipmentDate'] ?? '',
      imagePO: json['imagePO'] ?? '',
      uploadeSales: json['uploadeSales'] ?? '',
      status: json['status'] ?? '',
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'user_id': userId,
      'localId': localId,
      'visibility': visibility,
      'isEdited': true,
      'productId': productId,
      'po': po,
      'color': color,
      'qty': qty,
      'sizeBreakdown': jsonEncode(sizeBreakdown.map((e) => e.toJson()).toList()),
      'pcdDate': pcdDate,
      'destination': destination,
      'shipmentDate': shipmentDate,
      'imagePO': imagePO,
      'uploadeSales': uploadeSales,
      'status': status,
    };
  }

  List<SizeQtyPair> _cloneSizeBreakdown([List<SizeQtyPair>? source]) {
    return (source ?? sizeBreakdown)
        .map((pair) => SizeQtyPair(size: pair.size, qty: pair.qty))
        .toList();
  }

  OrderBreakdownModel copyWith({
    int? id,
    String? userId,
    String? localId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? deletedAt,
    bool? isEdited,
    bool? visibility,
    int? productId,
    String? po,
    String? color,
    int? qty,
    List<SizeQtyPair>? sizeBreakdown,
    String? pcdDate,
    String? destination,
    String? shipmentDate,
    String? imagePO,
    String? uploadeSales,
    String? status,
  }) {
    return OrderBreakdownModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      localId: localId ?? this.localId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      isEdited: isEdited ?? this.isEdited,
      visibility: visibility ?? this.visibility,
      productId: productId ?? this.productId,
      po: po ?? this.po,
      color: color ?? this.color,
      qty: qty ?? this.qty,
      sizeBreakdown: _cloneSizeBreakdown(sizeBreakdown),
      pcdDate: pcdDate ?? this.pcdDate,
      destination: destination ?? this.destination,
      shipmentDate: shipmentDate ?? this.shipmentDate,
      imagePO: imagePO ?? this.imagePO,
      uploadeSales: uploadeSales ?? this.uploadeSales,
      status: status ?? this.status,
    );
  }

  OrderBreakdownModel clone() => copyWith();
}
