package controllers

// po_workflow_controller.go is the Order Book PO approval flow
// (models/po_status.go): submitting a PO, Audit then the CEO approving or
// rejecting it,
// cancelling a draft, edit requests on approved POs, the Audit approval
// queue, and the duplicate-PO check the New Order form and AI Extract run
// before saving. settlePoOnSave decides a saved Draft PO's status: Approved
// with its order, or Pending Approval once the order has a cost sheet.
//
// PoOrderBook.Status is read-only on the generic /po-orderbook routes, so
// these handlers are its only writers. Every step is saved with
// dbmodel.SaveVersioned (version bump + revision row, so a stale client
// write conflicts instead of silently undoing it), logged to the activity
// feed with the actor and time (GET /activities/poorderbook/:id is the
// PO's timeline), and — where it changes which quantities count — followed
// by costing.RefreshOrderBook in the same transaction.

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/costing"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// poResource is the PO's resource name: its activity entity type, SSE
// resource and revision-log key (dbmodel.ResourceName[models.PoOrderBook]).
const poResource = "poorderbook"

// PO activity actions, beside the generic create/update/patch/delete.
const (
	poActionSubmit       = "submit"
	poActionApprove      = "approve"
	poActionAuditApprove = "audit_approve"
	poActionReject       = "reject"
	poActionCancel       = "cancel"
	poActionEditRequest  = "edit_request"
	poActionEditApproved = "edit_approved"
	poActionEditRejected = "edit_rejected"
	poActionSuperseded   = "superseded"
)

// poWorkflowError is a refused workflow step: an HTTP status, a stable
// code the app can branch on, and a message for the user.
type poWorkflowError struct {
	status  int
	code    string
	message string
}

func (e *poWorkflowError) Error() string { return e.message }

func poRefuse(status int, code, format string, args ...any) error {
	return &poWorkflowError{status: status, code: code, message: fmt.Sprintf(format, args...)}
}

func writePoWorkflowError(c *gin.Context, err error) {
	var we *poWorkflowError
	if errors.As(err, &we) {
		httpx.Fail(c, we.status, we.code, we.message)
		return
	}
	if errors.Is(err, dbmodel.ErrStaleWrite) {
		httpx.Fail(c, http.StatusConflict, "stale_write", "the PO was changed by someone else — reload it and try again")
		return
	}
	writeServiceError(c, err)
}

// ---------------------------------------------------------------------------
// Generic /po-orderbook hooks (wired in registry.go)
// ---------------------------------------------------------------------------

// applyPoDirectEdit runs after a PUT/PATCH of a PO, in its transaction: it
// refuses what the PO's status doesn't allow (models.CheckPoEditable), a PO
// number another live PO of the buyer holds, moves a Rejected PO the
// merchant revises back to Draft, and keeps every replaced attachment in
// AttachmentHistory so the old file stays viewable.
func applyPoDirectEdit(tx *gorm.DB, before, after *models.PoOrderBook) error {
	if before == nil || after == nil {
		return nil
	}
	if err := models.CheckPoEditable(before, after); err != nil {
		return err
	}
	if err := models.CheckAiPoNumberKept(before, after); err != nil {
		return err
	}
	if before.BuyerID != after.BuyerID ||
		models.NormalizePoNumber(before.PoNumber) != models.NormalizePoNumber(after.PoNumber) {
		if err := models.CheckDuplicatePo(tx, after.BuyerID, after.PoNumber, after.ID); err != nil {
			return err
		}
	}

	updates := map[string]any{}
	if before.Status == models.PoStatusRejected && models.PoBusinessFieldsChanged(before, after) {
		updates["status"] = models.PoStatusDraft
		after.Status = models.PoStatusDraft
	}

	var history []models.PoAttachmentVersion
	if len(after.AttachmentHistory) > 0 {
		_ = json.Unmarshal(after.AttachmentHistory, &history)
	}
	replacedBy := after.UpdatedByName
	if tx.Statement != nil && tx.Statement.Context != nil {
		if info := dbmodel.WriteInfoFrom(tx.Statement.Context); info.ActorName != "" {
			replacedBy = info.ActorName
		}
	}
	n := len(history)
	for _, f := range []struct{ field, old, new string }{
		{"poSheet", before.PoSheet, after.PoSheet},
		{"salesContract", before.SalesContract, after.SalesContract},
	} {
		if f.old != "" && f.old != f.new {
			history = append(history, models.PoAttachmentVersion{
				Field: f.field, URL: f.old, ReplacedAt: time.Now(), ReplacedByName: replacedBy,
			})
		}
	}
	if len(history) > n {
		raw, err := json.Marshal(history)
		if err != nil {
			return err
		}
		updates["attachment_history"] = datatypes.JSON(raw)
		after.AttachmentHistory = datatypes.JSON(raw)
	}

	if len(updates) == 0 {
		return nil
	}
	return tx.Model(&models.PoOrderBook{}).Where("id = ?", after.ID).UpdateColumns(updates).Error
}

