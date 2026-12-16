// Copy this file into a project (e.g. texora_merchant/lib/equation/merchant_equation_adapters.dart)
// and adjust the field names to that project's models.
//
// Usage:
//   final updated = recalculator.recalculate(product,
//       efficiencyReqs: effReqs, changeReqs: changeReqs);
//   await syncHelper.saveModel(model: updated, context: context);
import 'package:texora360/model/new_product.dart/costProductModel.dart';
import 'package:texora360/model/new_product.dart/efficiency_req_model.dart';
import 'package:texora360/model/product_item_model/change_model.dart';
import 'package:texora360/model/product_item_model/fabric_model.dart';
import 'package:texora360/model/product_item_model/m_model.dart';
import 'package:texora360/model/product_item_model/other_model.dart';
import 'package:texora360/model/product_item_model/packing_model.dart';
import 'package:texora360/model/product_item_model/trim_model.dart';
import 'package:texora360/model/setModel.dart';
import 'package:texora_equation/texora_equation.dart' as eq;

final fabricAdapter = eq.MaterialAdapter<FabricItem>(
  yy: (i) => i.yy, price: (i) => i.price, wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq, totalProjectedAmount: (i) => i.totalProjectedAmount,
  cost: (i) => i.cost, totalPiValue: (i) => i.totalPiValue,
  applyResult: (i, r) => i.copyWith(totalReq: r.totalReq,
      totalProjectedAmount: r.totalProjectedAmount, cost: r.cost, perPcsValue: r.perPcsValue),
);
final trimAdapter = eq.MaterialAdapter<TremItem>(
  yy: (i) => i.yy, price: (i) => i.price, wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq, totalProjectedAmount: (i) => i.totalProjectedAmount,
  cost: (i) => i.cost, totalPiValue: (i) => i.totalPiValue,
  applyResult: (i, r) => i.copyWith(totalReq: r.totalReq,
      totalProjectedAmount: r.totalProjectedAmount, cost: r.cost),
);
final packingAdapter = eq.MaterialAdapter<PackingModel>(
  yy: (i) => i.yy, price: (i) => i.price, wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq, totalProjectedAmount: (i) => i.totalProjectedAmount,
  cost: (i) => i.cost, totalPiValue: (i) => i.totalPiValue,
  applyResult: (i, r) => i.copyWith(totalReq: r.totalReq,
      totalProjectedAmount: r.totalProjectedAmount, cost: r.cost),
);
final otherAdapter = eq.MaterialAdapter<OtherChargeModel>(
  yy: (i) => i.yy, price: (i) => i.price, wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq, totalProjectedAmount: (i) => i.totalProjectedAmount,
  cost: (i) => i.cost, totalPiValue: (i) => i.totalPiValue,
  applyResult: (i, r) => i.copyWith(totalReq: r.totalReq,
      totalProjectedAmount: r.totalProjectedAmount, cost: r.cost),
);
final misAdapter = eq.MaterialAdapter<MiscellaneousModel>(
  yy: (i) => i.yy, price: (i) => i.price, wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq, totalProjectedAmount: (i) => i.totalProjectedAmount,
  cost: (i) => i.cost, totalPiValue: (i) => i.totalPiValue,
  applyResult: (i, r) => i.copyWith(totalReq: r.totalReq,
      totalProjectedAmount: r.totalProjectedAmount, cost: r.cost),
);

