import 'package:test/test.dart';
import 'package:texora_equation/texora_equation.dart';

// A project's own models — the package knows nothing about them.
class Item {
  final double yy, price, wastage, totalReq, projected, cost, pi;
  Item(this.yy, this.price, this.wastage,
      {this.totalReq = 0, this.projected = 0, this.cost = 0, this.pi = 0});
  Item copyWith({double? totalReq, double? projected, double? cost}) => Item(yy, price, wastage,
      totalReq: totalReq ?? this.totalReq,
      projected: projected ?? this.projected,
      cost: cost ?? this.cost,
      pi: pi);
}

class Product {
  final double fob, smv, mc, cm, totalCost, mcCost;
  final int qty;
  final List<Item> fabrics;
  Product(this.fob, this.qty, this.fabrics,
      {this.smv = 10, this.mc = 30, this.cm = 0, this.totalCost = 0, this.mcCost = 0});
  Product copyWith({List<Item>? fabrics, double? cm, double? totalCost, double? mcCost}) =>
      Product(fob, qty, fabrics ?? this.fabrics,
          smv: smv,
          mc: mc,
          cm: cm ?? this.cm,
          totalCost: totalCost ?? this.totalCost,
          mcCost: mcCost ?? this.mcCost);
}

class Eff {
  final double min, max;
  final List<int> days;
  Eff(this.min, this.max, this.days);
}

class Settings {
  final double rate, cost, days, hrs;
  Settings(this.rate, this.cost, this.days, this.hrs);
}

final itemAdapter = MaterialAdapter<Item>(
  yy: (i) => i.yy,
  price: (i) => i.price,
  wastage: (i) => i.wastage,
  totalReq: (i) => i.totalReq,
  totalProjectedAmount: (i) => i.projected,
  cost: (i) => i.cost,
  totalPiValue: (i) => i.pi,
  applyResult: (i, r) =>
      i.copyWith(totalReq: r.totalReq, projected: r.totalProjectedAmount, cost: r.cost),
);

final productAdapter = CostSheetAdapter<Product>(
  fob: (p) => p.fob,
  qty: (p) => p.qty,
  pack: (p) => 1,
  plannedLine: (p) => 1,
  smv: (p) => p.smv,
  totalMC: (p) => p.mc,
  commercial: (p) => 0,
  buying: (p) => 0,
  fabrics: MaterialSection<Product, Item>(
    read: (p) => p.fabrics,
    write: (p, items) => p.copyWith(fabrics: items),
    adapter: itemAdapter,
  ),
  applyResult: (p, r) => p.copyWith(cm: r.cm, totalCost: r.totalCost, mcCost: r.mcCost),
);

final recalculator = CostSheetRecalculator<Product, Eff, Settings>(
  product: productAdapter,
  efficiency: EfficiencyAdapter<Eff>(
      minSMV: (e) => e.min, maxSMV: (e) => e.max, dailyValues: (e) => e.days),
  change: ChangeAdapter<Settings>(
    dollarRate: (c) => c.rate,
    prodCostMachinePerMonth: (c) => c.cost,
    workDayMonth: (c) => c.days,
    workHrsDay: (c) => c.hrs,
  ),
);

void main() {
  test('plain formulas', () {
    expect(FinanceCalculator.calculate(fob: 10, commercial: 5), 0.5);
    expect(CMPercentCalculator.calculate(cm: 2, fob: 8), 25);
    expect(CostCalculatorHelper.costWithWastage(2, 3, 10), closeTo(6.6, 1e-9));
    expect(EPMCalculator.calculate(cm: 1, smv: 0), 0);
  });

  test('material recalculation returns the project\'s own items', () {
    final r = MaterialCalculator.recalculate(
      items: [Item(1, 2, 10)],
      adapter: itemAdapter,
      totalQty: 100,
      masterLc: 1000,
    );
    expect(r.items.single, isA<Item>());
    expect(r.items.single.totalReq, closeTo(110, 1e-9));
    expect(r.items.single.projected, closeTo(220, 1e-9));
    expect(r.items.single.cost, closeTo(22, 1e-9));
    expect(r.singleUnitPrice, closeTo(2.2, 1e-9));
  });

  test('full recalculation updates the project\'s own product', () {
    final updated = recalculator.recalculate(
      Product(5, 1000, [Item(1, 2, 10)]),
      efficiencyReqs: [Eff(0, 20, [50, 55, 60, 65, 70, 70, 70, 70, 70, 70])],
      changeReqs: [Settings(120, 900000, 26, 10)],
    );
    expect(updated, isA<Product>());
    expect(updated.fabrics.single.totalReq, closeTo(1100, 1e-9));
    expect(updated.totalCost, closeTo(2.2, 1e-9)); // direct cost only
    expect(updated.cm, closeTo(2.8, 1e-9)); // fob − totalCost
    expect(updated.mcCost, greaterThan(0));
  });

  test('recalculateAndSave hands the updated model to onSave', () async {
    Product? saved;
    final updated = await recalculator.recalculateAndSave(
      Product(5, 10, const []),
      efficiencyReqs: const [],
      changeReqs: const [],
      onSave: (p) async => saved = p,
    );
    expect(saved, same(updated));
  });

  test('direct cost % of FOB', () {
    expect(DirectCostPercentCalculator.calculate(directCost: 2.2, fob: 4.4),
        closeTo(50, 1e-9));
    expect(DirectCostPercentCalculator.calculate(directCost: 2.2, fob: 0), 0);
  });

  test('commercial % of FOB', () {
    expect(CommercialPercentCalculator.calculate(commercial: 1.5, fob: 6),
        closeTo(25, 1e-9));
    expect(CommercialPercentCalculator.calculate(commercial: 1.5, fob: 0), 0);
  });

  test('buying commission % of FOB', () {
    expect(
        BuyingCommissionPercentCalculator.calculate(commission: 0.3, fob: 6),
        closeTo(5, 1e-9));
    expect(BuyingCommissionPercentCalculator.calculate(commission: 0.3, fob: 0),
        0);
  });

  test('MC / Month = sum of revenue per MC x 26', () {
    expect(McPerMonthCalculator.calculate(revenuePerMc: [10, 5.5]),
        closeTo(403, 1e-9));
    expect(McPerMonthCalculator.calculate(revenuePerMc: const []), 0);
  });

  test('total CM = order qty x per pcs CM', () {
    expect(TotalCmCalculator.calculate(totalQty: 1000, cm: 1.25),
        closeTo(1250, 1e-9));
  });

  test('phase 1 COGS = sum of every section total costing value', () {
    expect(
        PhaseOneCogsCalculator.calculate(
          fabric: 3300,
          stitchingTrims: 200,
          packingTrims: 50,
          valueAddition: 300,
          otherCharge: 120,
        ),
        closeTo(3970, 1e-9));
  });

  test('revenue per MC = total CM / (MC per line x lines)', () {
    expect(
        RevenuePerMcCalculator.calculate(totalCm: 1200, mcPerLine: 30, lines: 2),
        closeTo(20, 1e-9));
    expect(
        RevenuePerMcCalculator.calculate(totalCm: 1200, mcPerLine: 0, lines: 2),
        0);
  });
}