// checkPoDeletable: only a Draft or Rejected PO may be deleted. One awaiting
// Audit has to be decided first; an approved one is cancelled through an
// edit request; Superseded and Cancelled POs stay for the audit trail.
func checkPoDeletable(po *models.PoOrderBook) error {
	switch po.Status {
	case models.PoStatusDraft, models.PoStatusRejected:
		return nil
	}
	return &models.PoLockedError{Status: po.Status}
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

// requirePoBuyerReach refuses (403 buyer_not_in_group) a partial user
// (access groups) acting on a PO of a buyer outside their groups. PO
// approvals are gated by role permission alone, so this is their only buyer
// check.
func requirePoBuyerReach(ctx context.Context, claims *authn.Claims, po *models.PoOrderBook) error {
	scope, err := rbac.UserAccessScope(ctx, config.DB, claims.UserID)
	if err != nil {
		return err
	}
	if !scope.AllowsBuyer(po.BuyerID) {
		return poRefuse(http.StatusForbidden, "buyer_not_in_group", "%s's buyer is not in any of your access groups", poLabel(po))
	}
	return nil
}

func poRowRef(po *models.PoOrderBook) dbmodel.RowRef {
	// BuyerID: a partial user (access groups) only acts on POs of their buyers.
	return dbmodel.RowRef{ID: po.ID, OwnerID: po.OUId, OwnerGroupID: po.OUGid, BuyerID: po.BuyerID, HasBuyer: true}
}

// canEditPo reports whether the caller may change po (the same grant a
// PUT/PATCH of it needs).
func canEditPo(ctx context.Context, claims *authn.Claims, po *models.PoOrderBook) bool {
	if poOrderBookController == nil {
		return false
	}
	policy := poOrderBookController.Service.Policy
	row := poRowRef(po)
	return dbmodel.AllowRow(ctx, policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, row, claims.UserID, claims.Role) ||
		dbmodel.AllowRow(ctx, policy, dbmodel.ActionPatchAll, dbmodel.ActionPatchLess, row, claims.UserID, claims.Role)
}

// poActorContext attaches the caller as the writer and nothing else — no
// expected version, so a PO saved inside another resource's request (e.g.
// a cost sheet approval) isn't checked against that resource's If-Match.
func poActorContext(ctx context.Context, id uint, name, role string) context.Context {
	return dbmodel.WithWriteInfo(ctx, &dbmodel.WriteInfo{ActorUserID: id, ActorName: name, ActorRole: role})
}

// savePoStep persists po (already changed in memory) as the next version,
// recording keys as the fields the step changed.
func savePoStep(ctx context.Context, tx *gorm.DB, po *models.PoOrderBook, current int, keys []string) error {
	sort.Strings(keys)
	return dbmodel.SaveVersioned[models.PoOrderBook](ctx, tx.WithContext(ctx), poResource, po, current, keys)
}

func poLabel(po *models.PoOrderBook) string {
	if po.PoNumber != "" {
		return "PO " + po.PoNumber
	}
	return "PO #" + strconv.FormatUint(uint64(po.ID), 10)
}

// logPoStep records one workflow step on the PO's timeline and publishes
// the PO's change to SSE subscribers.
func logPoStep(c *gin.Context, action, message string, before []byte, beforeRow, after *models.PoOrderBook, metadata map[string]any) {
	logRequestActivity(c, activityEntry{
		EntityType: poResource, EntityID: after.ID, EntityLabel: after.PoNumber,
		Action: action, BeforeJSON: before, After: after,
		OwnerID: after.OUId, OwnerGroupID: after.OUGid, RecordVersion: after.Version,
		Metadata: metadata, Message: message,
	})
	if poOrderBookController != nil && poOrderBookController.Service.OnChange != nil {
		poOrderBookController.Service.OnChange("patch", beforeRow, after)
	}
	// Whoever the PO now waits on hears about it (#1464).
	byName := ""
	if claims, ok := authz.ClaimsFromContext(c); ok {
		byName = claims.Name
	}
	notifyPoStep(beforeRow, after, byName)
}

func loadPo(db *gorm.DB, id uint) (*models.PoOrderBook, error) {
	var po models.PoOrderBook
	if err := db.First(&po, id).Error; err != nil {
		return nil, err
	}
	return &po, nil
}

type poDecisionBody struct {
	Comment string `json:"comment"`
}

func bindOptionalJSON(c *gin.Context, dst any) bool {
	if c.Request.ContentLength == 0 {
		return true
	}
	if err := c.ShouldBindJSON(dst); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return false
	}
	return true
}

// ---------------------------------------------------------------------------
// Duplicate check
// ---------------------------------------------------------------------------

type poDuplicateCheckBody struct {
	BuyerID    uint     `json:"buyerId"`
	PoNumbers  []string `json:"poNumbers"`
	ExcludeIDs []uint   `json:"excludeIds"`
}

type poDuplicateResult struct {
	PoNumber string                 `json:"poNumber"`
	Existing models.DuplicatePoInfo `json:"existing"`
}

// findPoDuplicates checks each of poNumbers for buyerID and returns the
// ones already held by a live PO.
func findPoDuplicates(db *gorm.DB, buyerID uint, poNumbers []string, excludeIDs []uint) ([]poDuplicateResult, error) {
	out := []poDuplicateResult{}
	seen := map[string]bool{}
	for _, n := range poNumbers {
		key := strings.ToLower(models.NormalizePoNumber(n))
		if key == "" || seen[key] {
			continue
		}
		seen[key] = true
		info, err := models.FindDuplicatePo(db, buyerID, n, excludeIDs...)
		if err != nil {
			return nil, err
		}
		if info != nil {
			out = append(out, poDuplicateResult{PoNumber: models.NormalizePoNumber(n), Existing: *info})
		}
	}
	return out, nil
}

// CheckPoDuplicates handles POST /api/v0.1/po-orderbook/check-duplicates
// {buyerId, poNumbers, excludeIds?} → {duplicates: [{poNumber, existing}]}.
// The same check every save runs (models.FindDuplicatePo), for the New
// Order form to warn before saving and for AI Extract results. Each
// duplicate names the PO already holding the number and who created it —
// across every merchant, since the clash it catches is usually another
// merchant on the same buyer.
func CheckPoDuplicates(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	var body poDuplicateCheckBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if body.BuyerID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "buyerId is required")
		return
	}
	dups, err := findPoDuplicates(config.DB, body.BuyerID, body.PoNumbers, body.ExcludeIDs)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, gin.H{"duplicates": dups})
}

// ---------------------------------------------------------------------------
// Submit / approve / reject / cancel
// ---------------------------------------------------------------------------

// submitPoTx moves one Draft/Rejected PO to Pending Approval, checking
// everything a submission needs: the caller may edit it, it has a PO
// number, a qty and a PO FOB, the number is not taken, and the order has a
// cost sheet (before that, its POs are approved with the order instead).
func submitPoTx(ctx context.Context, tx *gorm.DB, claims *authn.Claims, po *models.PoOrderBook) error {
	if !canEditPo(ctx, claims, po) {
		return dbmodel.ErrForbidden
	}
	if po.Status != models.PoStatusDraft && po.Status != models.PoStatusRejected {
		return poRefuse(http.StatusConflict, "illegal_transition", "%s is %s — only a Draft or Rejected PO can be submitted",
			poLabel(po), models.PoStatusLabel(po.Status))
	}
	var missing []string
	if strings.TrimSpace(po.PoNumber) == "" {
		missing = append(missing, "PO number")
	}
	if po.PoQty <= 0 {
		missing = append(missing, "PO qty")
	}
	if po.PoFob <= 0 {
		missing = append(missing, "PO FOB")
	}
	if len(missing) > 0 {
		return poRefuse(http.StatusUnprocessableEntity, "incomplete_po", "%s can't be submitted without %s", poLabel(po), strings.Join(missing, ", "))
	}
	if err := models.CheckDuplicatePo(tx, po.BuyerID, po.PoNumber, po.ID); err != nil {
		return err
	}
	hasSheet, err := models.OrderHasCostSheet(tx, po.OrderBookID)
	if err != nil {
		return err
	}
	if !hasSheet {
		return poRefuse(http.StatusConflict, "no_cost_sheet",
			"%s needs no submission yet: the order has no cost sheet, so its POs are approved when the order is added", poLabel(po))
	}
	now := time.Now()
	current := po.Version
	po.Status = models.PoStatusPendingApproval
	po.SubmittedByID, po.SubmittedByName, po.SubmittedAt = claims.UserID, claims.Name, &now
	return savePoStep(ctx, tx, po, current, []string{"status", "submittedById", "submittedByName", "submittedAt"})
}

