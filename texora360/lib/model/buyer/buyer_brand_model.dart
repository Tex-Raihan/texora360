import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// One buyer -> many brands (e.g. "Bestseller" -> "J&J", "Balmohk").
/// Repeating grid row — mirrors backend2/models/buyer.go's BuyerBrand.
class BuyerBrand {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String brandName;

  const BuyerBrand({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.brandName = '',
  });

  int get id => meta.id;

  /// A blank row for "add brand" in the grid — id 0 until saved.
  factory BuyerBrand.blank({int buyerId = 0}) =>
      BuyerBrand(buyerId: buyerId, brandName: '');

  factory BuyerBrand.fromJson(Map<String, dynamic> json) => BuyerBrand(
        meta: BuyerRecordMeta.fromJson(json),
        buyerId: buyerIntFrom(json['buyerId']),
        brandName: json['brandName'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'brandName': brandName,
      };

  BuyerBrand copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? brandName,
  }) {
    return BuyerBrand(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      brandName: brandName ?? this.brandName,
    );
  }
}
