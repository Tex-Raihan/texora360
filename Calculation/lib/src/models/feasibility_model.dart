import '../core/base_model.dart';

class FeasibilityModel extends BaseModel<FeasibilityModel> {
  @override
  String get modelKey => 'Feasibility';

  @override
  String get apiEndpoint => 'feasibility';
  final double dollarRate;
  final String buyer;
  final String style;
  final String itemDes;
  final String planProdFactory;
  final String season;
  final double target;
  final double reqDays;
  final double targetCM;
  final double qty;
  final double machine;
  final double helper;
  final double reqSMV;
  final double antieffTarget;
  final double prodperhrs;
  final double workhrsDay;
  final double avrprodDay;
  final double workDayMonth;
  final double prodCostMachineperMonth;
  final double dayMachineCost;
  final double costMintk;
  final double costMindollar;
  final double dayLineCostMachineUse;
  final double concernStyle;
  final double concernStyleMachineuseReqdays;
  final double concernStyleProdDaySetuptime;
  final double productionCostIncurredStyle;
  final double perPieceUnitcost;
  final double breakevenCM;
  final double reqCMstyle;
  final double projectedCM;
  final double profitLossperpPc;
  final double totalTargetEff;
  final double totalproductionDay;
  final double totalsetupLosshr;
  final double totalutilizedhr;
  final double plannedline;
  final double antisetupdayline;

  FeasibilityModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'feasibility',
    this.dollarRate = 0,
    this.buyer = '',
    this.style = '',
    this.itemDes = '',
    this.planProdFactory = '',
    this.season = '',
    this.target = 0,
    this.reqDays = 0,
    this.targetCM = 0,
    this.qty = 0,
    this.machine = 0,
    this.helper = 0,
    this.reqSMV = 0,
    this.antieffTarget = 0,
    this.prodperhrs = 0,
    this.workhrsDay = 0,
    this.avrprodDay = 0,
    this.workDayMonth = 0,
    this.prodCostMachineperMonth = 0,
    this.dayMachineCost = 0,
    this.costMintk = 0,
    this.costMindollar = 0,
    this.dayLineCostMachineUse = 0,
    this.concernStyle = 0,
    this.concernStyleMachineuseReqdays = 0,
    this.concernStyleProdDaySetuptime = 0,
    this.productionCostIncurredStyle = 0,
    this.perPieceUnitcost = 0,
    this.breakevenCM = 0,
    this.reqCMstyle = 0,
    this.projectedCM = 0,
    this.profitLossperpPc = 0,
    this.totalTargetEff = 0,
    this.totalproductionDay = 0,
    this.totalsetupLosshr = 0,
    this.totalutilizedhr = 0,
    this.plannedline = 0,
    this.antisetupdayline = 0,
  });

  @override
  FeasibilityModel fromJson(Map<String, dynamic> json) {
    return FeasibilityModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      dollarRate: json['dollarRate'] ?? 0,
      buyer: json['buyer'] ?? '',
      style: json['style'] ?? '',
      itemDes: json['itemDes'] ?? '',
      planProdFactory: json['planProdFactory'] ?? '',
      season: json['season'] ?? '',
      target: json['target'] ?? 0,
      reqDays: json['reqDays'] ?? 0,
      targetCM: json['targetCM'] ?? 0,
      qty: json['qty'] ?? 0,
      machine: json['machine'] ?? 0,
      helper: json['helper'] ?? 0,
      reqSMV: json['reqSMV'] ?? 0,
      antieffTarget: json['antieffTarget'] ?? 0,
      prodperhrs: json['prodperhrs'] ?? 0,
      workhrsDay: json['workhrsDay'] ?? 0,
      avrprodDay: json['avrprodDay'] ?? 0,
      workDayMonth: json['workDayMonth'] ?? 0,
      prodCostMachineperMonth: json['prodCostMachineperMonth'] ?? 0,
      dayMachineCost: json['dayMachineCost'] ?? 0,
      costMintk: json['costMintk'] ?? 0,
      costMindollar: json['costMindollar'] ?? 0,
      dayLineCostMachineUse: json['dayLineCostMachineUse'] ?? 0,
      concernStyle: json['concernStyle'] ?? 0,
      concernStyleMachineuseReqdays: json['concernStyleMachineuseReqdays'] ?? 0,
      concernStyleProdDaySetuptime: json['concernStyleProdDaySetuptime'] ?? 0,
      productionCostIncurredStyle: json['productionCostIncurredStyle'] ?? 0,
      perPieceUnitcost: json['perPieceUnitcost'] ?? 0,
      breakevenCM: json['breakevenCM'] ?? 0,
      reqCMstyle: json['reqCMstyle'] ?? 0,
      projectedCM: json['projectedCM'] ?? 0,
      profitLossperpPc: json['profitLossperpPc'] ?? 0,
      totalTargetEff: json['totalTargetEff'] ?? 0,
      totalproductionDay: json['totalproductionDay'] ?? 0,
      totalsetupLosshr: json['totalsetupLosshr'] ?? 0,
      totalutilizedhr: json['totalutilizedhr'] ?? 0,
      plannedline: json['plannedline'] ?? 0,
      antisetupdayline: json['antisetupdayline'] ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'dollarRate': dollarRate,
      'buyer': buyer,
      'style': style,
      'itemDes': itemDes,
      'planProdFactory': planProdFactory,
      'season': season,
      'target': target,
      'reqDays': reqDays,
      'targetCM': targetCM,
      'qty': qty,
      'machine': machine,
      'helper': helper,
      'reqSMV': reqSMV,
      'antieffTarget': antieffTarget,
      'prodperhrs': prodperhrs,
      'workhrsDay': workhrsDay,
      'avrprodDay': avrprodDay,
      'workDayMonth': workDayMonth,
      'prodCostMachineperMonth': prodCostMachineperMonth,
      'dayMachineCost': dayMachineCost,
      'costMintk': costMintk,
      'costMindollar': costMindollar,
      'dayLineCostMachineUse': dayLineCostMachineUse,
      'concernStyle': concernStyle,
      'concernStyleMachineuseReqdays': concernStyleMachineuseReqdays,
      'concernStyleProdDaySetuptime': concernStyleProdDaySetuptime,
      'productionCostIncurredStyle': productionCostIncurredStyle,
      'perPieceUnitcost': perPieceUnitcost,
      'breakevenCM': breakevenCM,
      'reqCMstyle': reqCMstyle,
      'projectedCM': projectedCM,
      'profitLossperpPc': profitLossperpPc,
      'totalTargetEff': totalTargetEff,
      'totalproductionDay': totalproductionDay,
      'totalsetupLosshr': totalsetupLosshr,
      'totalutilizedhr': totalutilizedhr,
      'plannedline': plannedline,
      'antisetupdayline': antisetupdayline,
    };
  }

  FeasibilityModel copyWith({
    double? dollarRate,
    String? buyer,
    String? style,
    String? itemDes,
    String? planProdFactory,
    String? season,
    double? target,
    double? reqDays,
    double? targetCM,
    double? qty,
    double? machine,
    double? helper,
    double? reqSMV,
    double? antieffTarget,
    double? prodperhrs,
    double? workhrsDay,
    double? avrprodDay,
    double? workDayMonth,
    double? prodCostMachineperMonth,
    double? dayMachineCost,
    double? costMintk,
    double? costMindollar,
    double? dayLineCostMachineUse,
    double? concernStyle,
    double? concernStyleMachineuseReqdays,
    double? concernStyleProdDaySetuptime,
    double? productionCostIncurredStyle,
    double? perPieceUnitcost,
    double? breakevenCM,
    double? reqCMstyle,
    double? projectedCM,
    double? profitLossperpPc,
    double? totalTargetEff,
    double? totalproductionDay,
    double? totalsetupLosshr,
    double? totalutilizedhr,
    double? plannedline,
    double? antisetupdayline,
  }) {
    return FeasibilityModel(
      dollarRate: dollarRate ?? this.dollarRate,
      buyer: buyer ?? this.buyer,
      style: style ?? this.style,
      itemDes: itemDes ?? this.itemDes,
      planProdFactory: planProdFactory ?? this.planProdFactory,
      season: season ?? this.season,
      target: target ?? this.target,
      reqDays: reqDays ?? this.reqDays,
      targetCM: targetCM ?? this.targetCM,
      qty: qty ?? this.qty,
      machine: machine ?? this.machine,
      helper: helper ?? this.helper,
      reqSMV: reqSMV ?? this.reqSMV,
      antieffTarget: antieffTarget ?? this.antieffTarget,
      prodperhrs: prodperhrs ?? this.prodperhrs,
      workhrsDay: workhrsDay ?? this.workhrsDay,
      avrprodDay: avrprodDay ?? this.avrprodDay,
      workDayMonth: workDayMonth ?? this.workDayMonth,
      prodCostMachineperMonth: prodCostMachineperMonth ?? this.prodCostMachineperMonth,
      dayMachineCost: dayMachineCost ?? this.dayMachineCost,
      costMintk: costMintk ?? this.costMintk,
      costMindollar: costMindollar ?? this.costMindollar,
      dayLineCostMachineUse: dayLineCostMachineUse ?? this.dayLineCostMachineUse,
      concernStyle: concernStyle ?? this.concernStyle,
      concernStyleMachineuseReqdays: concernStyleMachineuseReqdays ?? this.concernStyleMachineuseReqdays,
      concernStyleProdDaySetuptime: concernStyleProdDaySetuptime ?? this.concernStyleProdDaySetuptime,
      productionCostIncurredStyle: productionCostIncurredStyle ?? this.productionCostIncurredStyle,
      perPieceUnitcost: perPieceUnitcost ?? this.perPieceUnitcost,
      breakevenCM: breakevenCM ?? this.breakevenCM,
      reqCMstyle: reqCMstyle ?? this.reqCMstyle,
      projectedCM: projectedCM ?? this.projectedCM,
      profitLossperpPc: profitLossperpPc ?? this.profitLossperpPc,
      totalTargetEff: totalTargetEff ?? this.totalTargetEff,
      totalproductionDay: totalproductionDay ?? this.totalproductionDay,
      totalsetupLosshr: totalsetupLosshr ?? this.totalsetupLosshr,
      totalutilizedhr: totalutilizedhr ?? this.totalutilizedhr,
      plannedline: plannedline ?? this.plannedline,
      antisetupdayline: antisetupdayline ?? this.antisetupdayline,
    );
  }
}