// SubmitPoOrderBook handles POST /api/v0.1/po-orderbook/:id/submit — Draft
// (or Rejected) → Pending Approval. 409 no_cost_sheet until the
// order's cost sheet is approved; 409 duplicate_po if the number is taken.
func SubmitPoOrderBook(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}
	var po *models.PoOrderBook
	var before []byte
	var beforeRow models.PoOrderBook
	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		if po, err = loadPo(tx, id); err != nil {
			return err
		}
		if err := requirePoBuyerReach(ctx, claims, po); err != nil {
			return err
		}
		before, beforeRow = activity.Snapshot(po), *po
		return submitPoTx(ctx, tx, claims, po)
	})
	if err != nil {
		writePoWorkflowError(c, err)
		return
	}
	logPoStep(c, poActionSubmit, fmt.Sprintf("%s submitted %s for approval", claims.Name, poLabel(po)), before, &beforeRow, po, nil)
	httpx.OK(c, dto.ToPoOrderBookSummaryDTO(po))
}

type poSubmitFailure struct {
	PoID     uint   `json:"poId"`
	PoNumber string `json:"poNumber"`
	Code     string `json:"code"`
	Message  string `json:"message"`
}

// SubmitOrderPos handles POST /api/v0.1/orderbook/:id/submit-pos — submits
// every Draft / Rejected PO of the order the caller may edit, each in its
// own transaction so one PO's problem doesn't hold back the others.
// → {submitted: [PO], failed: [{poId, poNumber, code, message}]}.
func SubmitOrderPos(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderID, ok := parseIDParam(c)
	if !ok {
		return
	}
	ctx := actorContext(c, claims)
	var pos []models.PoOrderBook
	if err := config.DB.Where("order_book_id = ? AND status IN ?", orderID,
		[]string{models.PoStatusDraft, models.PoStatusRejected}).Order("id").Find(&pos).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	submitted := []dto.PoOrderBookSummaryDTO{}
	failed := []poSubmitFailure{}
	for i := range pos {
		po := &pos[i]
		before, beforeRow := activity.Snapshot(po), *po
		err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
			return submitPoTx(ctx, tx, claims, po)
		})
		if err != nil {
			f := poSubmitFailure{PoID: po.ID, PoNumber: po.PoNumber, Code: "error", Message: err.Error()}
			var we *poWorkflowError
			switch {
			case errors.As(err, &we):
				f.Code = we.code
			case errors.Is(err, dbmodel.ErrForbidden):
				f.Code, f.Message = "forbidden", "you can't submit this PO"
			default:
				if _, dup := models.AsDuplicatePoError(err); dup {
					f.Code = "duplicate_po"
				}
			}
			failed = append(failed, f)
			continue
		}
		logPoStep(c, poActionSubmit, fmt.Sprintf("%s submitted %s for approval", claims.Name, poLabel(po)), before, &beforeRow, po, nil)
		submitted = append(submitted, dto.ToPoOrderBookSummaryDTO(po))
	}
	httpx.OK(c, gin.H{"submitted": submitted, "failed": failed})
}

// poApprovalStage is who decides a pending PO next, by its status: Audit
// first (Pending Approval), then the CEO (Pending CEO).
type poApprovalStage struct {
	name              string // "Audit" / "CEO", for messages
	approvePerm       string
	rejectPerm        string
	next              string // the status an approval moves the PO to
	approveAction     string // activity action of an approval
	approveVerbSuffix string
}

func poStageFor(status string) (poApprovalStage, bool) {
	switch status {
	case models.PoStatusPendingApproval:
		return poApprovalStage{
			name: "Audit", approvePerm: rbac.PermPoAuditApprove, rejectPerm: rbac.PermPoAuditReject,
			next: models.PoStatusPendingCeo, approveAction: poActionAuditApprove,
			approveVerbSuffix: " — sent to the CEO for approval",
		}, true
	case models.PoStatusPendingCeo:
		return poApprovalStage{
			name: "CEO", approvePerm: rbac.PermPoCeoApprove, rejectPerm: rbac.PermPoCeoReject,
			next: models.PoStatusApproved, approveAction: poActionApprove,
		}, true
	}
	return poApprovalStage{}, false
}

