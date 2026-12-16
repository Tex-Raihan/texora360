import '../status/statusmap.dart';
import 'order_projection_json_helpers.dart';
import 'order_projection_record_meta_model.dart';

/// Values accepted by backend2/models.OrderProjection.OrderType.
enum OrderProjectionType {
  newOrder('new_order', 'New Order'),
  repeatOrder('repeat_order', 'Repeat Order'),
  devToConvertCosting('dev_to_convert_costing', 'Development to Costing');

  final String value;
  final String label;
  const OrderProjectionType(this.value, this.label);

  factory OrderProjectionType.fromJson(dynamic value) => values.firstWhere(
    (item) => item.value == value,
    orElse: () => OrderProjectionType.newOrder,
  );
}

enum OrderProjectionRecordType {
  projection('projection'),
  capacity('capacity');

  final String value;
  const OrderProjectionRecordType(this.value);

  factory OrderProjectionRecordType.fromJson(dynamic value) =>
      values.firstWhere(
        (item) => item.value == value,
        orElse: () => OrderProjectionRecordType.projection,
      );
}

/// Values accepted by backend2/models.OrderProjection.OrderStatus; the
/// codes are statusMap's (2710–2730).
enum OrderProjectionStatus {
  dropped(orderProjectionDroppedStatus, 'Dropped'),
  inDiscussion(orderProjectionInDiscussionStatus, 'In Discussion'),
  awaitingPo(orderProjectionAwaitingPoStatus, 'Awaiting PO');

  final String value;
  final String label;
  const OrderProjectionStatus(this.value, this.label);

  factory OrderProjectionStatus.fromJson(dynamic value) => values.firstWhere(
    (item) => item.value == value,
    orElse: () => OrderProjectionStatus.inDiscussion,
  );
}

/// Full frontend representation of backend2/models.OrderProjection.
class OrderProjection {
  final OrderProjectionRecordMeta meta;
  final OrderProjectionRecordType recordType;
  final String projectionNumber;
  final int buyerId;
  final String buyerName;
  final String brand;
  /// The buyer's brand row (buyer_brands.id). The server checks it against
  /// the buyer and keeps [brand] in step with it (#1851).
  final int? brandId;
  final String style;
  final String product;
  final String itemDescription;
  final String factory;
  final OrderProjectionType orderType;
  final OrderProjectionStatus orderStatus;
  final bool isCancelled;
  final String actionStatus;
  final int orderQty;
  final String pcdDate;
  final String deliveryDate;
  final double fob;
  final double cm;
  final double smv;
  final double epm;
  final int productivity;
  final double machineEarning;

  // UI terminology aliases for the established backend wire fields.
  String get productionMonth => pcdDate;
  String get shipDate => deliveryDate;

