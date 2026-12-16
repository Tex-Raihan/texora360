/// The order forms' (New Order, Repeat Order) checks on an order's costing
/// figures, each as (failed?, error text) like the forms' other field
/// checks. Beyond "filled in", the figures must make sense together:
///  * FOB and SMV above 0 — SMV is what EPM and the production days are
///    worked out from, so 0 would divide by zero;
///  * CM above 0 and below FOB — CM is what is left of FOB once the
///    materials are paid for, so it can never reach FOB.
/// backend2's OrderBook.validateCosting enforces the same limits.
library;

double? _number(String text) => double.tryParse(text.trim());

(bool, String) orderFobCheck(String fob) {
  final value = _number(fob);
  if (fob.trim().isEmpty) return (true, 'Please enter FOB');
  return (value == null || value <= 0, 'FOB must be greater than 0');
}

(bool, String) orderSmvCheck(String smv) {
  final value = _number(smv);
  if (smv.trim().isEmpty) return (true, 'Please enter SMV');
  return (value == null || value <= 0, 'SMV must be greater than 0');
}

(bool, String) orderCmCheck(String cm, String fob) {
  final value = _number(cm);
  if (cm.trim().isEmpty) return (true, 'Please enter CM');
  if (value == null || value <= 0) return (true, 'CM must be greater than 0');
  final fobValue = _number(fob);
  if (fobValue != null && fobValue > 0 && value >= fobValue) {
    return (true, 'CM must be less than FOB (${fob.trim()})');
  }
  return (false, '');
}