// decidePo is the decision on a pending PO at its current stage: Audit
// approves a Pending Approval PO on to the CEO (Pending CEO); the CEO's
// approval makes it Approved, and only then does its qty count towards the
// cost sheet and the Capacity Board (costing.RefreshOrderBook). Either
// stage may reject it. The caller needs the stage's own permission —
// po:audit.* for Audit, po:ceo.* for the CEO.
func decidePo(c *gin.Context, approve bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body poDecisionBody
	if !bindOptionalJSON(c, &body) {
		return
	}
	comment := strings.TrimSpace(body.Comment)
	if !approve && comment == "" {
		httpx.Fail(c, http.StatusUnprocessableEntity, "reason_required", "say why the PO is rejected")
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}
	var po *models.PoOrderBook
	var stage poApprovalStage
	var before []byte
	var beforeRow models.PoOrderBook
	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		if po, err = loadPo(tx, id); err != nil {
			return err
		}
		if err := requirePoBuyerReach(ctx, claims, po); err != nil {
			return err
		}
		before, beforeRow = activity.Snapshot(po), *po
		var pending bool
		if stage, pending = poStageFor(po.Status); !pending {
			return poRefuse(http.StatusConflict, "illegal_transition", "%s is %s — only a PO pending approval can be decided",
				poLabel(po), models.PoStatusLabel(po.Status))
		}
		perm := stage.rejectPerm
		if approve {
			perm = stage.approvePerm
		}
		if rbac.Cache == nil || !rbac.Cache.Has(claims.Role, perm) {
			return poRefuse(http.StatusForbidden, "forbidden", "%s is waiting for %s — only %s can decide it now",
				poLabel(po), stage.name, stage.name)
		}
		now := time.Now()
		current := po.Version
		po.DecisionComment = comment
		if !approve {
			po.Status = models.PoStatusRejected
			po.RejectedByName, po.RejectedAt = claims.Name, &now
			return savePoStep(ctx, tx, po, current, []string{"status", "rejectedByName", "rejectedAt", "decisionComment"})
		}
		if err := models.CheckDuplicatePo(tx, po.BuyerID, po.PoNumber, po.ID); err != nil {
			return err
		}
		if problem := models.PoApprovalProblem(po.PoFob, po.Matrix); problem != "" {
			return poRefuse(http.StatusUnprocessableEntity, "po_incomplete",
				"%s can't be approved: %s — reject it so the merchant can correct it", poLabel(po), problem)
		}
		po.Status = stage.next
		if stage.next == models.PoStatusPendingCeo {
			po.AuditApprovedByID, po.AuditApprovedByName, po.AuditApprovedAt = claims.UserID, claims.Name, &now
			return savePoStep(ctx, tx, po, current, []string{"status", "auditApprovedById", "auditApprovedByName", "auditApprovedAt", "decisionComment"})
		}
		po.ApprovedByID, po.ApprovedByName, po.ApprovedAt = claims.UserID, claims.Name, &now
		if err := savePoStep(ctx, tx, po, current, []string{"status", "approvedById", "approvedByName", "approvedAt", "decisionComment"}); err != nil {
			return err
		}
		return costing.RefreshOrderBook(tx, po.OrderBookID)
	})
	if err != nil {
		writePoWorkflowError(c, err)
		return
	}
	action, msg := stage.approveAction, fmt.Sprintf("%s (%s) approved %s%s", claims.Name, stage.name, poLabel(po), stage.approveVerbSuffix)
	if !approve {
		action, msg = poActionReject, fmt.Sprintf("%s (%s) rejected %s", claims.Name, stage.name, poLabel(po))
	}
	if comment != "" {
		msg += ": " + comment
	}
	logPoStep(c, action, msg, before, &beforeRow, po, map[string]any{"comment": comment, "stage": stage.name})
	httpx.OK(c, dto.ToPoOrderBookSummaryDTO(po))
}

// ApprovePoOrderBook handles POST /api/v0.1/po-orderbook/:id/approve
// {comment?} — the approval at the PO's current stage: Audit
// (po:audit.approve) sends a Pending Approval PO to the CEO; the CEO
// (po:ceo.approve) approves a Pending CEO PO, whose qty then counts towards
// the cost sheet's material requirement and the Capacity Board.
func ApprovePoOrderBook(c *gin.Context) { decidePo(c, true) }

// RejectPoOrderBook handles POST /api/v0.1/po-orderbook/:id/reject
// {comment} — Audit (po:audit.reject) or, after Audit, the CEO
// (po:ceo.reject) rejects a pending PO. The merchant may revise and
// resubmit it (back to Audit); its PO number is free again meanwhile.
func RejectPoOrderBook(c *gin.Context) { decidePo(c, false) }

// CancelPoOrderBook handles POST /api/v0.1/po-orderbook/:id/cancel
// {comment?} — the merchant cancels a Draft (or Rejected) PO before it was
// ever approved. An approved PO is cancelled through an edit request
// instead, since it releases booked qty and capacity.
func CancelPoOrderBook(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body poDecisionBody
	if !bindOptionalJSON(c, &body) {
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}
	var po *models.PoOrderBook
	var before []byte
	var beforeRow models.PoOrderBook
	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		if po, err = loadPo(tx, id); err != nil {
			return err
		}
		if err := requirePoBuyerReach(ctx, claims, po); err != nil {
			return err
		}
		before, beforeRow = activity.Snapshot(po), *po
		if !canEditPo(ctx, claims, po) {
			return dbmodel.ErrForbidden
		}
		switch po.Status {
		case models.PoStatusDraft, models.PoStatusRejected:
		case models.PoStatusApproved:
			return poRefuse(http.StatusConflict, "edit_request_required",
				"%s is approved — raise an edit request to cancel it", poLabel(po))
		default:
			return poRefuse(http.StatusConflict, "illegal_transition", "%s is %s and can't be cancelled",
				poLabel(po), models.PoStatusLabel(po.Status))
		}
		current := po.Version
		po.Status = models.PoStatusCancelled
		po.DecisionComment = strings.TrimSpace(body.Comment)
		if err := savePoStep(ctx, tx, po, current, []string{"status", "decisionComment"}); err != nil {
			return err
		}
		return costing.RefreshOrderBook(tx, po.OrderBookID)
	})
	if err != nil {
		writePoWorkflowError(c, err)
		return
	}
	logPoStep(c, poActionCancel, fmt.Sprintf("%s cancelled %s", claims.Name, poLabel(po)), before, &beforeRow, po,
		map[string]any{"comment": po.DecisionComment})
	httpx.OK(c, dto.ToPoOrderBookSummaryDTO(po))
}

