import 'package:texora_equation/texora_equation.dart' as eq;

import '../model/cost_sheet/cost_sheet_model.dart';
import '../model/efficiency/efficiency_other.dart';
import '../model/efficiency/efficiency_req_model.dart';
import '../models/learning_efficiency_model.dart';
import '../models/production_costing_model.dart';

class FeasibilityInput {
  final double smv;
  final double totalMC;
  final double totalHelper;
  final int qty;
  final int pack;
  final int plannedLine;
  final double additionalEff;
  final double cm;

  const FeasibilityInput({
    required this.smv,
    required this.totalMC,
    this.totalHelper = 0,
    required this.qty,
    required this.pack,
    required this.plannedLine,
    this.additionalEff = 0,
    required this.cm,
  });

  factory FeasibilityInput.fromOrderCostSheet(
    OrderCostSheet data, {
    double additionalEff = 0,
    List<OperationalBreakdownLine>? itemSets,
    int? pack,
  }) {
    final sheet = data.costSheet;
    final breakdown = [
      for (final row
          in itemSets ?? sheet?.itemSets ?? const <OperationalBreakdownLine>[])
        if (!row.revision) row,
    ];
    final order = data.orderBook;
    final hasSavedCm = sheet != null && sheet.financials.containsKey('cm');
    final packSize = pack ?? sheet?.pack ?? 0;
    // The sheet's CM is per pack (FOB is per pack); the report works in
    // pieces (Total Quantity = qty × pack), so Projected CM is per piece.
    final packCm = hasSavedCm ? sheet.financial('cm') : order.cm;

    return FeasibilityInput(
      smv: breakdown.isNotEmpty
          ? breakdown.fold(0.0, (sum, r) => sum + r.smv)
          : order.smv,
      totalMC: breakdown.fold(0.0, (sum, r) => sum + r.mcPerLine),
      totalHelper: breakdown.fold(0.0, (sum, r) => sum + r.helperPerLine),
      qty: data.orderQty > 0 ? data.orderQty : (sheet?.qty ?? 0),
      pack: packSize,
      plannedLine: order.planedLine,
      additionalEff: additionalEff,
      cm: packSize > 0 ? packCm / packSize : packCm,
    );
  }
}

// ---- texora_equation adapters for the v2 models --------------------------

final eq.CostSheetAdapter<FeasibilityInput> feasibilityInputAdapter =
    eq.CostSheetAdapter<FeasibilityInput>(
  fob: (p) => 0,
  qty: (p) => p.qty,
  pack: (p) => p.pack,
  plannedLine: (p) => p.plannedLine,
  smv: (p) => p.smv,
  totalMC: (p) => p.totalMC,
  commercial: (p) => 0,
  buying: (p) => 0,
  additionalEff: (p) => p.additionalEff,
  cm: (p) => p.cm,
);

final eq.EfficiencyAdapter<EfficiencyReqModel> efficiencyReqAdapter =
    eq.EfficiencyAdapter<EfficiencyReqModel>(
  minSMV: (e) => e.minSMV,
  maxSMV: (e) => e.maxSMV,
  dailyValues: (e) => e.dailyValues,
);

final eq.ChangeAdapter<EfficiencyOther> changeAdapter = eq.ChangeAdapter<EfficiencyOther>(
  dollarRate: (c) => c.dollarRate,
  prodCostMachinePerMonth: (c) => c.prodCostMachinePerMonth,
  workDayMonth: (c) => c.workDayMonth,
  workHrsDay: (c) => c.workHrsDay,
);

// ---- report ---------------------------------------------------------------
class FeasibilityReport {
  final FeasibilityInput input;

  /// The order-calculation input map (v1 keys: smvValue, machineValue,
  /// helper, totalQty, planLine, dollarRate, …).
  final Map<String, dynamic> orderInput;
  final eq.FeasibilityResult result;

  const FeasibilityReport._(this.input, this.orderInput, this.result);

  factory FeasibilityReport.calculate({
    required FeasibilityInput input,
    required List<EfficiencyReqModel> efficiencies,
    required List<EfficiencyOther> changes,
  }) {
    final orderInput = eq.buildOrderCalculationInput<FeasibilityInput,
        EfficiencyReqModel, EfficiencyOther>(
      product: input,
      productAdapter: feasibilityInputAdapter,
      efficiencyReqs: efficiencies,
      efficiencyAdapter: efficiencyReqAdapter,
      changeReqs: changes,
      changeAdapter: changeAdapter,
    );
    // Helper comes from the cost sheet's Operational Breakdown (Helper/Line).
    if (input.totalHelper > 0) {
      orderInput['helper'] = eq.safeDouble(input.totalHelper);
    }
    final result = eq.FeasibilityCalculator.calculate(
      smvValue: orderInput['smvValue'],
      machineValue: orderInput['machineValue'],
      helper: orderInput['helper'],
      totalQty: orderInput['totalQty'],
      planLine: orderInput['planLine'],
      dailyValues: List<int>.from(orderInput['dailyValues']),
      additionalEff: orderInput['additionalEff'],
      dollarRate: orderInput['dollarRate'],
      prodCostPerMonth: orderInput['prodCostPerMonth'],
      workDaysInMonth: orderInput['workDaysInMonth'],
      workhrsDay: orderInput['workhrsDay'],
      projectedCM: orderInput['projectedCM'],
    );
    return FeasibilityReport._(input, orderInput, result);
  }

