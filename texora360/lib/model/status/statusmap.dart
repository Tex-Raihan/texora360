// The one place every status code in the app is spelled out.
//
// Status strings are a contract with backend2 — change one here and nowhere
// else. Nothing outside this file holds a status literal: pages, models and
// services all import these names instead, so a flow can be traced,
// renumbered or extended from a single file.
//
// Every status starts with its own number, and each feature has a range of
// its own. Codes are grouped by flow, in the order the number ranges run:
//
//   10–11       buyer
//   20–26       order book
//   27–28       order projection actions; 2710–2730 its pipeline statuses
//   2910–2982   order book PO approval (2910–2970) and PO edit requests (2980–2982)
//   30–34       supplier
//   40–42       material requests
//   100–400     cost sheet approval chain (125–127 the older codes)
//   500–600     Revision Log, item revisions
//   510–610     Revision Log, "Update Order Information"
//   700         UNS Pool query
//   6100–6420   sourcing / price quotation: item groups (61xx), bidding
//               events (62xx), bid quotations (63xx), USN verification (64xx)
//
// [statusMap] at the foot of the file lists every one of them by its number.
//
// Codes only: this file has no imports and knows nothing about roles,
// permissions or who approves what. The cost sheet's approval chain —
// which role reviews which status, and the permission behind each button
// — lives in `model/cost_sheet/cost_sheet_flow.dart`, which reads from
// here.

// ===========================================================================
// Buyer flow — 10, 11
// ===========================================================================

/// "Save as Draft" on the Add Buyer page.
const String buyerDraftStatus = "10_buyer_draft";

/// "Add Now" / "Update" on the Add Buyer page.
const String buyerAddStatus = "11_buyer_add";

// ===========================================================================
// Order book flow — 20–26
// ===========================================================================
//
// Each of the three order forms has its own pair: a draft code it saves
// under and a created code it submits under, so a row can always be traced
// back to the form that made it.

/// The legacy order draft code, superseded by the per-form draft codes.
const String orderDraftStatus = "20_order_draft";

/// A live order created from "New Order" -> "Add Now".
const String orderCreatedStatus = "21_order_create";

/// A live order created from "Repeat Order".
const String repeatOrderCreatedStatus = "22_repeat_order";

/// A live order created from "Dev to convert costing".
const String convertCostingCreatedStatus = "23_convert_costing";

/// "Save as Draft" on New Order.
const String newOrderDraftStatus = "24_new_order";

/// "Save as Draft" on Repeat Order.
const String repeatOrderDraftStatus = "25_repeat_order";

/// "Save as Draft" on Dev to convert costing.
const String convertCostingDraftStatus = "26_convert_order";

/// A UNS Pool item on which Sourcing/Admin has raised a query. It remains
/// visible in the pool while the merchandiser supplies the missing data.
const String unsQueryStatus = "700_uns_query";

/// Every order-book draft code. A row carrying one of these belongs on the
/// Draft List and is kept off the Order Book list.
const Set<String> orderBookDraftStatuses = {
  newOrderDraftStatus,
  repeatOrderDraftStatus,
  convertCostingDraftStatus,
};

/// The order codes still awaiting costing — what the "Dev to convert
/// costing" DN ID picker offers. An order already converted
/// ([convertCostingCreatedStatus]) or still a draft is not one of them.
const Set<String> orderAwaitingCostingStatuses = {
  orderCreatedStatus,
  repeatOrderCreatedStatus,
};

/// Whether [status] is an order-book draft (see [orderBookDraftStatuses]).
bool isOrderBookDraftStatus(String status) =>
    orderBookDraftStatuses.contains(status);

// ===========================================================================
// Order projection — 27, 28
// ===========================================================================

const String orderProjectionConfirmStatus = "27_order_projection_confirm";
const String orderProjectionCancelStatus = "28_order_projection_cancel";

/// The button wording for a projection row's action status.
String orderProjectionActionLabel(String status) => switch (status) {
  orderProjectionConfirmStatus => 'Confirm',
  orderProjectionCancelStatus => 'Cancel',
  _ => '',
};

// --- Pipeline status — 2710–2730 ---
//
// Where a projected order stands (backend2 models.OrderProjectionStatus*),
// separate from the Confirm / Cancel action above.

const String orderProjectionDroppedStatus = "2710_projection_dropped";
const String orderProjectionInDiscussionStatus =
    "2720_projection_in_discussion";
const String orderProjectionAwaitingPoStatus = "2730_projection_awaiting_po";

// ===========================================================================
// Supplier flow — 30–34
// ===========================================================================
//
// Supplier status codes as backend2 stores them (backend2/models/supplier.go).
// "Save as Draft" sends [supplierDraftStatus], "Submit" sends
// [supplierAddStatus] (shown as "Pending" until approved).

const String supplierDraftStatus = "30_supplier_draft";
const String supplierAddStatus = "31_supplier_add";
const String supplierActiveStatus = "32_supplier_active";

/// An external application a reviewer sent back; the supplier can edit and
/// resubmit it.
const String supplierRejectedStatus = "33_supplier_rejected";

/// A pending supplier an Audit user checked and sent on to the CEO, whose
/// approval then makes it [supplierActiveStatus].
const String supplierSentForApprovalStatus = "34_supplier_sent_for_approval";

