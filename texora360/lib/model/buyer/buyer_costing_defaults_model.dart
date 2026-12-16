/// GET /buyers/:id/costing-defaults (backend2/dto/buyer_costing_defaults.go):
/// what a cost sheet takes from its buyer for one order (#1852).
class BuyerCostingDefaults {
  final int buyerId;

  /// The buyer's label as stored (comma-separated choices).
  final String label;

  /// The one-line Payment Term ("TT 60 days · from Invoice date · FOB"),
  /// '' when the payer has no payment terms.
  final String payTerm;

  /// Percentages of FOB (3 means 3%) from the buyer's other charges, null
  /// when no percentage charge of that kind applies to the order.
  final double? commercialPercent;
  final double? buyingCommissionPercent;

  /// Every buyer charge that applies to the order.
  final List<BuyerCostingCharge> charges;

  const BuyerCostingDefaults({
    this.buyerId = 0,
    this.label = '',
    this.payTerm = '',
    this.commercialPercent,
    this.buyingCommissionPercent,
    this.charges = const [],
  });

  /// The charges that fill no field on the sheet (testing, inspection,
  /// per-piece amounts, ...): shown to the merchant for reference only.
  List<BuyerCostingCharge> get referenceCharges =>
      charges.where((c) => c.appliedAs.isEmpty).toList();

  factory BuyerCostingDefaults.fromJson(Map<String, dynamic> json) =>
      BuyerCostingDefaults(
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        label: json['label'] as String? ?? '',
        payTerm: json['payTerm'] as String? ?? '',
        commercialPercent: (json['commercialPercent'] as num?)?.toDouble(),
        buyingCommissionPercent: (json['buyingCommissionPercent'] as num?)
            ?.toDouble(),
        charges: [
          for (final c in (json['charges'] as List? ?? const []))
            BuyerCostingCharge.fromJson(c as Map<String, dynamic>),
        ],
      );
}

/// One buyer charge as the cost sheet sees it.
class BuyerCostingCharge {
  final String chargeType;

  /// buyingCommission, commercialFinance, testing, inspection or other.
  final String kind;
  final double rate;
  final String currency;
  final String chargeBasis;
  final String brand;
  final String factory;

  /// The sheet field this charge fills ('commercialPercent' or
  /// 'buyingCommissionPercent'), '' when it is for reference only.
  final String appliedAs;

  const BuyerCostingCharge({
    this.chargeType = '',
    this.kind = 'other',
    this.rate = 0,
    this.currency = '',
    this.chargeBasis = '',
    this.brand = '',
    this.factory = '',
    this.appliedAs = '',
  });

  factory BuyerCostingCharge.fromJson(Map<String, dynamic> json) =>
      BuyerCostingCharge(
        chargeType: json['chargeType'] as String? ?? '',
        kind: json['kind'] as String? ?? 'other',
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? '',
        chargeBasis: json['chargeBasis'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        factory: json['factory'] as String? ?? '',
        appliedAs: json['appliedAs'] as String? ?? '',
      );

  /// "Testing fee: 0.2 USD, Per piece (Nordic Kids)".
  String get summary {
    final rateText = rate == rate.roundToDouble()
        ? rate.toStringAsFixed(0)
        : rate.toString();
    final amount = [
      rateText,
      currency.trim(),
    ].where((s) => s.isNotEmpty).join(' ');
    final type = chargeType.trim().isEmpty ? 'Charge' : chargeType.trim();
    final basis = chargeBasis.trim();
    final scope = [
      brand.trim(),
      factory.trim(),
    ].where((s) => s.isNotEmpty).join(', ');
    final head = basis.isEmpty ? '$type: $amount' : '$type: $amount, $basis';
    return scope.isEmpty ? head : '$head ($scope)';
  }
}
