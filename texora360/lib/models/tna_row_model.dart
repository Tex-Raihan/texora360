import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'order_model.dart';

/// Go/caution/stop status for one T&A tracking details (Sample, Fabric,
/// Stitching Trim, Finishing Trim, File & Approvals), shown as a colored
/// dot in the table.
enum TnaStatus { good, warning, danger }

extension TnaStatusX on TnaStatus {
  String get label => switch (this) {
        TnaStatus.good => 'Good',
        TnaStatus.warning => 'Warning',
        TnaStatus.danger => 'Danger',
      };

  Color get dotColor => switch (this) {
        TnaStatus.good => AppColors.statusGoodText,
        TnaStatus.warning => AppColors.statusCriticalText,
        TnaStatus.danger => AppColors.statusAtRiskText,
      };

  /// The T&A list's progress-bar fill colour.
  Color get progressColor => switch (this) {
        TnaStatus.good => const Color(0xFF039487),
        TnaStatus.warning => const Color(0xFFFFCC00),
        TnaStatus.danger => const Color(0xFFFF0000),
      };
}

/// One T&A list progress bar: how much of a card (Sample, Fabric, ...) is
/// done, coloured by [status] (null when there's no risk to show, e.g. no
/// PCD yet).
class TnaProgress {
  final int percentage;
  final TnaStatus? status;

  const TnaProgress({required this.percentage, this.status});

  String get label => '$percentage%';
}

/// A single row of T&A (Time & Action) tracking data: one PO's details
/// checklist plus its overall schedule [risk] — reuses [OrderPriority] for
/// the Low/Medium/High risk badge, matching the Order Book table's palette.
class TnaRow {
  final String id;
  /// The order whose cost sheet this T&A belongs to; opens its details.
  final int? orderBookId;
  final String oan;
  final String buyer;
  final String style;
    /// Style thumbnail URL (empty when the order has no image).
  final String styleImage;
  final String poNumber;
  final String orderQty;
  final String pcdDate;
  final String shipDate;
  // null when the card has no items.
  final TnaProgress? sample;
  final TnaProgress? fabric;
  final TnaProgress? stitchingTrim;
  final TnaProgress? finishingTrim;
  final TnaProgress? fileApprovals;
  final OrderPriority? risk;

  const TnaRow({
    required this.id,
    this.orderBookId,
    required this.oan,
    required this.buyer,
    required this.style,
    required this.poNumber,
    required this.orderQty,
    required this.pcdDate,
    required this.shipDate,
    this.sample,
    this.fabric,
    this.stitchingTrim,
    this.finishingTrim,
    this.fileApprovals,
    this.risk,
    this.styleImage='',
  });
}

/// One T&A details-table status pill state, e.g. "Submitted" / "Approved".
enum TnaDetailsStatus {
  submitted,
  approved,
  received,
  partial,
  waiting,
  notStarted,
  notSubmit,
  done,
  pending,
  materialsAwaited,
  rejected,
  wip,
  awaitingDispatch,
  sentToCustomer,
  awaitingApproval,
  sentToHo,
  pass,
  failed,
}

/// A saved item status (e.g. backend2 models.Item.Status "pending") as a
/// badge state; null for an empty or unknown status.
TnaDetailsStatus? tnaDetailsStatusFrom(String status) =>
    switch (status.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '')) {
      'submitted' => TnaDetailsStatus.submitted,
      'approved' => TnaDetailsStatus.approved,
      'received' => TnaDetailsStatus.received,
      'partial' => TnaDetailsStatus.partial,
      'waiting' => TnaDetailsStatus.waiting,
      'notstarted' => TnaDetailsStatus.notStarted,
      'notsubmit' || 'notsubmitted' => TnaDetailsStatus.notSubmit,
      'done' => TnaDetailsStatus.done,
      'pending' => TnaDetailsStatus.pending,
      'materialsawaited' => TnaDetailsStatus.materialsAwaited,
      'rejected' => TnaDetailsStatus.rejected,
      'wip' || 'workinprogress' || 'inprogress' => TnaDetailsStatus.wip,
      'awaitingdispatch' => TnaDetailsStatus.awaitingDispatch,
      'senttocustomer' => TnaDetailsStatus.sentToCustomer,
      'awaitingapproval' => TnaDetailsStatus.awaitingApproval,
      'senttoho' => TnaDetailsStatus.sentToHo,
      'pass' || 'passed' => TnaDetailsStatus.pass,
      'failed' || 'fail' => TnaDetailsStatus.failed,
      _ => null,
    };