  const OrderProjection({
    this.meta = const OrderProjectionRecordMeta(),
    this.recordType = OrderProjectionRecordType.projection,
    this.projectionNumber = '',
    this.buyerId = 0,
    this.buyerName = '',
    this.brand = '',
    this.brandId,
    this.style = '',
    this.product = '',
    this.itemDescription = '',
    this.factory = '',
    this.orderType = OrderProjectionType.newOrder,
    this.orderStatus = OrderProjectionStatus.inDiscussion,
    this.isCancelled = false,
    this.actionStatus = '',
    this.orderQty = 0,
    this.pcdDate = '',
    this.deliveryDate = '',
    this.fob = 0,
    this.cm = 0,
    this.smv = 0,
    this.epm = 0,
    this.productivity = 0,
    this.machineEarning = 0,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  factory OrderProjection.blank() => const OrderProjection();

  factory OrderProjection.fromJson(Map<String, dynamic> json) =>
      OrderProjection(
        meta: OrderProjectionRecordMeta.fromJson(json),
        recordType: OrderProjectionRecordType.fromJson(json['type']),
        projectionNumber: json['projectionNumber'] as String? ?? '',
        buyerId: orderProjectionIntFrom(json['buyerId']),
        buyerName: json['buyerName'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        brandId: json['brandId'] == null
            ? null
            : orderProjectionIntFrom(json['brandId']),
        style: json['style'] as String? ?? '',
        product: json['product'] as String? ?? '',
        itemDescription: json['itemDescription'] as String? ?? '',
        factory: json['factory'] as String? ?? '',
        orderType: OrderProjectionType.fromJson(json['orderType']),
        orderStatus: OrderProjectionStatus.fromJson(json['orderStatus']),
        isCancelled: json['isCancelled'] as bool? ?? false,
        actionStatus: json['actionStatus'] as String? ?? '',
        orderQty: orderProjectionIntFrom(json['orderQty']),
        pcdDate: json['pcdDate'] as String? ?? '',
        deliveryDate: json['deliveryDate'] as String? ?? '',
        fob: orderProjectionDoubleFrom(json['fob']),
        cm: orderProjectionDoubleFrom(json['cm']),
        smv: orderProjectionDoubleFrom(json['smv']),
        epm: orderProjectionDoubleFrom(json['epm']),
        productivity: orderProjectionIntFrom(json['productivity']),
        machineEarning: orderProjectionDoubleFrom(json['machineEarning']),
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'type': recordType.value,
    'projectionNumber': projectionNumber,
    'buyerId': buyerId,
    'buyerName': buyerName,
    'brand': brand,
    'brandId': brandId,
    'style': style,
    'product': product,
    'itemDescription': itemDescription,
    'factory': factory,
    'orderType': orderType.value,
    'orderStatus': orderStatus.value,
    'isCancelled': isCancelled,
    'actionStatus': actionStatus,
    'orderQty': orderQty,
    'pcdDate': pcdDate,
    'deliveryDate': deliveryDate,
    'fob': fob,
    'cm': cm,
    'smv': smv,
    'epm': epm,
    'productivity': productivity,
    'machineEarning': machineEarning,
  };

  OrderProjection copyWith({
    OrderProjectionRecordMeta? meta,
    OrderProjectionRecordType? recordType,
    String? projectionNumber,
    int? buyerId,
    String? buyerName,
    String? brand,
    int? brandId,
    String? style,
    String? product,
    String? itemDescription,
    String? factory,
    OrderProjectionType? orderType,
    OrderProjectionStatus? orderStatus,
    bool? isCancelled,
    String? actionStatus,
    int? orderQty,
    String? pcdDate,
    String? deliveryDate,
    double? fob,
    double? cm,
    double? smv,
    double? epm,
    int? productivity,
    double? machineEarning,
  }) => OrderProjection(
    meta: meta ?? this.meta,
    recordType: recordType ?? this.recordType,
    projectionNumber: projectionNumber ?? this.projectionNumber,
    buyerId: buyerId ?? this.buyerId,
    buyerName: buyerName ?? this.buyerName,
    brand: brand ?? this.brand,
    brandId: brandId ?? this.brandId,
    style: style ?? this.style,
    product: product ?? this.product,
    itemDescription: itemDescription ?? this.itemDescription,
    factory: factory ?? this.factory,
    orderType: orderType ?? this.orderType,
    orderStatus: orderStatus ?? this.orderStatus,
    isCancelled: isCancelled ?? this.isCancelled,
    actionStatus: actionStatus ?? this.actionStatus,
    orderQty: orderQty ?? this.orderQty,
    pcdDate: pcdDate ?? this.pcdDate,
    deliveryDate: deliveryDate ?? this.deliveryDate,
    fob: fob ?? this.fob,
    cm: cm ?? this.cm,
    smv: smv ?? this.smv,
    epm: epm ?? this.epm,
    productivity: productivity ?? this.productivity,
    machineEarning: machineEarning ?? this.machineEarning,
  );
}

/// Structured 422 field error returned by backend2's validator.
class OrderProjectionFieldError {
  final String field;
  final String tag;
  final String message;

  const OrderProjectionFieldError({
    required this.field,
    required this.tag,
    required this.message,
  });

  factory OrderProjectionFieldError.fromJson(Map<String, dynamic> json) =>
      OrderProjectionFieldError(
        field: json['field'] as String? ?? '',
        tag: json['tag'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'field': field,
    'tag': tag,
    'message': message,
  };

  @override
  String toString() => message.isNotEmpty ? message : '$field: $tag';
}
