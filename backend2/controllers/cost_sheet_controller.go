package controllers

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"sort"
	"strings"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// costSheetAccessPolicy resolves fresh per call (not cached at package-init
// time, since it needs config.DB, which isn't connected until main() runs)
// — the same 9-action scheme (see dbmodel.Allow/Action*) registry.go's
// generic controllers use for Item/PI/etc, applied by hand here because
// CostSheet's Create/Update orchestrate several related tables in one
// request and so doesn't go through GenericService (see generic.go's
// package doc).
func costSheetAccessPolicy() dbmodel.AccessPolicy {
	return rbac.Cache.AccessPolicyFor(rbac.ResourceCostSheet, rbac.NewAssignmentRepo(config.DB))
}

// costSheetResource is the key cost sheet revisions are stored under.
var costSheetResource = dbmodel.ResourceName[models.CostSheet]()

// costSheetConflictRecord attaches the latest cost sheet to a version
// conflict so the client can refresh itself from the 409 alone: the full
// detail for a caller with view.all, the summary for view.less. Any other
// error passes through unchanged. A dbmodel.ErrForbidden from a retry loop
// likewise passes through for writeServiceError to map.
func costSheetConflictRecord(ctx context.Context, claims *authn.Claims, id uint, err error) error {
	ce, ok := dbmodel.AsVersionConflict(err)
	if !ok {
		return err
	}
	var latest models.CostSheet
	if config.DB.WithContext(ctx).
		Preload("Items", func(db *gorm.DB) *gorm.DB { return db.Order("id asc") }).
		Preload("ItemSets").Preload("OrderBreak").Preload("Feasibility").Preload("FeasibilitySub").
		First(&latest, id).Error != nil {
		return ce
	}
	ce.Details.CurrentVersion = latest.Version
	policy := costSheetAccessPolicy()
	switch {
	case dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, "", costSheetRef(&latest), claims.UserID, claims.Role):
		ce.Details.Record = dto.ToCostSheetDetailDTO(latest)
	case dbmodel.AllowRow(ctx, policy, "", dbmodel.ActionViewLess, costSheetRef(&latest), claims.UserID, claims.Role):
		ce.Details.Record = dto.ToCostSheetSummaryDTO(latest)
	}
	return ce
}

func forbidCostSheetAction(c *gin.Context) {
	httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
}

// costSheetRef is the access-check reference for a cost sheet: it is its own
// shareable root, so grants on it apply.
func costSheetRef(cs *models.CostSheet) dbmodel.RowRef {
	return dbmodel.RowRef{ID: cs.ID, GrantID: cs.ID, OwnerID: cs.OUId, OwnerGroupID: cs.OUGid}
}

// ownRowRef is the reference for a row nothing is shared under (an order
// book, say): ownership and group only, no grant lookup.
func ownRowRef(id, ownerID, groupID uint) dbmodel.RowRef {
	return dbmodel.RowRef{ID: id, OwnerID: ownerID, OwnerGroupID: groupID}
}

// requireBuyerReach answers 403 buyer_not_in_group and returns false when
// the caller is a partial user (access groups, internal/rbac/access_group.go)
// and buyerID is not one of their buyers. A head always passes.
func requireBuyerReach(c *gin.Context, claims *authn.Claims, buyerID uint) bool {
	ids, restricted := dbmodel.BuyerScopeFor(c.Request.Context(), costSheetAccessPolicy(), claims.UserID)
	if !restricted || dbmodel.ContainsID(ids, buyerID) {
		return true
	}
	httpx.Fail(c, http.StatusForbidden, "buyer_not_in_group", "this buyer is not in any of your access groups")
	return false
}

// bodyBuyerID reads a top-level "buyerId" from a JSON body; 0 when absent
// or not a number.
func bodyBuyerID(raw []byte) uint {
	var body struct {
		BuyerID *uint `json:"buyerId"`
	}
	if json.Unmarshal(raw, &body) != nil || body.BuyerID == nil {
		return 0
	}
	return *body.BuyerID
}

// orderBookBuyerID is an order's buyer, 0 when it has none or is gone.
func orderBookBuyerID(ctx context.Context, id uint) uint {
	var ids []uint
	if err := config.DB.WithContext(ctx).Table("orderbook").Where("id = ?", id).Pluck("buyer_id", &ids).Error; err != nil || len(ids) == 0 {
		return 0
	}
	return ids[0]
}

// newRowGroup picks the group a new row created by the caller belongs to.
// Claims carry no group yet, so the policy chooses from the caller's
// memberships; claimed is kept when the policy has no opinion.
func newRowGroup(c *gin.Context, policy dbmodel.AccessPolicy, claims *authn.Claims) uint {
	if policy.OwnerGroup != nil {
		if gid, ok := policy.OwnerGroup(c.Request.Context(), claims.UserID, claims.GroupID); ok {
			return gid
		}
	}
	return claims.GroupID
}

// scopeCostSheetList narrows a cost sheet list query to what the caller may
// see (?scope=all asks for everything their groups hold view.all on, the
// default for their own and shared rows) and writes the 403 itself when they
// may not list at all. Callers without group memberships keep the
// role-string behaviour (own rows, or every row for view.all holders).
func scopeCostSheetList(c *gin.Context, claims *authn.Claims, query *gorm.DB) (*gorm.DB, bool) {
	return scopeCostSheetTable(c, claims, query, "cost_sheets", "cost_sheets.id", "ou_id")
}