extension TnaDetailsStatusX on TnaDetailsStatus {
  String get label => switch (this) {
        TnaDetailsStatus.submitted => 'Submitted',
        TnaDetailsStatus.approved => 'Approved',
        TnaDetailsStatus.received => 'Received',
        TnaDetailsStatus.partial => 'Partial',
        TnaDetailsStatus.waiting => 'Waiting',
        TnaDetailsStatus.notStarted => 'Not Started',
        TnaDetailsStatus.notSubmit => 'Not submitted',
        TnaDetailsStatus.done => 'Done',
        TnaDetailsStatus.pending => 'Pending',
        TnaDetailsStatus.materialsAwaited => 'Materials Awaited',
        TnaDetailsStatus.rejected => 'Rejected',
        TnaDetailsStatus.wip => 'WIP',
        TnaDetailsStatus.awaitingDispatch => 'Awaiting dispatch',
        TnaDetailsStatus.sentToCustomer => 'Sent to customer',
        TnaDetailsStatus.awaitingApproval => 'Awaiting Approval',
        TnaDetailsStatus.sentToHo => 'Sent to HO',
        TnaDetailsStatus.pass => 'Pass',
        TnaDetailsStatus.failed => 'Failed',
      };

  Color get bgColor => switch (this) {
        TnaDetailsStatus.submitted ||
        TnaDetailsStatus.received => AppColors.statusGoodBg,
        TnaDetailsStatus.approved => AppColors.statusApprovedBg,
        TnaDetailsStatus.partial ||
        TnaDetailsStatus.waiting => AppColors.statusCriticalBg,
        TnaDetailsStatus.notStarted => AppColors.statusInDiscussionBg,
        TnaDetailsStatus.done => AppColors.statusAwaitingPoBg,
        TnaDetailsStatus.notSubmit => const Color(0xFFE6E6E6),
        TnaDetailsStatus.pending => const Color(0xFFFFF3C4),
        TnaDetailsStatus.materialsAwaited => const Color(0xFFFEF0D0),
        TnaDetailsStatus.rejected ||
        TnaDetailsStatus.failed => const Color(0xFFFDD3D3),
        TnaDetailsStatus.wip => const Color(0xFFDEDFF9),
        TnaDetailsStatus.awaitingDispatch => const Color(0xFFFFF8CC),
        TnaDetailsStatus.sentToCustomer => const Color(0xFFEAE4DC),
        TnaDetailsStatus.awaitingApproval => const Color(0xFFFFE8C4),
        TnaDetailsStatus.sentToHo => const Color(0xFFF4DCFA),
        TnaDetailsStatus.pass => const Color(0xFFD9E9FF),
      };

  Color get textColor => switch (this) {
        TnaDetailsStatus.submitted ||
        TnaDetailsStatus.received => AppColors.statusGoodText,
        TnaDetailsStatus.approved => AppColors.statusApprovedText,
        TnaDetailsStatus.partial ||
        TnaDetailsStatus.waiting => AppColors.statusCriticalText,
        TnaDetailsStatus.notStarted => AppColors.statusInDiscussionText,
        TnaDetailsStatus.done => AppColors.statusAwaitingPoText,
        TnaDetailsStatus.notSubmit => const Color(0xFF5F5F5F),
        TnaDetailsStatus.pending => const Color(0xFFF2B200),
        TnaDetailsStatus.materialsAwaited => const Color(0xFFF5A623),
        TnaDetailsStatus.rejected ||
        TnaDetailsStatus.failed => const Color(0xFFE53935),
        TnaDetailsStatus.wip => const Color(0xFF5B5FDB),
        TnaDetailsStatus.awaitingDispatch => const Color(0xFFF2C200),
        TnaDetailsStatus.sentToCustomer => const Color(0xFF8B7B6B),
        TnaDetailsStatus.awaitingApproval => const Color(0xFFF59E0B),
        TnaDetailsStatus.sentToHo => const Color(0xFFB44FD6),
        TnaDetailsStatus.pass => const Color(0xFF3B82F6),
      };