/// Source has verified an external supplier and passed it to Audit. Older
/// records may still carry [supplierAddStatus] with `sourceReviewedAt` set.
const String supplierSourceVerifiedStatus = "35_supplier_source_verified";

/// Display label for a supplier [status] code, shared by the supplier list
/// table and the supplier details page. A newly added supplier shows which
/// review queue owns it.
String supplierStatusLabel(String status, {bool isExternal = false}) =>
    switch (status) {
  supplierActiveStatus => 'Approved',
  supplierDraftStatus => 'Draft',
  supplierRejectedStatus => 'Rejected',
  supplierSentForApprovalStatus => 'Pending CEO',
  supplierSourceVerifiedStatus => 'Pending Audit',
  supplierAddStatus => isExternal ? 'Pending Source' : 'Pending Audit',
  _ => 'Pending',
};

// ===========================================================================
// Sourcing / price quotation — 6100–6420
// ===========================================================================
//
// The USN Pool → item group → bidding event → bid quotation process, as
// backend2 stores it (models.ItemGroupStatus*, BiddingStatus*,
// BidQuotationStatus*, ItemVerify*).

// --- Item groups — 61xx (backend2 models.ItemGroupStatus*) ---

/// Collecting USNs: lines are added and removed.
const String itemGroupStatusOpen = "6100_group_open";

/// Its lines are on a bidding event (a draft too), so the group is locked.
const String itemGroupStatusBidding = "6110_group_bidding";

// --- Bidding events — 62xx (backend2 models.BiddingStatus*) ---

/// Saved, not launched or scheduled; no dates yet.
const String biddingStatusDraft = "6200_bid_draft";

/// Waiting for its start time.
const String biddingStatusScheduled = "6210_bid_scheduled";

/// Open to suppliers until its end time.
const String biddingStatusLive = "6220_bid_live";

/// Ended (on time, or closed early).
const String biddingStatusClosed = "6230_bid_closed";

/// Cancelled before it ended.
const String biddingStatusCancelled = "6240_bid_cancelled";

// --- Bid quotations — 63xx (backend2 models.BidQuotationStatus*) ---
//
// A closed bid's quotation and its approval chain: Sourcing → Audit → CEO.

/// A closed bid with no quotation saved yet ("Bid Completed").
const String biddingQuotationBidCompletedStatus = "6300_bq_bid_completed";

/// Saved by Sourcing, not sent yet.
const String biddingQuotationDraftStatus = "6310_bq_draft";

/// Sent back by Audit or the CEO; with Sourcing again.
const String biddingQuotationSentBackStatus = "6315_bq_sent_back";

/// Sent on to Audit for the price check.
const String biddingQuotationAuditReviewStatus = "6320_bq_audit_review";

/// Audit passed it on; with the CEO.
const String biddingQuotationCeoReviewStatus = "6330_bq_ceo_review";

/// Approved by the CEO: the bid is awarded.
const String biddingQuotationApprovedStatus = "6340_bq_approved";

/// A quotation already sent for approval — with Audit or with the CEO. What
/// the Pending Approvals and CEO Price Approval lists go by.
const Set<String> biddingQuotationSentStatuses = {
  biddingQuotationAuditReviewStatus,
  biddingQuotationCeoReviewStatus,
};

/// The user-facing status for an item while it moves through sourcing.
///
/// The backend writes these statuses to the affected cost-sheet items when a
/// bid changes stage.  Keeping the labels here means the cost-sheet table and
/// its item popup cannot drift from the bidding pages.  An unknown status is
/// deliberately returned unchanged: item statuses belonging to another
/// workflow (for example a UNS query or a future booking flow) must never be
/// replaced merely because this UI does not know about them yet.
String sourcingItemStatusLabel(String status) => switch (status) {
  biddingStatusDraft => 'Bid Draft',
  biddingStatusScheduled => 'Bid Scheduled',
  biddingStatusLive => 'Bidding Live',
  biddingStatusClosed || biddingQuotationBidCompletedStatus => 'Bid Closed',
  biddingStatusCancelled => 'Bid Cancelled',
  biddingQuotationDraftStatus => 'Quotation Draft',
  biddingQuotationSentBackStatus => 'Quotation Sent Back',
  biddingQuotationAuditReviewStatus => 'Pending Audit Approval',
  biddingQuotationCeoReviewStatus => 'Pending CEO Approval',
  biddingQuotationApprovedStatus => 'CEO Approved',
  _ => status,
};

/// Whether [status] is owned by the bid / quotation loop.  Callers updating
/// an item can use this guard to avoid overwriting a status owned by a
/// different process.
bool isSourcingItemStatus(String status) => switch (status) {
  biddingStatusDraft ||
  biddingStatusScheduled ||
  biddingStatusLive ||
  biddingStatusClosed ||
  biddingStatusCancelled ||
  biddingQuotationBidCompletedStatus ||
  biddingQuotationDraftStatus ||
  biddingQuotationSentBackStatus ||
  biddingQuotationAuditReviewStatus ||
  biddingQuotationCeoReviewStatus ||
  biddingQuotationApprovedStatus => true,
  _ => false,
};

