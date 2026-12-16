package controllers

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// revision_log_update_order_controller.go serves the Revision Log's third
// tab, "Update Order Information" (models/revision_log_update_order.go) —
// an order-level FOB or SMV change, which has no item line behind it and
// so lives in its own table with its own two-stage flow.
//
// Routes, all under one approved sheet's order book:
//
//	GET    /cost-sheets/order-book/:id/order-revisions
//	POST   /cost-sheets/order-book/:id/order-revisions
//	PATCH  /cost-sheets/order-book/:id/order-revisions/:rowId
//	PATCH  /cost-sheets/order-book/:id/order-revisions/:rowId/status
//	DELETE /cost-sheets/order-book/:id/order-revisions/:rowId
//
// The flow itself (510 → 511 → 540 → 610, with send-backs at 530 and 550)
// is in models.RevisionOrderTransitions; this file is only who may make
// each move, and what else has to be true when they do.

// revisionOrderRequest is the body of the create and update calls. Only
// what the merchant owns: the usn, item name, value and Δ value are the
// server's (models.RevisionLogUpdateOrder.ReadOnlyFields), and so is the
// status, which moves through the status route alone.
type revisionOrderRequest struct {
	ChangeType string  `json:"changeType"`
	RevNo      int     `json:"revNo"`
	Image      string  `json:"image"`
	Source     string  `json:"source"`
	Reason     string  `json:"reason"`
	TotalQty   float64 `json:"totalQty"`
	CurrentFob float64 `json:"currentFob"`
	LatestFob  float64 `json:"latestFob"`
	CurrentSmv float64 `json:"currentSmv"`
	LatestSmv  float64 `json:"latestSmv"`
	Version    int     `json:"version"`
}

// revisionOrderStatusRequest is the body of the status route: where the
// row is being moved to (one of models.RevisionOrderStatus*) and, for a
// send-back, why.
type revisionOrderStatusRequest struct {
	Summary *costSheetSaveSummary `json:"summary"`
	Status  string                `json:"status"`
	Comment string                `json:"comment"`
}

// ListRevisionOrderChanges handles
// GET /cost-sheets/order-book/:id/order-revisions — every order-level
// change raised on this order's sheet, newest last.
func ListRevisionOrderChanges(c *gin.Context) {
	_, costSheet, ok := revisionOrderSheet(c)
	if !ok {
		return
	}
	var rows []models.RevisionLogUpdateOrder
	if err := config.DB.
		Where("cost_sheet_id = ? AND visibility = ?", costSheet.ID, true).
		Order("id ASC").Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, rows)
}

// CreateRevisionOrderChange handles
// POST /cost-sheets/order-book/:id/order-revisions. The row is created in
// draft (510) and is the merchant's alone until they submit it.
func CreateRevisionOrderChange(c *gin.Context) {
	claims, costSheet, ok := revisionOrderSheet(c)
	if !ok {
		return
	}
	var req revisionOrderRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if err := requireRevisionOrderEdit(c, claims, costSheet); err != nil {
		writeServiceError(c, err)
		return
	}

	row := models.RevisionLogUpdateOrder{
		CostSheetID: costSheet.ID,
		Status:      models.RevisionOrderStatusDraft,
	}
	// A development sheet has no order behind it; the row still belongs
	// to the sheet either way.
	if costSheet.OrderBookID != nil {
		row.OrderBookID = *costSheet.OrderBookID
	}
	applyRevisionOrderRequest(&row, req, true)
	// One open change per measure: a second FOB (or SMV) change while
	// another is still not approved — draft, with Audit or the CEO, or sent
	// back — would leave two different new FOBs competing for the order.
	measureTypes := []string{models.RevisionOrderSmvIncrease, models.RevisionOrderSmvDecrease}
	if row.IsFob() {
		measureTypes = []string{models.RevisionOrderFobUpcharge, models.RevisionOrderFobDeduction}
	}
	var open int64
	if err := config.DB.Model(&models.RevisionLogUpdateOrder{}).
		Where("cost_sheet_id = ? AND change_type IN ? AND status <> ?",
			costSheet.ID, measureTypes, models.RevisionOrderStatusApproved).
		Count(&open).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if open > 0 {
		measure := "SMV"
		if row.IsFob() {
			measure = "FOB"
		}
		httpx.Fail(c, http.StatusConflict, "pending_revision",
			"this cost sheet already has an open "+measure+" revision; it must be approved before another one is raised")
		return
	}
	// Who raised it, so an Admin can never approve its own change (see
	// requireRevisionOrderStage).
	row.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name})
	if err := config.DB.Omit(clause.Associations).Create(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:       activity.ActionCreate,
		After:        gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{row}},
		OwnerID:      costSheet.OUId,
		OwnerGroupID: costSheet.OUGid,
	})
	httpx.OK(c, row)
}