final productAdapter = eq.CostSheetAdapter<CostProductModel>(
  fob: (p) => p.fob, qty: (p) => p.qty, pack: (p) => p.pack,
  plannedLine: (p) => p.plannedline, smv: (p) => p.smv, totalMC: (p) => p.totalMC,
  commercial: (p) => p.commercial, buying: (p) => p.buying,
  additionalEff: (p) => p.additionalEff, cm: (p) => p.cm,
  fabrics: eq.MaterialSection<CostProductModel, FabricItem>(
      read: (p) => p.fabrics, write: (p, l) => p.copyWith(fabrics: l), adapter: fabricAdapter),
  trims: eq.MaterialSection<CostProductModel, TremItem>(
      read: (p) => p.trims, write: (p, l) => p.copyWith(trims: l), adapter: trimAdapter),
  packing: eq.MaterialSection<CostProductModel, PackingModel>(
      read: (p) => p.packing, write: (p, l) => p.copyWith(packing: l), adapter: packingAdapter),
  other: eq.MaterialSection<CostProductModel, OtherChargeModel>(
      read: (p) => p.other, write: (p, l) => p.copyWith(other: l), adapter: otherAdapter),
  mis: eq.MaterialSection<CostProductModel, MiscellaneousModel>(
      read: (p) => p.mis, write: (p, l) => p.copyWith(mis: l), adapter: misAdapter),
  applyResult: (p, r) => p.copyWith(
    masterLc: r.masterLc, directCost: r.directCost, finance: r.finance,
    commision: r.commision, totalCost: r.totalCost, cm: r.cm, cmPercent: r.cmPercent,
    cmPercentPtwo: r.cmPercentPtwo, epm: r.epm, avgProduction: r.avgProduction,
    totalCmEarn: r.totalCmEarn, mcCost: r.mcCost, mcCostPtwo: r.mcCostPtwo,
    productionDays: r.productionDays, machineCost: r.machineCost,
    totalRawMat: r.totalRawMat, totalCommercial: r.totalCommercial,
    buyingComission: r.buyingComission, totalCmValue: r.totalCmValue,
    perPcsCm: r.perPcsCm, perDznCm: r.perDznCm,
    totalPiValueAll: r.totalPiValueAll, totalCmValuePtwo: r.totalCmValuePtwo,
    perPcsCmPtwo: r.perPcsCmPtwo, perDznCmPtwo: r.perDznCmPtwo,
    fSingleUnitPrice: r.fabric.singleUnitPrice, tSingleUnitPrice: r.trim.singleUnitPrice,
    pSingleUnitPrice: r.packing.singleUnitPrice, oSingleUnitPrice: r.other.singleUnitPrice,
    mSingleUnitPrice: r.mis.singleUnitPrice,
    fSumTotalProjectedAmount: r.fabric.totalProjectedSum,
    tSumTotalProjectedAmount: r.trim.totalProjectedSum,
    pSumTotalProjectedAmount: r.packing.totalProjectedSum,
    oSumTotalProjectedAmount: r.other.totalProjectedSum,
    mSumTotalProjectedAmount: r.mis.totalProjectedSum,
    fAvgMatPrice: r.fabric.avgMatPrice, pAvgMatPrice: r.packing.avgMatPrice,
    tAvgMatPrice: r.trim.avgMatPrice, mAvgMatPrice: r.mis.avgMatPrice,
    oAvgMatPrice: r.other.avgMatPrice,
    fTotalCost: r.fabric.totalCost, pTotalCost: r.packing.totalCost,
    tTotalCost: r.trim.totalCost, mTotalCost: r.mis.totalCost, oTotalCost: r.other.totalCost,
    fSumTotalReq: r.fabric.totalReq, pSumTotalReq: r.packing.totalReq,
    tSumTotalReq: r.trim.totalReq, mSumTotalReq: r.mis.totalReq, oSumTotalReq: r.other.totalReq,
    fTotalQty: r.fabric.totalReq, pTotalQty: r.packing.totalReq,
    tTotalQty: r.trim.totalReq, mTotalQty: r.mis.totalReq, oTotalQty: r.other.totalReq,
  ),
);

final efficiencyAdapter = eq.EfficiencyAdapter<EfficiencyReqModel>(
  minSMV: (e) => e.minSMV, maxSMV: (e) => e.maxSMV,
  dailyValues: (e) => [e.firstDay, e.secondDay, e.thirdDay, e.fourthDay, e.fifthDay,
      e.sixthDay, e.seventhDay, e.eightthDay, e.ninethDay, e.tenthDay],
);
final changeAdapter = eq.ChangeAdapter<ChangeModel>(
  dollarRate: (c) => c.dollarRate, prodCostMachinePerMonth: (c) => c.prodCostMachinePerMonth,
  workDayMonth: (c) => c.workDayMonth, workHrsDay: (c) => c.workHrsDay,
);
final setAdapter = eq.SetAdapter<SetModel>(setSMV: (s) => s.setSMV, setMC: (s) => s.setMC);

final recalculator = eq.CostSheetRecalculator<CostProductModel, EfficiencyReqModel, ChangeModel>(
  product: productAdapter, efficiency: efficiencyAdapter, change: changeAdapter,
);
