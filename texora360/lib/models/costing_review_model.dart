enum BomResult { ok, check }

class OperationRow {
  final String sl;
  final String operation;
  final String machine;
  final String smv;
  final String target100;
  final String target55;

  const OperationRow({
    required this.sl,
    required this.operation,
    required this.machine,
    required this.smv,
    required this.target100,
    required this.target55,
  });
}

class BomRow {
  final String sl;
  final String item;
  final String unit;
  final String merchantConsumption;
  final String techPack;
  final String variance;
  final BomResult result;

  const BomRow({
    required this.sl,
    required this.item,
    required this.unit,
    required this.merchantConsumption,
    required this.techPack,
    required this.variance,
    required this.result,
  });
}

class CostingReviewData {
  // Style and order
  final String buyer;
  final String brand;
  final String style;
  final String product;
  final String orderQty;
  final String factory;
  final String shipDate;
  final String cmInCosting;
  final String efficiencyInCosting;
  final String merchantSmvSource;

  // SMV review
  final String merchantSmv;
  final String dataBankSmv;
  final String smvToUse;
  final List<String> styleRefOptions;
  final String cmMerchantSmv;
  final String cmIeSmv;
  final String lineOutputPerDay;
  final String efficiencyCheck;

  // Tables
  final List<OperationRow> operations;
  final String totalLabel;
  final String totalSmv;
  final String total100;
  final String total55;
  final List<BomRow> bom;

  const CostingReviewData({
    required this.buyer,
    required this.brand,
    required this.style,
    required this.product,
    required this.orderQty,
    required this.factory,
    required this.shipDate,
    required this.cmInCosting,
    required this.efficiencyInCosting,
    required this.merchantSmvSource,
    required this.merchantSmv,
    required this.dataBankSmv,
    required this.smvToUse,
    required this.styleRefOptions,
    required this.cmMerchantSmv,
    required this.cmIeSmv,
    required this.lineOutputPerDay,
    required this.efficiencyCheck,
    required this.operations,
    required this.totalLabel,
    required this.totalSmv,
    required this.total100,
    required this.total55,
    required this.bom,
  });
}