// settlePoOnSave runs after every create and update of a PO, in its
// transaction, and moves a Draft PO on by where its order stands:
//
//   - the order has a cost sheet: the PO was added after costing began
//     (Add PO, or a card added while editing the order), so it goes
//     straight to Pending Approval for Audit — no separate Submit. A
//     Rejected PO the merchant corrects (back to Draft on save) is
//     resubmitted the same way;
//   - no cost sheet yet and the order is live (added with "Add Now", Repeat
//     Order, Convert Costing, the Excel import): the PO is part of the
//     order as booked and is Approved with it;
//   - the order is still a draft: the PO stays Draft until the order is
//     added (its POs are saved again then, and approved).
func settlePoOnSave(tx *gorm.DB, po *models.PoOrderBook) error {
	if po == nil || po.Status != models.PoStatusDraft {
		return nil
	}
	var ob models.OrderBook
	if err := tx.Session(&gorm.Session{NewDB: true}).Select("id", "status", "order_no").
		First(&ob, po.OrderBookID).Error; err != nil {
		return err
	}
	hasSheet, err := models.OrderHasCostSheet(tx, po.OrderBookID)
	if err != nil {
		return err
	}
	var actorID uint
	actorName := po.UpdatedByName
	if tx.Statement != nil && tx.Statement.Context != nil {
		if info := dbmodel.WriteInfoFrom(tx.Statement.Context); info.ActorUserID != 0 {
			actorID, actorName = info.ActorUserID, info.ActorName
		}
	}
	now := time.Now()
	updates := map[string]any{}
	switch {
	case hasSheet:
		po.Status = models.PoStatusPendingApproval
		po.SubmittedByID, po.SubmittedByName, po.SubmittedAt = actorID, actorName, &now
		updates["submitted_by_id"], updates["submitted_by_name"], updates["submitted_at"] = actorID, actorName, now
	case !models.IsOrderBookDraftStatus(ob.Status):
		// An incomplete PO (FOB 0, no qty, sizes not adding up) is not
		// approved with its order: it stays Draft until it is corrected and
		// saved again (models.PoApprovalProblem).
		if models.PoApprovalProblem(po.PoFob, po.Matrix) != "" {
			return nil
		}
		po.Status = models.PoStatusApproved
		po.ApprovedByID, po.ApprovedByName, po.ApprovedAt = actorID, actorName, &now
		po.DecisionComment = "Approved with order " + ob.OrderNo
		updates["approved_by_id"], updates["approved_by_name"], updates["approved_at"] = actorID, actorName, now
		updates["decision_comment"] = po.DecisionComment
	default:
		return nil
	}
	updates["status"] = po.Status
	return tx.Session(&gorm.Session{NewDB: true}).Model(&models.PoOrderBook{}).
		Where("id = ?", po.ID).UpdateColumns(updates).Error
}

// ---------------------------------------------------------------------------
// Edit requests
// ---------------------------------------------------------------------------

type poChangeRequestBody struct {
	PoNumber *string         `json:"poNumber"`
	PoFob    *float64        `json:"poFob"`
	Matrix   json.RawMessage `json:"matrix"`
	Cancel   bool            `json:"cancel"`
	Reason   string          `json:"reason"`
}

type poFieldDiff struct {
	Old any `json:"old"`
	New any `json:"new"`
}

// CreatePoChangeRequest handles POST /api/v0.1/po-orderbook/:id/change-requests
// {poNumber?, poFob?, matrix?, cancel?, reason} — the merchant asks to
// change an Approved PO's PO number, qty breakdown or PO FOB, or to cancel
// it. Nothing changes on the PO until Audit approves; meanwhile it shows as
// Edit Requested and its approved figures stay in force. Ship date, PCD,
// destination and attachments aren't part of a request — they're edited on
// the PO directly.
func CreatePoChangeRequest(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body poChangeRequestBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var po *models.PoOrderBook
	var before []byte
	var beforeRow models.PoOrderBook
	var cr models.PoChangeRequest
	var summary []string
	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		if po, err = loadPo(tx, id); err != nil {
			return err
		}
		if err := requirePoBuyerReach(ctx, claims, po); err != nil {
			return err
		}
		before, beforeRow = activity.Snapshot(po), *po
		if !canEditPo(ctx, claims, po) {
			return dbmodel.ErrForbidden
		}
		switch po.Status {
		case models.PoStatusApproved:
		case models.PoStatusEditRequested:
			return poRefuse(http.StatusConflict, "edit_request_pending", "%s already has an edit request waiting for Audit", poLabel(po))
		default:
			return poRefuse(http.StatusConflict, "illegal_transition",
				"%s is %s — edit requests are only for approved POs (edit a draft directly)", poLabel(po), models.PoStatusLabel(po.Status))
		}

		types := []string{}
		diffs := map[string]poFieldDiff{}
		warnings := []string{}
		cr = models.PoChangeRequest{
			PoID: po.ID, OrderBookID: po.OrderBookID, BuyerID: po.BuyerID,
			NewPoNumber: po.PoNumber, NewPoFob: po.PoFob, NewMatrix: po.Matrix,
			NewPoQty: po.PoQty, NewPoValue: po.PoValue,
			Reason: strings.TrimSpace(body.Reason), Status: models.PoChangeRequestPending,
			RequestedByID: claims.UserID, RequestedByName: claims.Name, RequestedAt: time.Now(),
		}

		if body.Cancel {
			if body.PoNumber != nil || body.PoFob != nil || len(body.Matrix) > 0 {
				return poRefuse(http.StatusUnprocessableEntity, "invalid_body", "a cancellation can't also change the PO's fields")
			}
			if cr.Reason == "" {
				return poRefuse(http.StatusUnprocessableEntity, "reason_required", "say why the PO is being cancelled")
			}
			cr.Cancel = true
			types = append(types, models.PoChangeTypeCancel)
			diffs["status"] = poFieldDiff{Old: models.PoStatusLabel(po.Status), New: models.PoStatusLabel(models.PoStatusCancelled)}
			summary = append(summary, "cancel the PO")
		}

		if body.PoNumber != nil {
			n := models.NormalizePoNumber(*body.PoNumber)
			if n == "" {
				return poRefuse(http.StatusUnprocessableEntity, "invalid_body", "the new PO number can't be empty")
			}
			if n != models.NormalizePoNumber(po.PoNumber) {
				if err := models.CheckDuplicatePo(tx, po.BuyerID, n, po.ID); err != nil {
					return err
				}
				cr.NewPoNumber = n
				types = append(types, models.PoChangeTypePoNumber)
				diffs["poNumber"] = poFieldDiff{Old: po.PoNumber, New: n}
				summary = append(summary, fmt.Sprintf("PO number %s → %s (as a new PO)", po.PoNumber, n))
			}
		}

		if len(body.Matrix) > 0 && string(body.Matrix) != "null" {
			raw := datatypes.JSON(body.Matrix)
			if err := models.ValidatePoMatrix(raw); err != nil {
				return err
			}
			if !models.SamePoMatrix(po.Matrix, raw) {
				newQty := models.PoMatrixOrderQty(raw)
				if newQty <= 0 {
					return poRefuse(http.StatusUnprocessableEntity, "invalid_body", "the new PO qty must be more than 0 — to drop the PO, request a cancellation")
				}
				cr.NewMatrix, cr.NewPoQty = raw, newQty
				switch {
				case newQty > po.PoQty:
					types = append(types, models.PoChangeTypeQtyIncrease)
				case newQty < po.PoQty:
					types = append(types, models.PoChangeTypeQtyDecrease)
					warnings = append(warnings, fmt.Sprintf(
						"PO qty reduces from %d to %d — check materials already booked and line planning for this order", po.PoQty, newQty))
				default:
					types = append(types, models.PoChangeTypeQtyChange)
				}
				diffs["poQty"] = poFieldDiff{Old: po.PoQty, New: newQty}
				diffs["matrix"] = poFieldDiff{Old: json.RawMessage(po.Matrix), New: json.RawMessage(raw)}
				summary = append(summary, fmt.Sprintf("qty %d → %d", po.PoQty, newQty))
			}
		}

		if body.PoFob != nil {
			if *body.PoFob <= 0 {
				return poRefuse(http.StatusUnprocessableEntity, "invalid_body", "the new PO FOB must be more than 0")
			}
			if *body.PoFob != po.PoFob {
				cr.NewPoFob = *body.PoFob
				types = append(types, models.PoChangeTypeFob)
				diffs["poFob"] = poFieldDiff{Old: po.PoFob, New: *body.PoFob}
				summary = append(summary, fmt.Sprintf("FOB %s → %s", money(po.PoFob), money(*body.PoFob)))
			}
		}

		if len(types) == 0 {
			return poRefuse(http.StatusUnprocessableEntity, "nothing_to_change",
				"the request changes nothing — PO number, qty, PO FOB or cancellation need approval; ship date, PCD, destination and attachments can be edited directly")
		}
		if !cr.Cancel {
			if problem := models.PoApprovalProblem(cr.NewPoFob, cr.NewMatrix); problem != "" {
				return poRefuse(http.StatusUnprocessableEntity, "po_incomplete", "the edited PO is incomplete: %s", problem)
			}
		}
		cr.NewPoValue = models.PoValueFor(cr.NewPoQty, cr.NewPoFob)
		if cr.NewPoValue != po.PoValue && !cr.Cancel {
			diffs["poValue"] = poFieldDiff{Old: po.PoValue, New: cr.NewPoValue}
		}
		cr.ChangeTypes = mustJSON(types)
		cr.FieldDiffs = mustJSON(diffs)
		cr.Warnings = mustJSON(warnings)
		cr.OUId, cr.OUName, cr.OUGid = po.OUId, po.OUName, po.OUGid
		cr.CreatedByName, cr.CreatedByRole = claims.Name, claims.Role
		cr.UpdatedByName, cr.UpdatedByRole = claims.Name, claims.Role
		cr.Visibility = true
		if err := tx.Create(&cr).Error; err != nil {
			return err
		}

		current := po.Version
		po.Status = models.PoStatusEditRequested
		return savePoStep(ctx, tx, po, current, []string{"status"})
	})
	if err != nil {
		writePoWorkflowError(c, err)
		return
	}
	msg := fmt.Sprintf("%s requested a change to %s: %s", claims.Name, poLabel(po), strings.Join(summary, "; "))
	if cr.Reason != "" {
		msg += " — " + cr.Reason
	}
	logPoStep(c, poActionEditRequest, msg, before, &beforeRow, po, map[string]any{"changeRequestId": cr.ID})
	httpx.Created(c, cr)
}

