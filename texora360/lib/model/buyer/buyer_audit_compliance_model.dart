import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Audit & Compliance list grid rows — mirrors backend2/models/buyer.go's
/// BuyerAuditCompliance.
class BuyerAuditCompliance {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String auditName;
  final String expiryDate; // ISO date (yyyy-MM-dd)
  final double annualCost;

  const BuyerAuditCompliance({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.auditName = '',
    this.expiryDate = '',
    this.annualCost = 0,
  });

  int get id => meta.id;

  factory BuyerAuditCompliance.blank({int buyerId = 0}) =>
      BuyerAuditCompliance(buyerId: buyerId);

  factory BuyerAuditCompliance.fromJson(Map<String, dynamic> json) {
    return BuyerAuditCompliance(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      auditName: json['auditName'] as String? ?? '',
      expiryDate: json['expiryDate'] as String? ?? '',
      annualCost: buyerDoubleFrom(json['annualCost']),
    );
  }

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'auditName': auditName,
        'expiryDate': expiryDate,
        'annualCost': annualCost,
      };

  BuyerAuditCompliance copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? auditName,
    String? expiryDate,
    double? annualCost,
  }) {
    return BuyerAuditCompliance(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      auditName: auditName ?? this.auditName,
      expiryDate: expiryDate ?? this.expiryDate,
      annualCost: annualCost ?? this.annualCost,
    );
  }
}