// --- USN verification — 64xx (backend2 models.ItemVerify*) ---
//
// A nominated pool USN's verification by the merchandiser. No request yet
// is the empty string.

/// Sent to the merchandiser, not answered yet; the USN stays in the pool,
/// tagged "Non-Verified".
const String unsVerifyStatusVerified = "6410_uns_verify_requested";

/// The merchandiser has answered: the USN drops the "Non-Verified" tag.
const String unsVerifyStatusMerchantVerified = "6420_uns_merchant_verified";

// ===========================================================================
// Material requests — 40–42
// ===========================================================================

/// Material request statuses (backend2 models.MaterialRequest*).
abstract final class MaterialRequestStatus {
  static const pending = "40_matreq_pending";
  static const approved = "41_matreq_approved";
  static const rejected = "42_matreq_rejected";

  static String label(String status) => switch (status) {
    pending => 'Pending',
    approved => 'Approved',
    rejected => 'Rejected',
    _ => status,
  };
}

// ===========================================================================
// Cost sheet approval chain — 100–400
// ===========================================================================
//
// Mirrors backend2/models/cost_sheet.go's CostSheetStatus* constants. Which
// role reviews each of these, and what Approve / Send Back do, is in
// `model/cost_sheet/cost_sheet_flow.dart`.

/// The status a merchant's brand-new cost sheet is created with ("CS
/// Create", code 100). A later Save-as-draft keeps it; both codes below are
/// editable drafts, so test with `CostSheetDetail.isDraft` rather than
/// comparing to one of them.
const String costSheetCreatedStatus = "100_cs_draft";
const String costSheetDraftStatus = "125_dn_draft";

// --- IE stage ---
/// What "Submit" sets (code 101): the sheet leaves the merchant's hands for
/// IE's list, and nothing on it can be added, edited or deleted any more.
const String costSheetIeReviewStatus = "101_cs_ie";
const String costSheetIeSentBackStatus = "120_cs_snd_back_IEToMar";
const String costSheetIeResendStatus = "150_cs_snd_merToie";
const String costSheetSubmittedStatus = "126_dn_submitted";

// --- Audit stage ---
/// 201 is IE's approval and Audit's review queue in one (the SMV check).
const String costSheetAuditReviewStatus = "201_cs_smv_ie_check";
const String costSheetAuditSentBackStatus = "220_cs_snd_back_audit";
const String costSheetAuditResendStatus = "250_cs_snd_merToAud";

// --- CEO stage ---
/// 301 is Audit's approval and CEO's review queue.
const String costSheetCeoReviewStatus = "301_cs_audit_rv";
const String costSheetCeoSentBackStatus = "320_cs_ceo_snd_back";

/// What the merchant's Submit sets on a sheet the CEO sent back. The
/// resubmitted sheet returns directly to the CEO's queue.
const String costSheetCeoResendStatus = "350_cs_snd_merToCeo";

/// The end of the flow (400), and the older approved code.
const String costSheetCeoApprovedStatus = "400_cs_ceo_approved";
const String costSheetApprovedStatus = "127_dn_approved";

/// The user-facing name of a cost sheet workflow status code, e.g.
/// `320_cs_ceo_snd_back` -> "Sent Back by CEO". Raw codes must never reach
/// the screen; an unknown code is returned unchanged.
String costSheetStatusLabel(String status) => switch (status) {
  costSheetCreatedStatus || costSheetDraftStatus => 'Draft',
  costSheetIeReviewStatus || costSheetSubmittedStatus => 'With IE',
  costSheetIeSentBackStatus => 'Sent Back by IE',
  costSheetIeResendStatus => 'Resubmitted to IE',
  costSheetAuditReviewStatus => 'With Audit',
  costSheetAuditSentBackStatus => 'Sent Back by Audit',
  costSheetAuditResendStatus => 'Resubmitted to Audit',
  costSheetCeoReviewStatus => 'With CEO',
  costSheetCeoSentBackStatus => 'Sent Back by CEO',
  costSheetCeoResendStatus => 'Resubmitted to CEO',
  costSheetCeoApprovedStatus || costSheetApprovedStatus => 'Approved',
  _ => status,
};

const _costSheetStatusCodes = [
  costSheetCreatedStatus,
  costSheetDraftStatus,
  costSheetIeReviewStatus,
  costSheetSubmittedStatus,
  costSheetIeSentBackStatus,
  costSheetIeResendStatus,
  costSheetAuditReviewStatus,
  costSheetAuditSentBackStatus,
  costSheetAuditResendStatus,
  costSheetCeoReviewStatus,
  costSheetCeoSentBackStatus,
  costSheetCeoResendStatus,
  costSheetCeoApprovedStatus,
  costSheetApprovedStatus,
];

/// Replaces every quoted cost sheet status code in an activity sentence
String costSheetStatusCodesToLabels(String text) {
  var out = text;
  for (final code in _costSheetStatusCodes) {
    out = out.replaceAll("'$code'", "'${costSheetStatusLabel(code)}'");
  }
  return out;
}

// ===========================================================================
// Revision Log, item revisions — 500–600
// ===========================================================================

