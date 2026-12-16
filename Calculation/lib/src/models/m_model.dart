import 'dart:math';
import '../core/base_model.dart';

class MiscellaneousModel extends BaseModel<MiscellaneousModel> {
  @override
  String get modelKey => 'Miscellaneous';

  @override
  String get apiEndpoint => 'mis';
  final String usn;
  final String itemType;
  final String itemThumbnailPath;
  final String itemThumbnailName;
  final String description;
  final String source;
  final double wastage;
  final double yy;
  final double price;
  final double total;
  final String field7;
  final String field8;
  final String field9;
  final String field10;
  final String field11;
  final String field12;
  final String field13;
  final String field14;
  final double totalReq;
  final double sumTotalReq;
  final double totalProjectedAmount;
  final double cost;
  final String status;
  final String um;
  final double totalPiPrice;
  final double totalPiQty;
  final double totalPiValue;
  final List<double>? totalPiPriceArr;
  final List<double>? totalPiQtyArr;
  final List<double>? totalPiValueArr;
  final String piItem;
  final String piUM;
  final double totalMultiPiValue;
  final double excessShort;
  final double? excessShortValue;
  final double totalAllowedQty;
  final double earlierPIQty;
  final double earlierPIValue;
  final String itemsubmitdate;
  String target;
  String ceoComment;
  final String? comment;
  final String? ceoUserName;
  final double? approvedPrice;
  final double perPcsValue;
  List<List<String>>? orderNo;
  List<List<String>>? submittedOrderNos;
  List<List<String>>? unorderNo;
  final String auditsubmitDate;
  final String ceoapproveDate;
  final String auditsendBackDate;
  final String ceosendBackDate;

  MiscellaneousModel({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'mis',
    String? usn,
    this.itemType = '',
    this.itemThumbnailPath = '',
    this.itemThumbnailName = '',
    this.description = '',
    this.source = '',
    this.yy = 0,
    this.price = 0,
    this.total = 0,
    this.wastage = 0,
    this.field7 = '',
    this.field8 = '',
    this.field9 = '',
    this.field10 = '',
    this.field11 = '',
    this.field12 = '',
    this.field13 = '',
    this.field14 = '',
    this.totalReq = 0,
    this.sumTotalReq = 0,
    this.totalProjectedAmount = 0,
    this.cost = 0,
    this.status = '',
    this.um = '',
    this.totalPiPrice = 0,
    this.totalPiQty = 0,
    this.totalPiValue = 0,
    this.totalPiPriceArr = const [],
    this.totalPiQtyArr = const [],
    this.totalPiValueArr = const [],
    this.piItem = '',
    this.piUM = '',
    this.totalMultiPiValue = 0,
    this.excessShort = 0,
    this.excessShortValue = 0,
    this.earlierPIQty = 0,
    this.earlierPIValue = 0,
    this.totalAllowedQty = 0,
    this.itemsubmitdate = '',
    this.target = '',
    this.ceoComment = '',
    this.comment = '',
    this.ceoUserName = '',
    this.orderNo = const [[]],
    this.unorderNo = const [[]],
    this.submittedOrderNos = const [[]],
    this.approvedPrice = 0,
    this.perPcsValue = 0,
    this.auditsubmitDate = '',
    this.ceoapproveDate = '',
    this.auditsendBackDate = '',
    this.ceosendBackDate = '',
  }) : usn = usn ?? MiscellaneousModel.generateMisUSN(id); //fixed call