// scopeCostSheetTable is scopeCostSheetList for a query over a different
// table that CostSheet's permissions still govern — orderbook, whose rows
// are read under the same costsheet:view.less/.all split (see
// registry.go's costSheetScoped).
//
// table/idExpr are what a group scope filters on; idExpr is empty for a
// table with no resource-level grants of its own, exactly as
// GetPoOrderBookOrderSummaries passes it. ownerExpr is the owner column
// the "mine" scope compares, qualified ("orderbook.ou_id") whenever the
// query joins two tables that both have an ou_id — Postgres rejects the
// bare name as ambiguous there.
//
// On top of all that, a partial user (access groups, internal/rbac/
// access_group.go) only gets rows of their buyers: table.buyer_id is ANDed
// on, so nothing above can widen past it.
func scopeCostSheetTable(c *gin.Context, claims *authn.Claims, query *gorm.DB, table, idExpr, ownerExpr string) (*gorm.DB, bool) {
	scoped, ok := scopeCostSheetTableByGroup(c, claims, query, table, idExpr, ownerExpr)
	if !ok {
		return nil, false
	}
	ids, restricted := dbmodel.BuyerScopeFor(c.Request.Context(), costSheetAccessPolicy(), claims.UserID)
	if !restricted {
		return scoped, true
	}
	return dbmodel.RestrictToBuyers(scoped, table+".buyer_id", ids), true
}

// scopeCostSheetTableByGroup is scopeCostSheetTable without the access group
// filter.
func scopeCostSheetTableByGroup(c *gin.Context, claims *authn.Claims, query *gorm.DB, table, idExpr, ownerExpr string) (*gorm.DB, bool) {
	ctx := c.Request.Context()
	policy := costSheetAccessPolicy()
	scopeAll := c.Query("scope") == "all"

	mode := dbmodel.ListModeMine
	if scopeAll {
		mode = dbmodel.ListModeAll
	}
	// The sheets of the buyers Head of CAD assigned the caller are listed on
	// top of whatever else they may see, in either scope. Only for a query
	// over cost sheets themselves (idExpr set).
	var buyerSheets *gorm.DB
	if idExpr != "" {
		buyerSheets = rbac.CadBuyerSheetIDs(ctx, config.DB, claims.UserID)
	}

	if scope, allowed, handled := dbmodel.ScopeFor(ctx, policy, claims.UserID, mode); handled {
		switch {
		case !allowed && buyerSheets != nil:
			return query.Where(idExpr+" IN (?)", buyerSheets), true
		case !allowed:
			forbidCostSheetAction(c)
			return nil, false
		case buyerSheets != nil:
			scoped := scope(config.DB.Table(table).Select(idExpr), table, idExpr)
			return query.Where("("+idExpr+" IN (?) OR "+idExpr+" IN (?))", scoped, buyerSheets), true
		}
		return scope(query, table, idExpr), true
	}

	switch {
	case scopeAll && !dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewAll),
		!scopeAll && !dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewLess) &&
			!dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewAll):
		if buyerSheets != nil {
			return query.Where(idExpr+" IN (?)", buyerSheets), true
		}
		forbidCostSheetAction(c)
		return nil, false
	}
	if !scopeAll {
		if buyerSheets != nil {
			return query.Where("("+ownerExpr+" = ? OR "+idExpr+" IN (?))", claims.UserID, buyerSheets), true
		}
		query = query.Where(ownerExpr+" = ?", claims.UserID)
	}
	return query, true
}

// GetCostSheetSummaries handles GET /api/v0.1/cost-sheets/summary — the data
// source for the Development list table. Loads only the columns the DTO
// needs and returns only CostSheetSummaryDTO fields, never the full
// CostSheet/Order/Item rows.
//
// Requires costsheet:view.less (own rows only — the default) or, with
// ?scope=all, costsheet:view.all (every row). Rows the caller can only see
// via a resource-scoped Assignment (not ownership) don't appear in this
// list even so — same limitation as GenericService.ListMine, see its doc.
//
// Optional query param: ?status=125_dn_draft filters to that
// CostSheet.Status (the Development page only wants draft rows; other
// pages, e.g. Approved Development, will pass a different status).
func GetCostSheetSummaries(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var costSheets []models.CostSheet

	query := config.DB.
		// ou_id (not the old, orphaned user_id column) is what
		// dto.ToCostSheetSummaryDTO's OwnerID field reads — omitting it here
		// would silently leave OwnerID at its zero value on every row.
		Select("id, order_no, buyer_id, buyer, style, label, dev_type, status, ou_id, child_id").
		Preload("Items", func(db *gorm.DB) *gorm.DB {
			return db.
				Select("id, cost_sheet_id, category, item_name").
				Where("category = ?", models.ItemCategoryFabric).
				Order("id asc")
		})

	query, ok = scopeCostSheetList(c, claims, query)
	if !ok {
		return
	}

	if status := c.Query("status"); status != "" {
		query = query.Where("status = ?", status)
	}

	if err := query.Find(&costSheets).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, dto.ToCostSheetSummaryDTOs(costSheets))
}

// GetCostSheet handles GET /api/v0.1/cost-sheets/:id — the full cost sheet
// detail (fabrics/trims/packing/mis/other, item sets, order breaks,
// feasibility), used by the frontend's duplicate flow and the costing
// detail/edit screen. See CostSheetDetailDTO for the response shape and its
// caveats.
//
// Returns the full CostSheetDetailDTO if the caller holds costsheet:view.all
// (every row); costsheet:view.less (own row, or resource-scoped-assigned to
// it) gets the lighter CostSheetSummaryDTO instead — same "less"/"ALL"
// field-shape split GenericService.Get applies to every generic model.
func GetCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var costSheet models.CostSheet
	err := config.DB.
		Preload("Items", func(db *gorm.DB) *gorm.DB { return db.Order("id asc") }).
		Preload("ItemSets").
		Preload("OrderBreak").
		Preload("Feasibility").
		Preload("FeasibilitySub").
		First(&costSheet, id).Error
	if err != nil {
		writeServiceError(c, err)
		return
	}

	policy := costSheetAccessPolicy()
	ctx := c.Request.Context()
	switch {
	case dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, "", costSheetRef(&costSheet), claims.UserID, claims.Role):
		c.JSON(http.StatusOK, dto.ToCostSheetDetailDTO(costSheet))
	case dbmodel.AllowRow(ctx, policy, "", dbmodel.ActionViewLess, costSheetRef(&costSheet), claims.UserID, claims.Role):
		c.JSON(http.StatusOK, dto.ToCostSheetSummaryDTO(costSheet))
	default:
		forbidCostSheetAction(c)
	}
}

