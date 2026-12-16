/// How a cost sheet moves through its approval chain: who reviews it at
/// each step, which permission gates that step, and which sheets land on
/// a given role's list.
///
/// This is workflow wiring rather than status data. The status codes
/// themselves live in `model/status/statusmap.dart`, which this file reads
/// and which deliberately knows nothing about roles or permissions.
library;

import '../permission/permission_codes.dart';
import '../status/statusmap.dart';

// ===========================================================================
// Roles
// ===========================================================================

/// The approver roles, as backend2 stores them (internal/rbac/seed.go's
/// baselineRoles), lowercased for comparison — `users.role` keeps the
/// backend's own casing, so always compare through [costSheetStageForRole]
/// rather than against these directly.
const String costSheetIeRole = 'ie';
const String costSheetAuditRole = 'audit';
const String costSheetCeoRole = 'ceo';

String? _normalizeRole(String? role) => role?.toLowerCase().trim();

// ===========================================================================
// The approval chain
// ===========================================================================

/// One review stage of the approval flow: an approver reviews a sheet and
/// either passes it on ([approve]) or sends it back to the merchant
/// ([sentBack]), who corrects it and resubmits under this stage's [resend]
/// code. Mirrors backend2's CostSheetApprovalStage.
///
/// A [resend] is reviewed by the same stage that sent the sheet back.
class CostSheetApprovalStage {
  /// The role, lowercased, whose approver acts at this stage.
  final String role;

  /// What this stage's buttons are labelled with, for toasts and prompts.
  final String label;

  /// The statuses this stage reviews: a sheet arriving for the first time,
  /// and arriving again after a send-back. These are the codes that put a
  /// sheet on this role's cost sheet list.
  final List<String> review;

  /// Pre-flow statuses this stage can also act on — sheets saved before the
  /// approval flow existed. Deliberately kept out of [review] so they do
  /// not show up on the role's list; they are only honoured when such a
  /// sheet is opened directly.
  final List<String> legacyReview;

  final String approve;
  final String sentBack;
  final String resend;

  /// The permission codes behind this stage's Approve and Send Back
  /// buttons. backend2 checks the matching keys on the status change
  /// itself, so a role without one can't take that step from anywhere.
  final String approvePermission;
  final String sendBackPermission;

  const CostSheetApprovalStage({
    required this.role,
    required this.label,
    required this.review,
    required this.approve,
    required this.sentBack,
    required this.resend,
    required this.approvePermission,
    required this.sendBackPermission,
    this.legacyReview = const [],
  });

  /// Every status this stage will act on, flow and legacy alike.
  List<String> get allReview => [...review, ...legacyReview];
}

/// The whole approval chain, in order. Adding a stage here is all it takes
/// for the Cost Details page to offer its buttons.
const List<CostSheetApprovalStage> costSheetApprovalStages = [
  CostSheetApprovalStage(
    role: costSheetIeRole,
    label: 'IE',
    review: [costSheetIeReviewStatus, costSheetIeResendStatus],
    // Sheets saved before this flow existed can still be moved along, but
    // they do not appear on IE's list.
    legacyReview: [costSheetSubmittedStatus],
    approve: costSheetAuditReviewStatus,
    sentBack: costSheetIeSentBackStatus,
    resend: costSheetIeResendStatus,
    approvePermission: PermissionCodes.csIeApprove,
    sendBackPermission: PermissionCodes.csIeSendBack,
  ),
  CostSheetApprovalStage(
    role: costSheetAuditRole,
    label: 'Audit',
    review: [costSheetAuditReviewStatus, costSheetAuditResendStatus],
    approve: costSheetCeoReviewStatus,
    sentBack: costSheetAuditSentBackStatus,
    resend: costSheetAuditResendStatus,
    approvePermission: PermissionCodes.csAuditApprove,
    sendBackPermission: PermissionCodes.csAuditSendBack,
  ),
  CostSheetApprovalStage(
    role: costSheetCeoRole,
    label: 'CEO',
    review: [costSheetCeoReviewStatus, costSheetCeoResendStatus],
    approve: costSheetCeoApprovedStatus,
    sentBack: costSheetCeoSentBackStatus,
    resend: costSheetCeoResendStatus,
    approvePermission: PermissionCodes.csCeoApprove,
    sendBackPermission: PermissionCodes.csCeoSendBack,
  ),
];

/// The stage a sheet in [status] is sitting with, or null when it is with
/// the merchant or fully approved.
CostSheetApprovalStage? costSheetStageAwaitingReview(String status) {
  for (final stage in costSheetApprovalStages) {
    if (stage.allReview.contains(status)) return stage;
  }
  return null;
}

/// The stage that sent a sheet back, or null when [status] is not a
/// send-back. Its [CostSheetApprovalStage.resend] is where Submit must take
/// the sheet, which is what keeps a corrected sheet in the stage that
/// rejected it instead of restarting the chain.
CostSheetApprovalStage? costSheetStageSentBackFrom(String status) {
  for (final stage in costSheetApprovalStages) {
    if (stage.sentBack == status) return stage;
  }
  return null;
}

/// The stage whose approver is [role], or null for the merchant and every
/// other role.
CostSheetApprovalStage? costSheetStageForRole(String? role) {
  final normalized = _normalizeRole(role);
  if (normalized == null) return null;
  for (final stage in costSheetApprovalStages) {
    if (stage.role == normalized) return stage;
  }
  return null;
}

// ===========================================================================
// Whose list a sheet lands on
// ===========================================================================

/// The status codes [role] may see on the cost sheet list, or null when the
/// role isn't restricted (merchant and everyone else sees all cost sheets).
///
/// Derived from [costSheetApprovalStages]: an approval role sees exactly
/// the sheets its own stage is reviewing, so IE sees 101/150, Audit 201/250
/// and CEO 301/350 without that being listed a second time here. A stage's
/// legacy pre-flow statuses are deliberately not included — see
/// [CostSheetApprovalStage.legacyReview].
List<int>? costSheetStatusCodesForRole(String? role) {
  final stage = costSheetStageForRole(role);
  if (stage == null) return null;
  return [
    for (final status in stage.review)
      if (statusCodeOf(status) case final int code) code,
  ];
}

/// Whether a cost sheet with [status] belongs on [role]'s cost sheet list.
///
/// [revisionsWithAudit] is how many of the sheet's Revision Log rows have
/// been submitted and not yet settled. A sheet is approved by the time it
/// can carry revisions, so its status keeps it off every approval list —
/// a revision waiting on Audit is what puts it back on Audit's, which is
/// where that decision is taken.
/// [revisionsWithCeo] is the same count for the Revision Log's
/// "Update Order Information" rows that have reached the CEO's check —
/// those are checked twice, so an approved sheet can be back on the CEO's
/// list as well as Audit's.
bool costSheetVisibleToRole(
  String status,
  String? role, {
  int revisionsWithAudit = 0,
  int revisionsWithCeo = 0,
}) {
  final stage = costSheetStageForRole(role);
  if (stage == null) return true;
  if (revisionsWithAudit > 0 && stage.role == costSheetAuditRole) return true;
  if (revisionsWithCeo > 0 && stage.role == costSheetCeoRole) return true;
  final codes = costSheetStatusCodesForRole(role);
  if (codes == null) return true;
  final code = statusCodeOf(status);
  return code != null && codes.contains(code);
}
