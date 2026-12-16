class EfficiencyOther {
  final int? id;
  final double dollarRate;
  final double prodCostMachinePerMonth;
  final double workDayMonth;
  final double workHrsDay;

  const EfficiencyOther({
    this.id,
    this.dollarRate = 0,
    this.prodCostMachinePerMonth = 0,
    this.workDayMonth = 0,
    this.workHrsDay = 0,
  });

  bool get isEmpty =>
      dollarRate == 0 &&
      prodCostMachinePerMonth == 0 &&
      workDayMonth == 0 &&
      workHrsDay == 0;

  factory EfficiencyOther.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return EfficiencyOther(
      id: json['id'] as int?,
      dollarRate: toDouble(json['dollarRate']),
      prodCostMachinePerMonth: toDouble(json['prodCostMachinePerMonth']),
      workDayMonth: toDouble(json['workDayMonth']),
      workHrsDay: toDouble(json['workHrsDay']),
    );
  }

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'dollarRate': dollarRate,
    'prodCostMachinePerMonth': prodCostMachinePerMonth,
    'workDayMonth': workDayMonth,
    'workHrsDay': workHrsDay,
  };

  EfficiencyOther copyWith({
    int? id,
    double? dollarRate,
    double? prodCostMachinePerMonth,
    double? workDayMonth,
    double? workHrsDay,
  }) {
    return EfficiencyOther(
      id: id ?? this.id,
      dollarRate: dollarRate ?? this.dollarRate,
      prodCostMachinePerMonth:
          prodCostMachinePerMonth ?? this.prodCostMachinePerMonth,
      workDayMonth: workDayMonth ?? this.workDayMonth,
      workHrsDay: workHrsDay ?? this.workHrsDay,
    );
  }
}