  IconData get icon => switch (this) {
        TnaDetailsStatus.submitted => Icons.send_outlined,
        TnaDetailsStatus.approved => Icons.check_circle_outline,
        TnaDetailsStatus.received => Icons.inventory_2_outlined,
        TnaDetailsStatus.partial => Icons.donut_large_outlined,
        TnaDetailsStatus.waiting => Icons.hourglass_empty_outlined,
        TnaDetailsStatus.notStarted => Icons.radio_button_unchecked,
        TnaDetailsStatus.notSubmit => Icons.block_outlined,
        TnaDetailsStatus.done => Icons.task_alt_outlined,
        TnaDetailsStatus.pending => Icons.schedule_outlined,
        TnaDetailsStatus.materialsAwaited => Icons.inventory_outlined,
        TnaDetailsStatus.rejected => Icons.cancel_outlined,
        TnaDetailsStatus.wip => Icons.autorenew_outlined,
        TnaDetailsStatus.awaitingDispatch => Icons.local_shipping_outlined,
        TnaDetailsStatus.sentToCustomer => Icons.outbox_outlined,
        TnaDetailsStatus.awaitingApproval => Icons.pending_actions_outlined,
        TnaDetailsStatus.sentToHo => Icons.apartment_outlined,
        TnaDetailsStatus.pass => Icons.check_circle_outline,
        TnaDetailsStatus.failed => Icons.error_outline,
      };
}
/// Whether an item's actual date landed ahead of, on, behind, or still
/// ahead-of-schedule relative to its planned date.
enum TnaTimelineStatus { early, onTime, atRisk, delayed, upcoming }

extension TnaTimelineStatusX on TnaTimelineStatus {
  String get label => switch (this) {
        TnaTimelineStatus.early => 'Early',
        TnaTimelineStatus.onTime => 'On Time',
        TnaTimelineStatus.atRisk => 'At Risk',
        TnaTimelineStatus.delayed => 'Delayed',
        TnaTimelineStatus.upcoming => 'Upcoming',
      };

  Color get bgColor => switch (this) {
        TnaTimelineStatus.early => AppColors.statusGoodBg,
        TnaTimelineStatus.onTime => AppColors.statusOnTimeBg,
        TnaTimelineStatus.atRisk => AppColors.statusCriticalBg,
        TnaTimelineStatus.delayed => AppColors.statusAtRiskBg,
        TnaTimelineStatus.upcoming => AppColors.statusUpcomingBg,
      };

  Color get textColor => switch (this) {
        TnaTimelineStatus.early => AppColors.statusGoodText,
        TnaTimelineStatus.onTime => AppColors.statusOnTimeText,
        TnaTimelineStatus.atRisk => AppColors.statusCriticalText,
        TnaTimelineStatus.delayed => AppColors.statusAtRiskText,
        TnaTimelineStatus.upcoming => AppColors.statusUpcomingText,
      };

  IconData get icon => switch (this) {
        TnaTimelineStatus.early => Icons.fast_forward_outlined,
        TnaTimelineStatus.onTime => Icons.check_circle_outline,
        TnaTimelineStatus.atRisk => Icons.warning_amber_outlined,
        TnaTimelineStatus.delayed => Icons.error_outline,
        TnaTimelineStatus.upcoming => Icons.upcoming_outlined,
      };
}

/// One line item in the T&A details table, e.g. "Fit Sample" under the
/// "Sample" group — reuses [OrderPriority] for the Low/Medium/High [risk]
/// label, matching the palette used elsewhere for that scale.
class TnaDetailsItem {
  final String name;
  final String unit;
  final String plannedDate;
  final String actualDate;
  final String requiredQty;
  final String pendingQty;
  // null shows "-" (nothing recorded yet).
  final TnaDetailsStatus? status;
  final TnaTimelineStatus? timelineStatus;
  final OrderPriority? risk;

  const TnaDetailsItem({
    required this.name,
    required this.unit,
    required this.plannedDate,
    required this.actualDate,
    required this.requiredQty,
    required this.pendingQty,
    this.status,
    this.timelineStatus,
    this.risk,
  });
}

/// A named group of [TnaDetailsItem]s in the T&A details table, e.g.
/// "Sample" or "Fabric" — rendered as a rotated label spanning every row in
/// [items].
class TnaDetailsGroup {
  final String label;
  final List<TnaDetailsItem> items;

  const TnaDetailsGroup({required this.label, required this.items});
}