/// A revision's own standing, as `CostSheetLine.revisionStatus` holds it
/// (backend2 models.RevisionStatus*) — coded like every other status in the
/// system, carrying on from the cost sheet flow's 100–400. A revision is
/// raised at 500 and stays there until it is settled: 600 approved, 520
/// rejected. A usn may carry only one revision at 500 at a time.
abstract final class CostSheetRevisionStatus {
  static const raised = "500_cs_revision";
  static const submitted = "501_cs_revision_audit";
  static const rejected = "520_cs_revision_rejected";

  /// Audit passed it on; with the CEO, who approves it or sends it back.
  static const ceo = "502_cs_revision_ceo";
  static const approved = "600_cs_revision_approved";

  /// What the Revision Log's Status column shows for each: the status
  /// code itself.
  static const labels = {
    raised: raised,
    submitted: submitted,
    ceo: ceo,
    rejected: rejected,
    approved: approved,
  };

  static String label(String status) =>
      labels[status] ?? (status.isEmpty ? raised : status);
}

// ===========================================================================
// Revision Log, "Update Order Information" — 510–610
// ===========================================================================

/// Where an order-level change has got to, as
/// `RevisionLogUpdateOrderLine.status` holds it (backend2
/// models.RevisionOrderStatus*).
///
/// The item Revision Log is settled by Audit alone
/// ([CostSheetRevisionStatus]). An order-level change moves the order's own
/// FOB or SMV, so it is checked twice — Audit first, then the CEO:
///
///     510 draft ──submit──▶ 511 Audit ──┬─pass─▶ 540 CEO ──┬─approve─▶ 610
///                                       │                  │
///                              send back│         send back│
///                                       ▼                  ▼
///                                 530 with merchant   550 with merchant
///                                       │                  │
///                              resubmit │         resubmit │
///                                       ▼                  ▼
///                                 531 Audit again     551 CEO again
///
/// A resubmission goes back to the stage that sent the row back rather than
/// restarting the chain, and nothing the row says counts towards the order
/// until it reaches 610.
abstract final class RevisionOrderStatus {
  /// Created, with the merchant — the only point the row may be deleted.
  static const draft = "510_cs_rev_order_draft";

  /// Submitted, with Audit.
  static const audit = "511_cs_rev_order_audit";

  /// Audit sent it back; with the merchant to correct.
  static const auditSentBack = "530_cs_rev_order_audit_snd_back";

  /// Corrected and resubmitted, with Audit again.
  static const resendAudit = "531_cs_rev_order_snd_merToAud";

  /// Audit passed it on, with the CEO.
  static const ceo = "540_cs_rev_order_ceo";

  /// The CEO sent it back; with the merchant to correct.
  static const ceoSentBack = "550_cs_rev_order_ceo_snd_back";

  /// Corrected and resubmitted, with the CEO again.
  static const resendCeo = "551_cs_rev_order_snd_merToCeo";

  /// Through both checks. Only now do the row's figures count towards the
  /// order.
  static const approved = "610_cs_rev_order_approved";

  /// Every status, in flow order.
  static const all = [
    draft,
    audit,
    auditSentBack,
    resendAudit,
    ceo,
    ceoSentBack,
    resendCeo,
    approved,
  ];

  /// The statuses each approver's list goes by.
  static const withAudit = [audit, resendAudit];
  static const withCeo = [ceo, resendCeo];

  /// What the Revision Log's Status column shows for each: the status
  /// code itself, as for an item revision.
  static const labels = {
    draft: draft,
    audit: audit,
    auditSentBack: auditSentBack,
    resendAudit: resendAudit,
    ceo: ceo,
    ceoSentBack: ceoSentBack,
    resendCeo: resendCeo,
    approved: approved,
  };

  static String label(String status) =>
      labels[status] ?? (status.isEmpty ? draft : status);

  /// Every move a row may make, by the status it is in — the same table
  /// the server enforces (models.RevisionOrderTransitions). A status with
  /// no moves left is final.
  static const transitions = {
    draft: [audit],
    audit: [ceo, auditSentBack],
    auditSentBack: [resendAudit],
    resendAudit: [ceo, auditSentBack],
    ceo: [approved, ceoSentBack],
    ceoSentBack: [resendCeo],
    resendCeo: [approved, ceoSentBack],
    approved: <String>[],
  };

  /// Whether a row may move from one status to another. An empty [from]
  /// is read as a draft, so a row stored before the flow existed can
  /// still be submitted.
  static bool canTransition(String from, String to) {
    if (from == to) return false;
    return (transitions[from.isEmpty ? draft : from] ?? const []).contains(to);
  }

  /// Which approver [status] is sitting with — 'audit', 'ceo', or '' when
  /// the row is with the merchant or finished. It is what puts the sheet
  /// carrying the row on that approver's list. The role names are spelled
  /// out here rather than taken from `cost_sheet_flow.dart`'s
  /// costSheetAuditRole / costSheetCeoRole, so that this file stays free
  /// of imports.
  static String stageOf(String status) => switch (status) {
    audit || resendAudit => 'audit',
    ceo || resendCeo => 'ceo',
    _ => '',
  };

  /// Whether the row may still be removed. Submitting is one-way: once it
  /// has been sent for checking it stays on the record, whatever is
  /// decided — a sent-back row is corrected and resubmitted, never
  /// dropped.
  static bool isDeletable(String status) => status.isEmpty || status == draft;

