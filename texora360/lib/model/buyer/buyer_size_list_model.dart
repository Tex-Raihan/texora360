import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Size List grid rows — mirrors backend2/models/buyer.go's BuyerSizeList.
class BuyerSizeList {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String department;
  final String productCategory;
  final String productType;
  final String sizeType;

  const BuyerSizeList({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.department = '',
    this.productCategory = '',
    this.productType = '',
    this.sizeType = '',
  });

  int get id => meta.id;

  factory BuyerSizeList.blank({int buyerId = 0}) =>
      BuyerSizeList(buyerId: buyerId);

  factory BuyerSizeList.fromJson(Map<String, dynamic> json) {
    return BuyerSizeList(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      department: json['department'] as String? ?? '',
      productCategory: json['productCategory'] as String? ?? '',
      productType: json['productType'] as String? ?? '',
      sizeType: json['sizeType'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'department': department,
        'productCategory': productCategory,
        'productType': productType,
        'sizeType': sizeType,
      };

  BuyerSizeList copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? department,
    String? productCategory,
    String? productType,
    String? sizeType,
  }) {
    return BuyerSizeList(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      department: department ?? this.department,
      productCategory: productCategory ?? this.productCategory,
      productType: productType ?? this.productType,
      sizeType: sizeType ?? this.sizeType,
    );
  }
}
