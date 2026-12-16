import '../core/base_model.dart';

class FeasibilitySubModel extends BaseModel<FeasibilitySubModel> {
  @override
  String get modelKey => 'FeasibilitySub';

  @override
  String get apiEndpoint => 'feasibility_sub';
  final int days;
  final int productionDay;
  final double TargetEff;
  final double setupLosshr;
  final double utilizedhr;
  final double totalTargetEff;
  final double totalproductionDay;
  final double totalsetupLosshr;
  final double totalutilizedhr;

  FeasibilitySubModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'feasibility_sub',
    this.productionDay = 0,
    this.setupLosshr = 0,
    this.utilizedhr = 0,
    this.days = 0,
    this.TargetEff = 0,
    this.totalTargetEff = 0,
    this.totalproductionDay = 0,
    this.totalsetupLosshr = 0,
    this.totalutilizedhr = 0,
  });

  @override
  FeasibilitySubModel fromJson(Map<String, dynamic> json) {
    return FeasibilitySubModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      productionDay: json['productionDay'] ?? 0,
      setupLosshr: json['setupLosshr'] ?? 0,
      utilizedhr: json['utilizedhr'] ?? 0,
      days: json['days'] ?? 0,
      TargetEff: json['TargetEff'] ?? 0,
      totalTargetEff: json['totalTargetEff'] ?? 0,
      totalproductionDay: json['totalproductionDay'] ?? 0,
      totalsetupLosshr: json['totalsetupLosshr'] ?? 0,
      totalutilizedhr: json['totalutilizedhr'] ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'productionDay': productionDay,
      'setupLosshr': setupLosshr,
      'utilizedhr': utilizedhr,
      'days': days,
      'TargetEff': TargetEff,
      'totalTargetEff': totalTargetEff,
      'totalproductionDay': totalproductionDay,
      'totalsetupLosshr': totalsetupLosshr,
      'totalutilizedhr': totalutilizedhr,
    };
  }

  FeasibilitySubModel copyWith({
    int? days,
    int? productionDay,
    double? TargetEff,
    double? setupLosshr,
    double? utilizedhr,
    double? totalTargetEff,
    double? totalproductionDay,
    double? totalsetupLosshr,
    double? totalutilizedhr,
  }) {
    return FeasibilitySubModel(
      productionDay: productionDay ?? this.productionDay,
      setupLosshr: setupLosshr ?? this.setupLosshr,
      utilizedhr: utilizedhr ?? this.utilizedhr,
      days: days ?? this.days,
      TargetEff: TargetEff ?? this.TargetEff,
      totalTargetEff: totalTargetEff ?? this.totalTargetEff,
      totalproductionDay: totalproductionDay ?? this.totalproductionDay,
      totalsetupLosshr: totalsetupLosshr ?? this.totalsetupLosshr,
      totalutilizedhr: totalutilizedhr ?? this.totalutilizedhr,
    );
  }
}