// CreateCostSheet handles POST /api/v0.1/cost-sheets — backs the Add
// Development Costing dialog. Accepts the flat request shape (see
// CostSheetUpsertRequest) and returns the created cost sheet in the same
// shape GetCostSheet returns, so the frontend can read .id off the response
// the same way either way.
//
// Requires costsheet:create. Stamps the caller as the row's immutable
// Origin (see dbmodel.Base.SetOrigin) — previously this was a TODO left as
// the zero value, meaning every cost sheet's ou_id came back 0 forever and
// no ownership-based access control could ever work for CostSheet. Now that
// authz.AuthMiddleware/claims exist (Phase 3), there's no reason left not
// to stamp it, the same way every GenericService-backed model already does.
func CreateCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	createPolicy := costSheetAccessPolicy()
	if !dbmodel.CanAction(c.Request.Context(), createPolicy, claims.UserID, claims.Role, dbmodel.ActionCreate) {
		forbidCostSheetAction(c)
		return
	}

	var req dto.CostSheetUpsertRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// A standalone sheet is costed for a buyer from the master, not a typed
	// name: the buyer must be picked (and selectable, which the model's
	// applyBuyer checks while saving). Sheets made from an order take the
	// order's buyer instead (SaveOrderCostSheet).
	if req.BuyerID == nil || *req.BuyerID == 0 {
		writeServiceError(c, &models.ValidationErrors{Errors: []models.FieldValidationError{{
			Field: "buyerId", Tag: "required", Message: "pick the buyer this cost sheet is for",
		}}})
		return
	}
	if !requireBuyerReach(c, claims, *req.BuyerID) {
		return
	}

	costSheet := req.ToCostSheet()
	costSheet.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: newRowGroup(c, createPolicy, claims)})
	// A new cost sheet starts as created ("100_cs_draft"). Clients that
	// still send the draft status on create are normalised rather than
	// rejected by CheckNew — they mean "a fresh draft", which is what
	// created is.
	if costSheet.Status == "" || costSheet.Status == models.CostSheetStatusDraft {
		costSheet.Status = models.CostSheetStatusCreated
	}
	if err := dbmodel.CheckNew(&costSheet); err != nil {
		writeServiceError(c, err)
		return
	}

	if err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&costSheet).Error; err != nil {
			return err
		}
		return AfterCreateCostSheet(tx, &costSheet)
	}); err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "create", dto.ToCostSheetSummaryDTO(costSheet))
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action: activity.ActionCreate, After: &costSheet,
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
	})

	c.JSON(http.StatusCreated, dto.ToCostSheetDetailDTO(costSheet))
}

// AfterCreateCostSheet writes the new row's human-readable order number —
// which is also the OAN the Order Book shows — straight to the database,
// since OrderNo is read-only for clients (see models.CostSheet.
// ReadOnlyFields). Ported from basemodel-playground's costsheet.AfterCreate.
//
// A sheet started from an order-book row is numbered from that ORDER
// (CostSheetOrderNo below), not from its own id: the order exists first
// and its cost sheet row isn't created until someone saves one (adds an
// item, etc.), so numbering by the sheet's own id would mean an order has
// no number until then — and a different one from the id the order was
// booked under. A development sheet with no order keeps being numbered by
// its own id.
func AfterCreateCostSheet(tx *gorm.DB, costSheet *models.CostSheet) error {
	orderNo, err := CostSheetOrderNo(tx, costSheet)
	if err != nil {
		return err
	}
	if err := tx.Model(costSheet).UpdateColumn("order_no", orderNo).Error; err != nil {
		return err
	}
	costSheet.OrderNo = orderNo

	// The T&A page's File & Approvals rows, each with its own FA usn.
	fileApprovals := models.NewDefaultFileApprovals(costSheet)
	if err := tx.Omit(clause.Associations).Create(&fileApprovals).Error; err != nil {
		return err
	}
	costSheet.FileApprovals = fileApprovals
	return nil
}