  /// Whether the merchant may still change the row's figures: before it
  /// is submitted, and again whenever an approver sends it back for
  /// exactly that.
  static bool isEditable(String status) =>
      status.isEmpty ||
      status == draft ||
      status == auditSentBack ||
      status == ceoSentBack;

  /// Where "Submit" takes a row the merchant is holding, or '' when there
  /// is nothing for them to submit — a resubmission goes back to the
  /// stage that sent it back.
  static String submitTarget(String status) => switch (status) {
    '' || draft => audit,
    auditSentBack => resendAudit,
    ceoSentBack => resendCeo,
    _ => '',
  };
}

// ===========================================================================
// Typed Revision Log workflow - 5000-5405
// ===========================================================================

/// The five kinds of revision shown on the cost-sheet list. Each kind has
/// exactly the same six workflow states, but uses its own status code so the
/// list can say what is being revised without loading the full cost sheet.
abstract final class RevisionLogStatus {
  static const kindFob = 'fob';
  static const kindSmv = 'smv';
  static const kindNewMaterial = 'new_material';
  static const kindPrice = 'price';
  static const kindQty = 'qty';

  static const stageMerchant = 'merchant';
  static const stageAudit = 'audit';
  static const stageCeo = 'ceo';
  static const stageAuditSentBack = 'audit_sent_back';
  static const stageApproved = 'approved';
  static const stageCeoSentBack = 'ceo_sent_back';

  static const fobMerchant = '5000_cs_rev_fob_merchant';
  static const fobAudit = '5001_cs_rev_fob_audit';
  static const fobCeo = '5002_cs_rev_fob_ceo';
  static const fobAuditSentBack = '5003_cs_rev_fob_audit_snd_back';
  static const fobApproved = '5004_cs_rev_fob_approved';
  static const fobCeoSentBack = '5005_cs_rev_fob_ceo_snd_back';

  static const smvMerchant = '5100_cs_rev_smv_merchant';
  static const smvAudit = '5101_cs_rev_smv_audit';
  static const smvCeo = '5102_cs_rev_smv_ceo';
  static const smvAuditSentBack = '5103_cs_rev_smv_audit_snd_back';
  static const smvApproved = '5104_cs_rev_smv_approved';
  static const smvCeoSentBack = '5105_cs_rev_smv_ceo_snd_back';

  static const newMaterialMerchant = '5200_cs_rev_new_material_merchant';
  static const newMaterialAudit = '5201_cs_rev_new_material_audit';
  static const newMaterialCeo = '5202_cs_rev_new_material_ceo';
  static const newMaterialAuditSentBack =
      '5203_cs_rev_new_material_audit_snd_back';
  static const newMaterialApproved = '5204_cs_rev_new_material_approved';
  static const newMaterialCeoSentBack =
      '5205_cs_rev_new_material_ceo_snd_back';

  static const priceMerchant = '5300_cs_rev_price_merchant';
  static const priceAudit = '5301_cs_rev_price_audit';
  static const priceCeo = '5302_cs_rev_price_ceo';
  static const priceAuditSentBack = '5303_cs_rev_price_audit_snd_back';
  static const priceApproved = '5304_cs_rev_price_approved';
  static const priceCeoSentBack = '5305_cs_rev_price_ceo_snd_back';

  static const qtyMerchant = '5400_cs_rev_qty_merchant';
  static const qtyAudit = '5401_cs_rev_qty_audit';
  static const qtyCeo = '5402_cs_rev_qty_ceo';
  static const qtyAuditSentBack = '5403_cs_rev_qty_audit_snd_back';
  static const qtyApproved = '5404_cs_rev_qty_approved';
  static const qtyCeoSentBack = '5405_cs_rev_qty_ceo_snd_back';

  /// All 30 statuses, grouped by revision type and ordered by workflow.
  static const all = [
    fobMerchant, fobAudit, fobCeo, fobAuditSentBack, fobApproved,
    fobCeoSentBack,
    smvMerchant, smvAudit, smvCeo, smvAuditSentBack, smvApproved,
    smvCeoSentBack,
    newMaterialMerchant, newMaterialAudit, newMaterialCeo,
    newMaterialAuditSentBack, newMaterialApproved, newMaterialCeoSentBack,
    priceMerchant, priceAudit, priceCeo, priceAuditSentBack, priceApproved,
    priceCeoSentBack,
    qtyMerchant, qtyAudit, qtyCeo, qtyAuditSentBack, qtyApproved,
    qtyCeoSentBack,
  ];

  static const _fob = {
    fobMerchant, fobAudit, fobCeo, fobAuditSentBack, fobApproved,
    fobCeoSentBack,
  };
  static const _smv = {
    smvMerchant, smvAudit, smvCeo, smvAuditSentBack, smvApproved,
    smvCeoSentBack,
  };
  static const _newMaterial = {
    newMaterialMerchant, newMaterialAudit, newMaterialCeo,
    newMaterialAuditSentBack, newMaterialApproved, newMaterialCeoSentBack,
  };
  static const _price = {
    priceMerchant, priceAudit, priceCeo, priceAuditSentBack, priceApproved,
    priceCeoSentBack,
  };
  static const _qty = {
    qtyMerchant, qtyAudit, qtyCeo, qtyAuditSentBack, qtyApproved,
    qtyCeoSentBack,
  };

