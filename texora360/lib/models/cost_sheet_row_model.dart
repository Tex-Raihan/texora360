import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Workflow status of a cost sheet, shown as a colored pill in the list.
enum CostSheetStatus { draft, submitted, audit, ie, ceo, approved }

extension CostSheetStatusX on CostSheetStatus {
  String get label => switch (this) {
    CostSheetStatus.draft => 'Draft',
    CostSheetStatus.submitted => 'Submitted',
    CostSheetStatus.audit => 'Audit',
    CostSheetStatus.ie => 'IE',
    CostSheetStatus.ceo => 'CEO',
    CostSheetStatus.approved => 'Approved',
  };

  // Each stage its own colour, so a draft, a sheet with IE, one waiting
  // for Audit and one waiting for the CEO read apart at a glance: grey,
  // blue, orange, purple — and green once approved.
  Color get bgColor => switch (this) {
    CostSheetStatus.draft => AppColors.statusInDiscussionBg,
    CostSheetStatus.submitted => AppColors.statusAwaitingPoBg,
    CostSheetStatus.ie => AppColors.statusAwaitingPoBg,
    CostSheetStatus.audit => AppColors.statusCriticalBg,
    CostSheetStatus.ceo => AppColors.statusUpcomingBg,
    CostSheetStatus.approved => AppColors.statusApprovedBg,
  };

  Color get textColor => switch (this) {
    CostSheetStatus.draft => AppColors.statusInDiscussionText,
    CostSheetStatus.submitted => AppColors.statusAwaitingPoText,
    CostSheetStatus.ie => AppColors.statusAwaitingPoText,
    CostSheetStatus.audit => AppColors.statusCriticalText,
    CostSheetStatus.ceo => AppColors.statusUpcomingText,
    CostSheetStatus.approved => AppColors.statusApprovedText,
  };
}

/// A single row of the Cost sheet list.
class CostSheetRow {
  /// The order this sheet belongs to — what the Cost Details page loads.
  /// Null for sheets not started from an order.
  final int? orderBookId;
  final String csNumber;
  final String buyer;
  final String style;
  final String styleImage;
  final String orderQty;
  final String cm;
  final String fob;
  final String mcEarning;
  final String createDate;
  final String shipDate;
  final String approveDate;
  final String orderLeadTime;
  final CostSheetStatus status;

  /// A typed Revision Log status such as "Price Change F01-... • Audit".
  /// Empty when the row only needs its normal cost-sheet workflow status.
  final String revisionStatusLabel;

  /// Each revision behind [revisionStatusLabel], one per line, the ones
  /// waiting for Audit first — what the Status cell's tooltip lists.
  final String revisionStatusDetails;
  final String workflowStatusLabel;

  /// Phase-wise Costing phases (1–4) that have data; the list's Phase
  /// filter shows the row under each of them.
  final Set<int> phases;

  const CostSheetRow({
    this.orderBookId,
    required this.csNumber,
    required this.buyer,
    required this.style,
    this.styleImage = '',
    required this.orderQty,
    required this.cm,
    required this.fob,
    required this.mcEarning,
    required this.createDate,
    required this.shipDate,
    required this.approveDate,
    required this.orderLeadTime,
    required this.status,
    this.revisionStatusLabel = '',
    this.revisionStatusDetails = '',
    this.workflowStatusLabel = '',
    this.phases = const {},
  });

  String get statusLabel => revisionStatusLabel.isNotEmpty
      ? revisionStatusLabel
      : workflowStatusLabel.isNotEmpty
      ? workflowStatusLabel
      : status.label;
}