// UpdateCostSheet handles PUT /api/v0.1/cost-sheets/:id. Loads the existing
// row first and applies the request onto it (rather than overwriting
// wholesale), so fields CostSheetUpsertRequest doesn't cover — Items,
// ItemSets, PublicID, ChildID, etc. — are left exactly as they were.
// CostSheet.BeforeSave still guards ChildID on top of this.
//
// Requires costsheet:update.any (any row) or costsheet:update.mine (own row,
// or resource-scoped-assigned to it).
func UpdateCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req dto.CostSheetUpsertRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	// A partial user cannot move a sheet to a buyer outside their groups.
	if req.BuyerID != nil && *req.BuyerID != 0 && !requireBuyerReach(c, claims, *req.BuyerID) {
		return
	}

	var costSheet models.CostSheet
	var previousStatus string
	var beforeJSON []byte
	err := dbmodel.WithRetry(func() error {
		costSheet = models.CostSheet{}
		if err := config.DB.First(&costSheet, id).Error; err != nil {
			return err
		}
		policy := costSheetAccessPolicy()
		if !dbmodel.AllowRow(ctx, policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
			return dbmodel.ErrForbidden
		}

		current := costSheet.Version
		previousStatus = costSheet.Status
		// Captured before ApplyTo, which overlays the request in place —
		// see dbmodel.ActivityEvent.BeforeJSON for why a copy taken after
		// would report the new values as the old ones.
		beforeJSON = activity.Snapshot(&costSheet)
		req.ApplyTo(&costSheet)
		if err := checkCostSheetTransition(previousStatus, costSheet.Status); err != nil {
			return err
		}
		if err := checkCostSheetDecision(claims.Role, previousStatus, costSheet.Status); err != nil {
			return err
		}
		// The day the CEO approved it: the USN Pool's Due Day counts from it.
		models.StampCeoApprovalBy(&costSheet, claims.Name, time.Now())
		// The day it arrived at the CEO: the CEO list's Due Since counts from it.
		models.StampCeoSubmit(&costSheet, time.Now())
		// A PUT replaces the sheet's whole header, so it carries no "changed
		// fields" set: a stale one always conflicts (see dbmodel.CheckVersion).
		return config.DB.Transaction(func(tx *gorm.DB) error {
			return dbmodel.SaveVersioned[models.CostSheet](ctx, tx, costSheetResource, &costSheet, current, nil)
		})
	})
	if err != nil {
		writeServiceError(c, costSheetConflictRecord(ctx, claims, id, err))
		return
	}
	setMergedHeader(c, info)
	publishCostSheetStatusChange(&costSheet, previousStatus)
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "update", dto.ToCostSheetSummaryDTO(costSheet))
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action: activity.ActionUpdate, BeforeJSON: beforeJSON, After: &costSheet,
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
	})

	c.JSON(http.StatusOK, dto.ToCostSheetDetailDTO(costSheet))
}

// checkCostSheetTransition rejects an illegal status move with
// dbmodel.ErrIllegalTransition (409) — from == to (the common case, status
// untouched by this write) is always legal, see dbmodel.Transitions.
// CanTransition.
func checkCostSheetTransition(from, to string) error {
	return dbmodel.CheckTransition(&models.CostSheet{Order: models.Order{Status: from}}, &models.CostSheet{Order: models.Order{Status: to}})
}

// costSheetStagePermissions is the approve and send-back key of each
// approval stage, by models.CostSheetApprovalStage.Role. Kept here rather
// than on the stage because models can't import rbac.
var costSheetStagePermissions = map[string]struct{ approve, sendBack string }{
	"ie":    {rbac.PermCostSheetIeApprove, rbac.PermCostSheetIeSendBack},
	"audit": {rbac.PermCostSheetAuditApprove, rbac.PermCostSheetAuditSendBack},
	"ceo":   {rbac.PermCostSheetCeoApprove, rbac.PermCostSheetCeoSendBack},
}

// checkCostSheetDecision rejects a status move out of an approval stage's
// review with dbmodel.ErrForbidden (403) unless role holds that stage's
// permission: its send-back key for a Send Back, its approve key for any
// other move on (the next stage, or the legacy approved code). Run after
// checkCostSheetTransition, which has already ruled out illegal moves — so
// a merchant's patch.less can no longer approve their own sheet, nor can a
// full-access role act for a stage that isn't theirs.
func checkCostSheetDecision(role, from, to string) error {
	if from == to {
		return nil
	}
	stage := models.CostSheetStageAwaitingReview(from)
	if stage == nil {
		// Not under review — but a draft may still jump straight to the
		// legacy approved code, which only the final approver may do.
		if to == models.CostSheetStatusApproved || to == models.CostSheetStatusCeoApproved {
			return requireCostSheetPermission(role, rbac.PermCostSheetCeoApprove)
		}
		return nil
	}
	perms, ok := costSheetStagePermissions[stage.Role]
	if !ok {
		return dbmodel.ErrForbidden
	}
	key := perms.approve
	if to == stage.SentBack {
		key = perms.sendBack
	}
	return requireCostSheetPermission(role, key)
}

// costSheetStageRoleForKey is the stage role (models.CostSheetApprovalStage
// .Role) each approve / send-back key belongs to, built from
// costSheetStagePermissions.
var costSheetStageRoleForKey = func() map[string]string {
	m := make(map[string]string, 2*len(costSheetStagePermissions))
	for role, p := range costSheetStagePermissions {
		m[p.approve] = role
		m[p.sendBack] = role
	}
	return m
}()

// requireCostSheetPermission rejects (403) a role that doesn't hold key. A
// stage's approve / send-back key also needs the role to be that stage
// (IE, Audit or CEO): holding the key is not enough, so a Merchandiser —
// or any other role — switched on for it on the Role Permission page still
// can't act as an approver. Same rule as the Revision Log's
// requireRevisionOrderStage.
func requireCostSheetPermission(role, key string) error {
	if stageRole, ok := costSheetStageRoleForKey[key]; ok &&
		!strings.EqualFold(strings.TrimSpace(role), stageRole) {
		return dbmodel.ErrForbidden
	}
	if rbac.Cache == nil || !rbac.Cache.Has(role, key) {
		return dbmodel.ErrForbidden
	}
	return nil
}