  /// The revision description required by the list. Material changes include
  /// the affected USN; FOB and SMV are order-level and therefore do not.
  static String title(String status, {String usn = ''}) {
    final suffix = usn.isEmpty ? '' : ' $usn';
    if (_fob.contains(status)) return 'FOB Revision';
    if (_smv.contains(status)) return 'SMV Revision';
    if (_newMaterial.contains(status)) return 'Revision : +New$suffix';
    if (_price.contains(status)) return 'Price Change$suffix';
    if (_qty.contains(status)) return 'Qty Change$suffix';
    return '';
  }

  /// The owner/result of each of the six states. Sent-back states remain
  /// visibly distinct while making it clear that the row is with Merchant.
  static String workflowLabel(String status) => switch (status) {
    fobMerchant || smvMerchant || newMaterialMerchant || priceMerchant ||
    qtyMerchant => 'Merchant',
    fobAudit || smvAudit || newMaterialAudit || priceAudit || qtyAudit =>
      'Audit',
    fobCeo || smvCeo || newMaterialCeo || priceCeo || qtyCeo => 'CEO',
    fobAuditSentBack || smvAuditSentBack || newMaterialAuditSentBack ||
    priceAuditSentBack || qtyAuditSentBack =>
      'Merchant (Audit sent back)',
    fobApproved || smvApproved || newMaterialApproved || priceApproved ||
    qtyApproved => 'Approved',
    fobCeoSentBack || smvCeoSentBack || newMaterialCeoSentBack ||
    priceCeoSentBack || qtyCeoSentBack => 'Merchant (CEO sent back)',
    _ => '',
  };

  static String listLabel(String status, {String usn = ''}) {
    final revision = title(status, usn: usn);
    final workflow = workflowLabel(status);
    if (revision.isEmpty) return workflow;
    if (workflow.isEmpty) return revision;
    return '$revision • $workflow';
  }

  /// Resolves a revision kind and workflow stage to its persisted status.
  /// Unknown values return an empty string instead of producing a fake code.
  static String statusFor(String kind, String stage) => switch ((kind, stage)) {
    (kindFob, stageMerchant) => fobMerchant,
    (kindFob, stageAudit) => fobAudit,
    (kindFob, stageCeo) => fobCeo,
    (kindFob, stageAuditSentBack) => fobAuditSentBack,
    (kindFob, stageApproved) => fobApproved,
    (kindFob, stageCeoSentBack) => fobCeoSentBack,
    (kindSmv, stageMerchant) => smvMerchant,
    (kindSmv, stageAudit) => smvAudit,
    (kindSmv, stageCeo) => smvCeo,
    (kindSmv, stageAuditSentBack) => smvAuditSentBack,
    (kindSmv, stageApproved) => smvApproved,
    (kindSmv, stageCeoSentBack) => smvCeoSentBack,
    (kindNewMaterial, stageMerchant) => newMaterialMerchant,
    (kindNewMaterial, stageAudit) => newMaterialAudit,
    (kindNewMaterial, stageCeo) => newMaterialCeo,
    (kindNewMaterial, stageAuditSentBack) => newMaterialAuditSentBack,
    (kindNewMaterial, stageApproved) => newMaterialApproved,
    (kindNewMaterial, stageCeoSentBack) => newMaterialCeoSentBack,
    (kindPrice, stageMerchant) => priceMerchant,
    (kindPrice, stageAudit) => priceAudit,
    (kindPrice, stageCeo) => priceCeo,
    (kindPrice, stageAuditSentBack) => priceAuditSentBack,
    (kindPrice, stageApproved) => priceApproved,
    (kindPrice, stageCeoSentBack) => priceCeoSentBack,
    (kindQty, stageMerchant) => qtyMerchant,
    (kindQty, stageAudit) => qtyAudit,
    (kindQty, stageCeo) => qtyCeo,
    (kindQty, stageAuditSentBack) => qtyAuditSentBack,
    (kindQty, stageApproved) => qtyApproved,
    (kindQty, stageCeoSentBack) => qtyCeoSentBack,
    _ => '',
  };
}

// ===========================================================================
// Order Book PO approval — 2910–2970, edit requests 2980–2982
// ===========================================================================

/// Where one PO of an order stands (`PoOrderBook.status`, backend2
/// models.PoStatus*). Every PO has its own status, separate from its order's.
///
///     2910 Draft ──submit──▶ 2920 Pending Approval ──Audit──▶ 2925 Pending CEO ──CEO──▶ 2930 Approved
///        │                          │                              │
///        │                          └──reject──▶ 2940 Rejected ◀──reject──┘   (Rejected ─edit─▶ Draft)
///        └─cancel─▶ 2970 Cancelled
///     2930 Approved ──edit request──▶ 2950 Edit Requested ──Audit──▶ Approved
///                                                       ├──▶ 2960 Superseded (PO number change)
///                                                       └──▶ 2970 Cancelled
///
/// Where a PO starts (decided by the server when it's saved): one saved with
/// its order, before the order has a cost sheet, is Approved with the order;
/// one added once the order has a cost sheet goes straight to Pending
/// Approval for Audit, then to the CEO; its qty counts towards the cost sheet
/// and capacity only once the CEO approves it (a rejected PO the merchant corrects goes back there
/// too); one on an order still saved as a draft stays Draft until the order
/// is added.
abstract final class PoStatus {
  static const draft = "2910_po_draft";
  static const pendingApproval = "2920_po_pending_approval";
  static const pendingCeo = "2925_po_pending_ceo";
  static const approved = "2930_po_approved";
  static const rejected = "2940_po_rejected";
  static const editRequested = "2950_po_edit_requested";
  static const superseded = "2960_po_superseded";
  static const cancelled = "2970_po_cancelled";

