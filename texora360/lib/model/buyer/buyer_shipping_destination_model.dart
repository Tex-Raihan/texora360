import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Shipping Destination grid rows — mirrors backend2/models/buyer.go's
/// BuyerShippingDestination.
class BuyerShippingDestination {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String destinationCountry;
  final String address;
  final String portOrigin;
  final String portDestination;

  const BuyerShippingDestination({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.destinationCountry = '',
    this.address = '',
    this.portOrigin = '',
    this.portDestination = '',
  });

  int get id => meta.id;

  factory BuyerShippingDestination.blank({int buyerId = 0}) =>
      BuyerShippingDestination(buyerId: buyerId);

  factory BuyerShippingDestination.fromJson(Map<String, dynamic> json) {
    return BuyerShippingDestination(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      destinationCountry: json['destinationCountry'] as String? ?? '',
      address: json['address'] as String? ?? '',
      portOrigin: json['portOrigin'] as String? ?? '',
      portDestination: json['portDestination'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'destinationCountry': destinationCountry,
        'address': address,
        'portOrigin': portOrigin,
        'portDestination': portDestination,
      };

  BuyerShippingDestination copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? destinationCountry,
    String? address,
    String? portOrigin,
    String? portDestination,
  }) {
    return BuyerShippingDestination(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      destinationCountry: destinationCountry ?? this.destinationCountry,
      address: address ?? this.address,
      portOrigin: portOrigin ?? this.portOrigin,
      portDestination: portDestination ?? this.portDestination,
    );
  }
}
