import 'package:flutter/material.dart';

/// Visual emphasis for a [ProductionCostingRow] — [none] renders in the
/// default text color, [alert] renders every cell in the row (label +
/// all three value columns) in red, [warning] renders only the value
/// columns in amber/orange while the label stays default.
enum RowEmphasis { none, alert, warning }

/// One row of the Production & Costing Parameters table.
class ProductionCostingRow {
  final int slNo;
  final String parameter;
  final String unit;
  final String budgeted;
  final String target;
  final String actual;
  final RowEmphasis emphasis;

  const ProductionCostingRow({
    required this.slNo,
    required this.parameter,
    required this.unit,
    required this.budgeted,
    required this.target,
    required this.actual,
    this.emphasis = RowEmphasis.none,
  });
}