  static const labels = {
    draft: 'Draft',
    pendingApproval: 'Pending Audit',
    pendingCeo: 'Pending CEO',
    approved: 'Approved',
    rejected: 'Rejected',
    editRequested: 'Edit Requested',
    superseded: 'Superseded',
    cancelled: 'Cancelled',
  };

  /// A row stored before the flow existed has no status: it was live data,
  /// read as Approved (same as the server).
  static String normalize(String status) => status.isEmpty ? approved : status;

  static String label(String status) => labels[normalize(status)] ?? status;

  /// The merchant may change every field: before submission, and after a
  /// rejection (which puts it back to Draft on save).
  static bool isFullyEditable(String status) =>
      status == draft || status == rejected;

  /// Approved: only ship date, PCD, destination and the attachments may be
  /// edited directly; qty, PO FOB and PO number need an edit request.
  static bool isLogisticsOnly(String status) =>
      normalize(status) == approved || status == editRequested;

  /// Nothing may change (awaiting Audit or the CEO, or finished).
  static bool isLocked(String status) =>
      isPending(status) || status == superseded || status == cancelled;

  /// Waiting for a decision, at either stage.
  static bool isPending(String status) =>
      status == pendingApproval || status == pendingCeo;

  static bool canSubmit(String status) => status == draft || status == rejected;
  static bool canDelete(String status) => status == draft || status == rejected;
  static bool canCancelDirectly(String status) =>
      status == draft || status == rejected;
  static bool canRequestEdit(String status) => normalize(status) == approved;

  /// Superseded and Cancelled POs no longer belong to the order's totals.
  static bool isInactive(String status) =>
      status == superseded || status == cancelled;
}

/// Where a PO edit request stands (`PoChangeRequest.status`).
abstract final class PoChangeRequestStatus {
  static const pending = "2980_po_cr_pending";
  static const approved = "2981_po_cr_approved";
  static const rejected = "2982_po_cr_rejected";

  static const labels = {
    pending: 'Pending',
    approved: 'Approved',
    rejected: 'Rejected',
  };

  static String label(String status) => labels[status] ?? status;
}

// ===========================================================================
// Numeric-code lookup
// ===========================================================================

