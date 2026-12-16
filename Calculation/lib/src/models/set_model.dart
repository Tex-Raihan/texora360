import '../core/base_model.dart';

class SetModel extends BaseModel<SetModel> {
  @override
  String get modelKey => 'Activity';

  @override
  String get apiEndpoint => 'activities';
  final String itemName;
  final double setSMV;
  final double setMC;
  final double reqCM;
  final double targetPercent;
  final double targetEff;
  final double target;
  final double reqDays;
  final double targetCM;

  SetModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.endpoint = 'item_sets',
    super.isEdited = false,
    super.visibility = true,
    this.itemName = '',
    this.setSMV = 0,
    this.setMC = 0,
    this.reqCM = 0,
    this.targetPercent = 0,
    this.targetEff = 0,
    this.target = 0,
    this.reqDays = 0,
    this.targetCM = 0,
  });

  @override
  SetModel fromJson(Map<String, dynamic> json) {
    return SetModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      itemName: json['itemName'] ?? '',
      setSMV: json['setSMV'] ?? 0,
      setMC: json['setMC'] ?? 0,
      reqCM: json['reqCM'] ?? 0,
      targetPercent: json['targetPercent'] ?? 0,
      targetEff: json['targetEff'] ?? 0,
      target: json['target'] ?? 0,
      reqDays: json['reqDays'] ?? 0,
      targetCM: json['targetCM'] ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'localId': localId,
      'itemName': itemName,
      'setSMV': setSMV,
      'setMC': setMC,
      'reqCM': reqCM,
      'targetPercent': targetPercent,
      'targetEff': targetEff,
      'target': target,
      'reqDays': reqDays,
      'targetCM': targetCM,
    };
  }

  SetModel copyWith({
    int? id,
    String? userId,
    String? localId,
    String? itemName,
    double? setSMV,
    double? setMC,
    double? reqCM,
    double? targetPercent,
    double? targetEff,
    double? target,
    double? reqDays,
    double? targetCM,
  }) {
    return SetModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      localId: localId ?? this.localId,
      itemName: itemName ?? this.itemName,
      setSMV: setSMV ?? this.setSMV,
      setMC: setMC ?? this.setMC,
      reqCM: reqCM ?? this.reqCM,
      targetPercent: targetPercent ?? this.targetPercent,
      targetEff: targetEff ?? this.targetEff,
      target: target ?? this.target,
      reqDays: reqDays ?? this.reqDays,
      targetCM: targetCM ?? this.targetCM,
    );
  }

  SetModel resetId() {
    return SetModel(
      userId: userId,
      localId: localId,
      itemName: itemName,
      setSMV: setSMV,
      setMC: setMC,
      reqCM: reqCM,
      targetPercent: targetPercent,
      targetEff: targetEff,
      target: target,
      reqDays: reqDays,
      targetCM: targetCM,
    );
  }
}
