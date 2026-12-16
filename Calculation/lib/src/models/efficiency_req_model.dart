import '../core/base_model.dart';

class EfficiencyReqModel extends BaseModel<EfficiencyReqModel> {
  @override
  String get modelKey => 'EfficiencyReqModel';

  @override
  String get apiEndpoint => 'efficiencyreq';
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

  EfficiencyReqModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'efficiencyreq',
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

  @override
  EfficiencyReqModel fromJson(Map<String, dynamic> json) {
    return EfficiencyReqModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      isEdited: json['isEdited'] ?? false,
      localId: json['localId'],
      minSMV: json['minSMV'] ?? 0,
      maxSMV: json['maxSMV'] ?? 0,
      firstDay: json['firstDay'] ?? 0,
      secondDay: json['secondDay'] ?? 0,
      thirdDay: json['thirdDay'] ?? 0,
      fourthDay: json['fourthDay'] ?? 0,
      fifthDay: json['fifthDay'] ?? 0,
      sixthDay: json['sixthDay'] ?? 0,
      seventhDay: json['seventhDay'] ?? 0,
      eightthDay: json['eightthDay'] ?? 0,
      ninethDay: json['ninethDay'] ?? 0,
      tenthDay: json['tenthDay'] ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'localId': localId,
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
      'tenthDay': tenthDay
    };
  }

  EfficiencyReqModel copyWith({
    int? id,
    String? userId,
    String? localId,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isEdited,
    bool? visibility,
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
      userId: userId ?? this.userId,
      localId: localId ?? this.localId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isEdited: isEdited ?? this.isEdited,
      visibility: visibility ?? this.visibility,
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