// UpdateRevisionOrderChange handles
// PATCH /cost-sheets/order-book/:id/order-revisions/:rowId — the
// merchant correcting a row. Only while the row is theirs: in draft, or
// sent back by an approver for exactly this. A row sitting with Audit or
// the CEO cannot be edited underneath them, and an approved one is
// settled.
func UpdateRevisionOrderChange(c *gin.Context) {
	claims, costSheet, row, ok := revisionOrderRow(c)
	if !ok {
		return
	}
	var req revisionOrderRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if err := requireRevisionOrderEdit(c, claims, costSheet); err != nil {
		writeServiceError(c, err)
		return
	}
	if !row.Editable() {
		httpx.Fail(c, http.StatusConflict, "not_editable",
			"a change being checked, or already approved, cannot be edited")
		return
	}
	if req.Version != 0 && req.Version != row.Version {
		httpx.Fail(c, http.StatusConflict, "version_conflict",
			"this change was updated by someone else — reload and try again")
		return
	}

	before := *row
	// changeType is immutable: a row that changed type would be a
	// different row, with different columns filled in.
	applyRevisionOrderRequest(row, req, false)
	if err := config.DB.Omit(clause.Associations).Save(row).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:       activity.ActionUpdate,
		BeforeJSON:   activity.Snapshot(gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{before}}),
		After:        gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{*row}},
		OwnerID:      costSheet.OUId,
		OwnerGroupID: costSheet.OUGid,
	})
	httpx.OK(c, row)
}

// UpdateRevisionOrderChangeStatus handles
// PATCH /cost-sheets/order-book/:id/order-revisions/:rowId/status — the
// whole flow: the merchant submits (and resubmits), Audit passes the row
// on to the CEO or sends it back, the CEO approves it or sends it back.
func UpdateRevisionOrderChangeStatus(c *gin.Context) {
	claims, costSheet, row, ok := revisionOrderRow(c)
	if !ok {
		return
	}
	var req revisionOrderStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	next := strings.TrimSpace(req.Status)
	if next == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "status is required")
		return
	}
	// A send-back always says why: the merchant has to know what to fix.
	if (next == models.RevisionOrderStatusAuditSentBack || next == models.RevisionOrderStatusCeoSentBack) &&
		strings.TrimSpace(req.Comment) == "" {
		httpx.Fail(c, http.StatusBadRequest, "comment_required",
			"a comment is required to send a change back")
		return
	}
	from := row.Status
	if from == "" {
		from = models.RevisionOrderStatusDraft
	}
	if !models.CanTransitionRevisionOrder(from, next) {
		httpx.Fail(c, http.StatusConflict, "illegal_transition",
			"an order change cannot move from "+from+" to "+next)
		return
	}
	if err := checkRevisionOrderDecision(c, claims, costSheet, row.OUId, from, next); err != nil {
		writeServiceError(c, err)
		return
	}

	before := *row
	row.Status = next
	stampRevisionOrderDecision(row, claims, next, strings.TrimSpace(req.Comment))
	// The CEO's approval is the moment the change reaches the order, so
	// the row and the order book move together or not at all.
	if err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Omit(clause.Associations).Save(row).Error; err != nil {
			return err
		}
		if next != models.RevisionOrderStatusApproved {
			return nil
		}
		if err := applyApprovedRevisionOrder(tx, costSheet, row); err != nil {
			return err
		}
		if req.Summary != nil && (costSheet.Status == models.CostSheetStatusCeoApproved || costSheet.Status == models.CostSheetStatusApproved) {
			current := costSheet.Version
			applySaveSummary(costSheet, *req.Summary)
			return dbmodel.SaveVersioned[models.CostSheet](actorContext(c, claims), tx, costSheetResource, costSheet, current, []string{"financials.phaseTwo"})
		}
		return nil
	}); err != nil {
		writeServiceError(c, err)
		return
	}

	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:       activity.ActionUpdate,
		BeforeJSON:   activity.Snapshot(gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{before}}),
		After:        gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{*row}},
		OwnerID:      costSheet.OUId,
		OwnerGroupID: costSheet.OUGid,
	})
	// The cost sheet boards show pending revisions: they refetch (#1464).
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "patch", nil)
	notifyRevisionStep(costSheet, "Order change ("+strings.ReplaceAll(row.ChangeType, "_", " ")+")", next, strings.TrimSpace(req.Comment), claims.Name)
	httpx.OK(c, row)
}

