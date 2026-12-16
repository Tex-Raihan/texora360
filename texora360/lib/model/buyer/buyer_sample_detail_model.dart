import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Sample Details grid rows — mirrors backend2/models/buyer.go's
/// BuyerSampleDetail.
class BuyerSampleDetail {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String sampleType;
  final int totalQty;

  const BuyerSampleDetail({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.sampleType = '',
    this.totalQty = 0,
  });

  int get id => meta.id;

  factory BuyerSampleDetail.blank({int buyerId = 0}) =>
      BuyerSampleDetail(buyerId: buyerId);

  factory BuyerSampleDetail.fromJson(Map<String, dynamic> json) {
    return BuyerSampleDetail(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      sampleType: json['sampleType'] as String? ?? '',
      totalQty: buyerIntFrom(json['totalQty']),
    );
  }

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'sampleType': sampleType,
        'totalQty': totalQty,
      };

  BuyerSampleDetail copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? sampleType,
    int? totalQty,
  }) {
    return BuyerSampleDetail(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      sampleType: sampleType ?? this.sampleType,
      totalQty: totalQty ?? this.totalQty,
    );
  }
}
