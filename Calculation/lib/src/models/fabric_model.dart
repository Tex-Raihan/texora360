import 'dart:math';
import '../core/base_model.dart';

class FabricItem extends BaseModel<FabricItem> {
  @override
  String get modelKey => 'Fabric';

  @override
  String get apiEndpoint => 'fabrics';

  final String usn;
  final String fabricName;
  final double perPcsValue;
  final String source;
  final String count;
  final String construction;
  final String solidAop;
  final double yy;
  final String um;
  final double wastage;
  final double price;
  final double total;
  final double totalReq;
  final double sumTotalReq;
  final double totalProjectedAmount;
  final double cost;
  final String approvedYy;
  final String action;
  final String finalizedSupplier;
  final String financial;
  final String approval;
  final String poDownload;
  final String lcNumber;
  final String inHouse;
  final String imagePath;
  final String itemThumbnailPath;
  final String itemThumbnailName;
  final String status;
  String target;
  String ceoComment;
  String comment;
  final String? ceoUserName;
  final String fabricTypeOption;
  final String gsm;
  final double totalPiPrice;

  ///piprice
  final double totalPiQty;

  ///piqty
  final double totalPiValue;
  final List<double> totalPiPriceArr;
  final List<double> totalPiQtyArr;
  final List<double> totalPiValueArr;

  ///pivalue
  final String piUM;
  final String piItem;
  final double? totalMultiPiValue;

  ///listtotal
  final double? earlierPIQty;
  final double? earlierPIValue;
  final double? excessShort;
  final double? excessShortValue;

  final double? totalAllowedQty;
  final String itemsubmitdate;
  final double? approvedPrice;
  List<List<String>>? orderNo;
  List<List<String>>? submittedOrderNos;
  List<List<String>>? unorderNo;
  final String auditsubmitDate;
  final String ceoapproveDate;
  final String auditsendBackDate;
  final String ceosendBackDate;

  FabricItem({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'fabrics',
    String? usn,
    this.fabricName = '',
    this.source = '',
    this.fabricTypeOption = '',
    this.gsm = '',
    this.count = '',
    this.construction = '',
    this.solidAop = '',
    this.yy = 0,
    this.um = '',
    this.wastage = 0,
    this.price = 0,
    this.total = 0,
    this.totalReq = 0,
    this.sumTotalReq = 0,
    this.totalProjectedAmount = 0,
    this.cost = 0,
    this.approvedYy = '',
    this.action = '',
    this.finalizedSupplier = '',
    this.financial = '',
    this.approval = '',
    this.poDownload = '',
    this.lcNumber = '',
    this.inHouse = '',
    this.imagePath = '',
    this.itemThumbnailPath = '',
    this.itemThumbnailName = '',
    this.target = '',
    this.ceoComment = '',
    this.status = '',
    this.comment = '',
    this.ceoUserName = '',
    this.perPcsValue = 0,
    this.totalPiPrice = 0,
    this.totalPiQty = 0,
    this.totalPiValue = 0,
    this.totalPiPriceArr = const [],
    this.totalPiQtyArr = const [],
    this.totalPiValueArr = const [],
    this.piItem = '',
    this.piUM = '',
    this.totalMultiPiValue = 0,
    this.earlierPIQty = 0,
    this.earlierPIValue = 0,
    this.excessShort = 0,
    this.excessShortValue = 0,
    this.totalAllowedQty = 0,
    this.orderNo = const [[]],
    this.submittedOrderNos = const [[]],
    this.unorderNo = const [[]],
    this.itemsubmitdate = '',
    this.approvedPrice = 0,
    this.auditsubmitDate = '',
    this.ceoapproveDate = '',
    this.auditsendBackDate = '',
    this.ceosendBackDate = '',
  }) : usn = usn ?? generateFabricUSN(id);

