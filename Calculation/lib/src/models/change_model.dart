import '../core/base_model.dart';

class ChangeModel extends BaseModel<ChangeModel> {
  @override
  String get modelKey => 'ChangeModel';

  @override
  String get apiEndpoint => 'change';
  final double dollarRate;
  final double prodCostMachinePerMonth;
  final double workDayMonth;
  final double workHrsDay;

  ChangeModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'change',
    this.dollarRate = 0,
    this.prodCostMachinePerMonth = 0,
    this.workDayMonth = 0,
    this.workHrsDay = 0,
  });

  @override
  ChangeModel fromJson(Map<String, dynamic> json) {
    return ChangeModel(
      dollarRate: json['dollarRate'] ?? 0,
      prodCostMachinePerMonth: json['prodCostMachinePerMonth'] ?? 0,
      workDayMonth: json['workDayMonth'] ?? 0,
      workHrsDay: json['workHrsDay'] ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'dollarRate': dollarRate,
      'prodCostMachinePerMonth': prodCostMachinePerMonth,
      'workDayMonth': workDayMonth,
      'workHrsDay': workHrsDay,
    };
  }

  ChangeModel copyWith({
    double? dollarRate,
    double? prodCostMachinePerMonth,
    double? workDayMonth,
    double? workHrsDay,
  }) {
    return ChangeModel(
      dollarRate: dollarRate ?? this.dollarRate,
      prodCostMachinePerMonth:
          prodCostMachinePerMonth ?? this.prodCostMachinePerMonth,
      workDayMonth: workDayMonth ?? this.workDayMonth,
      workHrsDay: workHrsDay ?? this.workHrsDay,
    );
  }
}