// DeleteRevisionOrderChange handles
// DELETE /cost-sheets/order-book/:id/order-revisions/:rowId.
//
// Submitting is one-way: a row that has been sent for checking stays on
// the record whatever is decided, so only a draft can be removed. A row
// sent back is corrected and resubmitted, never dropped — that is the
// point of keeping the trail.
func DeleteRevisionOrderChange(c *gin.Context) {
	claims, costSheet, row, ok := revisionOrderRow(c)
	if !ok {
		return
	}
	if err := requireRevisionOrderEdit(c, claims, costSheet); err != nil {
		writeServiceError(c, err)
		return
	}
	if !row.Deletable() {
		httpx.Fail(c, http.StatusConflict, "already_submitted",
			"this change has been submitted for checking and can no longer be deleted")
		return
	}

	before := *row
	// Dropped the way every other cost sheet row is: hidden, not erased.
	row.Visibility = false
	if err := config.DB.Omit(clause.Associations).Save(row).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:       activity.ActionDelete,
		BeforeJSON:   activity.Snapshot(gin.H{"orderRevisions": []models.RevisionLogUpdateOrder{before}}),
		OwnerID:      costSheet.OUId,
		OwnerGroupID: costSheet.OUGid,
	})
	httpx.OK(c, gin.H{"id": row.ID, "deleted": true})
}

// applyApprovedRevisionOrder moves the order itself, which is the whole
// point of an order-level change: approving one is the moment it counts.
//
//   - An FOB change writes the new FOB onto the order book. OrderBook's
//     BeforeUpdate hook appends it to FobHistory on the way through
//     (models.appendFob), so the trail of what the order has been booked
//     at keeps every earlier value — the Cost Details FOB card reads that
//     history, latest first.
//   - An SMV change writes the new SMV. It moves no money, so the FOB and
//     its history are untouched (appendFob sees an unchanged FOB and adds
//     nothing).
//
// It is a no-op for a row with no order behind it (a development sheet),
// and for one whose figure the order already carries — so re-running it
// can never double-apply or add a duplicate history entry.
func applyApprovedRevisionOrder(
	tx *gorm.DB, costSheet *models.CostSheet, row *models.RevisionLogUpdateOrder,
) error {
	orderBookID := row.OrderBookID
	if orderBookID == 0 && costSheet.OrderBookID != nil {
		orderBookID = *costSheet.OrderBookID
	}
	if orderBookID == 0 {
		return nil
	}
	var order models.OrderBook
	if err := tx.First(&order, orderBookID).Error; err != nil {
		return err
	}
	if row.IsFob() {
		// A zero FOB would wipe the order's price rather than revise it;
		// Validate already refuses one, so this is belt and braces.
		if row.LatestFob <= 0 || order.Fob == row.LatestFob {
			return nil
		}
		order.Fob = row.LatestFob
	} else {
		if row.LatestSmv <= 0 || order.Smv == row.LatestSmv {
			return nil
		}
		order.Smv = row.LatestSmv
	}
	return tx.Omit(clause.Associations).Save(&order).Error
}

