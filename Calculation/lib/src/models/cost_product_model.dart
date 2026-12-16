import 'order_break.dart';
import 'fabric_model.dart';
import 'm_model.dart';
import 'other_model.dart';
import 'packing_model.dart';
import 'trim_model.dart';
import 'set_model.dart';
import '../core/base_model.dart';

class CostProductModel extends BaseModel<CostProductModel> {
  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  @override
  String get modelKey => 'Product';

  @override
  String get apiEndpoint => 'products';
  final String publicId;
  String orderNo;

  /// Display label used in place of [orderNo] (e.g. "DN-686" for id 686).
  String get dnLabel => id != null ? 'DN-$id' : orderNo;
  final int orderLead;
  final String imagePath;
  final String thumbnailPath;
  final String thumbnailName;
  final String salesContract;
  final String approvedDate;
  final String imageSales;
  final String imageTach;
  final String buyer;
  final String style;
  final String season;
  final String item;
  final int qty;
  final int packQty;
  final String planLineQty;
  final String orderCreateDate;
  final String shipment;
  final String pcddate;
  final String podate;
  final double fob;
  final double moq;
  final double cm;
  final String? assign;
  final String? status;
  final String imagePath2;
  final String totalColor;
  final String color;
  final String origin;
  final double smv;
  final double epm;
  final String payTeam;
  final String type;
  final double mcCost;
  final double mcCostPtwo;
  final double avgProduction;
  final double totalMC;
  double directCost;
  final double commercial;
  final double cmPercent;
  final double cmPercentPtwo;
  final double finance;
  final double buying;
  final double commision;
  final double machineCost;
  final double? dnAvgEfficiency;
  final double? dnNumberOfMachine;
  final double? dnSupportingManpower;
  final double? dnMachineCost;
  final int pack;
  final int plannedline;
  final double breakevenCM;
  final double productionDays;
  final double totalTargetCM;
  final double bookedCM;
  final double pl;
  final String qrCodeUrl;
  final double masterLc;
  final double totalRawMat;
  final double totalPiValueAll;
  final double totalCommercial;
  final double buyingComission;
  final double totalCmValue;
  final double totalCmValuePtwo;
  final double perPcsCm;
  final double perDznCm;
  final double perPcsCmPtwo;
  final double perDznCmPtwo;
  final double additionalEff;
  final String? comment;
  final String? IeComment;
  final String? AuditComment;
  final String? IeUserCommentName;
  final String? IeSubmitDate;
  final String? IeSendBackDate;
  final String? IeSendBackUserName;
  final String? AuditUserCommentName;
  final String? AuditSubmitDate;
  final String? AuditSendBackDate;
  final String? AuditSendBackUserName;
  final String? CeoUserCommentName;
  final String? CeoSubmitDate;
  final String? CeoSendBackDate;
  final String? CeoSendBackUserName;
  final String? ceoUserName;
  final double? totalCost;
  final double? totalCmEarn;
  final String? submitdate;
  final double fSingleUnitPrice;
  final double pSingleUnitPrice;
  final double tSingleUnitPrice;
  final double mSingleUnitPrice;
  final double oSingleUnitPrice;
  final double fSumTotalProjectedAmount;
  final double pSumTotalProjectedAmount;
  final double tSumTotalProjectedAmount;
  final double mSumTotalProjectedAmount;
  final double oSumTotalProjectedAmount;
  final double fAvgMatPrice;
  final double pAvgMatPrice;
  final double tAvgMatPrice;
  final double mAvgMatPrice;
  final double oAvgMatPrice;
  final double fTotalQty;
  final double pTotalQty;
  final double tTotalQty;
  final double mTotalQty;
  final double oTotalQty;
  final double fTotalCost;
  final double pTotalCost;
  final double tTotalCost;
  final double mTotalCost;
  final double oTotalCost;
  final double fSumTotalReq;
  final double pSumTotalReq;
  final double tSumTotalReq;
  final double mSumTotalReq;
  final double oSumTotalReq;
  final List<FabricItem> fabrics;
  final List<PackingModel> packing;
  final List<TremItem> trims;
  final List<MiscellaneousModel> mis;
  final List<OtherChargeModel> other;
  final List<SetModel> itemSets;
  final List<AssignedTo> assignedTo;
  final List<OrderBreakdownModel> orderbreak;

  CostProductModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'products',
    this.publicId = '',
    this.orderNo = '',
    this.fabrics = const [],
    this.packing = const [],
    this.trims = const [],
    this.mis = const [],
    this.other = const [],
    this.itemSets = const [],
    this.assignedTo = const [],
    this.orderbreak = const [],
    this.imagePath = '',
    this.thumbnailPath = '',
    this.thumbnailName = '',
    this.salesContract = '',
    this.imageSales = '',
    this.imageTach = '',
    this.buyer = '',
    this.style = '',
    this.season = '',
    this.item = '',
    this.qty = 0,
    this.packQty = 0,
    this.orderLead = 0,
    this.planLineQty = '',
    this.orderCreateDate = '',
    this.shipment = '',
    this.pcddate = '',
    this.approvedDate = '',
    this.podate = '',
    this.fob = 0,
    this.moq = 0,
    this.cm = 0,
    this.cmPercent = 0,
    this.cmPercentPtwo = 0,
    this.assign,
    this.status,
    this.imagePath2 = '',
    this.totalColor = '',
    this.color = '',
    this.origin = '',
    this.smv = 0,
    this.epm = 0,
    this.payTeam = '',
    this.type = '',
    this.mcCost = 0,
    this.mcCostPtwo = 0,
    this.avgProduction = 0,
    this.totalMC = 0,
    this.directCost = 0,
    this.commercial = 0,
    this.finance = 0,
    this.buying = 0,
    this.commision = 0,
    this.machineCost = 0,
    this.dnAvgEfficiency,
    this.dnNumberOfMachine,
    this.dnSupportingManpower,
    this.dnMachineCost,
    this.pack = 0,
    this.plannedline = 0,
    this.breakevenCM = 0,
    this.productionDays = 0,
    this.totalTargetCM = 0,
    this.bookedCM = 0,
    this.pl = 0,
    this.qrCodeUrl = '',
    this.masterLc = 0,
    this.totalRawMat = 0,
    this.totalPiValueAll = 0,
    this.totalCommercial = 0,
    this.buyingComission = 0,
    this.totalCmValue = 0,
    this.totalCmValuePtwo = 0,
    this.perPcsCm = 0,
    this.perDznCm = 0,
    this.perPcsCmPtwo = 0,
    this.perDznCmPtwo = 0,
    this.additionalEff = 0,
    this.comment = '',
    this.IeComment = '',
    this.AuditComment = '',
    this.IeUserCommentName = '',
    this.IeSubmitDate = '',
    this.IeSendBackDate = '',
    this.IeSendBackUserName = '',
    this.AuditUserCommentName = '',
    this.AuditSubmitDate = '',
    this.AuditSendBackDate = '',
    this.AuditSendBackUserName = '',
    this.CeoUserCommentName = '',
    this.CeoSubmitDate = '',
    this.CeoSendBackDate = '',
    this.CeoSendBackUserName = '',
    this.ceoUserName = '',
    this.submitdate = '',
    this.totalCost = 0,
    this.totalCmEarn = 0,
    this.fSingleUnitPrice = 0,
    this.pSingleUnitPrice = 0,
    this.tSingleUnitPrice = 0,
    this.mSingleUnitPrice = 0,
    this.oSingleUnitPrice = 0,
    this.fSumTotalProjectedAmount = 0,
    this.pSumTotalProjectedAmount = 0,
    this.tSumTotalProjectedAmount = 0,
    this.mSumTotalProjectedAmount = 0,
    this.oSumTotalProjectedAmount = 0,
    this.fAvgMatPrice = 0,
    this.pAvgMatPrice = 0,
    this.tAvgMatPrice = 0,
    this.mAvgMatPrice = 0,
    this.oAvgMatPrice = 0,
    this.fTotalQty = 0,
    this.pTotalQty = 0,
    this.tTotalQty = 0,
    this.mTotalQty = 0,
    this.oTotalQty = 0,
    this.fTotalCost = 0,
    this.pTotalCost = 0,
    this.tTotalCost = 0,
    this.mTotalCost = 0,
    this.oTotalCost = 0,
    this.fSumTotalReq = 0,
    this.pSumTotalReq = 0,
    this.tSumTotalReq = 0,
    this.mSumTotalReq = 0,
    this.oSumTotalReq = 0,
  });

  @override
  CostProductModel fromJson(Map<String, dynamic> json) {
    return CostProductModel(
      id: json['id'],
      publicId: json['publicId'] ?? '',
      userId: json['userId'] ?? json['user_id'],
      visibility: json['visibility'] ?? true,
      isEdited: json['isEdited'] ?? false,
      localId: json['localId'],
      orderNo: json['orderNo'] ?? '',
      imagePath: json['imagePath'] ?? '',
      thumbnailPath: json['thumbnailPath'] ?? '',
      thumbnailName: json['thumbnailName'] ?? '',
      salesContract: json['salesContract'] ?? '',
      imageSales: json['imageSales'] ?? '',
      imageTach: json['imageTach'] ?? '',
      buyer: json['buyer'] ?? '',
      style: json['style'] ?? '',
      season: json['season'] ?? '',
      item: json['item'] ?? '',
      qty: json['qty'] ?? 0,
      packQty: json['packQty'] ?? 0,
      orderLead: _asInt(json['orderLead']),
      planLineQty: json['planLineQty'] ?? '',
      createdAt: json['created_at'] != null && json['created_at'] != ''
          ? DateTime.tryParse(json['created_at'])
          : DateTime.now(),
      updatedAt: json['updated_at'] != null && json['updated_at'] != ''
          ? DateTime.tryParse(json['updated_at'])
          : DateTime.now(),
      shipment: json['shipment'] ?? '',
      pcddate: json['pcddate'] ?? '',
      approvedDate: json['approvedDate'] ?? '',
      podate: json['podate'] ?? '',
      fob: json['fob'] ?? 0,
      moq: json['moq'] ?? 0,
      cm: json['cm'] ?? 0,
      cmPercent: json['cmPercent'] ?? 0,
      cmPercentPtwo: json['cmPercentPtwo'] ?? 0,
      assign: json['assign'] ?? '',
      status: json['status'] ?? '',
      imagePath2: json['imagePath2'] ?? '',
      totalColor: json['totalColor'] ?? '',
      // `totalColor` is the number of colors, not a color name. Actual color
      // names normally come from `orderbreak[].color`.
      color: json['color'] ?? '',
      origin: json['origin'] ?? '',
      smv: json['smv'] ?? 0,
      epm: json['epm'] ?? 0,
      payTeam: json['payTeam'] ?? '',
      type: json['type'] ?? '',
      mcCost: json['mcCost'] ?? 0,
      mcCostPtwo: json['mcCostPtwo'] ?? 0,
      avgProduction: json['avgProduction'] ?? 0,
      totalMC: json['totalMC'] ?? 0,
      directCost: json['directCost'] ?? 0,
      commercial: json['commercial'] ?? 0,
      finance: json['finance'] ?? 0,
      buying: json['buying'] ?? 0,
      commision: json['commision'] ?? 0,
      machineCost: json['machineCost'] ?? 0,
      dnAvgEfficiency: json['dn_avgEfficiency'],
      dnNumberOfMachine: json['dn_numberOfMachine'],
      dnSupportingManpower: json['dn_supportingManpower'],
      dnMachineCost: json['dn_machineCost'],
      pack: json['pack'] ?? 0,
      plannedline: json['plannedline'] ?? 0,
      breakevenCM: json['breakevenCM'] ?? 0,
      productionDays: json['productionDays'] ?? 0,
      totalTargetCM: json['totalTargetCM'] ?? 0,
      bookedCM: json['bookedCM'] ?? 0,
      pl: json['pl'] ?? 0,
      qrCodeUrl: json['qrCodeUrl'] ?? '',
      masterLc: json['masterLc'] ?? 0,
      totalRawMat: json['totalRawMat'] ?? 0,
      totalPiValueAll: json['totalPiValueAll'] ?? 0,
      totalCommercial: json['totalCommercial'] ?? 0,
      buyingComission: json['buyingComission'] ?? 0,
      totalCmValue: json['totalCmValue'] ?? 0,
      totalCmValuePtwo: json['totalCmValuePtwo'] ?? 0,
      perPcsCm: json['perPcsCm'] ?? 0,
      perDznCm: json['perDznCm'] ?? 0,
      perPcsCmPtwo: json['perPcsCmPtwo'] ?? 0,
      perDznCmPtwo: json['perDznCmPtwo'] ?? 0,
      additionalEff: json['additionalEff'] ?? 0,
      comment: json['comment'] ?? '',
      IeComment: json['IeComment'] ?? '',
      AuditComment: json['AuditComment'] ?? '',
      IeUserCommentName: json['IeUserCommentName'] ?? '',
      IeSubmitDate: json['IeSubmitDate'] ?? json['ieSubmitDate'] ?? '',
      IeSendBackDate: json['IeSendBackDate'] ?? json['ieSendBackDate'] ?? '',
      IeSendBackUserName:
          json['IeSendBackUserName'] ?? json['ieSendBackUserName'] ?? '',
      AuditUserCommentName: json['AuditUserCommentName'] ?? '',
      AuditSubmitDate: json['AuditSubmitDate'] ?? json['auditSubmitDate'] ?? '',
      AuditSendBackDate:
          json['AuditSendBackDate'] ?? json['auditSendBackDate'] ?? '',
      AuditSendBackUserName:
          json['AuditSendBackUserName'] ?? json['auditSendBackUserName'] ?? '',
      CeoUserCommentName: json['CeoUserCommentName'] ?? '',
      CeoSubmitDate: json['CeoSubmitDate'] ?? json['ceoSubmitDate'] ?? '',
      CeoSendBackDate: json['CeoSendBackDate'] ?? json['ceoSendBackDate'] ?? '',
      CeoSendBackUserName:
          json['CeoSendBackUserName'] ?? json['ceoSendBackUserName'] ?? '',
      ceoUserName: json['ceoUserName'] ?? '',
      submitdate: json['submitdate'] ?? '',
      totalCost: json['totalCost'] ?? 0,
      totalCmEarn: json['totalCmEarn'] ?? 0,
      fSingleUnitPrice: json['fSingleUnitPrice'] ?? 0,
      pSingleUnitPrice: json['pSingleUnitPrice'] ?? 0,
      tSingleUnitPrice: json['tSingleUnitPrice'] ?? 0,
      mSingleUnitPrice: json['mSingleUnitPrice'] ?? 0,
      oSingleUnitPrice: json['oSingleUnitPrice'] ?? 0,
      fSumTotalProjectedAmount: json['fSumTotalProjectedAmount'] ?? 0,
      pSumTotalProjectedAmount: json['pSumTotalProjectedAmount'] ?? 0,
      tSumTotalProjectedAmount: json['tSumTotalProjectedAmount'] ?? 0,
      mSumTotalProjectedAmount: json['mSumTotalProjectedAmount'] ?? 0,
      oSumTotalProjectedAmount: json['oSumTotalProjectedAmount'] ?? 0,
      fAvgMatPrice: json['fAvgMatPrice'] ?? 0,
      pAvgMatPrice: json['pAvgMatPrice'] ?? 0,
      tAvgMatPrice: json['tAvgMatPrice'] ?? 0,
      mAvgMatPrice: json['mAvgMatPrice'] ?? 0,
      oAvgMatPrice: json['oAvgMatPrice'] ?? 0,
      fTotalCost: json['fTotalCost'] ?? 0,
      pTotalCost: json['pTotalCost'] ?? 0,
      tTotalCost: json['tTotalCost'] ?? 0,
      mTotalCost: json['mTotalCost'] ?? 0,
      oTotalCost: json['oTotalCost'] ?? 0,
      fTotalQty: json['fTotalQty'] ?? 0,
      pTotalQty: json['pTotalQty'] ?? 0,
      tTotalQty: json['tTotalQty'] ?? 0,
      mTotalQty: json['mTotalQty'] ?? 0,
      oTotalQty: json['oTotalQty'] ?? 0,
      fabrics:
          (json['fabrics'] as List<dynamic>?)
              ?.map((item) => FabricItem().fromJson(item))
              .toList() ??
          [],
      packing:
          (json['packing'] as List<dynamic>?)
              ?.map((item) => PackingModel().fromJson(item))
              .toList() ??
          [],
      trims:
          (json['trims'] as List<dynamic>?)
              ?.map((item) => TremItem().fromJson(item))
              .toList() ??
          [],
      mis:
          (json['mis'] as List<dynamic>?)
              ?.map((item) => MiscellaneousModel().fromJson(item))
              .toList() ??
          [],
      other:
          (json['other'] as List<dynamic>?)
              ?.map((item) => OtherChargeModel().fromJson(item))
              .toList() ??
          [],
      itemSets:
          (json['itemSets'] as List<dynamic>?)
              ?.map((item) => SetModel().fromJson(item))
              .toList() ??
          [],
      fSumTotalReq: json['fSumTotalReq'] ?? 0,
      pSumTotalReq: json['pSumTotalReq'] ?? 0,
      tSumTotalReq: json['tSumTotalReq'] ?? 0,
      mSumTotalReq: json['mSumTotalReq'] ?? 0,
      oSumTotalReq: json['oSumTotalReq'] ?? 0,
      assignedTo:
          (json['assignedTo'] as List<dynamic>?)
              ?.map((item) => AssignedTo.fromJson(item))
              .toList() ??
          [],
      orderbreak:
          (json['orderbreak'] as List<dynamic>?)
              ?.map((item) => OrderBreakdownModel().fromJson(item))
              .toList() ??
          [],
    );
  }

  // Optional: for JSON/Map conversion
  @override
  Map<String, dynamic> toJson() {
    return {
      'fabrics': fabrics.map((e) => e.toJson()).toList(),
      'packing': packing.map((p) => p.toJson()).toList(),
      'trims': trims.map((t) => t.toJson()).toList(),
      'mis': mis.map((m) => m.toJson()).toList(),
      'other': other.map((o) => o.toJson()).toList(),
      'itemSets': itemSets.map((s) => s.toJson()).toList(),
      'fSumTotalReq': fSumTotalReq,
      'pSumTotalReq': pSumTotalReq,
      'tSumTotalReq': tSumTotalReq,
      'mSumTotalReq': mSumTotalReq,
      'oSumTotalReq': oSumTotalReq,
      'assignedTo': assignedTo.map((f) => f.toJson()).toList(),
      'orderbreak': orderbreak.map((o) => o.toJson()).toList(),
      'fSingleUnitPrice': fSingleUnitPrice,
      'pSingleUnitPrice': pSingleUnitPrice,
      'tSingleUnitPrice': tSingleUnitPrice,
      'mSingleUnitPrice': mSingleUnitPrice,
      'oSingleUnitPrice': oSingleUnitPrice,
      'fSumTotalProjectedAmount': fSumTotalProjectedAmount,
      'pSumTotalProjectedAmount': pSumTotalProjectedAmount,
      'tSumTotalProjectedAmount': tSumTotalProjectedAmount,
      'mSumTotalProjectedAmount': mSumTotalProjectedAmount,
      'oSumTotalProjectedAmount': oSumTotalProjectedAmount,
      'fAvgMatPrice': fAvgMatPrice,
      'pAvgMatPrice': pAvgMatPrice,
      'tAvgMatPrice': tAvgMatPrice,
      'mAvgMatPrice': mAvgMatPrice,
      'oAvgMatPrice': oAvgMatPrice,
      'fTotalCost': fTotalCost,
      'pTotalCost': pTotalCost,
      'tTotalCost': tTotalCost,
      'mTotalCost': mTotalCost,
      'oTotalCost': oTotalCost,
      'fTotalQty': fTotalQty,
      'pTotalQty': pTotalQty,
      'tTotalQty': tTotalQty,
      'mTotalQty': mTotalQty,
      'oTotalQty': oTotalQty,
      if (publicId.isNotEmpty) 'publicId': publicId,
      'orderNo': orderNo,
      'IeUserCommentName': IeUserCommentName,
      'IeSubmitDate': IeSubmitDate,
      'IeSendBackDate': IeSendBackDate,
      'IeSendBackUserName': IeSendBackUserName,
      'CeoUserCommentName': CeoUserCommentName,
      'AuditUserCommentName': AuditUserCommentName,
      'AuditSubmitDate': AuditSubmitDate,
      'AuditSendBackDate': AuditSendBackDate,
      'AuditSendBackUserName': AuditSendBackUserName,
      'CeoSubmitDate': CeoSubmitDate,
      'CeoSendBackDate': CeoSendBackDate,
      'CeoSendBackUserName': CeoSendBackUserName,
      'ceoUserName': ceoUserName,
      'buyer': buyer,
      'style': style,
      'season': season,
      'status': status,
      'item': item,
      'qty': qty,
      'packqty': packQty,
      'orderLead': orderLead,
      'planLineQty': planLineQty,
      'orderCreateDate': orderCreateDate,
      'shipment': shipment,
      'id': id,
      'userId': userId,
      'user_id': userId,
      'localId': localId,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'pcddate': pcddate,
      'approvedDate': approvedDate,
      'podate': podate,
      'fob': fob,
      'moq': moq,
      'cm': cm,
      'cmPercent': cmPercent,
      'cmPercentPtwo': cmPercentPtwo,
      'visibility': visibility,
      'isEdited': isEdited,
      'imagePath': imagePath,
      'thumbnailPath': thumbnailPath,
      'thumbnailName': thumbnailName,
      'salesContract': salesContract,
      'imageSales': imageSales,
      'imageTach': imageTach,
      'imagePath2': imagePath2,
      'totalColor': totalColor,
      'color': color,
      'origin': origin,
      'smv': smv,
      'epm': epm,
      'payTeam': payTeam,
      'type': type,
      'mcCost': mcCost,
      'mcCostPtwo': mcCostPtwo,
      'avgProduction': avgProduction,
      'totalMC': totalMC,
      'directCost': directCost,
      'commercial': commercial,
      'finance': finance,
      'buying': buying,
      'commision': commision,
      'machineCost': machineCost,
      'dn_avgEfficiency': dnAvgEfficiency,
      'dn_numberOfMachine': dnNumberOfMachine,
      'dn_supportingManpower': dnSupportingManpower,
      'dn_machineCost': dnMachineCost,
      'pack': pack,
      'plannedline': plannedline,
      'breakevenCM': breakevenCM,
      'productionDays': productionDays,
      'totalTargetCM': totalTargetCM,
      'bookedCM': bookedCM,
      'pl': pl,
      'qrCodeUrl': qrCodeUrl,
      'totalCmValue': totalCmValue,
      'totalCmValuePtwo': totalCmValuePtwo,
      'perPcsCm': perPcsCm,
      'perDznCm': perDznCm,
      'perPcsCmPtwo': perPcsCmPtwo,
      'perDznCmPtwo': perDznCmPtwo,
      'masterLc': masterLc,
      'totalRawMat': totalRawMat,
      'totalPiValueAll': totalPiValueAll,
      'totalCommercial': totalCommercial,
      'buyingComission': buyingComission,
      'additionalEff': additionalEff,
      'comment': comment,
      'IeComment': IeComment,
      'AuditComment': AuditComment,
      'submitdate': submitdate,
      'totalCost': totalCost,
      'totalCmEarn': totalCmEarn,
    };
  }

  CostProductModel copyWith({
    int? id,
    String? userId,
    String? localId,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? isEdited,
    bool? visibility,
    String? publicId,
    String? orderNo,
    String? imagePath,
    String? thumbnailPath,
    String? thumbnailName,
    String? salesContract,
    String? imageSales,
    String? imageTach,
    String? buyer,
    String? style,
    String? season,
    String? item,
    int? qty,
    int? packQty,
    int? orderLead,
    String? planLineQty,
    String? orderCreateDate,
    String? shipment,
    String? pcddate,
    String? approvedDate,
    String? podate,
    double? fob,
    double? moq,
    double? cm,
    double? cmPercent,
    double? cmPercentPtwo,
    String? assign,
    String? status,
    String? imagePath2,
    String? totalColor,
    String? color,
    String? origin,
    double? smv,
    double? epm,
    String? payTeam,
    String? type,
    double? mcCost,
    double? mcCostPtwo,
    double? avgProduction,
    double? totalMC,
    double? directCost,
    double? commercial,
    double? finance,
    double? buying,
    double? commision,
    int? pack,
    int? plannedline,
    double? breakevenCM,
    double? productionDays,
    double? totalTargetCM,
    double? bookedCM,
    double? pl,
    double? machineCost,
    double? dnAvgEfficiency,
    double? dnNumberOfMachine,
    double? dnSupportingManpower,
    double? dnMachineCost,
    double? additionalEff,
    String? qrCodeUrl,
    double? totalCmValue,
    double? totalPiValue,
    double? totalCmValuePtwo,
    double? perPcsCm,
    double? perDznCm,
    double? perPcsCmPtwo,
    double? perDznCmPtwo,
    double? masterLc,
    double? totalRawMat,
    double? totalPiValueAll,
    double? totalCommercial,
    double? buyingComission,
    String? comment,
    String? IeComment,
    String? AuditComment,
    String? IeUserCommentName,
    String? IeSubmitDate,
    String? IeSendBackDate,
    String? IeSendBackUserName,
    String? CeoUserCommentName,
    String? AuditUserCommentName,
    String? AuditSubmitDate,
    String? AuditSendBackDate,
    String? AuditSendBackUserName,
    String? CeoSubmitDate,
    String? CeoSendBackDate,
    String? CeoSendBackUserName,
    String? ceoUserName,
    String? submitdate,
    double? totalCost,
    double? totalCmEarn,
    double? fSingleUnitPrice,
    double? pSingleUnitPrice,
    double? tSingleUnitPrice,
    double? mSingleUnitPrice,
    double? oSingleUnitPrice,
    double? fSumTotalProjectedAmount,
    double? pSumTotalProjectedAmount,
    double? tSumTotalProjectedAmount,
    double? mSumTotalProjectedAmount,
    double? oSumTotalProjectedAmount,
    double? fAvgMatPrice,
    double? pAvgMatPrice,
    double? tAvgMatPrice,
    double? mAvgMatPrice,
    double? oAvgMatPrice,
    double? fSumTotalReq,
    double? pSumTotalReq,
    double? tSumTotalReq,
    double? mSumTotalReq,
    double? oSumTotalReq,
    double? fTotalQty,
    double? pTotalQty,
    double? tTotalQty,
    double? mTotalQty,
    double? oTotalQty,
    double? fTotalCost,
    double? pTotalCost,
    double? tTotalCost,
    double? mTotalCost,
    double? oTotalCost,
    List<FabricItem>? fabrics,
    List<PackingModel>? packing,
    List<TremItem>? trims,
    List<MiscellaneousModel>? mis,
    List<OtherChargeModel>? other,
    List<SetModel>? itemSets,
    List<AssignedTo>? assignedTo,
    List<OrderBreakdownModel>? orderbreak,
  }) {
    return CostProductModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      localId: localId ?? this.localId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt as String? ?? this.deletedAt,
      isEdited: isEdited ?? this.isEdited,
      visibility: visibility ?? this.visibility,
      publicId: publicId ?? this.publicId,
      imagePath: imagePath ?? this.imagePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      thumbnailName: thumbnailName ?? this.thumbnailName,
      salesContract: salesContract ?? this.salesContract,
      imageSales: imageSales ?? this.imageSales,
      imageTach: imageTach ?? this.imageTach,
      assignedTo: assignedTo ?? this.assignedTo,
      orderbreak: orderbreak ?? this.orderbreak,
      orderNo: orderNo ?? this.orderNo,
      buyer: buyer ?? this.buyer,
      style: style ?? this.style,
      season: season ?? this.season,
      item: item ?? this.item,
      qty: qty ?? this.qty,
      packQty: packQty ?? this.packQty,
      orderLead: orderLead ?? this.orderLead,
      planLineQty: planLineQty ?? this.planLineQty,
      orderCreateDate: orderCreateDate ?? this.orderCreateDate,
      shipment: shipment ?? this.shipment,
      pcddate: pcddate ?? this.pcddate,
      approvedDate: approvedDate ?? this.approvedDate,
      podate: podate ?? this.podate,
      fob: fob ?? this.fob,
      moq: moq ?? this.moq,
      cm: cm ?? this.cm,
      cmPercent: cmPercent ?? this.cmPercent,
      cmPercentPtwo: cmPercentPtwo ?? this.cmPercentPtwo,
      assign: assign ?? this.assign,
      status: status ?? this.status,
      imagePath2: imagePath2 ?? this.imagePath2,
      totalColor: totalColor ?? this.totalColor,
      color: color ?? this.color,
      origin: origin ?? this.origin,
      smv: smv ?? this.smv,
      epm: epm ?? this.epm,
      payTeam: payTeam ?? this.payTeam,
      type: type ?? this.type,
      mcCost: mcCost ?? this.mcCost,
      mcCostPtwo: mcCostPtwo ?? this.mcCostPtwo,
      avgProduction: avgProduction ?? this.avgProduction,
      totalMC: totalMC ?? this.totalMC,
      directCost: directCost ?? this.directCost,
      commercial: commercial ?? this.commercial,
      finance: finance ?? this.finance,
      buying: buying ?? this.buying,
      commision: commision ?? this.commision,
      machineCost: machineCost ?? this.machineCost,
      dnAvgEfficiency: dnAvgEfficiency ?? this.dnAvgEfficiency,
      dnNumberOfMachine: dnNumberOfMachine ?? this.dnNumberOfMachine,
      dnSupportingManpower: dnSupportingManpower ?? this.dnSupportingManpower,
      dnMachineCost: dnMachineCost ?? this.dnMachineCost,
      pack: pack ?? this.pack,
      plannedline: plannedline ?? this.plannedline,
      breakevenCM: breakevenCM ?? this.breakevenCM,
      productionDays: productionDays ?? this.productionDays,
      totalTargetCM: totalTargetCM ?? this.totalTargetCM,
      bookedCM: bookedCM ?? this.bookedCM,
      pl: pl ?? this.pl,
      fabrics: fabrics ?? this.fabrics,
      packing: packing ?? this.packing,
      trims: trims ?? this.trims,
      mis: mis ?? this.mis,
      other: other ?? this.other,
      itemSets: itemSets ?? this.itemSets,
      qrCodeUrl: qrCodeUrl ?? this.qrCodeUrl,
      totalCmValue: totalCmValue ?? this.totalCmValue,
      totalCmValuePtwo: totalCmValuePtwo ?? this.totalCmValuePtwo,
      perPcsCm: perPcsCm ?? this.perPcsCm,
      perDznCm: perDznCm ?? this.perDznCm,
      perPcsCmPtwo: perPcsCmPtwo ?? this.perPcsCmPtwo,
      perDznCmPtwo: perDznCmPtwo ?? this.perDznCmPtwo,
      masterLc: masterLc ?? this.masterLc,
      totalRawMat: totalRawMat ?? this.totalRawMat,
      totalPiValueAll: totalPiValueAll ?? this.totalPiValueAll,
      additionalEff: additionalEff ?? this.additionalEff,
      totalCommercial: totalCommercial ?? this.totalCommercial,
      buyingComission: buyingComission ?? this.buyingComission,
      comment: comment ?? this.comment,
      IeComment: IeComment ?? this.IeComment,
      AuditComment: AuditComment ?? this.AuditComment,
      IeUserCommentName: IeUserCommentName ?? this.IeUserCommentName,
      IeSubmitDate: IeSubmitDate ?? this.IeSubmitDate,
      IeSendBackDate: IeSendBackDate ?? this.IeSendBackDate,
      IeSendBackUserName: IeSendBackUserName ?? this.IeSendBackUserName,
      CeoUserCommentName: CeoUserCommentName ?? this.CeoUserCommentName,
      AuditUserCommentName: AuditUserCommentName ?? this.AuditUserCommentName,
      AuditSubmitDate: AuditSubmitDate ?? this.AuditSubmitDate,
      AuditSendBackDate: AuditSendBackDate ?? this.AuditSendBackDate,
      AuditSendBackUserName:
          AuditSendBackUserName ?? this.AuditSendBackUserName,
      CeoSubmitDate: CeoSubmitDate ?? this.CeoSubmitDate,
      CeoSendBackDate: CeoSendBackDate ?? this.CeoSendBackDate,
      CeoSendBackUserName: CeoSendBackUserName ?? this.CeoSendBackUserName,
      ceoUserName: ceoUserName ?? this.ceoUserName,
      submitdate: submitdate ?? this.submitdate,
      totalCost: totalCost ?? this.totalCost,
      totalCmEarn: totalCmEarn ?? this.totalCmEarn,
      fSingleUnitPrice: fSingleUnitPrice ?? this.fSingleUnitPrice,
      pSingleUnitPrice: pSingleUnitPrice ?? this.pSingleUnitPrice,
      tSingleUnitPrice: tSingleUnitPrice ?? this.tSingleUnitPrice,
      mSingleUnitPrice: mSingleUnitPrice ?? this.mSingleUnitPrice,
      oSingleUnitPrice: oSingleUnitPrice ?? this.oSingleUnitPrice,
      fSumTotalProjectedAmount:
          fSumTotalProjectedAmount ?? this.fSumTotalProjectedAmount,
      pSumTotalProjectedAmount:
          pSumTotalProjectedAmount ?? this.pSumTotalProjectedAmount,
      tSumTotalProjectedAmount:
          tSumTotalProjectedAmount ?? this.tSumTotalProjectedAmount,
      mSumTotalProjectedAmount:
          mSumTotalProjectedAmount ?? this.mSumTotalProjectedAmount,
      oSumTotalProjectedAmount:
          oSumTotalProjectedAmount ?? this.oSumTotalProjectedAmount,
      fTotalCost: fTotalCost ?? this.fTotalCost,
      pTotalCost: pTotalCost ?? this.pTotalCost,
      tTotalCost: tTotalCost ?? this.tTotalCost,
      mTotalCost: mTotalCost ?? this.mTotalCost,
      oTotalCost: oTotalCost ?? this.oTotalCost,
      fAvgMatPrice: fAvgMatPrice ?? this.fAvgMatPrice,
      pAvgMatPrice: pAvgMatPrice ?? this.pAvgMatPrice,
      tAvgMatPrice: tAvgMatPrice ?? this.tAvgMatPrice,
      mAvgMatPrice: mAvgMatPrice ?? this.mAvgMatPrice,
      oAvgMatPrice: oAvgMatPrice ?? this.oAvgMatPrice,
      fTotalQty: fTotalQty ?? this.fTotalQty,
      pTotalQty: pTotalQty ?? this.pTotalQty,
      tTotalQty: tTotalQty ?? this.tTotalQty,
      mTotalQty: mTotalQty ?? this.mTotalQty,
      oTotalQty: oTotalQty ?? this.oTotalQty,
      fSumTotalReq: fSumTotalReq ?? this.fSumTotalReq,
      pSumTotalReq: pSumTotalReq ?? this.pSumTotalReq,
      tSumTotalReq: tSumTotalReq ?? this.tSumTotalReq,
      mSumTotalReq: mSumTotalReq ?? this.mSumTotalReq,
      oSumTotalReq: oSumTotalReq ?? this.oSumTotalReq,
    );
  }
}

