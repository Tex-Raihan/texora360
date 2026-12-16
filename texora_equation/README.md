# texora_equation

Costsheet **calculations only**: cost, finance, commission, CM, EPM, phase one
and two, feasibility, production, efficiency. Based on
`texora_merchant/lib/page/costsheet/equation/`.

There are **no models** in this package. Each project keeps its own models and
tells the package how to read and update them through small adapters (getter
lambdas plus your own `copyWith`). The package gives your own model type back,
so any project with any model can use it.

## 1. Add to pubspec

```yaml
dependencies:
  texora_equation:
    path: ../texora_equation
```

```dart
import 'package:texora_equation/texora_equation.dart' as eq;
```

Use the `as eq` prefix, because the old equation files in an app use the same
class names.

## 2. Plain formulas (no adapter needed)

```dart
final finance = eq.FinanceCalculator.calculate(fob: p.fob, commercial: p.commercial);
final cm      = eq.NormalCMCalculator.calculate(fob: p.fob, totalCost: p.totalCost);
final epm     = eq.EPMCalculator.calculate(cm: p.cm, smv: p.smv);
final reqCm   = eq.RequiredCM.calculate(mcCost: p.mcCost, qty: p.qty, setSMV: s.setSMV, setMC: s.setMC);
```

## 3. Adapters for your models

| Adapter | For |
|---|---|
| `MaterialAdapter<T>` | a material item (fabric, trim, packing, other, misc) |
| `MaterialSection<P, T>` | a material list inside your product (read and write the list) |
| `CostSheetAdapter<P>` | your product (fob, qty, smv, … plus `applyResult` → your `copyWith`) |
| `EfficiencyAdapter<E>` | SMV-wise day 1–10 efficiency model |
| `ChangeAdapter<C>` | dollar rate, machine cost, working days/hours model |
| `SetAdapter<S>` | set SMV and MC |

A complete, tested set of adapters for merchant's models is in
[`example/merchant_adapters.dart`](example/merchant_adapters.dart). Copy it into
a project and change the field names to match that project's models.

Always give `MaterialSection` its type arguments explicitly, for example
`MaterialSection<CostProductModel, FabricItem>(...)`. Otherwise `write`
receives a `List<dynamic>`.

## 4. Full recalculation

```dart
final updated = recalculator.recalculate(product,
    efficiencyReqs: effReqs, changeReqs: changeReqs);   // your CostProductModel

await syncHelper.saveModel(model: updated, context: context);
// or: await recalculator.recalculateAndSave(product, ..., onSave: (p) => ...);
```

This runs the same steps as merchant's `RecalculationService.recalculateProduct`.
It was checked against the original for 14 product cases, and the resulting
`toJson()` was identical.

If your model has an extra field, just add it in your `applyResult`. If a
project lacks a material section, leave it `null`.

## Feasibility

```dart
final f = eq.FeasibilityCalculator.forProduct(
  product: p, productAdapter: productAdapter,
  efficiencyReqs: effReqs, efficiencyAdapter: efficiencyAdapter,
  changeReqs: changes, changeAdapter: changeAdapter,
);
f.avrprodDay; f.reqCM; f.profitLoss;
final rows = f.mapDays((d) => FeasibilitySubModel(days: d.days, TargetEff: d.targetEff /* … */));
```

- `forProduct` behaves like `performCalculations`.
- `forOrderInput` behaves like `performOrderCalculations(buildOrderCalculationInput(...))`.
- `FeasibilityCalculator.calculate(...)` takes plain numbers.