  int get totalQty => orderInput['totalQty'] as int;
  double get machine => orderInput['machineValue'] as double;
  double get helper => orderInput['helper'] as double;
  double get reqSmv => orderInput['smvValue'] as double;
  double get dollarRate => orderInput['dollarRate'] as double;
  double get workHrsDay => orderInput['workhrsDay'] as double;
  double get workDaysInMonth => orderInput['workDaysInMonth'] as double;
  double get prodCostPerMonth => orderInput['prodCostPerMonth'] as double;

  /// Days the learning-curve table takes to sew the order on each line —
  /// its "Days" total, and the cost sheet's Required Day.
  double get productionDays => result.days.length.toDouble();

  bool get hasMatchingEfficiency =>
      (orderInput['matchedEff'] as EfficiencyReqModel?) != null;

  double get prodDaysIncludingSetup =>
      eq.safeDouble(totalQty / result.avrprodDay + result.concernStyle);

  List<ProductionCostingRow> productionCostingRows() {
    final r = result;
    String f2(double v) => v.toStringAsFixed(2);
    String usd(double v) => '\$${v.toStringAsFixed(2)}';
    var sl = 0;
    ProductionCostingRow row(String parameter, String unit, String value,
            {RowEmphasis emphasis = RowEmphasis.none}) =>
        ProductionCostingRow(
          slNo: ++sl,
          parameter: parameter,
          unit: unit,
          budgeted: value,
          target: '-',
          actual: '-',
          emphasis: emphasis,
        );

    return [
      row('Total Quantity For Related Style', 'Pcs.', '$totalQty'),
      row('No. of Machine Required Per Line', 'No.', f2(machine)),
      row('No. of Helper Required Per Line', 'No.', f2(helper)),
      row('Required SMV for this style', 'Min.', f2(reqSmv)),
      row('Anticipated Efficiency Target  %', '%', '${f2(r.updateeff)}%'),
      row('Anticipated Production Per Hour', 'Pcs/hr', f2(r.prodPerHr)),
      row('Total Working Hours In a Day', 'Hr.', f2(workHrsDay)),
      row('Average Production Per Day', 'Pcs/day', r.avrprodDay.toStringAsFixed(0)),
      row('Total Working Days in Month', 'Days', f2(workDaysInMonth)),
      row('Total Production Cost Per Machine Per Month', 'Tk.', f2(prodCostPerMonth)),
      row('Per Day Machine Cost', 'Tk.', f2(r.dayMachineCost)),
      row('Cost Per Minute In Tk.', 'Tk/min', f2(r.costMintk)),
      row('Cost Per Minute In Dollar', 'USD', f2(r.costMindollar)),
      row('Per Day Line Cost Based On The No. of Machine Used', 'Tk.',
          f2(r.dayLineCostMachineUse)),
      row('Set Up Time For The Concern Style', 'Days', f2(r.concernStyle)),
      row('Set Up Time Cost For The Concern Style Based On No. of Machine Used & Required Days',
          'Tk.', f2(r.concernSetupCost)),
      row('Total Production Days Required For The Concern Style Including Set Up Time',
          'Days', f2(prodDaysIncludingSetup)),
      row('Total Production Cost Incurred For This Style', 'Tk.', f2(r.totalProdCost)),
      row('Per Piece Projected Unit Cost', 'Tk./pc', f2(r.perPieceCost)),
      row('Break-even CM', 'Dollar', usd(r.breakevenCM)),
      row('Required CM for this style', 'Dollar', usd(r.reqCM),
          emphasis: r.reqCM > input.cm ? RowEmphasis.warning : RowEmphasis.none),
      row('Projected CM', 'Dollar', usd(input.cm)),
      row('Anticipated Profit & Loss per pc', 'Dollar', usd(r.profitLoss),
          emphasis: r.profitLoss < 0 ? RowEmphasis.alert : RowEmphasis.none),
      // Same value as the cost sheet's product-details "Line (Budget)".
      row('Line (Budget)', 'No.', '${input.plannedLine}'),
    ];
  }

  /// Day-by-day Learning Efficiency rows. Same display rule as v1's
  /// FeasibilityTable: set-up loss shows 0 when utilized hour > 10.
  List<LearningEfficiencyRow> learningEfficiencyRows() => [
        for (final d in result.days)
          LearningEfficiencyRow(
            day: d.days,
            days: d.days.toDouble(),
            targetEffPercent: d.targetEff,
            productionPerDay: d.productionDay.toDouble(),
            setUpLossHour: d.utilizedhr > 10 ? 0 : d.setupLosshr,
            utilizedHour: d.utilizedhr,
          ),
      ];

  /// Total row, as v1's FeasibilityTable: set-up loss sums only days whose
  /// utilized hour ≤ 10.
  LearningEfficiencyRow learningEfficiencyTotal() => LearningEfficiencyRow(
        days: productionDays,
        targetEffPercent: result.days.isEmpty ? 0 : result.avgEff,
        productionPerDay: result.totalProductionDay,
        setUpLossHour: result.days
            .where((d) => d.utilizedhr <= 10)
            .fold(0.0, (sum, d) => sum + d.setupLosshr),
        utilizedHour: result.totalUtilized,
        isTotal: true,
      );
}