class AssignedTo {
  final String name;
  final String role;
  final int id;

  AssignedTo({this.name = '', this.role = '', this.id = 0});

  factory AssignedTo.fromJson(Map<String, dynamic> json) {
    return AssignedTo(
      name: json['name'] ?? '',
      role: json['role'] ?? '',
      id: json['id'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'role': role, 'id': id};
  }

  AssignedTo copyWith({String? name, String? role, int? id}) {
    return AssignedTo(
      name: name ?? this.name,
      role: role ?? this.role,
      id: id ?? this.id,
    );
  }
}

const Map<int, String> statusMap = {
  //Product Status
  125: "125_dn_draft", // DN Create
  100: "100_cs_draft", // CS Create
  101: "101_cs_ie", // Merchant send CS to IE
  120: "120_cs_snd_back_IEToMar", //IE send back to Merchant
  150: "150_cs_snd_back", //bad
  200: "200_cs_posted", // Merchant Send to Audit/Notused
  201: "201_cs_smv_ie_check",

  ///cs_smv_ie_sendAudit
  250: "250_cs_snd_back_audit", //audit send back to Merchant
  300: "300_cs_audit_rv", //audit send back to CEO
  350: "350_cs_ceo_snd_back", //ceo send back to Merchant
  400: "400_cs_ceo_approved", //ceo_approved
  // 500: "500_cs_m_pricequa)",
  600: "600_pq_fixing", //item price quating done
  111: "000_cs_reject",

  ///ceo reject CS
  ////pi///product////
  520: "520_pi_add_cs", //Product-- pi add
  ///po//productstatus
  920: "920_bookingpo_add_cs", ////Product-bookingpo
  ///po//productstatus
  980: "980_po_add_cs", //Product-- po add
  ///piitemstatus//
  507: "507_pi_add",

  ///pi_add
  500: "500_pi_send", //pi send to audit
  501: "501_pi_rv_audit", //pi  audit send ceo
  550: "550_pi_send_back", //pi send back to Merchant
  505: "505_pi_approved", //pi approved
  ///BookingPOItemstatus
  900: "900_bookingpo_add", //Booking PO add
  901: "901_bookingpo_rv_audit", //Booking PO audit
  950: "950_bookingpo_send_back", //Booking PO send back
  905: "905_bookingpo_approved", //Booking PO approved
  ////POstatus
  1200: "1200_po_add", //PO add
  1201: "1201_po_audit", //PO audit
  1202: "1202_po_rv_audit", //PO audit send ceo
  1250: "1250_po_send_back", //PO send back
  1205: "1205_po_approved", //PO approved
  ///fabircsapprove...///
  //CAD and IE Approved Status
  700: "700_cad_approved", //CAD approved
  750: "750_cad_sendback", //CAD reject
  800: "800_ie_app_pc", //IE approved PC
  850: "850_ie_sendback_pc", //IE reject PC
  // PI Extended statuses
  8000: "8000_pi_rv_posted", //pi add/////
  8001: "8001_pi_add__posted", //pi add posted
  8100: "8100_pi_rv_audit", //pi Mer send Audit
  8150: "8150_pi_rv_sendback", //pi sendback
  8180: "8180_pi_rv2post_audit", //pi audit send to ceo
  8200: "8200_pi_re_ceo", //pi ceo Approve
  // PQ Extended statuses
  // 6100: "6100_pq_draft",
  // Item supplier status
  1025: "dnc_pending", //item add
  1000: "pending", ////item add
  6100: "6100_sp_added", //source add supplier
  6200: "6200_pq_sp_posted", //source add supplier and send to audit
  6300: "6300_pq_sp_audit_rv", //audit send back to ceo
  6400: "6400_pq_ceo_set_target",

  ///ceo set target
  6500: "6500_pq_sp2_posted",

  ///source add target
  6600: "6600_pq_sp2_audit_rv",

  ///audit add target
  6700: "6700_pq_ceo_approved", //supplier
  6001: "6001_sp_reject", ////supplier reject
  6900: "6900_sp_reject_by_ceo",

  // BookingPO Extended statusesitem
  7000: "7000_bookingpo_rv_posted", //booking po add
  7001: "7001_bookingpo_add__posted", //booking po posted
  7100: "7100_bookingpo_rv_audit", //booking po audit
  7150: "7150_bookingpo_rv_sendback", //booking po sendback
  7200: "7200_bookingpo_re_ceo",

  ///booking po ceo Approve
  //PO Item supplier status
  5000: "5000_po_add", //po add
  5001: "5001_po__audit", //po audit
  5100: "5100_po_rv_audit", //po review audit
  5050: "5050_po_send_back", //po send back
  5080: "5080_po_rv2post_audit", //po review to post audit
};
