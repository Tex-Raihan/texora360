import 'dart:math';
import '../core/base_model.dart';

class TremItem extends BaseModel<TremItem> {
  @override
  String get modelKey => 'Trim';

  @override
  String get apiEndpoint => 'trims';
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
  final String status;
  String target;
  String ceoComment;
  String comment;
  final String? ceoUserName;
  final double totalReq;
  final double sumTotalReq;
  final double totalProjectedAmount;
  final double cost;
  final double totalPiPrice;
  final double totalPiQty;
  final double totalPiValue;
    final List<double> totalPiPriceArr;
  final List<double> totalPiQtyArr;
  final List<double> totalPiValueArr;
  final String? piItem;
  final String piUM;
  final double totalMultiPiValue;
  final double excessShort;
  final double? excessShortValue;
  final double earlierPIQty;
  final double earlierPIValue;
  final double totalAllowedQty;
  final String itemsubmitdate;
  final double? approvedPrice;
  final double perPcsValue;
  List<List<String>>? orderNo;
  List<List<String>>? submittedOrderNos;
  List<List<String>>? unorderNo;
  final String auditsubmitDate;
  final String ceoapproveDate;
  final String auditsendBackDate;
  final String ceosendBackDate;

  TremItem({
    super.id,
    super.userId,
    super.localId,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.isEdited = false,
    super.visibility = true,
    super.endpoint = 'trims',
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
    this.status = '',
    this.target = '',
    this.ceoComment = '',
    this.comment = '',
    this.ceoUserName = '',
    this.totalReq = 0,
    this.sumTotalReq = 0,
    this.totalProjectedAmount = 0,
    this.cost = 0,
    this.totalPiPrice = 0,
    this.totalPiQty = 0,
    this.totalPiValue = 0,
      this.totalPiPriceArr = const [],
    this.totalPiQtyArr = const [],
    this.totalPiValueArr = const [],
    this.piItem,
    this.piUM = '',
    this.totalMultiPiValue = 0,
    this.perPcsValue = 0,
    this.orderNo = const [[]],
    this.submittedOrderNos = const [[]],
    this.unorderNo = const [[]],
    this.itemsubmitdate ='',
    this.approvedPrice = 0,
    this.excessShort = 0,
    this.excessShortValue = 0,
    this.earlierPIQty = 0,
    this.earlierPIValue = 0,
    this.totalAllowedQty = 0,
    this.auditsubmitDate = '',
    this.ceoapproveDate = '',
    this.auditsendBackDate = '',
    this.ceosendBackDate = '',
  }) : usn = usn ?? generateTrimUSN(id);

  @override
  TremItem fromJson(Map<String, dynamic> json, {int? id}) {
    return TremItem(
      id: json['id'],
      userId: json['userId'] ?? '',
      visibility: json['visibility'] ?? true,
      usn: json['usn'] ?? generateTrimUSN(id),
      imagePath: json['imagePath'] ?? '',
      itemThumbnailPath: json['itemThumbnailPath'] ?? '',
      itemThumbnailName: json['itemThumbnailName'] ?? '',
      item: json['item'] ?? '',
      description: json['description'] ?? '',
      source: json['source'] ?? '',
      gsm: json['gsm'] ?? '',
      yy: json['yy'] ?? 0,
      um: json['um'] ?? '',
      wastage: json['wastage'] ?? 0,
      price: json['price'] ?? 0,
      total: json['total'] ?? 0,
      totalReq: json['totalReq'] ?? 0,
      sumTotalReq: json['sumTotalReq'] ?? 0,
      totalProjectedAmount: json['totalProjectedAmount'] ?? 0,
      cost: json['cost'] ?? 0,
      status: json['status'] ?? '',
      target: json['target'] ?? '',
      ceoComment: json['ceoComment'] ?? '',
      comment: json['comment'] ?? '',
      ceoUserName: json['ceoUserName'] ?? '',
      totalPiPrice: json['totalPiPrice'] ?? 0,
      totalPiQty: json['totalPiQty'] ?? 0,
      totalPiValue: json['totalPiValue'] ?? 0,
      totalPiPriceArr: _parseDoubleList(json['totalPiPriceArr']),
      totalPiQtyArr: _parseDoubleList(json['totalPiQtyArr']),
      totalPiValueArr: _parseDoubleList(json['totalPiValueArr']),
      piItem: json['piItem'],
      piUM: json['piUM'] ?? '',
      totalMultiPiValue: json['totalMultiPiValue'] ?? 0,
      excessShort: json['excessShort'] ?? 0,
      excessShortValue: json['excessShortValue'] ?? 0,
      earlierPIQty: json['earlierPIQty'] ?? 0,
      earlierPIValue: json['earlierPIValue'] ?? 0,
      orderNo: _parseOrderNo(json['orderNo']),
      submittedOrderNos: _parseOrderNo(json['submittedOrderNos']),
      totalAllowedQty: json['totalAllowedQty'] ?? 0,
      unorderNo: _parseOrderNo(json['unorderNo']),
      perPcsValue: json['perPcsValue'] ?? 0,
      itemsubmitdate: json['itemsubmitdate'],
      approvedPrice: json['approvedPrice'] ?? 0,
      auditsubmitDate: json['auditsubmitDate'] ?? '',
      ceoapproveDate: json['ceoapproveDate'] ?? '',
      auditsendBackDate: json['auditsendBackDate'] ?? '',
      ceosendBackDate: json['ceosendBackDate'] ?? '',
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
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
      'status': status,
      'target': target,
      'ceoComment': ceoComment,
      'comment': comment,
      'ceoUserName':ceoUserName,
      'totalReq': totalReq,
      'sumTotalReq': sumTotalReq,
      'totalProjectedAmount': totalProjectedAmount,
      'cost': cost,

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
      'ceosendBackDate' : ceosendBackDate,
    };
  }

  TremItem copyWith({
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
    String? status,
    String? target,
    String? ceoComment,
    String? comment,
    String? ceoUserName,
    double? totalReq,
    double? sumTotalReq,
    double? totalProjectedAmount,
    double? cost,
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
    List<List<String>>? orderNo,
    List<List<String>>? submittedOrderNos,
    List<List<String>>? unorderNo,
    double? perPcsValue,
    String? itemsubmitdate,
    double? approvedPrice,
    double? singleUnitPrice,
    String? auditsubmitDate,
    String? ceoapproveDate,
    String? auditsendBackDate,
    String? ceosendBackDate,
  }) {
    return TremItem(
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
      status: status ?? this.status,
      target: target ?? this.target,
      ceoComment: ceoComment ?? this.ceoComment,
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
      excessShort: excessShort ?? this.excessShort,
      excessShortValue: excessShortValue ?? this.excessShortValue,
      earlierPIQty: earlierPIQty ?? this.earlierPIQty,
      earlierPIValue: earlierPIValue ?? this.earlierPIValue,
      totalAllowedQty: totalAllowedQty ?? this.totalAllowedQty,
      itemsubmitdate: itemsubmitdate ?? this.itemsubmitdate,
      approvedPrice: approvedPrice ?? this.approvedPrice,
      perPcsValue: perPcsValue ?? this.perPcsValue,
      submittedOrderNos: submittedOrderNos ?? this.submittedOrderNos,
      orderNo: orderNo ?? this.orderNo,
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

  // ✅ Static helper function to generate a short, unique ID
  static String generateTrimUSN(int? id, {int length = 6}) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random.secure();
    final shortId =
        List.generate(length, (index) => chars[rand.nextInt(chars.length)])
            .join();
    return 'T${id ?? 0}-$shortId';
  }
}