// publishCostSheetStatusChange publishes an SSE event on
// sse.TopicCostSheet(id) (for anyone watching this specific cost sheet) and
// a personal notification on sse.TopicUser(costSheet.OUId) (for its owner),
// but only if Status actually changed — a save that touches other fields
// shouldn't spam a status-change event. Shared by UpdateCostSheet and
// PatchCostSheet.
func publishCostSheetStatusChange(costSheet *models.CostSheet, previousStatus string) {
	if costSheet.Status == previousStatus {
		return
	}
	hub := Hub()
	if hub == nil {
		return
	}
	hub.Publish(sse.Event{
		Topic: sse.TopicCostSheet(costSheet.ID),
		Name:  "costsheet.status_changed",
		Data:  dto.ToCostSheetSummaryDTO(*costSheet),
	})
	hub.Publish(sse.Event{
		Topic: sse.TopicUser(costSheet.OUId),
		Name:  "notification",
		Data: gin.H{
			"kind":        "costsheet.status_changed",
			"message":     "Cost sheet " + costSheet.OrderNo + " status changed to " + costSheet.Status,
			"costSheetId": costSheet.ID,
		},
	})
	// …and the role it now waits on (#1464).
	notifyCostSheetStep(costSheet)
}

// costSheetPatchRequest carries only the fields a PATCH is allowed to
// touch — the same flat field surface CostSheetUpsertRequest covers for
// create/update (see cost_sheet_upsert.go), just with every field made a
// pointer so an omitted key means "leave unchanged," not "set to zero
// value." Mirrors buyerPatchRequest/PatchBuyer in buyer_controller.go.
// Items, ItemSets, OrderBreak, Feasibility, PublicID, ChildID and OrderNo
// aren't part of a PATCH — Items/ItemSets/etc for the same reason as
// Buyer's child grids (use PUT), OrderNo/PublicID/ChildID because they're
// read-only (see models.CostSheet.ReadOnlyFields); PatchCostSheet decodes
// with DisallowUnknownFields, so naming any of them in a PATCH body is a
// 400, not a silent no-op.
//
// DnSupportingManpower is already nullable on the model itself
// (*float64); a PATCH body that omits the key and one that explicitly
// sends `"dnSupportingManpower": null` are indistinguishable here (both
// leave the stored value untouched) — the same simplification
// buyerPatchRequest makes for its own fields, just called out here since
// this is the one field where "omitted" vs "explicitly null" could
// plausibly mean different things to a caller.
type costSheetPatchRequest struct {
	Buyer                *string  `json:"buyer"`
	Style                *string  `json:"style"`
	Qty                  *int     `json:"qty"`
	Season               *string  `json:"season"`
	Label                *string  `json:"label"`
	Pcddate              *string  `json:"pcddate"`
	Item                 *string  `json:"item"`
	Pack                 *int     `json:"pack"`
	PackQty              *int     `json:"packQty"`
	Plannedline          *int     `json:"plannedline"`
	Commercial           *float64 `json:"commercial"`
	Podate               *string  `json:"podate"`
	AdditionalEff        *float64 `json:"additionalEff"`
	DnSupportingManpower *float64 `json:"dnSupportingManpower"`
	McCost               *float64 `json:"mcCost"`
	Shipment             *string  `json:"shipment"`
	Buying               *float64 `json:"buying"`
	// Financial Details "Commercial + Finance" and "Buying Commission" —
	// the percentage of FOB the merchant types, saved as typed. The
	// per-piece amount it works out to is sent alongside in Commercial/
	// Buying, derived rather than typed.
	CommercialPercent       *float64  `json:"commercialPercent"`
	BuyingCommissionPercent *float64  `json:"buyingCommissionPercent"`
	SalesContract           *string   `json:"salesContract"`
	PayTeam                 *string   `json:"payTeam"`
	Status                  *string   `json:"status"`
	ResubmitNote            *string   `json:"resubmitNote"`
	ImagePath               *[]string `json:"imagePath"`
	ThumbnailPath           *string   `json:"thumbnailPath"`
	ThumbnailName           *string   `json:"thumbnailName"`
	ImageTach               *string   `json:"imageTach"`
	Moq                     *float64  `json:"moq"`
	NoOfColor               *string   `json:"noOfColor"`
	SampleQty               *float64  `json:"sampleQty"`
	DevType                 *string   `json:"devType"`
	OrderLeadTime           *string   `json:"orderLeadTime"`
	WashType                *string   `json:"washType"`

	// Approve / send-back comment per approval stage — the reason typed in
	// the approver's popup, saved alongside the status change. Each key is
	// gated on that stage's permission (see costSheetCommentPermissions).
	IeApproveCmnt     *string `json:"ieApproveCmnt"`
	AuditApproveCmnt  *string `json:"auditApproveCmnt"`
	CeoApproveCmnt    *string `json:"ceoApproveCmnt"`
	IeSendbackCmnt    *string `json:"ieSendbackCmnt"`
	AuditSendbackCmnt *string `json:"auditSendbackCmnt"`
	CeoSendbackCmnt   *string `json:"ceoSendbackCmnt"`

	// ChangeReason feeds BaseModel.ChangeReason — same as buyerPatchRequest.
	ChangeReason *string `json:"changeReason"`
}