  @override
  FabricItem fromJson(Map<String, dynamic> json) {
    return FabricItem(
      id: json['id'] ?? id,
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      usn: json['usn'] ?? generateFabricUSN(id),
      fabricName: json['fabricName'] ?? '',
      source: json['source'] ?? '',
      gsm: json['gsm'] ?? '',
      fabricTypeOption: json['fabricTypeOption'] ?? '',
      count: json['count'] ?? '',
      construction: json['construction'] ?? '',
      solidAop: json['solidAop'] ?? '',
      yy: (json['yy'] ?? 0).toDouble(),
      um: json['um'] ?? '',

      wastage: (json['wastage'] ?? 0).toDouble(),
      price: (json['price'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      totalReq: (json['totalReq'] ?? 0).toDouble(),
      sumTotalReq: (json['sumTotalReq'] ?? 0).toDouble(),
      orderNo: _parseOrderNo(json['orderNo']),
      submittedOrderNos: _parseOrderNo(json['submittedOrderNos']),
      unorderNo: _parseOrderNo(json['unorderNo']),
      totalProjectedAmount: (json['totalProjectedAmount'] ?? 0).toDouble(),
      cost: (json['cost'] ?? 0).toDouble(),
      approvedYy: json['approvedYy'] ?? '',
      action: json['action'] ?? '',
      finalizedSupplier: json['finalizedSupplier'] ?? '',
      financial: json['financial'] ?? '',
      approval: json['approval'] ?? '',
      poDownload: json['poDownload'] ?? '',
      lcNumber: json['lcNumber'] ?? '',
      inHouse: json['inHouse'] ?? '',
      imagePath: json['imagePath'] ?? '',
      itemThumbnailPath: json['itemThumbnailPath'] ?? '',
      itemThumbnailName: json['itemThumbnailName'] ?? '',
      target: json['target'] ?? '',
      ceoComment: json['ceoComment'] ?? '',
      status: json['status'] ?? '',
      comment: json['comment'] ?? '',
      ceoUserName: json['ceoUserName'] ?? '',
      totalPiPrice: (json['totalPiPrice'] ?? 0).toDouble(),
      totalPiQty: (json['totalPiQty'] ?? 0).toDouble(),
      totalPiValue: (json['totalPiValue'] ?? 0).toDouble(),
      totalPiPriceArr: _parseDoubleList(json['totalPiPriceArr']),
      totalPiQtyArr: _parseDoubleList(json['totalPiQtyArr']),
      totalPiValueArr: _parseDoubleList(json['totalPiValueArr']),
      piItem: json['piItem'] ?? '',
      piUM: json['piUM'] ?? '',
      totalMultiPiValue: (json['totalMultiPiValue'] ?? 0).toDouble(),
      perPcsValue: (json['perPcsValue'] ?? 0).toDouble(),
      earlierPIQty: (json['earlierPIQty'] ?? 0).toDouble(),
      earlierPIValue: (json['earlierPIValue'] ?? 0).toDouble(),
      excessShort: (json['excessShort'] ?? 0).toDouble(),
      excessShortValue: (json['excessShortValue'] ?? 0).toDouble(),
      totalAllowedQty: (json['totalAllowedQty'] ?? 0).toDouble(),
      itemsubmitdate: json['itemsubmitdate'] ?? '',
      auditsubmitDate: json['auditsubmitDate'] ?? '',
      ceoapproveDate: json['ceoapproveDate'] ?? '',
      auditsendBackDate: json['auditsendBackDate'] ?? '',
      ceosendBackDate: json['ceosendBackDate'] ?? '',
      // approvedPrice: json['approvedPrice'],
      approvedPrice: _parseApprovedPriceToDouble(json['approvedPrice']),
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'usn': usn,
      'fabricName': fabricName,
      'source': source,
      'gsm': gsm,
      'fabricTypeOption': fabricTypeOption,
      'count': count,
      'construction': construction,
      'solidAop': solidAop,
      'yy': yy,
      'um': um,
      'wastage': wastage,
      'price': price,
      'total': total,
      'totalReq': totalReq,
      'sumTotalReq': sumTotalReq,
      'totalProjectedAmount': totalProjectedAmount,
      'cost': cost,
      'approvedYy': approvedYy,
      'action': action,
      'finalizedSupplier': finalizedSupplier,
      'financial': financial,
      'approval': approval,
      'poDownload': poDownload,
      'lcNumber': lcNumber,
      'inHouse': inHouse,
      'imagePath': imagePath,
      'itemThumbnailPath': itemThumbnailPath,
      'itemThumbnailName': itemThumbnailName,
      'orderNo': orderNo,
      'unorderNo': unorderNo,
      'submittedOrderNos': submittedOrderNos,
      'status': status,
      'comment': comment,
      'ceoUserName': ceoUserName,
      'earlierPIQty': earlierPIQty,
      'earlierPIValue': earlierPIValue,
      'excessShort': excessShort,
      'excessShortValue': excessShortValue,
      'totalAllowedQty': totalAllowedQty,
      'totalPiPrice': totalPiPrice,
      'totalPiQty': totalPiQty,
      'totalPiValue': totalPiValue,
      'totalPiPriceArr': totalPiPriceArr,
      'totalPiQtyArr': totalPiQtyArr,
      'totalPiValueArr': totalPiValueArr,
      'target': target,
      'ceoComment': ceoComment,
      'piItem': piItem,
      'piUM': piUM,
      'totalMultiPiValue': totalMultiPiValue,
      'itemsubmitdate': itemsubmitdate,
      'perPcsValue': perPcsValue,
      'approvedPrice': approvedPrice,
      'auditsubmitDate': auditsubmitDate,
      'ceoapproveDate': ceoapproveDate,
      'auditsendBackDate': auditsendBackDate,
      'ceosendBackDate': ceosendBackDate,
    };
  }

  FabricItem copyWith({
    int? id,
    String? usn,
    String? fabricName,
    String? source,
    String? gsm,
    String? fabricTypeOption,
    String? count,
    String? construction,
    String? solidAop,
    double? yy,
    String? um,
    double? wastage,
    double? price,
    double? total,
    double? totalReq,
    double? sumTotalReq,
    double? totalProjectedAmount,
    double? cost,
    String? approvedYy,
    String? action,
    String? finalizedSupplier,
    String? financial,
    String? approval,
    String? poDownload,
    String? lcNumber,
    String? inHouse,
    String? imagePath,
    String? itemThumbnailPath,
    String? itemThumbnailName,
    String? target,
    String? ceoComment,
    String? status,
    String? comment,
    String? ceoUserName,
    double? totalPiPrice,
    double? totalPiQty,
    double? totalPiValue,
    List<double>? totalPiPriceArr,
    List<double>? totalPiQtyArr,
    List<double>? totalPiValueArr,
    String? piItem,
    String? piUM,
    double? totalMultiPiValue,
    double? earlierPIQty,
    double? earlierPIValue,
    double? excessShort,
    double? excessShortValue,
    double? totalAllowedQty,
    String? itemsubmitdate,
    double? perPcsValue,
    List<List<String>>? orderNo,
    List<List<String>>? unorderNo,
    List<List<String>>? submittedOrderNos,
    double? approvedPrice,
    String? auditsubmitDate,
    String? ceoapproveDate,
    String? auditsendBackDate,
    String? ceosendBackDate,
  }) {
    return FabricItem(
      id: id ?? this.id,
      usn: usn ?? this.usn,
      fabricName: fabricName ?? this.fabricName,
      source: source ?? this.source,
      gsm: gsm ?? this.gsm,
      fabricTypeOption: fabricTypeOption ?? this.fabricTypeOption,
      count: count ?? this.count,
      construction: construction ?? this.construction,
      solidAop: solidAop ?? this.solidAop,
      yy: yy ?? this.yy,
      um: um ?? this.um,
      wastage: wastage ?? this.wastage,
      price: price ?? this.price,
      total: total ?? this.total,
      totalReq: totalReq ?? this.totalReq,
      sumTotalReq: sumTotalReq ?? this.sumTotalReq,
      totalProjectedAmount: totalProjectedAmount ?? this.totalProjectedAmount,
      cost: cost ?? this.cost,
      approvedYy: approvedYy ?? this.approvedYy,
      action: action ?? this.action,
      finalizedSupplier: finalizedSupplier ?? this.finalizedSupplier,
      financial: financial ?? this.financial,
      approval: approval ?? this.approval,
      poDownload: poDownload ?? this.poDownload,
      lcNumber: lcNumber ?? this.lcNumber,
      inHouse: inHouse ?? this.inHouse,
      imagePath: imagePath ?? this.imagePath,
      itemThumbnailPath: itemThumbnailPath ?? this.itemThumbnailPath,
      itemThumbnailName: itemThumbnailName ?? this.itemThumbnailName,
      target: target ?? this.target,
      ceoComment: ceoComment ?? this.ceoComment,
      status: status ?? this.status,
      comment: comment ?? this.comment,
      ceoUserName: ceoUserName ?? this.ceoUserName,
      totalPiPrice: totalPiPrice ?? this.totalPiPrice,
      totalPiQty: totalPiQty ?? this.totalPiQty,
      totalPiValue: totalPiValue ?? this.totalPiValue,
      totalPiPriceArr: totalPiPriceArr ?? this.totalPiPriceArr,
      totalPiQtyArr: totalPiQtyArr ?? this.totalPiQtyArr,
      totalPiValueArr: totalPiValueArr ?? this.totalPiValueArr,
      piItem: piItem ?? this.piItem,
      piUM: piUM ?? this.piUM,
      totalMultiPiValue: totalMultiPiValue ?? this.totalMultiPiValue,
      earlierPIQty: earlierPIQty ?? this.earlierPIQty,
      earlierPIValue: earlierPIValue ?? this.earlierPIValue,
      excessShort: excessShort ?? this.excessShort,
      excessShortValue: excessShortValue ?? this.excessShortValue,
      totalAllowedQty: totalAllowedQty ?? this.totalAllowedQty,
      itemsubmitdate: itemsubmitdate ?? this.itemsubmitdate,
      approvedPrice: approvedPrice ?? this.approvedPrice,
      perPcsValue: perPcsValue ?? this.perPcsValue,
      orderNo: orderNo ?? this.orderNo,
      unorderNo: unorderNo ?? this.unorderNo,
      submittedOrderNos: submittedOrderNos ?? this.submittedOrderNos,
      auditsubmitDate: auditsubmitDate ?? this.auditsubmitDate,
      ceoapproveDate: ceoapproveDate ?? this.ceoapproveDate,
      auditsendBackDate: auditsendBackDate ?? this.auditsendBackDate,
      ceosendBackDate: ceosendBackDate ?? this.ceosendBackDate,
    );
  }
  List<double> _parseDoubleList(dynamic value) {
    if (value == null) return [];

    if (value is List) {
      return value.map((e) {
        if (e is num) return e.toDouble();
        if (e is String) return double.tryParse(e) ?? 0.0;

        if (e is Map<String, dynamic>) {
          final v = e['value'];
          if (v is num) return v.toDouble();
          if (v is String) return double.tryParse(v) ?? 0.0;
        }

        return 0.0;
      }).toList();
    }

    return [];
  }

  static List<List<String>> _parseOrderNo(dynamic value) {
    if (value == null) return [[]];

    if (value is List) {
      if (value.isNotEmpty && value.first is List) {
        return value
            .map((e) =>
                (e as List<dynamic>).map((item) => item.toString()).toList())
            .toList();
      } else {
        return [value.map((e) => e.toString()).toList()];
      }
    }

    if (value is String) {
      return [
        [value]
      ];
    }

    return [[]];
  }

  // Helper function - list hole first element nibe, na hole direct double e convert korbe
  static double? _parseApprovedPriceToDouble(dynamic value) {
    if (value == null) return 0;

    // Jodi list hoy, tahole prothom element nao
    if (value is List && value.isNotEmpty) {
      return (value.first as num).toDouble();
    }

    // Jodi number hoy
    if (value is num) {
      return value.toDouble();
    }

    // String hole parse koro
    if (value is String) {
      return double.tryParse(value) ?? 0;
    }

    return 0;
  }

  // ✅ Static helper function to generate a short, unique ID
  static String generateFabricUSN(int? id, {int length = 6}) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random.secure();
    final shortId =
        List.generate(length, (index) => chars[rand.nextInt(chars.length)])
            .join();
    return 'F${id ?? 0}-$shortId';
  }
}
