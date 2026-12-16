/// One row of a cost-category breakdown table (Fabric / Stitching Trims /
/// Finishing & Packing Trims / Value Addition / Other Charge) — the same
/// shape is reused across all of them; only the column captions differ per
/// section.
class CostLineItemRow {
  final String usnCode;
  final String itemName;
  final String source;
  final String wastage;
  final String quantity;
  final String price;
  final String value;
  final String plValue;

  const CostLineItemRow({
    required this.usnCode,
    required this.itemName,
    required this.source,
    required this.wastage,
    required this.quantity,
    required this.price,
    required this.value,
    required this.plValue,
  });
}

/// One row of the Supplementary / Upcharge tables.
class SupplementaryItemRow {
  final String usnCode;
  final String itemName;
  final String source;
  final String reason;
  final String quantity;
  final String price;
  final String value;

  const SupplementaryItemRow({
    required this.usnCode,
    required this.itemName,
    required this.source,
    required this.reason,
    required this.quantity,
    required this.price,
    required this.value,
  });
}

/// One row of the Operational Breakdown table.
class OperationalBreakdownRow {
  final String usnCode;
  final String productCategory;
  final String productType;
  final String itemName;
  final String smv;
  final String mcPerLine;
  final String efficiency;
  final String requiredDay;
  final String avgProductionPerLine;
  final String epm;
  final String cm;
  final String revenuePerMc;

  const OperationalBreakdownRow({
    required this.usnCode,
    required this.productCategory,
    required this.productType,
    required this.itemName,
    required this.smv,
    required this.mcPerLine,
    required this.efficiency,
    required this.requiredDay,
    required this.avgProductionPerLine,
    required this.epm,
    required this.cm,
    required this.revenuePerMc,
  });
}

/// Visual emphasis for a [LineItemStat] — [none] renders as plain text,
/// [good] and [highlight] render as a small colored pill.
enum StatEmphasis { none, unitPrice, avgPrice, quantity, totalCost, good, highlight }

/// One "label: value" summary figure shown inline in a line-item section's
/// header, e.g. "Single Unit Price: $2.04".
class LineItemStat {
  final String label;
  final String value;
  final StatEmphasis emphasis;

  const LineItemStat(this.label, this.value, {this.emphasis = StatEmphasis.none});
}

/// One label/value line in a [PhaseComparison] card; [isAlert] renders the
/// value in the "below target" warning tone.
class PhaseStatRow {
  final String label;
  final String value;
  final bool isAlert;

  const PhaseStatRow(this.label, this.value, {this.isAlert = false});
}

/// One "Phase N" column of the Phase-wise Costing Comparison table.
class PhaseComparison {
  final String title;
  final List<PhaseStatRow> rows;

  const PhaseComparison({required this.title, required this.rows});
}
