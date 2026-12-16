import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// Bank Information grid rows — mirrors backend2/models/buyer.go's
/// BuyerBankInfo.
class BuyerBankInfo {
  final BuyerRecordMeta meta;
  final int buyerId;
  final String bankName;
  final String branchName;
  final String accountHolderName;
  final String accountNumber;
  final String swiftCode;
  final String currency;

  const BuyerBankInfo({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.bankName = '',
    this.branchName = '',
    this.accountHolderName = '',
    this.accountNumber = '',
    this.swiftCode = '',
    this.currency = '',
  });

  int get id => meta.id;

  factory BuyerBankInfo.blank({int buyerId = 0}) =>
      BuyerBankInfo(buyerId: buyerId);

  factory BuyerBankInfo.fromJson(Map<String, dynamic> json) {
    return BuyerBankInfo(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      bankName: json['bankName'] as String? ?? '',
      branchName: json['branchName'] as String? ?? '',
      accountHolderName: json['accountHolderName'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      swiftCode: json['swiftCode'] as String? ?? '',
      currency: json['currency'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'bankName': bankName,
        'branchName': branchName,
        'accountHolderName': accountHolderName,
        'accountNumber': accountNumber,
        'swiftCode': swiftCode,
        'currency': currency,
      };

  BuyerBankInfo copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    String? bankName,
    String? branchName,
    String? accountHolderName,
    String? accountNumber,
    String? swiftCode,
    String? currency,
  }) {
    return BuyerBankInfo(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      bankName: bankName ?? this.bankName,
      branchName: branchName ?? this.branchName,
      accountHolderName: accountHolderName ?? this.accountHolderName,
      accountNumber: accountNumber ?? this.accountNumber,
      swiftCode: swiftCode ?? this.swiftCode,
      currency: currency ?? this.currency,
    );
  }
}