// applyTo writes only the fields present in the request onto an existing
// CostSheet. Financials sub-fields are patched individually the same way —
// p.Financials.Data() is read once, only the provided sub-fields are
// overwritten, and the whole blob is written back — so a PATCH that only
// sends "commercial" doesn't wipe Fob/Cm/every other calculated figure the
// way a naive re-bind onto a zero-value Financials would.
func (r costSheetPatchRequest) applyTo(p *models.CostSheet) {
	if r.Buyer != nil {
		p.Buyer = *r.Buyer
	}
	if r.Style != nil {
		p.Style = *r.Style
	}
	if r.Qty != nil {
		p.Qty = *r.Qty
	}
	if r.Season != nil {
		p.Season = *r.Season
	}
	if r.Label != nil {
		p.Label = *r.Label
	}
	if r.Pcddate != nil {
		p.Pcddate = *r.Pcddate
	}
	if r.Item != nil {
		p.Item = *r.Item
	}
	if r.Pack != nil {
		p.Pack = *r.Pack
	}
	if r.PackQty != nil {
		p.PackQty = *r.PackQty
	}
	if r.Plannedline != nil {
		p.Plannedline = *r.Plannedline
	}
	if r.Podate != nil {
		p.Podate = *r.Podate
	}
	if r.Shipment != nil {
		p.Shipment = *r.Shipment
	}
	if r.SalesContract != nil {
		p.SalesContract = *r.SalesContract
	}
	if r.Status != nil {
		p.Status = *r.Status
	}

	if r.ThumbnailPath != nil {
		p.Images.ThumbnailPath = *r.ThumbnailPath
	}
	if r.ThumbnailName != nil {
		p.Images.ThumbnailName = *r.ThumbnailName
	}
	if r.ImageTach != nil {
		p.Images.TachPath = *r.ImageTach
	}
	if r.ImagePath != nil {
		if paths, err := json.Marshal(*r.ImagePath); err == nil {
			p.Images.Paths = datatypes.JSON(paths)
		}
	}

	if r.Commercial != nil || r.AdditionalEff != nil || r.DnSupportingManpower != nil || r.McCost != nil || r.Buying != nil || r.CommercialPercent != nil || r.BuyingCommissionPercent != nil {
		financials := p.Financials.Data()
		if r.Commercial != nil {
			financials.Commercial = *r.Commercial
		}
		if r.CommercialPercent != nil {
			financials.CommercialPercent = r.CommercialPercent
		}
		if r.BuyingCommissionPercent != nil {
			financials.BuyingCommissionPercent = r.BuyingCommissionPercent
		}
		if r.AdditionalEff != nil {
			financials.AdditionalEff = *r.AdditionalEff
		}
		if r.DnSupportingManpower != nil {
			financials.DnSupportingManpower = r.DnSupportingManpower
		}
		if r.McCost != nil {
			financials.McCost = *r.McCost
		}
		if r.Buying != nil {
			financials.Buying = *r.Buying
		}
		p.Financials = datatypes.NewJSONType(financials)
	}

	if r.PayTeam != nil {
		p.PayTeam = *r.PayTeam
	}
	if r.NoOfColor != nil {
		p.NoOfColor = *r.NoOfColor
	}
	if r.SampleQty != nil {
		p.SampleQty = *r.SampleQty
	}
	if r.DevType != nil {
		p.DevType = *r.DevType
	}
	if r.OrderLeadTime != nil {
		p.OrderLeadTime = *r.OrderLeadTime
	}
	if r.WashType != nil {
		p.WashType = *r.WashType
	}
	if r.Moq != nil {
		p.Public.MOQ = int(*r.Moq) // truncates fractional MOQ, same as CostSheetUpsertRequest.ApplyTo
	}
	if r.IeApproveCmnt != nil {
		p.IeApproveCmnt = *r.IeApproveCmnt
	}
	if r.AuditApproveCmnt != nil {
		p.AuditApproveCmnt = *r.AuditApproveCmnt
	}
	if r.CeoApproveCmnt != nil {
		p.CeoApproveCmnt = *r.CeoApproveCmnt
	}
	if r.IeSendbackCmnt != nil {
		p.IeSendbackCmnt = *r.IeSendbackCmnt
	}
	if r.AuditSendbackCmnt != nil {
		p.AuditSendbackCmnt = *r.AuditSendbackCmnt
	}
	if r.CeoSendbackCmnt != nil {
		p.CeoSendbackCmnt = *r.CeoSendbackCmnt
	}
	if r.ChangeReason != nil {
		p.ChangeReason = *r.ChangeReason
	}
}

// costSheetCommentPermissions maps each stage comment key a PATCH may carry
// to the permission needed to write it — the same approve/send-back key
// that stage's decision needs — so only that stage's approver can set its
// comment, whatever their patch.all/patch.less access.
var costSheetCommentPermissions = map[string]string{
	"ieApproveCmnt":     rbac.PermCostSheetIeApprove,
	"auditApproveCmnt":  rbac.PermCostSheetAuditApprove,
	"ceoApproveCmnt":    rbac.PermCostSheetCeoApprove,
	"ieSendbackCmnt":    rbac.PermCostSheetIeSendBack,
	"auditSendbackCmnt": rbac.PermCostSheetAuditSendBack,
	"ceoSendbackCmnt":   rbac.PermCostSheetCeoSendBack,
}

// isCostSheetStageDecision reports whether a PATCH body is nothing but an
// approval stage's decision on a sheet in [current] status: the sheet is
// sitting in a stage's review, the body moves its status on, and it carries
// no other key than a stage comment. Such a request needs only the stage's
// approve / send-back permission (Role Permission page "Approval"), not a
// cost sheet edit permission; the caller still runs checkCostSheetDecision
// and checkCostSheetCommentKeys, which hold it to that stage's role and key.
func isCostSheetStageDecision(raw []byte, current string) bool {
	if models.CostSheetStageAwaitingReview(current) == nil {
		return false
	}
	var keys map[string]json.RawMessage
	if err := json.Unmarshal(raw, &keys); err != nil {
		return false
	}
	var status string
	if err := json.Unmarshal(keys["status"], &status); err != nil ||
		status == "" || status == current {
		return false
	}
	for key := range keys {
		if key == "status" {
			continue
		}
		if _, ok := costSheetCommentPermissions[key]; !ok {
			return false
		}
	}
	return true
}

// checkCostSheetCommentKeys rejects (403) a stage comment key the role
// doesn't hold that stage's permission for.
func checkCostSheetCommentKeys(role string, keys map[string]json.RawMessage) error {
	for key, perm := range costSheetCommentPermissions {
		if _, ok := keys[key]; !ok {
			continue
		}
		if err := requireCostSheetPermission(role, perm); err != nil {
			return err
		}
	}
	return nil
}