// GetPoChangeRequests handles GET /api/v0.1/po-orderbook/:id/change-requests
// — the PO's edit requests, newest first (any the caller may see the PO of).
func GetPoChangeRequests(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	po, err := loadPo(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if !canSeePo(c.Request.Context(), claims, po) {
		writeServiceError(c, dbmodel.ErrForbidden)
		return
	}
	// A superseded PO's history continues on its replacement and back: list
	// the requests of every PO in the chain.
	ids := poChainIDs(config.DB, po)
	var out []models.PoChangeRequest
	if err := config.DB.Where("po_id IN ?", ids).Order("id desc").Find(&out).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if out == nil {
		out = []models.PoChangeRequest{}
	}
	httpx.OK(c, out)
}

func canSeePo(ctx context.Context, claims *authn.Claims, po *models.PoOrderBook) bool {
	if poOrderBookController == nil {
		return false
	}
	if hasPoApprovalPermission(claims.Role) {
		return true
	}
	policy := poOrderBookController.Service.Policy
	row := poRowRef(po)
	return dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, row, claims.UserID, claims.Role)
}

// poChainIDs is po plus every PO it superseded or was superseded by.
func poChainIDs(db *gorm.DB, po *models.PoOrderBook) []uint {
	ids := []uint{po.ID}
	seen := map[uint]bool{po.ID: true}
	cur := po
	for cur.SupersedesPoID != nil && !seen[*cur.SupersedesPoID] {
		prev, err := loadPo(db, *cur.SupersedesPoID)
		if err != nil {
			break
		}
		seen[prev.ID] = true
		ids = append(ids, prev.ID)
		cur = prev
	}
	cur = po
	for cur.SupersededByPoID != nil && !seen[*cur.SupersededByPoID] {
		next, err := loadPo(db, *cur.SupersededByPoID)
		if err != nil {
			break
		}
		seen[next.ID] = true
		ids = append(ids, next.ID)
		cur = next
	}
	return ids
}

// hasPoApprovalPermission: the role decides POs at some stage (Audit or CEO).
func hasPoApprovalPermission(role string) bool {
	return hasPoAuditPermission(role) || hasPoCeoPermission(role)
}

func hasPoAuditPermission(role string) bool {
	return rbac.Cache != nil && (rbac.Cache.Has(role, rbac.PermPoAuditApprove) || rbac.Cache.Has(role, rbac.PermPoAuditReject))
}

func hasPoCeoPermission(role string) bool {
	return rbac.Cache != nil && (rbac.Cache.Has(role, rbac.PermPoCeoApprove) || rbac.Cache.Has(role, rbac.PermPoCeoReject))
}

