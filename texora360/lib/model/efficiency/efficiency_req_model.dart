class EfficiencyReqModel {
  final int? id;
  final double minSMV;
  final double maxSMV;
  final int firstDay;
  final int secondDay;
  final int thirdDay;
  final int fourthDay;
  final int fifthDay;
  final int sixthDay;
  final int seventhDay;
  final int eightthDay;
  final int ninethDay;
  final int tenthDay;

  const EfficiencyReqModel({
    this.id,
    this.minSMV = 0,
    this.maxSMV = 0,
    this.firstDay = 0,
    this.secondDay = 0,
    this.thirdDay = 0,
    this.fourthDay = 0,
    this.fifthDay = 0,
    this.sixthDay = 0,
    this.seventhDay = 0,
    this.eightthDay = 0,
    this.ninethDay = 0,
    this.tenthDay = 0,
  });

  /// Day 1 … day 10 efficiency %, in order.
  List<int> get dailyValues => [
        firstDay,
        secondDay,
        thirdDay,
        fourthDay,
        fifthDay,
        sixthDay,
        seventhDay,
        eightthDay,
        ninethDay,
        tenthDay,
      ];

  factory EfficiencyReqModel.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int toInt(dynamic v) => (v as num?)?.toInt() ?? 0;
    return EfficiencyReqModel(
      id: json['id'] as int?,
      minSMV: toDouble(json['minSMV']),
      maxSMV: toDouble(json['maxSMV']),
      firstDay: toInt(json['firstDay']),
      secondDay: toInt(json['secondDay']),
      thirdDay: toInt(json['thirdDay']),
      fourthDay: toInt(json['fourthDay']),
      fifthDay: toInt(json['fifthDay']),
      sixthDay: toInt(json['sixthDay']),
      seventhDay: toInt(json['seventhDay']),
      eightthDay: toInt(json['eightthDay']),
      ninethDay: toInt(json['ninethDay']),
      tenthDay: toInt(json['tenthDay']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'minSMV': minSMV,
        'maxSMV': maxSMV,
        'firstDay': firstDay,
        'secondDay': secondDay,
        'thirdDay': thirdDay,
        'fourthDay': fourthDay,
        'fifthDay': fifthDay,
        'sixthDay': sixthDay,
        'seventhDay': seventhDay,
        'eightthDay': eightthDay,
        'ninethDay': ninethDay,
        'tenthDay': tenthDay,
      };

  EfficiencyReqModel copyWith({
    int? id,
    double? minSMV,
    double? maxSMV,
    int? firstDay,
    int? secondDay,
    int? thirdDay,
    int? fourthDay,
    int? fifthDay,
    int? sixthDay,
    int? seventhDay,
    int? eightthDay,
    int? ninethDay,
    int? tenthDay,
  }) {
    return EfficiencyReqModel(
      id: id ?? this.id,
      minSMV: minSMV ?? this.minSMV,
      maxSMV: maxSMV ?? this.maxSMV,
      firstDay: firstDay ?? this.firstDay,
      secondDay: secondDay ?? this.secondDay,
      thirdDay: thirdDay ?? this.thirdDay,
      fourthDay: fourthDay ?? this.fourthDay,
      fifthDay: fifthDay ?? this.fifthDay,
      sixthDay: sixthDay ?? this.sixthDay,
      seventhDay: seventhDay ?? this.seventhDay,
      eightthDay: eightthDay ?? this.eightthDay,
      ninethDay: ninethDay ?? this.ninethDay,
      tenthDay: tenthDay ?? this.tenthDay,
    );
  }
}
