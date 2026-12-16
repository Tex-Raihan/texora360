enum CostingSmvSource { manual, system }

enum CostingCmCheck { cmShort, ok, check }

class CostingReviewRow {
  final int sl;
  final String csNumber;
  final String buyer;
  final String style;
  final int orderQty;
  final String factory;
  final String merchant;
  final double smvInCosting;
  final CostingSmvSource smvSource;
  final String submitted;
  final String dueDay;
  final CostingCmCheck cmCheck;

  const CostingReviewRow({
    required this.sl,
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.orderQty,
    required this.factory,
    required this.merchant,
    required this.smvInCosting,
    required this.smvSource,
    required this.submitted,
    required this.dueDay,
    required this.cmCheck,
  });

  String get orderQtyLabel {
    final withCommas = orderQty.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$withCommas PCs';
  }

  String get smvLabel => smvInCosting.toStringAsFixed(1);

  String get smvSourceLabel =>
      smvSource == CostingSmvSource.manual ? 'Manual' : 'System';

  String get cmCheckLabel => switch (cmCheck) {
    CostingCmCheck.cmShort => 'CM short',
    CostingCmCheck.ok => 'OK',
    CostingCmCheck.check => 'Check',
  };
}