/// Every status above, keyed by its number. Each number belongs to one
/// status only, so every status in the app is here. Built from the
/// constants, so it can never drift from them.
const Map<int, String> statusMap = {
  // Buyer flow
  10: buyerDraftStatus, // Buyer Draft
  11: buyerAddStatus, // Buyer Added
  // Order book flow
  20: orderDraftStatus, // Order Draft
  21: orderCreatedStatus, // Order Created
  22: repeatOrderCreatedStatus, // Repeat Order Created
  23: convertCostingCreatedStatus, // Dev converted to costing
  24: newOrderDraftStatus, // New Order Draft
  25: repeatOrderDraftStatus, // Repeat Order Draft
  26: convertCostingDraftStatus, // Dev to Convert Costing Draft
  27: orderProjectionConfirmStatus, // Projection confirmed
  28: orderProjectionCancelStatus, // Projection cancelled
  2710: orderProjectionDroppedStatus, // Projection dropped
  2720: orderProjectionInDiscussionStatus, // Projection in discussion
  2730: orderProjectionAwaitingPoStatus, // Projection awaiting PO
  // Order Book PO approval
  2910: PoStatus.draft,
  2920: PoStatus.pendingApproval,
  2930: PoStatus.approved,
  2940: PoStatus.rejected,
  2950: PoStatus.editRequested,
  2960: PoStatus.superseded,
  2970: PoStatus.cancelled,
  2980: PoChangeRequestStatus.pending,
  2981: PoChangeRequestStatus.approved,
  2982: PoChangeRequestStatus.rejected,
  // Supplier flow
  30: supplierDraftStatus, // Supplier Draft
  31: supplierAddStatus, // Supplier Added (In Review)
  32: supplierActiveStatus, // Supplier Active
  33: supplierRejectedStatus, // Supplier application rejected
  34: supplierSentForApprovalStatus, // Checked by Audit, with the CEO
  35: supplierSourceVerifiedStatus, // Checked by Source, with Audit
  // Material requests
  40: MaterialRequestStatus.pending,
  41: MaterialRequestStatus.approved,
  42: MaterialRequestStatus.rejected,
  // Cost sheet flow
  100: costSheetCreatedStatus, // CS Create
  101: costSheetIeReviewStatus, // Merchant send CS to IE
  120: costSheetIeSentBackStatus, // IE send back to Merchant
  125: costSheetDraftStatus, // older draft code
  126: costSheetSubmittedStatus, // older submitted code
  127: costSheetApprovedStatus, // older approved code
  150: costSheetIeResendStatus, // Merchant resend to ie
  201: costSheetAuditReviewStatus, // cs_smv_ie_sendAudit
  220: costSheetAuditSentBackStatus, // audit send back to Merchant
  250: costSheetAuditResendStatus, // Merchant resend to Audit
  301: costSheetCeoReviewStatus, // audit send to CEO
  320: costSheetCeoSentBackStatus, // ceo send back to Merchant
  350: costSheetCeoResendStatus, // Merchant resend to CEO
  400: costSheetCeoApprovedStatus, // ceo_approved
  // Revision Log flow — a change raised against an approved sheet's line,
  // carried on Item.revisionStatus (not the sheet's own status).
  500: CostSheetRevisionStatus.raised, // revision raised, with the merchant
  501: CostSheetRevisionStatus.submitted, // submitted to Audit
  502: CostSheetRevisionStatus.ceo, // Audit passed it on — with the CEO
  520: CostSheetRevisionStatus.rejected, // revision rejected
  600: CostSheetRevisionStatus.approved, // revision approved
  // UNS Pool query flow
  700: unsQueryStatus, // query raised, with the merchandiser
  // Revision Log, "Update Order Information" flow — an order-level FOB or
  // SMV change, carried on RevisionLogUpdateOrder.status. Unlike the item
  // revision above, which Audit settles alone, this one moves the order's
  // own figures and so is checked twice: Audit, then the CEO. A send-back
  // returns the row to the merchant, and their resubmission goes back to
  // the stage that sent it back rather than restarting the chain.
  510: RevisionOrderStatus.draft, // created, with the merchant
  511: RevisionOrderStatus.audit, // merchant submitted — Audit check
  530: RevisionOrderStatus.auditSentBack, // Audit sent it back
  531: RevisionOrderStatus.resendAudit, // merchant resend to Audit
  540: RevisionOrderStatus.ceo, // Audit passed it on — CEO check
  550: RevisionOrderStatus.ceoSentBack, // CEO sent it back
  551: RevisionOrderStatus.resendCeo, // merchant resend to CEO
  610: RevisionOrderStatus.approved, // CEO approved
  // Typed Revision Log flow: five revision types, each with six states.
  5000: RevisionLogStatus.fobMerchant,
  5001: RevisionLogStatus.fobAudit,
  5002: RevisionLogStatus.fobCeo,
  5003: RevisionLogStatus.fobAuditSentBack,
  5004: RevisionLogStatus.fobApproved,
  5005: RevisionLogStatus.fobCeoSentBack,
  5100: RevisionLogStatus.smvMerchant,
  5101: RevisionLogStatus.smvAudit,
  5102: RevisionLogStatus.smvCeo,
  5103: RevisionLogStatus.smvAuditSentBack,
  5104: RevisionLogStatus.smvApproved,
  5105: RevisionLogStatus.smvCeoSentBack,
  5200: RevisionLogStatus.newMaterialMerchant,
  5201: RevisionLogStatus.newMaterialAudit,
  5202: RevisionLogStatus.newMaterialCeo,
  5203: RevisionLogStatus.newMaterialAuditSentBack,
  5204: RevisionLogStatus.newMaterialApproved,
  5205: RevisionLogStatus.newMaterialCeoSentBack,
  5300: RevisionLogStatus.priceMerchant,
  5301: RevisionLogStatus.priceAudit,
  5302: RevisionLogStatus.priceCeo,
  5303: RevisionLogStatus.priceAuditSentBack,
  5304: RevisionLogStatus.priceApproved,
  5305: RevisionLogStatus.priceCeoSentBack,
  5400: RevisionLogStatus.qtyMerchant,
  5401: RevisionLogStatus.qtyAudit,
  5402: RevisionLogStatus.qtyCeo,
  5403: RevisionLogStatus.qtyAuditSentBack,
  5404: RevisionLogStatus.qtyApproved,
  5405: RevisionLogStatus.qtyCeoSentBack,
  // Sourcing / price quotation flow
  6100: itemGroupStatusOpen, // group collecting USNs
  6110: itemGroupStatusBidding, // group's lines on a bidding event
  6200: biddingStatusDraft, // bid saved as draft
  6210: biddingStatusScheduled, // bid scheduled
  6220: biddingStatusLive, // bid live
  6230: biddingStatusClosed, // bid closed
  6240: biddingStatusCancelled, // bid cancelled
  6300: biddingQuotationBidCompletedStatus, // bid completed, no quotation yet
  6310: biddingQuotationDraftStatus, // quotation draft
  6315: biddingQuotationSentBackStatus, // quotation sent back
  6320: biddingQuotationAuditReviewStatus, // quotation with Audit
  6330: biddingQuotationCeoReviewStatus, // quotation with the CEO
  6340: biddingQuotationApprovedStatus, // quotation approved
  6410: unsVerifyStatusVerified, // USN sent to the merchandiser to verify
  6420: unsVerifyStatusMerchantVerified, // USN verified by the merchandiser
};

/// Leading numeric code of a status label (e.g. `"101_cs_ie"` -> `101`),
/// or null when the label doesn't start with one.
int? statusCodeOf(String status) => int.tryParse(status.split('_').first);