// PatchCostSheet handles PATCH /api/v0.1/cost-sheets/:id — partial update
// of the cost sheet's own fields, leaving Items/ItemSets/OrderBreak/
// Feasibility/FeasibilitySub untouched. Only fields present in the request
// body are changed. Increments BaseModel.Version on every successful patch
// — mirrors PatchBuyer in buyer_controller.go.
//
// Requires costsheet:patch.all (any row, any field) or costsheet:patch.less
// (own row, or resource-scoped-assigned to it — and only the fields in
// costSheetPatchLessFields). A patch.less body naming any other field is
// rejected with 422, not silently ignored.
// costSheetPatchLessFields is what a costsheet:patch.less holder may change:
// dto.CostSheetSummaryDTO's json tags (dnId/buyer/style/label/fabric/devType/
// status/ownerId/hasChildren, of which costSheetPatchRequest only exposes
// buyer/style/label/devType/status as actually-patchable keys), plus the Cost
// Details header fields that page saves inline as they are picked — Product
// Details "Pack", Financial Details "Payment Term" and "Season". Merchandisers
// hold patch.less and are exactly who edits those dropdowns, so leaving them
// out meant every pick came back 422 instead of saving.
func costSheetPatchLessFields() map[string]struct{} {
	allowed := dbmodel.AllowedJSONFields[dto.CostSheetSummaryDTO]()
	allowed["resubmitNote"] = struct{}{}
	for _, field := range []string{
		"pack", "payTeam", "season",
		// Financial Details "Commercial + Finance" and "Buying Commission",
		// the percentages of FOB typed on the Cost Details page and saved by
		// each row's save icon; "commercial"/"buying" carry the per-piece
		// amounts they work out to.
		"commercialPercent", "buyingCommissionPercent", "commercial", "buying",
	} {
		allowed[field] = struct{}{}
	}
	// Approvers may hold only patch.less; their stage comment goes with the
	// status they set, and checkCostSheetCommentKeys still limits each key
	// to that stage's approver.
	for field := range costSheetCommentPermissions {
		allowed[field] = struct{}{}
	}
	return allowed
}

func PatchCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	raw, err := io.ReadAll(c.Request.Body)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "could not read request body")
		return
	}
	// A partial user cannot move a sheet to a buyer outside their groups.
	if b := bodyBuyerID(raw); b != 0 && !requireBuyerReach(c, claims, b) {
		return
	}

	var costSheet models.CostSheet
	var previousStatus string
	var beforeJSON []byte
	var changedKeys []string
	var conversationMessage *models.CostSheetMessage
	err = dbmodel.WithRetry(func() error {
		// Deliberately no Preload here — an empty/nil association slice is a
		// no-op for GORM's Save, so this alone already keeps Items/ItemSets/
		// etc untouched; SaveVersioned omits associations as a second,
		// explicit belt-and-braces guarantee of the same thing.
		//
		// The row is (re)loaded on every attempt: the patch is applied onto
		// the latest stored state, which is what lets a stale-but-disjoint
		// patch merge (see dbmodel.CheckVersion).
		costSheet = models.CostSheet{}
		if err := config.DB.First(&costSheet, id).Error; err != nil {
			return err
		}

		policy := costSheetAccessPolicy()
		canAll := dbmodel.AllowRow(ctx, policy, dbmodel.ActionPatchAll, "", costSheetRef(&costSheet), claims.UserID, claims.Role)
		canLess := !canAll && dbmodel.AllowRow(ctx, policy, "", dbmodel.ActionPatchLess, costSheetRef(&costSheet), claims.UserID, claims.Role)
		if !canAll && !canLess {
			// No edit access at all: only an approver's stage decision
			// (Approve / Send Back, with that stage's comment) may pass.
			// checkCostSheetDecision and checkCostSheetCommentKeys below
			// still require the stage's role and its approve / send-back key.
			if !isCostSheetStageDecision(raw, costSheet.Status) {
				return dbmodel.ErrForbidden
			}
		} else if !canAll {
			if err := dbmodel.CheckAllowedFields(raw, costSheetPatchLessFields()); err != nil {
				return err
			}
		}

		// DisallowUnknownFields: a key that isn't a costSheetPatchRequest field
		// at all — orderNo, publicId, childId, items, ... — is a 400, not a
		// silent no-op (see costSheetPatchRequest's doc).
		var req costSheetPatchRequest
		dec := json.NewDecoder(bytes.NewReader(raw))
		dec.DisallowUnknownFields()
		if err := dec.Decode(&req); err != nil {
			return fmt.Errorf("%w: %v", dbmodel.ErrUnknownField, err)
		}
		if req.Pack != nil {
			if err := checkPack(*req.Pack); err != nil {
				return err
			}
		}
		var keys map[string]json.RawMessage
		if err := json.Unmarshal(raw, &keys); err != nil {
			return fmt.Errorf("%w: %v", dbmodel.ErrBadBody, err)
		}
		if err := checkCostSheetCommentKeys(claims.Role, keys); err != nil {
			return err
		}
		changed := make([]string, 0, len(keys))
		for k := range keys {
			changed = append(changed, k)
		}
		sort.Strings(changed)

		current := costSheet.Version
		previousStatus = costSheet.Status
		conversationMessage = nil
		// Before applyTo overlays the patch in place — see
		// dbmodel.ActivityEvent.BeforeJSON.
		beforeJSON = activity.Snapshot(&costSheet)
		changedKeys = changed
		req.applyTo(&costSheet)
		if err := checkCostSheetTransition(previousStatus, costSheet.Status); err != nil {
			return err
		}
		if stage := models.CostSheetStageSentBackFrom(previousStatus); stage != nil &&
			costSheet.Status == stage.Resend {
			note := ""
			if req.ResubmitNote != nil {
				note = *req.ResubmitNote
			}
			message, err := newCostSheetResubmitMessage(costSheet.ID, claims.UserID, note)
			if err != nil {
				return err
			}
			conversationMessage = message
		}
		if err := checkCostSheetDecision(claims.Role, previousStatus, costSheet.Status); err != nil {
			return err
		}
		// The day the CEO approved it: the USN Pool's Due Day counts from it.
		if models.StampCeoApprovalBy(&costSheet, claims.Name, time.Now()) {
			changed = append(changed, "approvedDate", "ceoApprovedAt", "ceoApprovedBy")
		}
		// The day it arrived at the CEO: the CEO list's Due Since counts from it.
		if models.StampCeoSubmit(&costSheet, time.Now()) {
			changed = append(changed, "ceoSubmittedAt")
		}
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := dbmodel.SaveVersioned[models.CostSheet](ctx, tx, costSheetResource, &costSheet, current, changed); err != nil {
				return err
			}
			if conversationMessage != nil {
				if err := tx.Create(conversationMessage).Error; err != nil {
					return err
				}
				if err := createMessageActivity(c, tx, claims, &costSheet); err != nil {
					return err
				}
			}
			if previousStatus != models.CostSheetStatusCeoSentBack &&
				costSheet.Status == models.CostSheetStatusCeoSentBack &&
				req.CeoSendbackCmnt != nil {
				body := strings.TrimSpace(*req.CeoSendbackCmnt)
				if body != "" {
					// Preserve the decision in the conversation with its actor and timestamp.
					message := models.CostSheetMessage{
						CostSheetID: costSheet.ID,
						SenderID:    claims.UserID,
						Body:        body,
					}
					if err := tx.Create(&message).Error; err != nil {
						return err
					}
					conversationMessage = &message
				}
			}
			return nil
		})
	})
	if err != nil {
		writeServiceError(c, costSheetConflictRecord(ctx, claims, id, err))
		return
	}
	setMergedHeader(c, info)
	publishCostSheetStatusChange(&costSheet, previousStatus)
	if conversationMessage != nil {
		conversationMessage.Sender = models.User{
			BaseModel: models.BaseModel{ID: claims.UserID},
			Name:      claims.Name,
		}
		publishCostSheetMessage(conversationMessage)
	}
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "patch", dto.ToCostSheetSummaryDTO(costSheet))
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &costSheet, ChangedKeys: changedKeys,
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
	})

	c.JSON(http.StatusOK, dto.ToCostSheetDetailDTO(costSheet))
}

