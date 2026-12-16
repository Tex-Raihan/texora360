import 'order_projection_json_helpers.dart';
import 'order_projection_model.dart';

/// List-row shape returned by backend2/dto.OrderProjectionSummaryDTO.
class OrderProjectionSummary {
  final int id;

  /// Optimistic-concurrency version as loaded; send it back with an edit or
  /// delete so a change someone else saved meanwhile is detected.
  final int version;
  final OrderProjectionRecordType recordType;
  final String projectionNumber;
  final int buyerId;
  final String buyerName;
  final String brand;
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

  // The backend keeps its established pcdDate/deliveryDate wire keys. These
  // aliases expose the names used by the Add Projection design and table.
  String get productionMonth => pcdDate;
  String get shipDate => deliveryDate;

  const OrderProjectionSummary({
    required this.id,
    this.version = 1,
    this.recordType = OrderProjectionRecordType.projection,
    this.projectionNumber = '',
    this.buyerId = 0,
    this.buyerName = '',
    this.brand = '',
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

  factory OrderProjectionSummary.fromJson(Map<String, dynamic> json) =>
      OrderProjectionSummary(
        id: orderProjectionIntFrom(json['id']),
        version: orderProjectionIntFrom(json['version']) < 1
            ? 1
            : orderProjectionIntFrom(json['version']),
        recordType: OrderProjectionRecordType.fromJson(json['type']),
        projectionNumber: json['projectionNumber'] as String? ?? '',
        buyerId: orderProjectionIntFrom(json['buyerId']),
        buyerName: json['buyerName'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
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
    'id': id,
    'type': recordType.value,
    'projectionNumber': projectionNumber,
    'buyerId': buyerId,
    'buyerName': buyerName,
    'brand': brand,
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
}