// decideChangeRequest is Audit's decision on a pending edit request.
func decideChangeRequest(c *gin.Context, approve bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body poDecisionBody
	if !bindOptionalJSON(c, &body) {
		return
	}
	comment := strings.TrimSpace(body.Comment)
	if !approve && comment == "" {
		httpx.Fail(c, http.StatusUnprocessableEntity, "reason_required", "say why the edit request is rejected")
		return
	}
	ctx := actorContext(c, claims)

	type logged struct {
		action, message string
		before          []byte
		beforeRow       models.PoOrderBook
		after           models.PoOrderBook
	}
	var logs []logged
	var cr models.PoChangeRequest
	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&cr, id).Error; err != nil {
			return err
		}
		if cr.Status != models.PoChangeRequestPending {
			return poRefuse(http.StatusConflict, "illegal_transition", "this edit request has already been decided")
		}
		po, err := loadPo(tx, cr.PoID)
		if err != nil {
			return err
		}
		if err := requirePoBuyerReach(ctx, claims, po); err != nil {
			return err
		}
		if po.Status != models.PoStatusEditRequested {
			return poRefuse(http.StatusConflict, "illegal_transition", "%s is %s, not waiting on an edit request",
				poLabel(po), models.PoStatusLabel(po.Status))
		}
		before, beforeRow := activity.Snapshot(po), *po
		now := time.Now()
		current := po.Version
		cr.DecidedByID, cr.DecidedByName, cr.DecidedAt, cr.DecisionComment = claims.UserID, claims.Name, &now, comment
		cr.UpdatedByName, cr.UpdatedByRole = claims.Name, claims.Role

		var types []string
		_ = json.Unmarshal(cr.ChangeTypes, &types)
		has := func(t string) bool {
			for _, x := range types {
				if x == t {
					return true
				}
			}
			return false
		}

		if !approve {
			cr.Status = models.PoChangeRequestRejected
			if err := tx.Save(&cr).Error; err != nil {
				return err
			}
			po.Status = models.PoStatusApproved
			if err := savePoStep(ctx, tx, po, current, []string{"status"}); err != nil {
				return err
			}
			logs = append(logs, logged{poActionEditRejected,
				fmt.Sprintf("%s rejected the edit request on %s: %s", claims.Name, poLabel(po), comment), before, beforeRow, *po})
			return nil
		}

		if !has(models.PoChangeTypeCancel) {
			if problem := models.PoApprovalProblem(cr.NewPoFob, cr.NewMatrix); problem != "" {
				return poRefuse(http.StatusUnprocessableEntity, "po_incomplete",
					"the edit request on %s can't be approved: %s — reject it so the merchant can correct it", poLabel(po), problem)
			}
		}
		cr.Status = models.PoChangeRequestApproved
		resultID := po.ID
		switch {
		case has(models.PoChangeTypeCancel):
			po.Status = models.PoStatusCancelled
			po.ApprovedByID, po.ApprovedByName, po.ApprovedAt = claims.UserID, claims.Name, &now
			po.DecisionComment = firstNonEmpty(comment, cr.Reason)
			if err := savePoStep(ctx, tx, po, current, []string{"status", "approvedById", "approvedByName", "approvedAt", "decisionComment"}); err != nil {
				return err
			}
			logs = append(logs, logged{poActionCancel,
				fmt.Sprintf("%s approved the cancellation of %s", claims.Name, poLabel(po)), before, beforeRow, *po})

		case has(models.PoChangeTypePoNumber):
			// A new PO replaces the old one, which is kept as Superseded.
			if err := models.CheckDuplicatePo(tx, po.BuyerID, cr.NewPoNumber, po.ID); err != nil {
				return err
			}
			next := *po
			next.ID = 0
			next.Version = 1
			next.CreatedAt, next.UpdatedAt = time.Time{}, time.Time{}
			next.PoNumber = cr.NewPoNumber
			next.PoFob = cr.NewPoFob
			next.Matrix = cr.NewMatrix
			next.Status = models.PoStatusApproved
			next.ApprovedByID, next.ApprovedByName, next.ApprovedAt = claims.UserID, claims.Name, &now
			next.SubmittedByID, next.SubmittedByName, next.SubmittedAt = cr.RequestedByID, cr.RequestedByName, &cr.RequestedAt
			next.DecisionComment = comment
			next.RejectedByName, next.RejectedAt = "", nil
			oldID := po.ID
			next.SupersedesPoID, next.SupersededByPoID = &oldID, nil
			// The new number comes from the approved request, not the PO file.
			next.AiFields = models.PoWithoutAiField(next.AiFields, models.PoAiFieldPoNumber)
			if err := tx.Create(&next).Error; err != nil {
				return err
			}
			// The new PO belongs to the merchant who asked for it, as the old one
			// did — not to the approver whose request created the row.
			if err := tx.Model(&models.PoOrderBook{}).Where("id = ?", next.ID).
				UpdateColumns(map[string]any{"created_by_name": firstNonEmpty(cr.RequestedByName, po.CreatedByName)}).Error; err != nil {
				return err
			}
			next.CreatedByName = firstNonEmpty(cr.RequestedByName, po.CreatedByName)
			resultID = next.ID
			newID := next.ID
			po.Status = models.PoStatusSuperseded
			po.SupersededByPoID = &newID
			if err := savePoStep(ctx, tx, po, current, []string{"status", "supersededByPoId"}); err != nil {
				return err
			}
			logs = append(logs,
				logged{poActionSuperseded,
					fmt.Sprintf("%s approved the PO number change: %s is superseded by PO %s", claims.Name, poLabel(po), next.PoNumber),
					before, beforeRow, *po},
				logged{activity.ActionCreate,
					fmt.Sprintf("%s approved PO %s, replacing PO %s", claims.Name, next.PoNumber, po.PoNumber),
					nil, models.PoOrderBook{}, next})

		default:
			po.PoFob = cr.NewPoFob
			po.Matrix = cr.NewMatrix
			po.Status = models.PoStatusApproved
			po.ApprovedByID, po.ApprovedByName, po.ApprovedAt = claims.UserID, claims.Name, &now
			po.DecisionComment = comment
			if err := savePoStep(ctx, tx, po, current, []string{"poFob", "matrix", "poQty", "poValue", "status", "approvedById", "approvedByName", "approvedAt", "decisionComment"}); err != nil {
				return err
			}
			logs = append(logs, logged{poActionEditApproved,
				fmt.Sprintf("%s approved the edit request on %s", claims.Name, poLabel(po)), before, beforeRow, *po})
		}
		cr.ResultPoID = &resultID
		if err := tx.Save(&cr).Error; err != nil {
			return err
		}
		return costing.RefreshOrderBook(tx, po.OrderBookID)
	})
	if err != nil {
		writePoWorkflowError(c, err)
		return
	}
	for i := range logs {
		l := &logs[i]
		var beforeRow *models.PoOrderBook
		if l.before != nil {
			beforeRow = &l.beforeRow
		}
		logPoStep(c, l.action, l.message, l.before, beforeRow, &l.after, map[string]any{"changeRequestId": cr.ID, "comment": comment})
	}
	httpx.OK(c, cr)
}