// DeleteCostSheet handles DELETE /api/v0.1/cost-sheets/:id. Soft-deletes
// (sets deleted_at) — CostSheet embeds gorm.DeletedAt via BaseModel, so
// this is a normal GORM soft delete, not a hard row removal.
//
// Requires costsheet:delete.any (any row) or costsheet:delete.mine (own
// row, or resource-scoped-assigned to it).
func DeleteCostSheet(c *gin.Context) {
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

	var costSheet models.CostSheet
	var deletedJSON []byte
	err := dbmodel.WithRetry(func() error {
		costSheet = models.CostSheet{}
		if err := config.DB.First(&costSheet, id).Error; err != nil {
			return err
		}
		policy := costSheetAccessPolicy()
		if !dbmodel.AllowRow(ctx, policy, dbmodel.ActionDeleteAny, dbmodel.ActionDeleteMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
			return dbmodel.ErrForbidden
		}
		current := costSheet.Version
		deletedJSON = activity.Snapshot(&costSheet)
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := dbmodel.GuardDelete(ctx, tx, costSheetResource, id, current); err != nil {
				return err
			}
			// The version predicate makes a delete that raced an edit fail
			// instead of silently discarding that edit.
			res := tx.Where("version = ?", current).Delete(&models.CostSheet{}, id)
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return dbmodel.ErrStaleWrite
			}
			return cascadeDeleteCostSheetChildren(tx, id)
		})
	})
	if err != nil {
		writeServiceError(c, costSheetConflictRecord(ctx, claims, id, err))
		return
	}
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "delete", nil)
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action: activity.ActionDelete, BeforeJSON: deletedJSON,
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
	})

	c.Status(http.StatusNoContent)
}

// cascadeDeleteCostSheetChildren soft-deletes everything that hangs off
// costSheetID — items, item sets, order breaks, feasibility/feasibility-sub
// rows, file approvals, and each item's price quotations, PI and review-information rows —
// in the same transaction as the cost sheet's own delete, so a deleted
// cost sheet doesn't leave orphaned children behind in the list endpoints
// (see registry.go's generic controllers for Item/PriceQuotation/PI/
// ReviewInformation).
func cascadeDeleteCostSheetChildren(tx *gorm.DB, costSheetID uint) error {
	var itemIDs []uint
	if err := tx.Model(&models.Item{}).Where("cost_sheet_id = ?", costSheetID).Pluck("id", &itemIDs).Error; err != nil {
		return err
	}
	if len(itemIDs) > 0 {
		for _, child := range []any{&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{}} {
			if err := tx.Where("item_id IN ?", itemIDs).Delete(child).Error; err != nil {
				return err
			}
		}
	}
	for _, child := range []any{&models.Item{}, &models.ItemSets{}, &models.OrderBreak{}, &models.FeasibilityModel{}, &models.FeasibilitySubModel{}, &models.FileApproval{}} {
		if err := tx.Where("cost_sheet_id = ?", costSheetID).Delete(child).Error; err != nil {
			return err
		}
	}
	return nil
}
