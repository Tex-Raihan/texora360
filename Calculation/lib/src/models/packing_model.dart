import 'dart:math';

import '../core/base_model.dart';


class PackingModel extends BaseModel<PackingModel> {
  @override
  String get modelKey => 'Packing';

  @override
  String get apiEndpoint => 'packing';
  final String usn;
  final String imagePath;
  final String itemThumbnailPath;
  final String itemThumbnailName;
  final String item;
  final String description;
  final String source;
  final String gsm;
  final double yy;
  final String um;
  final double wastage;
  final double price;
  final double total;
  final double totalReq;
  final double sumTotalReq;
  final double totalProjectedAmount;
  final double cost;
  final String uniqueMaterialId;
  final String emptyColumn;
  final String date1;
  final String date2;
  final String date3;
  final String total2;
  final String piNumber;
  final String piReceivedData;

  final String delDate;
  final String poIssue;
  final String lcNumber;
  final String matInhouse;
  final String inhouseQty;
  final String inhouseDate;
  final String issueToCutting;
  final String rcvFromCutting;
  final String status;
  final double totalPiPrice;
  final double totalPiQty;
  final double totalPiValue;
  final List<double> totalPiPriceArr;
  final List<double> totalPiQtyArr;
  final List<double> totalPiValueArr;
  final String piItem;
  final String piUM;
  final double totalMultiPiValue;
  final double earlierPIQty;
  final double earlierPIValue;
  final double excessShort;
  final double? excessShortValue;
  final double totalAllowedQty;
  String target;
  String ceoComment;
  String comment;
  final String? ceoUserName;
  List<List<String>>? orderNo;
  List<List<String>>? submittedOrderNos;
  List<List<String>>? unorderNo;
  final String itemsubmitdate;
  final double? approvedPrice;
  final double perPcsValue;
  final String auditsubmitDate;
  final String ceoapproveDate;
  final String auditsendBackDate;
  final String ceosendBackDate;

  PackingModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'packing',
    String? usn,
    this.imagePath = '',
    this.itemThumbnailPath = '',
    this.itemThumbnailName = '',
    this.item = '',
    this.description = '',
    this.source = '',
    this.gsm = '',
    this.yy = 0,
    this.um = '',
    this.wastage = 0,
    this.price = 0,
    this.total = 0,
    this.totalReq = 0,
    this.sumTotalReq = 0,
    this.totalProjectedAmount = 0,
    this.cost = 0,
    this.uniqueMaterialId = '',
    this.emptyColumn = '',
    this.date1 = '',
    this.date2 = '',
    this.date3 = '',
    this.total2 = '',
    this.piNumber = '',
    this.piReceivedData = '',
    this.delDate = '',
    this.poIssue = '',
    this.lcNumber = '',
    this.matInhouse = '',
    this.inhouseQty = '',
    this.inhouseDate = '',
    this.issueToCutting = '',
    this.rcvFromCutting = '',
    this.status = '',
    this.target = '',
    this.ceoComment = '',
    this.comment = '',
    this.ceoUserName = '',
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
    this.perPcsValue = 0,
    this.orderNo = const [[]],
    this.unorderNo = const [[]],
    this.submittedOrderNos = const [[]],
    this.itemsubmitdate = '',
    this.approvedPrice = 0,
    this.auditsubmitDate = '',
    this.ceoapproveDate = '',
    this.auditsendBackDate = '',
    this.ceosendBackDate = '',
  }) : usn = usn ?? PackingModel.generatePackingUSN(id);

  PackingModel fromJson(Map<String, dynamic> json, {int? id}) {
    return PackingModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      usn: json['usn'] ?? PackingModel.generatePackingUSN(id),
      imagePath: json['imagePath'] ?? '',
      itemThumbnailPath: json['itemThumbnailPath'] ?? '',
      itemThumbnailName: json['itemThumbnailName'] ?? '',
      item: json['item'] ?? '',
      description: json['description'] ?? '',
      source: json['source'] ?? '',
      gsm: json['gsm'] ?? '',
      yy: (json['yy'] ?? 0).toDouble(),
      um: json['um'] ?? '',
      wastage: (json['wastage'] ?? 0).toDouble(),
      price: (json['price'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      totalReq: (json['totalReq'] ?? 0).toDouble(),
      sumTotalReq: (json['sumTotalReq'] ?? 0).toDouble(),
      totalProjectedAmount: (json['totalProjectedAmount'] ?? 0).toDouble(),
      cost: (json['cost'] ?? 0).toDouble(),
      uniqueMaterialId: json['uniqueMaterialId'] ?? '',
      emptyColumn: json['emptyColumn'] ?? '',
      date1: json['date1'] ?? '',
      date2: json['date2'] ?? '',
      date3: json['date3'] ?? '',
      total2: json['total2'] ?? '',
      piNumber: json['piNumber'] ?? '',
      piReceivedData: json['piReceivedData'] ?? '',
      delDate: json['delDate'] ?? '',
      poIssue: json['poIssue'] ?? '',
      lcNumber: json['lcNumber'] ?? '',
      matInhouse: json['matInhouse'] ?? '',
      inhouseQty: json['inhouseQty'] ?? '',
      inhouseDate: json['inhouseDate'] ?? '',
      orderNo: _parseOrderNo(json['orderNo']),
      unorderNo: _parseOrderNo(json['unorderNo']),
      submittedOrderNos: _parseOrderNo(json['submittedOrderNos']),
      issueToCutting: json['issueToCutting'] ?? '',
      rcvFromCutting: json['rcvFromCutting'] ?? '',
      status: json['status'] ?? '',
      target: json['target'] ?? '',
      ceoComment: json['ceoComment'] ?? '',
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
      itemsubmitdate: json['itemsubmitdate'],
      approvedPrice: (json['approvedPrice'] ?? 0).toDouble(),
      auditsubmitDate: json['auditsubmitDate'] ?? '',
      ceoapproveDate: json['ceoapproveDate'] ?? '',
      auditsendBackDate: json['auditsendBackDate'] ?? '',
      ceosendBackDate: json['ceosendBackDate'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'usn': usn,
        'imagePath': imagePath,
        'itemThumbnailPath': itemThumbnailPath,
        'itemThumbnailName': itemThumbnailName,
        'item': item,
        'description': description,
        'source': source,
        'gsm': gsm,
        'yy': yy,
        'um': um,
        'wastage': wastage,
        'price': price,
        'total': total,
        'totalReq': totalReq,
        'sumTotalReq': sumTotalReq,
        'totalProjectedAmount': totalProjectedAmount,
        'cost': cost,
        'uniqueMaterialId': uniqueMaterialId,
        'emptyColumn': emptyColumn,
        'date1': date1,
        'date2': date2,
        'date3': date3,
        'total2': total2,
        'piNumber': piNumber,
        'piReceivedData': piReceivedData,
        'delDate': delDate,
        'poIssue': poIssue,
        'lcNumber': lcNumber,
        'matInhouse': matInhouse,
        'inhouseQty': inhouseQty,
        'inhouseDate': inhouseDate,
        'orderNo': orderNo,
        'unorderNo': unorderNo,
        'submittedOrderNos': submittedOrderNos,
        'issueToCutting': issueToCutting,
        'rcvFromCutting': rcvFromCutting,
        'status': status,
        'target': target,
        'ceoComment': ceoComment,
        'comment': comment,
        'ceoUserName': ceoUserName,
        'totalPiPrice': totalPiPrice,
        'totalPiQty': totalPiQty,
        'totalPiValue': totalPiValue,
        'totalPiPriceArr': totalPiPriceArr,
        'totalPiQtyArr': totalPiQtyArr,
        'totalPiValueArr': totalPiValueArr,
        'piItem': piItem,
        'totalMultiPiValue': totalMultiPiValue,
        'excessShort': excessShort,
        'excessShortValue': excessShortValue,
        'earlierPIQty': earlierPIQty,
        'earlierPIValue': earlierPIValue,
        'totalAllowedQty': totalAllowedQty,
        'perPcsValue': perPcsValue,
        'piUM': piUM,
        'itemsubmitdate': itemsubmitdate,
        'approvedPrice': approvedPrice,
        'auditsubmitDate': auditsubmitDate,
        'ceoapproveDate': ceoapproveDate,
        'auditsendBackDate': auditsendBackDate,
        'ceosendBackDate': ceosendBackDate,
      };

  PackingModel copyWith({
    int? id,
    String? usn,
    String? imagePath,
    String? itemThumbnailPath,
    String? itemThumbnailName,
    String? item,
    String? description,
    String? source,
    String? gsm,
    double? yy,
    String? um,
    double? wastage,
    double? price,
    double? total,
    double? totalReq,
    double? sumTotalReq,
    double? totalProjectedAmount,
    double? cost,
    String? uniqueMaterialId,
    String? emptyColumn,
    String? date1,
    String? date2,
    String? date3,
    String? total2,
    String? piNumber,
    String? piReceivedData,
    String? piQty,
    String? delDate,
    String? poIssue,
    String? lcNumber,
    String? matInhouse,
    String? inhouseQty,
    String? inhouseDate,
    String? issueToCutting,
    String? rcvFromCutting,
    String? status,
    String? target,
    String? ceoComment,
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
    double? excessShort,
    double? excessShortValue,
    double? earlierPIQty,
    double? earlierPIValue,
    double? totalAllowedQty,
    double? perPcsValue,
    List<List<String>>? orderNo,
    List<List<String>>? unorderNo,
    List<List<String>>? submittedOrderNos,
    String? itemsubmitdate,
    double? approvedPrice,
    String? auditsubmitDate,
    String? ceoapproveDate,
    String? auditsendBackDate,
    String? ceosendBackDate,
  }) {
    return PackingModel(
      id: id ?? this.id,
      usn: usn ?? this.usn,
      imagePath: imagePath ?? this.imagePath,
      itemThumbnailPath: itemThumbnailPath ?? this.itemThumbnailPath,
      itemThumbnailName: itemThumbnailName ?? this.itemThumbnailName,
      item: item ?? this.item,
      description: description ?? this.description,
      source: source ?? this.source,
      gsm: gsm ?? this.gsm,
      yy: yy ?? this.yy,
      um: um ?? this.um,
      wastage: wastage ?? this.wastage,
      price: price ?? this.price,
      total: total ?? this.total,
      totalReq: totalReq ?? this.totalReq,
      sumTotalReq: sumTotalReq ?? this.sumTotalReq,
      totalProjectedAmount: totalProjectedAmount ?? this.totalProjectedAmount,
      cost: cost ?? this.cost,
      uniqueMaterialId: uniqueMaterialId ?? this.uniqueMaterialId,
      emptyColumn: emptyColumn ?? this.emptyColumn,
      date1: date1 ?? this.date1,
      date2: date2 ?? this.date2,
      date3: date3 ?? this.date3,
      total2: total2 ?? this.total2,
      piNumber: piNumber ?? this.piNumber,
      piReceivedData: piReceivedData ?? this.piReceivedData,
      delDate: delDate ?? this.delDate,
      poIssue: poIssue ?? this.poIssue,
      lcNumber: lcNumber ?? this.lcNumber,
      matInhouse: matInhouse ?? this.matInhouse,
      inhouseQty: inhouseQty ?? this.inhouseQty,
      inhouseDate: inhouseDate ?? this.inhouseDate,
      issueToCutting: issueToCutting ?? this.issueToCutting,
      rcvFromCutting: rcvFromCutting ?? this.rcvFromCutting,
      status: status ?? this.status,
      target: target ?? this.target,
      ceoComment: ceoComment ?? this.ceoComment,
      comment: comment ?? this.comment,
      ceoUserName: ceoUserName ?? this.ceoUserName,
      piUM: piUM ?? this.piUM,
      totalPiPrice: totalPiPrice ?? this.totalPiPrice,
      totalPiQty: totalPiQty ?? this.totalPiQty,
      totalPiValue: totalPiValue ?? this.totalPiValue,
      totalPiPriceArr: totalPiPriceArr ?? this.totalPiPriceArr,
      totalPiQtyArr: totalPiQtyArr ?? this.totalPiQtyArr,
      totalPiValueArr: totalPiValueArr ?? this.totalPiValueArr,
      piItem: piItem ?? this.piItem,
      totalMultiPiValue: totalMultiPiValue ?? this.totalMultiPiValue,
      excessShort: excessShort ?? this.excessShort,
      excessShortValue: excessShortValue ?? this.excessShortValue,
      earlierPIQty: earlierPIQty ?? this.earlierPIQty,
      earlierPIValue: earlierPIValue ?? this.earlierPIValue,
      totalAllowedQty: totalAllowedQty ?? this.totalAllowedQty,
      itemsubmitdate: itemsubmitdate ?? this.itemsubmitdate,
      perPcsValue: perPcsValue ?? this.perPcsValue,
      approvedPrice: approvedPrice ?? this.approvedPrice,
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

    // Case 1: Already List<List<String>> - new format
    if (value is List) {
      // Check if it's List<List<String>>
      if (value.isNotEmpty && value.first is List) {
        return value
            .map((e) =>
                (e as List<dynamic>).map((item) => item.toString()).toList())
            .toList();
      }
      // Case 2: Old format List<String> - migrate to new format
      else {
        return [value.map((e) => e.toString()).toList()];
      }
    }

    // Case 3: Single string (legacy data) - wrap in double list
    if (value is String) {
      return [
        [value]
      ];
    }

    return [[]];
  }

  //Static unique ID generator method
  static String generatePackingUSN(int? id, {int length = 6}) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random.secure();
    final shortId =
        List.generate(length, (index) => chars[rand.nextInt(chars.length)])
            .join();
    return 'P${id ?? 0}-$shortId';
  }
}
