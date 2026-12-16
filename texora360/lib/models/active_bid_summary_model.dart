class ActiveBidSummary {
  final String totalBudgetedValue;
  final String averageBudgetedPrice;
  final String totalRequiredQuantity;
  final String itemName;
  final int selectedUsnCount;
  final String source;
  final String targetPrice;
  final int timelineDays;
  final int invitedSupplierCount;
  final int bidsReceived;
  final String deadline;

  const ActiveBidSummary({
    required this.totalBudgetedValue,
    required this.averageBudgetedPrice,
    required this.totalRequiredQuantity,
    this.itemName = '',
    required this.selectedUsnCount,
    required this.source,
    required this.targetPrice,
    required this.timelineDays,
    required this.invitedSupplierCount,
    required this.bidsReceived,
    required this.deadline,
  });
}

class ActiveBidInsight {
  const ActiveBidInsight({
    required this.label,
    required this.iconAsset,
    this.detail,
    this.value,
    this.valueColor = 0xFF3E3E3E,
  });

  final String label;
  final String iconAsset;
  final String? detail;
  final String? value;
  final int valueColor;
}