// ApprovePoChangeRequest handles POST /api/v0.1/po-change-requests/:id/approve
// {comment?} (po:audit.approve). A qty / FOB change is applied to the PO in
// place; a PO number change creates the new PO and marks the old one
// Superseded; a cancellation cancels the PO. Material qty and capacity are
// recomputed in the same transaction.
func ApprovePoChangeRequest(c *gin.Context) { decideChangeRequest(c, true) }

// RejectPoChangeRequest handles POST /api/v0.1/po-change-requests/:id/reject
// {comment} (po:audit.reject) — the PO stays as it was, Approved.
func RejectPoChangeRequest(c *gin.Context) { decideChangeRequest(c, false) }

// ---------------------------------------------------------------------------
// Audit approval queue
// ---------------------------------------------------------------------------

type poApprovalRow struct {
	dto.PoOrderBookSummaryDTO
	OrderNo     string  `json:"orderNo"`
	StyleNum    string  `json:"styleNum"`
	Factory     string  `json:"factory"`
	StyleFob    float64 `json:"styleFob"`
	MerchantRow string  `json:"merchant"`
}

type poChangeRequestRow struct {
	models.PoChangeRequest
	PoNumber     string  `json:"poNumber"`
	BuyerName    string  `json:"buyerName"`
	OrderNo      string  `json:"orderNo"`
	StyleNum     string  `json:"styleNum"`
	CurrentQty   int     `json:"currentQty"`
	CurrentFob   float64 `json:"currentFob"`
	CurrentValue float64 `json:"currentValue"`
}

// GetPoApprovals handles GET /api/v0.1/po-orderbook/approvals — the
// approver's queue, oldest first, each with its order's number and style:
// for Audit (po:audit.*) every PO pending approval and every pending edit
// request; for the CEO (po:ceo.*) every PO Audit approved, waiting for the
// CEO. A role holding both sees both.
func GetPoApprovals(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	if !hasPoApprovalPermission(claims.Role) {
		writeServiceError(c, dbmodel.ErrForbidden)
		return
	}
	type orderInfo struct {
		ID       uint
		OrderNo  string
		StyleNum string
		Factory  string
		Fob      float64
	}
	orders := map[uint]orderInfo{}
	loadOrders := func(ids []uint) error {
		var missing []uint
		for _, id := range ids {
			if _, ok := orders[id]; !ok {
				missing = append(missing, id)
			}
		}
		if len(missing) == 0 {
			return nil
		}
		var rows []orderInfo
		if err := config.DB.Table("orderbook").Select("id, order_no, style_num, factory, fob").
			Where("id IN ?", missing).Scan(&rows).Error; err != nil {
			return err
		}
		for _, r := range rows {
			orders[r.ID] = r
		}
		return nil
	}

	// Each approver sees the POs waiting at their own stage: Audit the
	// Pending Approval ones, the CEO the Pending CEO ones Audit passed on.
	// Edit requests are Audit's alone.
	isAudit, isCeo := hasPoAuditPermission(claims.Role), hasPoCeoPermission(claims.Role)
	var statuses []string
	if isAudit {
		statuses = append(statuses, models.PoStatusPendingApproval)
	}
	if isCeo {
		statuses = append(statuses, models.PoStatusPendingCeo)
	}
	// Access groups: a partial approver's queue holds only their buyers.
	posQ, err := rbac.RestrictQueryToUserBuyers(c.Request.Context(), config.DB,
		config.DB.Where("status IN ?", statuses), claims.UserID, "po_orderbook.buyer_id")
	if err != nil {
		writeServiceError(c, err)
		return
	}
	var pos []models.PoOrderBook
	if err := posQ.Order("submitted_at, id").Find(&pos).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var crs []models.PoChangeRequest
	if isAudit {
		crQ, err := rbac.RestrictQueryToUserBuyers(c.Request.Context(), config.DB,
			config.DB.Where("status = ?", models.PoChangeRequestPending), claims.UserID, "po_change_requests.buyer_id")
		if err != nil {
			writeServiceError(c, err)
			return
		}
		if err := crQ.Order("requested_at, id").Find(&crs).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	ids := []uint{}
	for _, p := range pos {
		ids = append(ids, p.OrderBookID)
	}
	poIDs := []uint{}
	for _, r := range crs {
		ids = append(ids, r.OrderBookID)
		poIDs = append(poIDs, r.PoID)
	}
	if err := loadOrders(ids); err != nil {
		writeServiceError(c, err)
		return
	}
	crPos := map[uint]models.PoOrderBook{}
	if len(poIDs) > 0 {
		var rows []models.PoOrderBook
		if err := config.DB.Where("id IN ?", poIDs).Find(&rows).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, r := range rows {
			crPos[r.ID] = r
		}
	}

	outPos := make([]poApprovalRow, 0, len(pos))
	for i := range pos {
		o := orders[pos[i].OrderBookID]
		outPos = append(outPos, poApprovalRow{
			PoOrderBookSummaryDTO: dto.ToPoOrderBookSummaryDTO(&pos[i]),
			OrderNo:               o.OrderNo, StyleNum: o.StyleNum, Factory: o.Factory, StyleFob: o.Fob,
			MerchantRow: firstNonEmpty(pos[i].SubmittedByName, pos[i].CreatedByName),
		})
	}
	outCrs := make([]poChangeRequestRow, 0, len(crs))
	for _, r := range crs {
		p := crPos[r.PoID]
		o := orders[r.OrderBookID]
		outCrs = append(outCrs, poChangeRequestRow{
			PoChangeRequest: r, PoNumber: p.PoNumber, BuyerName: p.BuyerName,
			OrderNo: o.OrderNo, StyleNum: o.StyleNum,
			CurrentQty: p.PoQty, CurrentFob: p.PoFob, CurrentValue: p.PoValue,
		})
	}
	httpx.OK(c, gin.H{"pos": outPos, "changeRequests": outCrs})
}

// ---------------------------------------------------------------------------

func mustJSON(v any) datatypes.JSON {
	raw, err := json.Marshal(v)
	if err != nil {
		return datatypes.JSON("null")
	}
	return datatypes.JSON(raw)
}

func money(v float64) string { return strconv.FormatFloat(v, 'f', -1, 64) }
