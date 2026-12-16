import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Business Category / Product Category / Turnover / Annual Order Quantity
/// grid rows — mirrors backend2/models/buyer.go's BuyerBusinessInfo.
class BuyerBusinessInfo {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String businessCategory;
  final String productCategory;
  final String annualBusinessTurnover;
  final String annualOrderQuantity;

  const BuyerBusinessInfo({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.businessCategory = '',
    this.productCategory = '',
    this.annualBusinessTurnover = '',
    this.annualOrderQuantity = '',
  });

  int get id => meta.id;

  factory BuyerBusinessInfo.blank({int buyerId = 0}) =>
      BuyerBusinessInfo(buyerId: buyerId);

  factory BuyerBusinessInfo.fromJson(Map<String, dynamic> json) {
    return BuyerBusinessInfo(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      businessCategory: json['businessCategory'] as String? ?? '',
      productCategory: json['productCategory'] as String? ?? '',
      // toString keeps edit compatibility with rows created before these
      // columns were migrated from numeric types to text.
      annualBusinessTurnover: json['annualBusinessTurnover']?.toString() ?? '',
      annualOrderQuantity: json['annualOrderQuantity']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'businessCategory': businessCategory,
    'productCategory': productCategory,
    'annualBusinessTurnover': annualBusinessTurnover,
    'annualOrderQuantity': annualOrderQuantity,
  };

  BuyerBusinessInfo copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? businessCategory,
    String? productCategory,
    String? annualBusinessTurnover,
    String? annualOrderQuantity,
  }) {
    return BuyerBusinessInfo(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      businessCategory: businessCategory ?? this.businessCategory,
      productCategory: productCategory ?? this.productCategory,
      annualBusinessTurnover:
          annualBusinessTurnover ?? this.annualBusinessTurnover,
      annualOrderQuantity: annualOrderQuantity ?? this.annualOrderQuantity,
    );
  }
}