  @override
  MiscellaneousModel fromJson(Map<String, dynamic> json, {int? id}) {
    return MiscellaneousModel(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      usn: json['usn'] ?? MiscellaneousModel.generateMisUSN(id), //fixed call
      itemType: json['itemType'] ?? '',
      itemThumbnailPath: json['itemThumbnailPath'] ?? '',
      itemThumbnailName: json['itemThumbnailName'] ?? '',
      description: json['description'] ?? '',
      source: json['source'] ?? '',
      yy: (json['yy'] ?? 0).toDouble(),
      wastage: (json['wastage'] ?? 0).toDouble(),
      price: (json['price'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      field7: json['field7'] ?? '',
      field8: json['field8'] ?? '',
      field9: json['field9'] ?? '',
      field10: json['field10'] ?? '',
      field11: json['field11'] ?? '',
      field12: json['field12'] ?? '',
      field13: json['field13'] ?? '',
      field14: json['field14'] ?? '',
      totalReq: (json['totalReq'] ?? 0).toDouble(),
      sumTotalReq: (json['sumTotalReq'] ?? 0).toDouble(),
      totalPiPrice: (json['totalPiPrice'] ?? 0).toDouble(),
      totalPiQty: (json['totalPiQty'] ?? 0).toDouble(),
      totalPiValue: (json['totalPiValue'] ?? 0).toDouble(),
      totalPiPriceArr: _parseDoubleList(json['totalPiPriceArr']),
      totalPiQtyArr: _parseDoubleList(json['totalPiQtyArr']),
      totalPiValueArr: _parseDoubleList(json['totalPiValueArr']),
      piItem: json['piItem'] ?? '',
      piUM: json['piUM'] ?? '',
      totalMultiPiValue: (json['totalMultiPiValue'] ?? 0).toDouble(),
      excessShort: (json['excessShort'] ?? 0).toDouble(),
      excessShortValue: (json['excessShortValue'] ?? 0).toDouble(),
      earlierPIQty: (json['earlierPIQty'] ?? 0).toDouble(),
      earlierPIValue: (json['earlierPIValue'] ?? 0).toDouble(),
      totalAllowedQty: (json['totalAllowedQty'] ?? 0).toDouble(),
      totalProjectedAmount: (json['totalProjectedAmount'] ?? 0).toDouble(),
      cost: (json['cost'] ?? 0).toDouble(),
      status: json['status'] ?? '',
      um: json['um'] ?? '',
      orderNo: _parseOrderNo(json['orderNo']),
      unorderNo: _parseOrderNo(json['unorderNo']),
      submittedOrderNos: _parseOrderNo(json['submittedOrderNos']),
      perPcsValue: (json['perPcsValue'] ?? 0).toDouble(),

      itemsubmitdate: json['itemsubmitdate'] ?? '',
      target: json['target'],
      ceoComment: json['ceoComment'],
      comment: json['comment'] ?? '',
      ceoUserName: json['ceoUserName'] ?? '',
      approvedPrice: (json['approvedPrice'] ?? 0).toDouble(),
      auditsubmitDate: json['auditsubmitDate'] ?? '',
      ceoapproveDate: json['ceoapproveDate'] ?? '',
      auditsendBackDate: json['auditsendBackDate'] ?? '',
      ceosendBackDate: json['ceosendBackDate'] ?? '',
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'usn': usn,
        'itemType': itemType,
        'itemThumbnailPath': itemThumbnailPath,
        'itemThumbnailName': itemThumbnailName,
        'description': description,
        'source': source,
        'yy': yy,
        'wastage': wastage,
        'price': price,
        'total': total,
        'field7': field7,
        'field8': field8,
        'field9': field9,
        'field10': field10,
        'field11': field11,
        'field12': field12,
        'field13': field13,
        'field14': field14,
        'totalReq': totalReq,
        'sumTotalReq': sumTotalReq,
        'perPcsValue': perPcsValue,
        'totalProjectedAmount': totalProjectedAmount,
        'cost': cost,
        'status': status,
        'um': um,
        'orderNo': orderNo,
        'submittedOrderNos': submittedOrderNos,
        'unorderNo': unorderNo,
        'totalPiPrice': totalPiPrice,
        'totalPiQty': totalPiQty,
        'totalPiValue': totalPiValue,
        'totalPiPriceArr': totalPiPriceArr,
        'totalPiQtyArr': totalPiQtyArr,
        'totalPiValueArr': totalPiValueArr,
        'piItem': piItem,
        'piUM': piUM,
        'totalMultiPiValue': totalMultiPiValue,
        'excessShort': excessShort,
        'excessShortValue': excessShortValue,
        'earlierPIQty': earlierPIQty,
        'earlierPIValue': earlierPIValue,
        'totalAllowedQty': totalAllowedQty,
        'itemsubmitdate': itemsubmitdate,
        'target': target,
        'ceoComment': ceoComment,
        'comment': comment,
        'ceoUserName':ceoUserName,
        'approvedPrice': approvedPrice,
        'auditsubmitDate': auditsubmitDate,
        'ceoapproveDate': ceoapproveDate,
        'auditsendBackDate': auditsendBackDate,
        'ceosendBackDate': ceosendBackDate,
      };

  MiscellaneousModel copyWith({
    int? id,
    String? usn,
    String? itemType,
    String? itemThumbnailPath,
    String? itemThumbnailName,
    String? description,
    String? source,
    double? yy,
    double? price,
    double? total,
    double? wastage,
    String? field7,
    String? field8,
    String? field9,
    String? field10,
    String? field11,
    String? field12,
    String? field13,
    String? field14,
    double? totalReq,
    double? sumTotalReq,
    double? totalProjectedAmount,
    double? cost,
    String? status,
    String? um,
    List<List<String>>? orderNo,
    List<List<String>>? submittedOrderNos,
    List<List<String>>? unorderNo,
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
    String? itemsubmitdate,
    String? target,
    String? ceoComment,
    String? comment,
    String? ceoUserName,
    double? perPcsValue,
    double? approvedPrice,
    String? auditsubmitDate,
    String? ceoapproveDate,
    String? auditsendBackDate,
    String? ceosendBackDate,
  }) {
    return MiscellaneousModel(
      id: id ?? this.id,
      usn: usn ?? this.usn,
      itemType: itemType ?? this.itemType,
      itemThumbnailPath: itemThumbnailPath ?? this.itemThumbnailPath,
      itemThumbnailName: itemThumbnailName ?? this.itemThumbnailName,
      description: description ?? this.description,
      source: source ?? this.source,
      yy: yy ?? this.yy,
      wastage: wastage ?? this.wastage,
      price: price ?? this.price,
      total: total ?? this.total,
      field7: field7 ?? this.field7,
      field8: field8 ?? this.field8,
      field9: field9 ?? this.field9,
      field10: field10 ?? this.field10,
      field11: field11 ?? this.field11,
      field12: field12 ?? this.field12,
      field13: field13 ?? this.field13,
      field14: field14 ?? this.field14,
      totalReq: totalReq ?? this.totalReq,
      sumTotalReq: sumTotalReq ?? this.sumTotalReq,
      totalProjectedAmount: totalProjectedAmount ?? this.totalProjectedAmount,
      cost: cost ?? this.cost,
      status: status ?? this.status,
      um: um ?? this.um,
      totalPiPrice: totalPiPrice ?? this.totalPiPrice,
      totalPiQty: totalPiQty ?? this.totalPiQty,
      totalPiValue: totalPiValue ?? this.totalPiValue,
      totalPiPriceArr: totalPiPriceArr ?? this.totalPiPriceArr,
      totalPiQtyArr: totalPiQtyArr ?? this.totalPiQtyArr,
      totalPiValueArr: totalPiValueArr ?? this.totalPiValueArr,
      piItem: piItem ?? this.piItem,
      piUM: piUM ?? this.piUM,
      totalMultiPiValue: totalMultiPiValue ?? this.totalMultiPiValue,
      excessShort: excessShort ?? this.excessShort,
      excessShortValue: excessShortValue ?? this.excessShortValue,
      earlierPIQty: earlierPIQty ?? this.earlierPIQty,
      earlierPIValue: earlierPIValue ?? this.earlierPIValue,
      totalAllowedQty: totalAllowedQty ?? this.totalAllowedQty,
      itemsubmitdate: itemsubmitdate ?? this.itemsubmitdate,
      target: target ?? this.target,
      ceoComment: ceoComment ?? this.ceoComment,
      comment: comment ?? this.comment,
      ceoUserName: ceoUserName ?? this.ceoUserName,
      approvedPrice: approvedPrice ?? this.approvedPrice,
      perPcsValue: perPcsValue ?? this.perPcsValue,
      orderNo: orderNo ?? this.orderNo,
      submittedOrderNos: submittedOrderNos ?? this.submittedOrderNos,
      unorderNo: unorderNo ?? this.unorderNo,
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

  //Static unique short ID generator (moved inside)
  static String generateMisUSN(int? id, {int length = 6}) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random.secure();
    final shortId =
        List.generate(length, (index) => chars[rand.nextInt(chars.length)])
            .join();
    return 'S${id ?? 0}-$shortId';
  }
}