// --- shared plumbing ------------------------------------------------------

// revisionOrderSheet resolves the caller and the cost sheet behind
// :id (an order book id), writing the failure itself when either is
// missing.
func revisionOrderSheet(c *gin.Context) (*authn.Claims, *models.CostSheet, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, nil, false
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return nil, nil, false
	}
	var costSheet models.CostSheet
	if err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error; err != nil {
		writeServiceError(c, err)
		return nil, nil, false
	}
	return claims, &costSheet, true
}

// revisionOrderRow additionally resolves :rowId within that sheet.
func revisionOrderRow(c *gin.Context) (
	*authn.Claims, *models.CostSheet, *models.RevisionLogUpdateOrder, bool,
) {
	claims, costSheet, ok := revisionOrderSheet(c)
	if !ok {
		return nil, nil, nil, false
	}
	rowID, err := strconv.ParseUint(c.Param("rowId"), 10, 64)
	if err != nil || rowID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "row id must be a positive number")
		return nil, nil, nil, false
	}
	var row models.RevisionLogUpdateOrder
	if err := config.DB.Where("id = ? AND cost_sheet_id = ? AND visibility = ?",
		uint(rowID), costSheet.ID, true).First(&row).Error; err != nil {
		writeServiceError(c, err)
		return nil, nil, nil, false
	}
	return claims, costSheet, &row, true
}

// applyRevisionOrderRequest copies what the merchant sent onto the row.
// The figures belonging to the measure the row does not move are left to
// Recalculate (in BeforeCreate / BeforeUpdate) to zero, so an FOB row can
// never keep an SMV entered before the type was picked.
func applyRevisionOrderRequest(
	row *models.RevisionLogUpdateOrder, req revisionOrderRequest, create bool,
) {
	if create {
		row.ChangeType = strings.TrimSpace(req.ChangeType)
		row.RevNo = req.RevNo
	}
	row.Image = strings.TrimSpace(req.Image)
	row.Source = strings.TrimSpace(req.Source)
	row.Reason = strings.TrimSpace(req.Reason)
	row.TotalQty = req.TotalQty
	row.CurrentFob = req.CurrentFob
	row.LatestFob = req.LatestFob
	row.CurrentSmv = req.CurrentSmv
	row.LatestSmv = req.LatestSmv
}

// stampRevisionOrderDecision records who moved the row and when. A
// resubmission clears the send-back comment and the decision the row is
// waiting on again, so it never shows a verdict it no longer has.
func stampRevisionOrderDecision(
	row *models.RevisionLogUpdateOrder, claims *authn.Claims, next, comment string,
) {
	now := time.Now()
	switch next {
	case models.RevisionOrderStatusAudit, models.RevisionOrderStatusResendAudit:
		row.SubmittedAt, row.SubmittedByName = &now, claims.Name
		row.Comment = ""
		row.AuditAt, row.AuditByName = nil, ""
	case models.RevisionOrderStatusResendCeo:
		row.SubmittedAt, row.SubmittedByName = &now, claims.Name
		row.Comment = ""
		row.CeoAt, row.CeoByName = nil, ""
	case models.RevisionOrderStatusAuditSentBack:
		row.AuditAt, row.AuditByName = &now, claims.Name
		row.Comment = comment
	case models.RevisionOrderStatusCeo:
		row.AuditAt, row.AuditByName = &now, claims.Name
		row.Comment = ""
	case models.RevisionOrderStatusCeoSentBack:
		row.CeoAt, row.CeoByName = &now, claims.Name
		row.Comment = comment
	case models.RevisionOrderStatusApproved:
		row.CeoAt, row.CeoByName = &now, claims.Name
		row.ApprovedAt = &now
		row.Comment = ""
	}
}

// checkRevisionOrderDecision says who may make a given move. Submitting
// and resubmitting are the merchant's (whoever may edit this sheet's
// rows); the Audit moves are Audit's and the CEO moves the CEO's, each
// behind the same permission as that stage's decision on the sheet
// itself. The role has to be that stage, not merely hold a key it was
// granted along the way — a merchant settling their own change would make
// submitting it meaningless.
func checkRevisionOrderDecision(
	c *gin.Context, claims *authn.Claims, costSheet *models.CostSheet, raisedBy uint, from, next string,
) error {
	switch next {
	case models.RevisionOrderStatusCeo:
		// Audit passing the row on to the CEO.
		return requireRevisionOrderStage(claims, raisedBy, models.RevisionOrderStageAudit,
			rbac.PermCostSheetAuditApprove)
	case models.RevisionOrderStatusAuditSentBack:
		return requireRevisionOrderStage(claims, raisedBy, models.RevisionOrderStageAudit,
			rbac.PermCostSheetAuditSendBack)
	case models.RevisionOrderStatusApproved:
		return requireRevisionOrderStage(claims, raisedBy, models.RevisionOrderStageCeo,
			rbac.PermCostSheetCeoApprove)
	case models.RevisionOrderStatusCeoSentBack:
		return requireRevisionOrderStage(claims, raisedBy, models.RevisionOrderStageCeo,
			rbac.PermCostSheetCeoSendBack)
	default:
		// Everything left is the merchant's: the first submit, and the
		// two resubmits.
		_ = from
		return requireRevisionOrderEdit(c, claims, costSheet)
	}
}

// requireRevisionOrderStage checks the caller is the named approval stage
// and holds the key for the move.
func requireRevisionOrderStage(claims *authn.Claims, raisedBy uint, stage, perm string) error {
	// Admin is management: it may take either stage's decision — on a
	// change somebody else raised, never its own.
	if strings.EqualFold(strings.TrimSpace(claims.Role), rbac.PermissionBypassRole) {
		if raisedBy != 0 && raisedBy == claims.UserID {
			return dbmodel.ErrForbidden
		}
		return nil
	}
	if !strings.EqualFold(strings.TrimSpace(claims.Role), stage) {
		return dbmodel.ErrForbidden
	}
	return requireCostSheetPermission(claims.Role, perm)
}

// requireRevisionOrderEdit checks the caller may change this sheet's rows
// at all — the same access the rest of the Cost Details page goes by.
func requireRevisionOrderEdit(
	c *gin.Context, claims *authn.Claims, costSheet *models.CostSheet,
) error {
	policy := costSheetAccessPolicy()
	if !dbmodel.AllowRow(c.Request.Context(), policy,
		dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine,
		costSheetRef(costSheet), claims.UserID, claims.Role) {
		return dbmodel.ErrForbidden
	}
	return nil
}

// attachCostSheetOrderRevisionCounts sets, per sheet, how many
// "Update Order Information" rows are waiting on Audit and how many on
// the CEO. A sheet is approved by the time it can carry revisions at all,
// so its own status would keep it off every approval list — these counts
// are what put it back on Audit's and the CEO's.
func attachCostSheetOrderRevisionCounts(db *gorm.DB, ids []uint) (
	withAudit map[uint]int, withCeo map[uint]int, err error,
) {
	withAudit, withCeo = map[uint]int{}, map[uint]int{}
	if len(ids) == 0 {
		return withAudit, withCeo, nil
	}
	var counts []struct {
		CostSheetID uint
		Status      string
		Total       int
	}
	if err := db.Model(&models.RevisionLogUpdateOrder{}).
		Select("cost_sheet_id, status, COUNT(*) AS total").
		Where("cost_sheet_id IN ? AND visibility = ?", uniqueIDs(ids), true).
		Where("status IN ?", append(append([]string{},
			models.RevisionOrderWithAudit...), models.RevisionOrderWithCeo...)).
		Group("cost_sheet_id, status").
		Scan(&counts).Error; err != nil {
		return nil, nil, err
	}
	for _, row := range counts {
		switch models.RevisionOrderStageOf(row.Status) {
		case models.RevisionOrderStageAudit:
			withAudit[row.CostSheetID] += row.Total
		case models.RevisionOrderStageCeo:
			withCeo[row.CostSheetID] += row.Total
		}
	}
	return withAudit, withCeo, nil
}
