package controllers

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/costing"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type OrderCostSheetDTO struct {
	OrderBook      models.OrderBook            `json:"orderBook"`
	PurchaseOrders []dto.PoOrderBookSummaryDTO `json:"purchaseOrders"`
	// TotalPoQty is the qty of every PO on the order (not Superseded,
	// Cancelled or Rejected), the figure the Order Book and the Cost Sheet
	// list show as the order's total. The sheet itself is costed on
	// PurchaseOrders only, so the two differ while a PO awaits approval.
	TotalPoQty int                     `json:"totalPoQty"`
	CostSheet  *dto.CostSheetDetailDTO `json:"costSheet"`
}

type costSheetSaveSummary struct {
	PhaseTwoComparison *models.CostSheetPhaseTwoComparison `json:"phaseTwoComparison"`
	PhaseOneComparison *models.CostSheetPhaseOneComparison `json:"phaseOneComparison"`

	Fob             float64 `json:"fob"`
	Cm              float64 `json:"cm"`
	CmPercent       float64 `json:"cmPercent"`
	PerPcsCm        float64 `json:"perPcsCm"`
	PerDznCm        float64 `json:"perDznCm"`
	TotalRawMat     float64 `json:"totalRawMat"`
	TotalCost       float64 `json:"totalCost"`
	TotalCmValue    float64 `json:"totalCmValue"`
	ProductionDays  float64 `json:"productionDays"`
	AvgProduction   float64 `json:"avgProduction"`
	TotalMC         float64 `json:"totalMC"`
	McEarningPerDay float64 `json:"mcEarningPerDay"`

	// Financial Details "Commercial + Finance" and "Buying Commission".
	// Pointers, unlike the figures above: those are recalculated from the
	// rows on every save, while these two are the merchant's own typed
	// input, so a save that leaves them out must not zero them. Commercial
	// and Buying carry the per-piece amounts they work out to.
	CommercialPercent       *float64 `json:"commercialPercent"`
	BuyingCommissionPercent *float64 `json:"buyingCommissionPercent"`
	Commercial              *float64 `json:"commercial"`
	Buying                  *float64 `json:"buying"`
}

type costSheetSaveItemSet struct {
	ID uint `json:"id"`
	// Version is the row's version the client loaded (0 = not sent, last
	// write wins). A stale one is a conflict on that row.
	Version       int     `json:"version"`
	Department    string  `json:"department"`
	ProductType   string  `json:"productType"`
	ItemName      string  `json:"itemName"`
	SetSMV        float64 `json:"setSMV"`
	SetMC         float64 `json:"setMC"`
	HelperPerLine float64 `json:"helperPerLine"`
	TargetPercent float64 `json:"targetPercent"`
	Target        float64 `json:"target"`
	ReqDays       float64 `json:"reqDays"`
	ReqCM         float64 `json:"reqCM"`
	TargetEff     float64 `json:"targetEff"`
	TargetCM      float64 `json:"targetCM"`
	EPM           float64 `json:"epm"`
	TotalCM       float64 `json:"totalCm"`
	RevenuePerMC  float64 `json:"revenuePerMc"`
	// Revision and Extra: see models.ItemSets. Revision is read on create only.
	Revision bool            `json:"revision"`
	Extra    json.RawMessage `json:"extra"`
}

type costSheetSaveItem struct {
	ID uint `json:"id"`
	// Version: see costSheetSaveItemSet.Version.
	Version     int                 `json:"version"`
	Category    models.ItemCategory `json:"category"`
	ItemName    string              `json:"itemName"`
	ItemType    string              `json:"itemType"`
	Description string              `json:"description"`
	Source      string              `json:"source"`
	Gsm         string              `json:"gsm"`
	Um          string              `json:"um"`
	Yy          float64             `json:"yy"`
	Wastage     float64             `json:"wastage"`
	Price       float64             `json:"price"`
	Total       float64             `json:"total"`
	Cost        float64             `json:"cost"`
	PerPcsValue float64             `json:"perPcsValue"`
	Comment     string              `json:"comment"`
	// Knit fabric construction — zero/blank on every other row, see
	// models.Item.
	YarnCount       float64 `json:"yarnCount"`
	LoopLength      float64 `json:"loopLength"`
	Gauge           float64 `json:"gauge"`
	ShrinkageLength float64 `json:"shrinkageLength"`
	ShrinkageWidth  float64 `json:"shrinkageWidth"`
	FinishType      string  `json:"finishType"`
	DevelopSupplier string  `json:"developSupplier"`
	// ItemImage: the hosted WebP URL returned by
	// POST /upload/item-image (fileuploader.UploadItemImage).
	ItemImage string          `json:"itemImage"`
	Extra     json.RawMessage `json:"extra"`
	// Revision: see models.Item. Read on create only.
	Revision      bool `json:"revision"`
	MaterialsList bool `json:"materialsList"`
	// Revision Log columns — what a "Change Existing Item" row changes and
	// the figures it is measured against (see models.Item). Blank/zero on
	// every other row. RevisionStatus is deliberately not read here: a
	// revision is raised pending by the model and settled through its own
	// endpoint, never by a sheet save.
	RevisionType      string  `json:"revisionType"`
	RevisionNewValue  float64 `json:"revisionNewValue"`
	RevisionPrevPrice float64 `json:"revisionPrevPrice"`
	RevisionPrevQty   float64 `json:"revisionPrevQty"`
}

// costSheetRowsEditable guards the row endpoints: a sheet's rows may be
// added to, edited or deleted while it is editable (draft or sent back),
// and — once it is approved — only through its Revision Log, which exists
// precisely to record what changed after sign-off. [revisionOnly] says
// whether this request touches nothing but Revision Log rows. It writes
// the 409 itself and reports whether the handler may carry on.
func costSheetRowsEditable(c *gin.Context, status string, revisionOnly bool) bool {
	if models.IsCostSheetEditableStatus(status) {
		return true
	}
	if models.IsCostSheetApprovedStatus(status) {
		if revisionOnly {
			return true
		}
		httpx.Fail(c, http.StatusConflict, "not_editable",
			"an approved cost sheet takes Revision Log rows only")
		return false
	}
	httpx.Fail(c, http.StatusConflict, "not_editable", "only a draft cost sheet can be edited")
	return false
}

// revisionOnlyRows reports whether every row a request carries belongs to
// the Revision Log: items of a revision category, and breakdown rows
// flagged Revision (the "Add New Item" tab's Operational Breakdown
// choice). An empty request is not revision-only — there is nothing to
// let through.
func revisionOnlyRows(items []costSheetSaveItem, sets []costSheetSaveItemSet) bool {
	if len(items) == 0 && len(sets) == 0 {
		return false
	}
	for _, r := range items {
		if !models.IsRevisionCategory(r.Category) && !r.Revision {
			return false
		}
	}
	for _, r := range sets {
		if !r.Revision {
			return false
		}
	}
	return true
}

// revisionLocked reports whether a stored Revision Log row has left the
// merchant's hands: submitted, it is Audit's to settle; accepted, it is
// part of the sheet for good. Either way it may no longer be edited or
// deleted with the sheet's rows — the only thing that moves it is
// UpdateCostSheetRevisionStatus, which is Audit's decision.
func revisionLocked(status string) bool {
	return status == models.RevisionStatusSubmitted ||
		status == models.RevisionStatusCeo ||
		status == models.RevisionStatusApproved
}

// revisionLockedReason says why a locked row cannot be touched, for the
// 409 the row endpoints answer with.
func revisionLockedReason(label, status string) string {
	if status == models.RevisionStatusApproved {
		return label + "'s revision has been accepted by Audit and cannot be changed or deleted"
	}
	if status == models.RevisionStatusCeo {
		return label + "'s revision is with the CEO; it can only be changed once it is sent back"
	}
	return label + "'s revision is with Audit; it can only be changed once Audit sends it back"
}

// applyRevisionFields copies a row's Revision Log columns onto the item it
// is saved into. Every save path shares it, so a revision reads the same
// way however it was stored (full save, add rows, edit rows).
func applyRevisionFields(item *models.Item, r costSheetSaveItem) {
	item.RevisionType = strings.TrimSpace(r.RevisionType)
	item.RevisionNewValue = r.RevisionNewValue
	item.RevisionPrevPrice = r.RevisionPrevPrice
	item.RevisionPrevQty = r.RevisionPrevQty
}

// ensureSinglePendingRevision rejects a second revision on a usn that
// already has one: an item is revised once, whatever became of that
// revision — raised, with Audit, rejected or accepted. [exceptID] is the
// row being edited, which is of course allowed to be its own revision.
func ensureSinglePendingRevision(tx *gorm.DB, costSheetID uint, usn string, exceptID uint) error {
	if usn == "" {
		return nil
	}
	q := tx.Model(&models.Item{}).
		Where("cost_sheet_id = ? AND visibility = ? AND usn = ?", costSheetID, true, usn).
		Where("category = ?", models.ItemCategoryRevisionOld)
	if exceptID != 0 {
		q = q.Where("id <> ?", exceptID)
	}
	var count int64
	if err := q.Count(&count).Error; err != nil {
		return err
	}
	if count > 0 {
		return dbmodel.Invalid(
			"usn %s has already been revised; an item takes one revision", usn)
	}
	return nil
}

type costSheetSaveRequest struct {
	// Version is the cost sheet's version the client loaded; the full save
	// replaces every row, so a stale one is rejected (If-Match works too).
	Version      int                    `json:"version"`
	Status       string                 `json:"status"`
	ResubmitNote string                 `json:"resubmitNote"`
	Season       string                 `json:"season"`
	PayTeam      string                 `json:"payTeam"`
	Label        string                 `json:"label"`
	Pack         int                    `json:"pack"`
	Summary      costSheetSaveSummary   `json:"summary"`
	ItemSets     []costSheetSaveItemSet `json:"itemSets"`
	Items        []costSheetSaveItem    `json:"items"`
}

func GetOrderCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}

	var orderBook models.OrderBook
	if err := config.DB.First(&orderBook, orderBookID).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	policy := costSheetAccessPolicy()
	ref := ownRowRef(orderBook.ID, orderBook.OUId, orderBook.OUGid)
	// Access groups: a partial user only opens orders of their buyers.
	ref.BuyerID, ref.HasBuyer = orderBook.BuyerID, true
	// The order's cost sheet, if any, so a CAD user assigned its buyer can
	// open it (rbac.withCadBuyerAccess).
	var sheetIDs []uint
	if err := config.DB.Model(&models.CostSheet{}).Where("order_book_id = ?", orderBook.ID).
		Limit(1).Pluck("id", &sheetIDs).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if len(sheetIDs) > 0 {
		ref.CostSheetID = sheetIDs[0]
	}
	if !dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, ref, claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return
	}

	out, err := loadOrderCostSheet(config.DB, orderBook)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

var errCostSheetNotEditable = errors.New("cost sheet is not editable")

// Revision keys of the sheet's row types (the same ones GenericService uses).
var (
	itemResource     = dbmodel.ResourceName[models.Item]()
	itemSetsResource = dbmodel.ResourceName[models.ItemSets]()
)

// rowWriteCtx derives a context whose expected version is one row's own, so
// dbmodel.SaveVersioned checks that row against what the client loaded.
func rowWriteCtx(ctx context.Context, expected int) context.Context {
	base := dbmodel.WriteInfoFrom(ctx)
	return dbmodel.WithWriteInfo(ctx, &dbmodel.WriteInfo{
		ExpectedVersion: expected, ActorUserID: base.ActorUserID, ActorName: base.ActorName,
	})
}

// saveSheetHeader persists the cost sheet's own row (its figures and header
// fields) as its next version. The sheet's rows carry their own versions and
// are what conflicts are detected on, so this write is unchecked: a
// concurrent header write only advances the counter. The current version is
// read inside the transaction, right before the compare-and-swap, and the
// write retried if another header write lands in between.
func saveSheetHeader(ctx context.Context, tx *gorm.DB, cs *models.CostSheet, keys []string) error {
	for i := 0; i < 3; i++ {
		var cur int
		if err := tx.Model(&models.CostSheet{}).Where("id = ?", cs.ID).Select("version").Scan(&cur).Error; err != nil {
			return err
		}
		err := dbmodel.SaveVersioned[models.CostSheet](rowWriteCtx(ctx, 0), tx, costSheetResource, cs, cur, keys)
		if !errors.Is(err, dbmodel.ErrStaleWrite) {
			return err
		}
	}
	return dbmodel.ErrStaleWrite
}

// orderCostSheetConflict attaches the order's latest cost sheet (header and
// rows, each with its version) to a version conflict, so the Cost Details
// page can reload itself from the 409 alone.
func orderCostSheetConflict(db *gorm.DB, orderBook models.OrderBook, err error) error {
	ce, ok := dbmodel.AsVersionConflict(err)
	if !ok {
		return err
	}
	if out, lerr := loadOrderCostSheet(db, orderBook); lerr == nil {
		ce.Details.Record = out
		if out.CostSheet != nil {
			ce.Details.CurrentVersion = out.CostSheet.Version
		}
	}
	return ce
}

// SaveOrderCostSheet handles PUT /api/v0.1/cost-sheets/order-book/:id —
// creates the order's cost sheet on its first save, then replaces its
// Operational Breakdown rows and line items with the ones sent (rows
// with an id are updated, rows without one are created, stored rows not
// sent are deleted). Only a draft sheet can be edited.
func SaveOrderCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}
	wctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req costSheetSaveRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	// The Cost Details page decides the status it saves under and always
	// sends one — "100_cs_draft" for Save-as-draft (and for the first save,
	// which is what creates the sheet). The default is only for a client
	// that omits it.
	if req.Status == "" {
		req.Status = models.CostSheetStatusCreated
	}
	// A merchant saves under an editable status — a draft, or the send-back
	// status a returned sheet keeps while they correct it — or submits
	// under one of the submit statuses. Moving a sheet between review
	// stages is an approver's job and goes through PATCH, not here.
	if !models.IsCostSheetEditableStatus(req.Status) && !models.IsCostSheetMerchantSubmitStatus(req.Status) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "status must be one a merchant can save or submit under, not "+req.Status)
		return
	}
	if err := checkPack(req.Pack); err != nil {
		writeServiceError(c, err)
		return
	}
	if err := checkUniqueItemSetNames(req.ItemSets); err != nil {
		writeServiceError(c, err)
		return
	}

	var orderBook models.OrderBook
	if err := config.DB.First(&orderBook, orderBookID).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var costSheet models.CostSheet
	// The sheet takes the order's buyer: a partial user only costs orders of
	// their buyers.
	if !requireBuyerReach(c, claims, orderBook.BuyerID) {
		return
	}

	err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error
	isNew := errors.Is(err, gorm.ErrRecordNotFound)
	if err != nil && !isNew {
		writeServiceError(c, err)
		return
	}
	policy := costSheetAccessPolicy()
	ctx := c.Request.Context()
	if isNew {
		if !dbmodel.CanAction(c.Request.Context(), policy, claims.UserID, claims.Role, dbmodel.ActionCreate) {
			forbidCostSheetAction(c)
			return
		}
	} else {
		if !dbmodel.AllowRow(ctx, policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
			forbidCostSheetAction(c)
			return
		}
		if !models.IsCostSheetEditableStatus(costSheet.Status) {
			httpx.Fail(c, http.StatusConflict, "not_editable", "only a draft cost sheet can be edited")
			return
		}
	}

	var purchaseOrders []models.PoOrderBook
	if err := config.DB.Where("order_book_id = ?", orderBookID).Where(models.PoCountsSQL("po_orderbook")).Order("id asc").Find(&purchaseOrders).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	previousStatus := costSheet.Status
	var conversationMessage *models.CostSheetMessage
	// The audit snapshot for this endpoint is the whole order cost sheet as
	// the page sees it — header, item sets and item rows — because one save
	// replaces all of it at once. Diffing that against the reloaded result
	// below is what makes a change to a single item row show up as
	// "items[id=812].price", rather than the save reading as one opaque
	// "updated items". Nothing is logged for a brand-new sheet's before
	// side: there is no sheet to load yet.
	var beforeJSON []byte
	if !isNew {
		if before, err := loadOrderCostSheet(config.DB, orderBook); err == nil {
			beforeJSON = activity.Snapshot(before)
		}
	}
	origin := dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: newRowGroup(c, policy, claims)}
	// The full save replaces every row, so it is checked against the sheet's
	// version: the body's, or If-Match when the body carries none.
	expected := req.Version
	if expected == 0 {
		expected = info.ExpectedVersion
	}
	headerCtx := rowWriteCtx(wctx, expected)
	err = dbmodel.WithRetry(func() error {
		conversationMessage = nil
		if !isNew {
			// Re-read on every attempt: a retry (lost compare-and-swap) must
			// evaluate against the sheet as it is now.
			if err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error; err != nil {
				return err
			}
			if !models.IsCostSheetEditableStatus(costSheet.Status) {
				return errCostSheetNotEditable
			}
		}
		current := costSheet.Version
		return config.DB.Transaction(func(tx *gorm.DB) error {
			applyOrderToCostSheet(&costSheet, orderBook, purchaseOrders)
			costSheet.Season = req.Season
			costSheet.PayTeam = req.PayTeam
			costSheet.Label = req.Label
			costSheet.Pack = req.Pack
			applySaveSummary(&costSheet, req.Summary)
			costSheet.UpdatedByName = claims.Name
			costSheet.UpdatedByRole = claims.Role

			if isNew {
				costSheet.SetOrigin(origin)
				costSheet.CreatedByName = claims.Name
				costSheet.CreatedByRole = claims.Role
				costSheet.Status = models.CostSheetStatusCreated
				id := orderBook.ID
				costSheet.OrderBookID = &id
				if err := tx.Create(&costSheet).Error; err != nil {
					return err
				}
				if err := AfterCreateCostSheet(tx, &costSheet); err != nil {
					return err
				}
			}

			if req.Status != costSheet.Status {
				if err := checkCostSheetTransition(costSheet.Status, req.Status); err != nil {
					return err
				}
				if stage := models.CostSheetStageSentBackFrom(costSheet.Status); stage != nil &&
					req.Status == stage.Resend {
					message, err := newCostSheetResubmitMessage(costSheet.ID, claims.UserID, req.ResubmitNote)
					if err != nil {
						return err
					}
					conversationMessage = message
				}
				costSheet.Status = req.Status
				if models.IsCostSheetMerchantSubmitStatus(req.Status) {
					costSheet.Submitdate = time.Now().Format(time.RFC3339)
				}
				// The day the CEO approved it: the USN Pool's Due Day counts from it.
				models.StampCeoApprovalBy(&costSheet, claims.Name, time.Now())
				// The day it arrived at the CEO: the CEO list's Due Since counts from it.
				models.StampCeoSubmit(&costSheet, time.Now())
			}
			if isNew {
				if err := tx.Omit(clause.Associations).Save(&costSheet).Error; err != nil {
					return err
				}
			} else if err := dbmodel.SaveVersioned[models.CostSheet](headerCtx, tx, costSheetResource, &costSheet, current, nil); err != nil {
				return err
			}

			if err := syncCostSheetItemSets(wctx, tx, costSheet.ID, req.ItemSets, origin); err != nil {
				return err
			}
			if err := syncCostSheetItems(wctx, tx, costSheet.ID, req.Items, origin); err != nil {
				return err
			}
			if conversationMessage != nil {
				if err := tx.Create(conversationMessage).Error; err != nil {
					return err
				}
				return createMessageActivity(c, tx, claims, &costSheet)
			}
			return nil
		})
	})
	if err != nil {
		if errors.Is(err, errCostSheetNotEditable) {
			httpx.Fail(c, http.StatusConflict, "not_editable", "only a draft cost sheet can be edited")
			return
		}
		writeServiceError(c, orderCostSheetConflict(config.DB, orderBook, err))
		return
	}
	setMergedHeader(c, info)
	if conversationMessage != nil {
		conversationMessage.Sender = models.User{
			BaseModel: models.BaseModel{ID: claims.UserID},
			Name:      claims.Name,
		}
		publishCostSheetMessage(conversationMessage)
	}

	action := "update"
	if isNew {
		action = "create"
	}
	publishCostSheetStatusChange(&costSheet, previousStatus)
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, action, dto.ToCostSheetSummaryDTO(costSheet))

	out, err := loadOrderCostSheet(config.DB, orderBook)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action: action, BeforeJSON: beforeJSON, After: out,
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
		Metadata: map[string]any{"orderBookId": orderBookID},
	})
	c.JSON(http.StatusOK, out)
}

type costSheetAddRowsRequest struct {
	Season string `json:"season"`
	// Status is the draft status the Cost Details page saves the sheet
	// under — adding the first item or breakdown row is what converts the
	// order into a cost sheet, so the page sends its status here too (see
	// AddOrderCostSheetRows). Empty leaves an existing sheet's status alone.
	Status   string                 `json:"status"`
	PayTeam  string                 `json:"payTeam"`
	Label    string                 `json:"label"`
	Pack     int                    `json:"pack"`
	Summary  costSheetSaveSummary   `json:"summary"`
	ItemSets []costSheetSaveItemSet `json:"itemSets"`
	Items    []costSheetSaveItem    `json:"items"`
}

// OrderCostSheetRowsDTO is AddOrderCostSheetRows' response: the sheet's
// header (its rows aren't loaded) and just the rows this call created,
// with their ids and USNs.
type OrderCostSheetRowsDTO struct {
	CostSheet dto.CostSheetDetailDTO `json:"costSheet"`
	ItemSets  []models.ItemSets      `json:"itemSets"`
	Items     []models.Item          `json:"items"`
}

// AddOrderCostSheetRows handles POST /api/v0.1/cost-sheets/order-book/:id/rows
// — saves rows the moment they're added on the Cost Details page, without
// touching rows already stored. Creates the order's draft cost sheet first
// if it doesn't exist yet (taking season/payTeam/label/pack from the body
// then); summary refreshes the sheet's figures either way. Ids sent on
// rows are ignored — every row here is new.
func AddOrderCostSheetRows(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}
	wctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req costSheetAddRowsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if len(req.ItemSets) == 0 && len(req.Items) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "no rows to add")
		return
	}
	if err := checkPack(req.Pack); err != nil {
		writeServiceError(c, err)
		return
	}

	var orderBook models.OrderBook
	if err := config.DB.First(&orderBook, orderBookID).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var costSheet models.CostSheet
	// The sheet takes the order's buyer: a partial user only costs orders of
	// their buyers.
	if !requireBuyerReach(c, claims, orderBook.BuyerID) {
		return
	}

	err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error
	isNew := errors.Is(err, gorm.ErrRecordNotFound)
	if err != nil && !isNew {
		writeServiceError(c, err)
		return
	}

	policy := costSheetAccessPolicy()
	if isNew {
		if !dbmodel.CanAction(c.Request.Context(), policy, claims.UserID, claims.Role, dbmodel.ActionCreate) {
			forbidCostSheetAction(c)
			return
		}
	} else {
		if !dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
			forbidCostSheetAction(c)
			return
		}
		// Rows may still be added to an approved sheet, but only Revision
		// Log ones: a revision records a change made after sign-off.
		if !costSheetRowsEditable(c, costSheet.Status,
			revisionOnlyRows(req.Items, req.ItemSets)) {
			return
		}
	}

	// Adding a row never submits a sheet or moves it between review
	// stages, so the status sent with it has to be one a merchant may
	// edit under — a sheet a stage sent back keeps that send-back status
	// while rows are added to it. The exception is the status the sheet
	// already has, which asks for no move at all: that is what a Revision
	// Log row save on an approved sheet sends.
	if req.Status != "" && req.Status != costSheet.Status &&
		!models.IsCostSheetEditableStatus(req.Status) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body",
			"status must be one a merchant can edit under, not "+req.Status)
		return
	}

	// New breakdown names must be unique among themselves and against the
	// rows already stored (ux_itemsets_costsheet_item).
	names := append([]costSheetSaveItemSet{}, req.ItemSets...)
	if !isNew {
		var stored []string
		if err := config.DB.Model(&models.ItemSets{}).Where("cost_sheet_id = ? AND visibility = ?", costSheet.ID, true).Pluck("item_name", &stored).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, name := range stored {
			names = append(names, costSheetSaveItemSet{ItemName: name})
		}
	}
	if err := checkUniqueItemSetNames(names); err != nil {
		writeServiceError(c, err)
		return
	}

	var purchaseOrders []models.PoOrderBook
	if err := config.DB.Where("order_book_id = ?", orderBookID).Where(models.PoCountsSQL("po_orderbook")).Order("id asc").Find(&purchaseOrders).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	origin := dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: newRowGroup(c, policy, claims)}
	out := OrderCostSheetRowsDTO{ItemSets: []models.ItemSets{}, Items: []models.Item{}}
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		applyOrderToCostSheet(&costSheet, orderBook, purchaseOrders)
		applySaveSummary(&costSheet, req.Summary)
		costSheet.UpdatedByName = claims.Name
		costSheet.UpdatedByRole = claims.Role

		if isNew {
			costSheet.Season = req.Season
			costSheet.PayTeam = req.PayTeam
			costSheet.Label = req.Label
			costSheet.Pack = req.Pack
			costSheet.SetOrigin(origin)
			costSheet.CreatedByName = claims.Name
			costSheet.CreatedByRole = claims.Role
			costSheet.Status = models.CostSheetStatusCreated
			if req.Status != "" {
				costSheet.Status = req.Status
			}
			id := orderBook.ID
			costSheet.OrderBookID = &id
			if err := tx.Create(&costSheet).Error; err != nil {
				return err
			}
			if err := AfterCreateCostSheet(tx, &costSheet); err != nil {
				return err
			}
		} else {
			// An existing sheet is already a draft (checked above), so the
			// only move possible here is between the two draft statuses —
			// which is how a sheet still on the old draft code catches up
			// when a row is added to it.
			keys := []string{"summary"}
			if req.Status != "" && req.Status != costSheet.Status {
				if err := checkCostSheetTransition(costSheet.Status, req.Status); err != nil {
					return err
				}
				costSheet.Status = req.Status
				keys = append(keys, "status")
			}
			if err := saveSheetHeader(wctx, tx, &costSheet, keys); err != nil {
				return err
			}
		}

		for _, r := range req.ItemSets {
			row := models.ItemSets{
				CostSheetID:   costSheet.ID,
				Department:    r.Department,
				ProductType:   r.ProductType,
				ItemName:      strings.TrimSpace(r.ItemName),
				SetSMV:        r.SetSMV,
				SetMC:         r.SetMC,
				HelperPerLine: r.HelperPerLine,
				TargetPercent: r.TargetPercent,
				Target:        r.Target,
				ReqDays:       r.ReqDays,
				ReqCM:         r.ReqCM,
				TargetEff:     r.TargetEff,
				TargetCM:      r.TargetCM,
				EPM:           r.EPM,
				TotalCM:       r.TotalCM,
				RevenuePerMC:  r.RevenuePerMC,
				Revision:      r.Revision,
			}
			if hasJSON(r.Extra) {
				row.Extra = datatypes.JSON(r.Extra)
			}
			row.SetOrigin(origin)
			if err := tx.Create(&row).Error; err != nil {
				return err
			}
			out.ItemSets = append(out.ItemSets, row)
		}

		// A "Change Existing Item" row reuses the usn of the line it
		// changes, so the sheet's usns have to be known before creating it.
		usnsOnSheet := map[string]bool{}
		if hasRevisionOld(req.Items) {
			loaded, err := costSheetItemUsns(tx, costSheet.ID)
			if err != nil {
				return err
			}
			usnsOnSheet = loaded
		}

		for _, r := range req.Items {
			item := models.Item{
				CostSheetID:   costSheet.ID,
				Category:      r.Category,
				ItemName:      strings.TrimSpace(r.ItemName),
				ItemType:      r.ItemType,
				Description:   r.Description,
				Source:        r.Source,
				Gsm:           r.Gsm,
				Um:            r.Um,
				Yy:            r.Yy,
				Wastage:       r.Wastage,
				Price:         r.Price,
				Total:         r.Total,
				Cost:          r.Cost,
				PerPcsValue:   r.PerPcsValue,
				Comment:       r.Comment,
				Status:        "pending",
				Revision:      r.Revision,
				MaterialsList: r.MaterialsList,

				YarnCount:       r.YarnCount,
				LoopLength:      r.LoopLength,
				Gauge:           r.Gauge,
				ShrinkageLength: r.ShrinkageLength,
				ShrinkageWidth:  r.ShrinkageWidth,
				FinishType:      r.FinishType,
				DevelopSupplier: r.DevelopSupplier,

				ItemImage: r.ItemImage,
			}
			if len(r.Extra) > 0 && string(r.Extra) != "null" {
				item.Extra = datatypes.JSON(r.Extra)
			}
			applyRevisionFields(&item, r)
			if r.Category == models.ItemCategoryRevisionOld {
				usn, err := revisionOldUsn(r.Extra, usnsOnSheet)
				if err != nil {
					return err
				}
				// One pending revision per usn: a second one raised while
				// the first is still open is refused.
				if err := ensureSinglePendingRevision(tx, costSheet.ID, usn, 0); err != nil {
					return err
				}
				item.Usn = usn
			}
			item.SetOrigin(origin)
			if err := tx.Omit(clause.Associations).Create(&item).Error; err != nil {
				return err
			}
			out.Items = append(out.Items, item)
		}
		return nil
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}

	action := "update"
	if isNew {
		action = "create"
	}
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, action, dto.ToCostSheetSummaryDTO(costSheet))
	// out already holds exactly the rows this call created, so the diff
	// needs no "before" side: every field of every new row reads as added.
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:  activity.ActionCreate,
		After:   gin.H{"itemSets": out.ItemSets, "items": out.Items},
		OwnerID: costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
		Metadata: map[string]any{
			"orderBookId": orderBookID, "addedItemSets": len(out.ItemSets), "addedItems": len(out.Items),
		},
	})

	out.CostSheet = dto.ToCostSheetDetailDTO(costSheet)
	c.JSON(http.StatusCreated, out)
}

type costSheetDeleteRowsRequest struct {
	ItemSetIDs []uint `json:"itemSetIds"`
	ItemIDs    []uint `json:"itemIds"`
	// Summary, when sent, refreshes the sheet's figures for the rows left.
	Summary *costSheetSaveSummary `json:"summary"`
}

// DeleteOrderCostSheetRows handles DELETE /api/v0.1/cost-sheets/order-book/:id/rows
// — deletes Operational Breakdown rows (itemSetIds) and line items
// (itemIds) from the order's draft cost sheet the moment they're deleted
// on the Cost Details page (line items' price quotations, PIs and reviews
// too). The delete is GORM's soft delete: the row keeps its data and gets
// a deleted_at stamp, so it is gone from every query but still auditable.
// Every id must be a live row of that sheet, or nothing changes.
func DeleteOrderCostSheetRows(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}
	wctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req costSheetDeleteRowsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	itemSetIDs, itemIDs := uniqueIDs(req.ItemSetIDs), uniqueIDs(req.ItemIDs)
	if len(itemSetIDs) == 0 && len(itemIDs) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "no rows to delete")
		return
	}

	var costSheet models.CostSheet
	if err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	policy := costSheetAccessPolicy()
	if !dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return
	}
	// Read the rows about to be deleted while they are still visible, so
	// the activity row records what was removed field by field, not just
	// which ids went away. They also say whether this delete is a Revision
	// Log one, which an approved sheet still allows.
	var deletedItemSets []models.ItemSets
	var deletedItems []models.Item
	if len(itemSetIDs) > 0 {
		config.DB.Where("id IN ?", itemSetIDs).Order("id asc").Find(&deletedItemSets)
	}
	if len(itemIDs) > 0 {
		config.DB.Where("id IN ?", itemIDs).Order("id asc").Find(&deletedItems)
	}

	// A submitted revision is Audit's, and an accepted one is the record
	// of a change already costed into the sheet and the order's FOB.
	// Neither is the merchant's to drop.
	// A sent-back one stays in the log as the record of the decision; the
	// merchant edits and resubmits it rather than dropping it.
	for _, row := range deletedItems {
		if row.RevisionStatus == models.RevisionStatusRejected {
			httpx.Fail(c, http.StatusConflict, "revision_locked",
				"usn "+row.Usn+"'s revision was sent back; it stays in the log and can be edited and resubmitted, not deleted")
			return
		}
		if revisionLocked(row.RevisionStatus) {
			httpx.Fail(c, http.StatusConflict, "revision_locked",
				revisionLockedReason("usn "+row.Usn, row.RevisionStatus))
			return
		}
	}
	for _, row := range deletedItemSets {
		if row.RevisionStatus == models.RevisionStatusRejected {
			httpx.Fail(c, http.StatusConflict, "revision_locked",
				"\""+row.ItemName+"\"'s revision was sent back; it stays in the log and can be edited and resubmitted, not deleted")
			return
		}
		if revisionLocked(row.RevisionStatus) {
			httpx.Fail(c, http.StatusConflict, "revision_locked",
				revisionLockedReason("\""+row.ItemName+"\"", row.RevisionStatus))
			return
		}
	}

	// An approved sheet's rows may still be dropped through its Revision
	// Log, and through nothing else.
	revisionOnly := len(deletedItems) > 0 || len(deletedItemSets) > 0
	for _, row := range deletedItems {
		if !models.IsRevisionCategory(row.Category) && !row.Revision {
			revisionOnly = false
		}
	}
	for _, row := range deletedItemSets {
		if !row.Revision {
			revisionOnly = false
		}
	}
	if !costSheetRowsEditable(c, costSheet.Status, revisionOnly) {
		return
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if len(itemSetIDs) > 0 {
			if err := checkRowsOnSheet(tx, &models.ItemSets{}, costSheet.ID, itemSetIDs, "operational breakdown row"); err != nil {
				return err
			}
			if err := deleteItemSets(tx, itemSetIDs); err != nil {
				return err
			}
		}
		if len(itemIDs) > 0 {
			if err := checkRowsOnSheet(tx, &models.Item{}, costSheet.ID, itemIDs, "item"); err != nil {
				return err
			}
			if err := deleteItems(tx, itemIDs); err != nil {
				return err
			}
		}
		if req.Summary != nil {
			applySaveSummary(&costSheet, *req.Summary)
			costSheet.UpdatedByName = claims.Name
			costSheet.UpdatedByRole = claims.Role
			if err := saveSheetHeader(wctx, tx, &costSheet, []string{"summary"}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "update", dto.ToCostSheetSummaryDTO(costSheet))
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:     activity.ActionDelete,
		BeforeJSON: activity.Snapshot(gin.H{"itemSets": deletedItemSets, "items": deletedItems}),
		OwnerID:    costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
		Metadata: map[string]any{
			"orderBookId": orderBookID, "itemSetIds": itemSetIDs, "itemIds": itemIDs,
		},
	})
	// A 204 has no body, so the sheet's new version travels in a header: the
	// client needs it to keep its next full save from looking stale.
	c.Header("X-Record-Version", strconv.Itoa(costSheet.Version))
	c.Status(http.StatusNoContent)
}

type costSheetUpdateRowsRequest struct {
	ItemSets []costSheetSaveItemSet `json:"itemSets"`
	Items    []costSheetSaveItem    `json:"items"`
	// Summary, when sent, refreshes the sheet's figures for the edited rows.
	Summary *costSheetSaveSummary `json:"summary"`
}

// UpdateOrderCostSheetRows handles PUT /api/v0.1/cost-sheets/order-book/:id/rows
// — saves Operational Breakdown rows (itemSets) and line items (items)
// the moment they're edited on the Cost Details page, without touching
// the sheet's other rows. Every row needs the id of a visible row of the
// order's draft cost sheet (a line item keeps its category), or nothing
// changes. Responds with the sheet's header and the updated rows.
func UpdateOrderCostSheetRows(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}
	wctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req costSheetUpdateRowsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if len(req.ItemSets) == 0 && len(req.Items) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "no rows to update")
		return
	}
	itemSetIDs := make([]uint, 0, len(req.ItemSets))
	for _, r := range req.ItemSets {
		itemSetIDs = append(itemSetIDs, r.ID)
	}
	itemIDs := make([]uint, 0, len(req.Items))
	for _, r := range req.Items {
		itemIDs = append(itemIDs, r.ID)
	}
	if len(uniqueIDs(itemSetIDs)) != len(itemSetIDs) || len(uniqueIDs(itemIDs)) != len(itemIDs) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "every row needs its own id")
		return
	}

	var costSheet models.CostSheet
	if err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	policy := costSheetAccessPolicy()
	if !dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&costSheet), claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return
	}
	// A UNS query deliberately re-opens only the queried item for the
	// merchandiser, even though its cost sheet is already approved. Keep the
	// exception narrow: no breakdown rows, and every submitted item must be
	// a visible row of this sheet whose current status is ItemStatusUnsQuery.
	queryEdit := false
	if len(req.ItemSets) == 0 && len(req.Items) > 0 {
		var queried int64
		if err := config.DB.Model(&models.Item{}).
			Where("cost_sheet_id = ? AND visibility = ? AND id IN ? AND status = ?",
				costSheet.ID, true, itemIDs, models.ItemStatusUnsQuery).
			Count(&queried).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		queryEdit = queried == int64(len(itemIDs))
		if !queryEdit {
			// Or every line carries a query CAD raised and nobody answered.
			var cadQueried int64
			if err := config.DB.Model(&models.Item{}).
				Where("cost_sheet_id = ? AND visibility = ? AND id IN ?", costSheet.ID, true, itemIDs).
				Where("EXISTS (SELECT 1 FROM item_queries iq WHERE iq.item_id = items.id AND iq.answered_at IS NULL)").
				Count(&cadQueried).Error; err != nil {
				writeServiceError(c, err)
				return
			}
			queryEdit = cadQueried == int64(len(itemIDs))
		}
	}
	// An approved sheet's rows may still be edited through its Revision
	// Log, plus a row explicitly re-opened by a UNS query.
	if !queryEdit && !costSheetRowsEditable(c, costSheet.Status,
		revisionOnlyRows(req.Items, req.ItemSets)) {
		return
	}

	// Edited breakdown names must stay unique among themselves and against
	// the sheet's other visible rows (ux_itemsets_costsheet_item).
	if len(req.ItemSets) > 0 {
		names := append([]costSheetSaveItemSet{}, req.ItemSets...)
		var stored []string
		if err := config.DB.Model(&models.ItemSets{}).Where("cost_sheet_id = ? AND visibility = ? AND id NOT IN ?", costSheet.ID, true, itemSetIDs).Pluck("item_name", &stored).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, name := range stored {
			names = append(names, costSheetSaveItemSet{ItemName: name})
		}
		if err := checkUniqueItemSetNames(names); err != nil {
			writeServiceError(c, err)
			return
		}
	}

	// The rows as stored before this edit, for the audit diff — read here
	// (not inside the retry) against the same ids the request names, so the
	// change list reads per row and per field, e.g. "items[id=812].price".
	var beforeItemSets []models.ItemSets
	var beforeItems []models.Item
	if len(itemSetIDs) > 0 {
		config.DB.Where("cost_sheet_id = ? AND id IN ?", costSheet.ID, itemSetIDs).Order("id asc").Find(&beforeItemSets)
	}
	if len(itemIDs) > 0 {
		config.DB.Where("cost_sheet_id = ? AND id IN ?", costSheet.ID, itemIDs).Order("id asc").Find(&beforeItems)
	}

	out := OrderCostSheetRowsDTO{ItemSets: []models.ItemSets{}, Items: []models.Item{}}
	// Each row is saved against the version the client loaded for it (see
	// dbmodel.SaveVersioned): a row someone else changed since is a conflict
	// and nothing is written; different rows merge. A lost compare-and-swap
	// re-runs the whole unit, so the response lists are rebuilt each attempt.
	err := dbmodel.WithRetry(func() error {
		out.ItemSets, out.Items = []models.ItemSets{}, []models.Item{}
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if len(req.ItemSets) > 0 {
				var existing []models.ItemSets
				if err := tx.Where("cost_sheet_id = ? AND visibility = ? AND id IN ?", costSheet.ID, true, itemSetIDs).Find(&existing).Error; err != nil {
					return err
				}
				byID := map[uint]*models.ItemSets{}
				for i := range existing {
					byID[existing[i].ID] = &existing[i]
				}
				for _, r := range req.ItemSets {
					row := byID[r.ID]
					if row == nil {
						return dbmodel.Invalid("operational breakdown row not found on this cost sheet")
					}
					row.Department = r.Department
					row.ProductType = r.ProductType
					row.ItemName = strings.TrimSpace(r.ItemName)
					row.SetSMV = r.SetSMV
					row.SetMC = r.SetMC
					row.HelperPerLine = r.HelperPerLine
					row.TargetPercent = r.TargetPercent
					row.Target = r.Target
					row.ReqDays = r.ReqDays
					row.ReqCM = r.ReqCM
					row.TargetEff = r.TargetEff
					row.TargetCM = r.TargetCM
					row.EPM = r.EPM
					row.TotalCM = r.TotalCM
					row.RevenuePerMC = r.RevenuePerMC
					if hasJSON(r.Extra) {
						row.Extra = datatypes.JSON(r.Extra)
					}
					if err := dbmodel.SaveVersioned[models.ItemSets](rowWriteCtx(wctx, r.Version), tx, itemSetsResource, row, row.Version, nil); err != nil {
						return err
					}
					out.ItemSets = append(out.ItemSets, *row)
				}
			}

			if len(req.Items) > 0 {
				var existing []models.Item
				if err := tx.Where("cost_sheet_id = ? AND visibility = ? AND id IN ?", costSheet.ID, true, itemIDs).Find(&existing).Error; err != nil {
					return err
				}
				byID := map[uint]*models.Item{}
				for i := range existing {
					byID[existing[i].ID] = &existing[i]
				}
				// Editing a revision_old row can point it at a different line,
				// and its usn is that line's — so it has to follow.
				usnsOnSheet := map[string]bool{}
				if hasRevisionOld(req.Items) {
					loaded, err := costSheetItemUsns(tx, costSheet.ID)
					if err != nil {
						return err
					}
					usnsOnSheet = loaded
				}
				for _, r := range req.Items {
					item := byID[r.ID]
					if item == nil {
						return dbmodel.Invalid("item not found on this cost sheet")
					}
					if item.Category != r.Category {
						return dbmodel.Invalid("item %d is a %s line and cannot become %s", r.ID, item.Category, r.Category)
					}
					// Once a revision is submitted it is Audit's, and once
					// accepted it is final: neither comes back through a
					// row edit.
					if !queryEdit && revisionLocked(item.RevisionStatus) {
						return dbmodel.Invalid("%s", revisionLockedReason("usn "+item.Usn, item.RevisionStatus))
					}
					applyRevisionFields(item, r)
					if r.Category == models.ItemCategoryRevisionOld {
						usn, err := revisionOldUsn(r.Extra, usnsOnSheet)
						if err != nil {
							return err
						}
						// Re-pointing a revision at another line is only
						// allowed while that line has none pending of its
						// own; this row is of course not its own obstacle.
						if err := ensureSinglePendingRevision(tx, costSheet.ID, usn, item.ID); err != nil {
							return err
						}
						item.Usn = usn
					}
					item.ItemName = strings.TrimSpace(r.ItemName)
					item.ItemType = r.ItemType
					item.Description = r.Description
					item.Source = r.Source
					item.Gsm = r.Gsm
					item.Um = r.Um
					item.Yy = r.Yy
					item.Wastage = r.Wastage
					item.Price = r.Price
					item.Total = r.Total
					item.Cost = r.Cost
					item.PerPcsValue = r.PerPcsValue
					item.Comment = r.Comment
					// The knit construction columns and the uploaded Art
					// Work URL: an edit changes these like any other field,
					// so they are saved here too (syncCostSheetItems saves
					// the same set on a full save).
					item.YarnCount = r.YarnCount
					item.LoopLength = r.LoopLength
					item.Gauge = r.Gauge
					item.ShrinkageLength = r.ShrinkageLength
					item.ShrinkageWidth = r.ShrinkageWidth
					item.FinishType = r.FinishType
					item.DevelopSupplier = r.DevelopSupplier
					item.ItemImage = r.ItemImage
					if len(r.Extra) > 0 && string(r.Extra) != "null" {
						item.Extra = datatypes.JSON(r.Extra)
					}
					if err := dbmodel.SaveVersioned[models.Item](rowWriteCtx(wctx, r.Version), tx, itemResource, item, item.Version, nil); err != nil {
						return err
					}
					out.Items = append(out.Items, *item)
				}
			}

			if req.Summary != nil {
				applySaveSummary(&costSheet, *req.Summary)
				costSheet.UpdatedByName = claims.Name
				costSheet.UpdatedByRole = claims.Role
				if err := saveSheetHeader(wctx, tx, &costSheet, []string{"summary"}); err != nil {
					return err
				}
			}
			return nil
		})
	})
	if err != nil {
		var orderBook models.OrderBook
		if config.DB.First(&orderBook, orderBookID).Error == nil {
			err = orderCostSheetConflict(config.DB, orderBook, err)
		}
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "update", dto.ToCostSheetSummaryDTO(costSheet))
	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:     activity.ActionUpdate,
		BeforeJSON: activity.Snapshot(gin.H{"itemSets": beforeItemSets, "items": beforeItems}),
		After:      gin.H{"itemSets": out.ItemSets, "items": out.Items},
		OwnerID:    costSheet.OUId, OwnerGroupID: costSheet.OUGid, RecordVersion: costSheet.Version,
		Metadata: map[string]any{"orderBookId": orderBookID},
	})

	out.CostSheet = dto.ToCostSheetDetailDTO(costSheet)
	c.JSON(http.StatusOK, out)
}

// checkRowsOnSheet fails unless every id in ids is a visible row of model
// on cost sheet costSheetID.
func checkRowsOnSheet(tx *gorm.DB, model any, costSheetID uint, ids []uint, what string) error {
	var count int64
	if err := tx.Model(model).Where("cost_sheet_id = ? AND id IN ? AND visibility = ?", costSheetID, ids, true).Count(&count).Error; err != nil {
		return err
	}
	if count != int64(len(ids)) {
		return dbmodel.Invalid("%s not found on this cost sheet", what)
	}
	return nil
}

// deleteItemSets deletes Operational Breakdown rows the normal way — a
// GORM soft delete, stamping deleted_at — so a deleted row is excluded
// from every query by GORM itself rather than by a visibility filter it
// is easy to forget. Visibility is left alone: it says whether a live row
// shows, not whether it exists. The (cost_sheet_id, item_name) unique
// index skips deleted rows, so the name can be added again.
func deleteItemSets(tx *gorm.DB, ids []uint) error {
	return tx.Where("id IN ?", ids).Delete(&models.ItemSets{}).Error
}

// deleteItems deletes line items, and their price quotations, PIs and
// reviews, the same way (see [deleteItemSets]).
func deleteItems(tx *gorm.DB, ids []uint) error {
	for _, child := range []any{&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{}} {
		if err := tx.Where("item_id IN ?", ids).Delete(child).Error; err != nil {
			return err
		}
	}
	return tx.Where("id IN ?", ids).Delete(&models.Item{}).Error
}

// hasJSON reports whether a request sent a jsonb value (not absent/null).
func hasJSON(raw json.RawMessage) bool {
	return len(raw) > 0 && string(raw) != "null"
}

// revisionOldUsn is the usn a Revision Log "Change Existing Item" row
// takes: the one of the line it changes, which the client sends in
// Extra.changesUsn. Such a row is not a new line — it records a change to
// a line already on the sheet — so it is never issued a usn of its own
// (models.Item.BeforeCreate skips minting one) and instead shares that
// line's. [onSheet] is every usn currently on the cost sheet; a row
// pointing anywhere else, or at nothing, is rejected rather than stored
// with a usn that identifies no line.
func revisionOldUsn(extra json.RawMessage, onSheet map[string]bool) (string, error) {
	missing := dbmodel.Invalid(
		"a %s line must send the usn of the line it changes in extra.changesUsn",
		models.ItemCategoryRevisionOld,
	)
	if !hasJSON(extra) {
		return "", missing
	}
	var fields struct {
		ChangesUsn string `json:"changesUsn"`
	}
	if err := json.Unmarshal(extra, &fields); err != nil {
		return "", dbmodel.Invalid("a %s line's extra is not readable: %v",
			models.ItemCategoryRevisionOld, err)
	}
	usn := strings.TrimSpace(fields.ChangesUsn)
	if usn == "" {
		return "", missing
	}
	if !onSheet[usn] {
		return "", dbmodel.Invalid("usn %s is not a line on this cost sheet", usn)
	}
	return usn, nil
}

// costSheetItemUsns is every visible line's usn on [costSheetID], which
// is what a revision_old row's reused usn is checked against.
func costSheetItemUsns(tx *gorm.DB, costSheetID uint) (map[string]bool, error) {
	var usns []string
	if err := tx.Model(&models.Item{}).
		Where("cost_sheet_id = ? AND visibility = ? AND usn <> ''", costSheetID, true).
		Pluck("usn", &usns).Error; err != nil {
		return nil, err
	}
	out := make(map[string]bool, len(usns))
	for _, usn := range usns {
		out[usn] = true
	}
	return out, nil
}

// hasRevisionOld reports whether any row sent is a "Change Existing Item"
// one — i.e. whether the sheet's usns need loading at all.
func hasRevisionOld(rows []costSheetSaveItem) bool {
	for _, r := range rows {
		if r.Category == models.ItemCategoryRevisionOld {
			return true
		}
	}
	return false
}

func uniqueIDs(ids []uint) []uint {
	seen := map[uint]bool{}
	out := []uint{}
	for _, id := range ids {
		if id != 0 && !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out
}

func GetCostSheetList(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	rows, ok := costSheetListRows(c, claims)
	if !ok {
		return
	}
	c.JSON(http.StatusOK, rows)
}

// costSheetListRows is every cost sheet list row the caller may see,
// newest first, narrowed to ?status= when given; ok false once it has
// answered the request itself.
func costSheetListRows(c *gin.Context, claims *authn.Claims) ([]dto.CostSheetListRowDTO, bool) {
	query, ok := scopeCostSheetList(c, claims, config.DB.Model(&models.CostSheet{}).Order("id desc"))
	if !ok {
		return nil, false
	}
	if status := c.Query("status"); status != "" {
		query = query.Where("status = ?", status)
	}
	// The merchant list can request only sheets created by the signed-in user.
	// Apply this before list pagination, counts, and facet values are built.
	if c.Query("ownerOnly") == "true" {
		query = query.Where("cost_sheets.ou_id = ?", claims.UserID)
	}

	var costSheets []models.CostSheet
	if err := query.Find(&costSheets).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	rows := dto.ToCostSheetListRowDTOs(costSheets)
	if err := attachCostSheetListStyleImages(config.DB, rows); err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	if err := attachCostSheetRevisionsWithAudit(config.DB, rows); err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	if err := attachCostSheetEpm(config.DB, rows); err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	rebaseCostSheetFigures(costSheets, rows)
	return rows, true
}

// attachCostSheetRevisionsWithAudit counts, per sheet, the Revision Log
// rows the merchant has submitted and Audit has not settled. A sheet is
// approved by the time it has revisions at all, so its status alone would
// keep it off every approval list — this count is what the Audit portal's
// cost sheet list goes by instead.
func attachCostSheetRevisionsWithAudit(db *gorm.DB, rows []dto.CostSheetListRowDTO) error {
	if len(rows) == 0 {
		return nil
	}
	ids := make([]uint, 0, len(rows))
	for _, r := range rows {
		ids = append(ids, r.ID)
	}
	var counts []struct {
		CostSheetID uint
		Total       int
	}
	if err := db.Model(&models.Item{}).
		Select("cost_sheet_id, COUNT(*) AS total").
		Where("cost_sheet_id IN ? AND visibility = ?", uniqueIDs(ids), true).
		Where("revision_status = ?", models.RevisionStatusSubmitted).
		Group("cost_sheet_id").
		Scan(&counts).Error; err != nil {
		return err
	}
	bySheet := make(map[uint]int, len(counts))
	for _, c := range counts {
		bySheet[c.CostSheetID] = c.Total
	}
	// Item revisions Audit has passed on sit with the CEO.
	var ceoCounts []struct {
		CostSheetID uint
		Total       int
	}
	if err := db.Model(&models.Item{}).
		Select("cost_sheet_id, COUNT(*) AS total").
		Where("cost_sheet_id IN ? AND visibility = ?", uniqueIDs(ids), true).
		Where("revision_status = ?", models.RevisionStatusCeo).
		Group("cost_sheet_id").
		Scan(&ceoCounts).Error; err != nil {
		return err
	}
	itemWithCeo := make(map[uint]int, len(ceoCounts))
	for _, c := range ceoCounts {
		itemWithCeo[c.CostSheetID] = c.Total
	}
	// The Revision Log's "Update Order Information" rows are checked
	// twice, so they put a sheet on the CEO's list as well as Audit's.
	orderWithAudit, orderWithCeo, err := attachCostSheetOrderRevisionCounts(db, ids)
	if err != nil {
		return err
	}
	ceoSince, err := revisionsCeoSince(db, ids)
	if err != nil {
		return err
	}
	for i := range rows {
		rows[i].RevisionsWithAudit = bySheet[rows[i].ID] + orderWithAudit[rows[i].ID]
		rows[i].RevisionsWithCeo = orderWithCeo[rows[i].ID] + itemWithCeo[rows[i].ID]
		if at, ok := ceoSince[rows[i].ID]; ok {
			rows[i].RevisionCeoSince = at.Format(time.RFC3339)
		}
	}
	return nil
}

// revisionsCeoSince is, per sheet, when its longest-waiting Revision Log row
// reached the CEO: the CEO list's Due Since for an approved sheet that is
// listed only because of a revision. An "Update Order Information" row
// records the moment Audit passed it on (audit_at); an item revision has no
// such stamp, but nothing touches it while it waits at 502, so its last
// update is that moment.
func revisionsCeoSince(db *gorm.DB, ids []uint) (map[uint]time.Time, error) {
	out := map[uint]time.Time{}
	if len(ids) == 0 {
		return out, nil
	}
	note := func(sheet uint, at *time.Time) {
		if at == nil || at.IsZero() {
			return
		}
		if cur, ok := out[sheet]; !ok || at.Before(cur) {
			out[sheet] = *at
		}
	}

	var items []struct {
		CostSheetID uint
		UpdatedAt   time.Time
	}
	if err := db.Model(&models.Item{}).
		Select("cost_sheet_id, updated_at").
		Where("cost_sheet_id IN ? AND visibility = ?", uniqueIDs(ids), true).
		Where("revision_status = ?", models.RevisionStatusCeo).
		Scan(&items).Error; err != nil {
		return nil, err
	}
	for _, r := range items {
		note(r.CostSheetID, &r.UpdatedAt)
	}

	var orders []struct {
		CostSheetID uint
		AuditAt     *time.Time
		UpdatedAt   time.Time
	}
	if err := db.Model(&models.RevisionLogUpdateOrder{}).
		Select("cost_sheet_id, audit_at, updated_at").
		Where("cost_sheet_id IN ? AND visibility = ?", uniqueIDs(ids), true).
		Where("status IN ?", models.RevisionOrderWithCeo).
		Scan(&orders).Error; err != nil {
		return nil, err
	}
	for _, r := range orders {
		at := r.AuditAt
		if at == nil || at.IsZero() {
			at = &r.UpdatedAt
		}
		note(r.CostSheetID, at)
	}
	return out, nil
}

// attachCostSheetEpm sets each row's Epm and Smv from the sheet's Operational
// Breakdown rows (item_sets): the sum of EPM, and the total SMV the Cost
// Details figures are worked from. The sheet has no EPM of its own, and its
// own SMV field is not what the breakdown shows. A sheet with no breakdown
// keeps its own SMV. Revision rows are left out: nothing a revision says
// counts towards the sheet's figures until it is approved.
func attachCostSheetEpm(db *gorm.DB, rows []dto.CostSheetListRowDTO) error {
	if len(rows) == 0 {
		return nil
	}
	ids := make([]uint, 0, len(rows))
	for _, r := range rows {
		ids = append(ids, r.ID)
	}
	var sums []struct {
		CostSheetID uint
		Total       float64
		Smv         float64
	}
	if err := db.Model(&models.ItemSets{}).
		Select("cost_sheet_id, SUM(epm) AS total, SUM(set_smv) AS smv").
		Where("cost_sheet_id IN ? AND visibility = ? AND revision = ?", uniqueIDs(ids), true, false).
		Group("cost_sheet_id").
		Scan(&sums).Error; err != nil {
		return err
	}
	epm := make(map[uint]float64, len(sums))
	smv := make(map[uint]float64, len(sums))
	for _, s := range sums {
		epm[s.CostSheetID] = s.Total
		smv[s.CostSheetID] = s.Smv
	}
	for i := range rows {
		rows[i].Epm = epm[rows[i].ID]
		if v := smv[rows[i].ID]; v > 0 {
			rows[i].Smv = v
		}
	}
	return nil
}

// rebaseCostSheetFigures brings a row's CM, EPM and Revenue/MC/Day to the
// order's current FOB. The sheet saves them when the merchant saves it, but
// the Cost Details page costs every figure against the order's latest FOB
// (Commercial + Finance and Buying Commission are percentages of it), so a
// re-booking after that save left the list behind the page.
//
// Only the FOB-driven part moves: cm = fob - (direct cost + commercial +
// commission), the direct cost staying as saved, so
// cm' = cm + (1 - (commercial% + commission%) / 100) x (fob' - fob).
// EPM (cm / smv) and Revenue per MC (cm x avg production / machines) are both
// proportional to cm, so they scale with it. costSheets and rows are in the
// same order, and rows' Fob is already the order's.
func rebaseCostSheetFigures(costSheets []models.CostSheet, rows []dto.CostSheetListRowDTO) {
	for i := range rows {
		if costSheets[i].Status == models.CostSheetStatusCeoApproved || costSheets[i].Status == models.CostSheetStatusApproved {
			continue
		}
		f := costSheets[i].Financials.Data()
		saved, now := f.Fob, rows[i].Fob
		if saved <= 0 || now <= 0 || now == saved {
			continue
		}
		percent := 0.0
		if f.CommercialPercent != nil {
			percent += *f.CommercialPercent
		}
		if f.BuyingCommissionPercent != nil {
			percent += *f.BuyingCommissionPercent
		}
		cm := f.Cm + (1-percent/100)*(now-saved)
		if f.Cm != 0 {
			scale := cm / f.Cm
			rows[i].Epm *= scale
			rows[i].McEarningPerDay *= scale
		}
		rows[i].Cm = cm
	}
}

// attachCostSheetListStyleImages sets each row's StyleImage from its
// order's style images (thumbnail first), loading the orders in one query.
func attachCostSheetListStyleImages(db *gorm.DB, rows []dto.CostSheetListRowDTO) error {
	ids := []uint{}
	for _, r := range rows {
		if r.OrderBookID != nil {
			ids = append(ids, *r.OrderBookID)
		}
	}
	ids = uniqueIDs(ids)
	if len(ids) == 0 {
		return nil
	}

	var orders []models.OrderBook
	if err := db.Select("id", "style_images", "style_image_thumbnails", "fob_currency", "cm_currency",
		"brand", "department", "factory", "fob").
		Where("id IN ?", ids).Find(&orders).Error; err != nil {
		return err
	}
	// The order's current FOB is what the Cost Details header shows; the sheet's
	// own saved FOB is the figure it was costed at, which a re-booking leaves behind.
	fobs := make(map[uint]float64, len(orders))
	images := make(map[uint]string, len(orders))
	currencies := make(map[uint][2]string, len(orders))
	brands := make(map[uint]string, len(orders))
	departments := make(map[uint]string, len(orders))
	factories := make(map[uint]string, len(orders))
	for _, o := range orders {
		currencies[o.ID] = [2]string{o.FobCurrency, o.CmCurrency}
		brands[o.ID] = o.Brand
		departments[o.ID] = o.Department
		factories[o.ID] = o.Factory
		fobs[o.ID] = o.Fob
		if img := firstJSONString(o.StyleImageThumbnails); img != "" {
			images[o.ID] = img
		} else {
			images[o.ID] = firstJSONString(o.StyleImages)
		}
	}
	for i := range rows {
		if rows[i].OrderBookID != nil {
			rows[i].StyleImage = images[*rows[i].OrderBookID]
			rows[i].FobCurrency = currencies[*rows[i].OrderBookID][0]
			rows[i].CmCurrency = currencies[*rows[i].OrderBookID][1]
			rows[i].Brand = brands[*rows[i].OrderBookID]
			rows[i].Department = departments[*rows[i].OrderBookID]
			rows[i].Factory = factories[*rows[i].OrderBookID]
			// An order with no FOB yet (a draft) keeps the sheet's own figure.
			if fob := fobs[*rows[i].OrderBookID]; fob > 0 {
				rows[i].Fob = fob
			}
		}
	}
	return nil
}

// firstJSONString returns the first non-empty string of a jsonb string
// array, or "" if there is none.
func firstJSONString(raw datatypes.JSON) string {
	var items []string
	if len(raw) == 0 || json.Unmarshal(raw, &items) != nil {
		return ""
	}
	for _, s := range items {
		if s != "" {
			return s
		}
	}
	return ""
}

func loadOrderCostSheet(db *gorm.DB, orderBook models.OrderBook) (OrderCostSheetDTO, error) {
	out := OrderCostSheetDTO{OrderBook: orderBook, PurchaseOrders: []dto.PoOrderBookSummaryDTO{}}

	var purchaseOrders []models.PoOrderBook
	// The POs the sheet's qty is worked out from (models.PoCountsSQL), the
	// same set internal/costing counts, so the page and the stored figures
	// agree.
	if err := db.Where("order_book_id = ?", orderBook.ID).Where(models.PoCountsSQL("po_orderbook")).Order("id asc").Find(&purchaseOrders).Error; err != nil {
		return out, err
	}
	for i := range purchaseOrders {
		out.PurchaseOrders = append(out.PurchaseOrders, dto.ToPoOrderBookSummaryDTO(&purchaseOrders[i]))
	}
	var allMatrices []datatypes.JSON
	if err := db.Model(&models.PoOrderBook{}).
		Where("order_book_id = ?", orderBook.ID).
		Where(models.PoVisibleSQL("po_orderbook")).
		Where("COALESCE(status, '') <> ?", models.PoStatusRejected).
		Pluck("matrix", &allMatrices).Error; err != nil {
		return out, err
	}
	for _, m := range allMatrices {
		out.TotalPoQty += poOrderQty(m)
	}

	var costSheet models.CostSheet
	err := db.
		Preload("Items", func(db *gorm.DB) *gorm.DB { return db.Where("visibility = ?", true).Order("id asc") }).
		Preload("ItemSets", func(db *gorm.DB) *gorm.DB { return db.Where("visibility = ?", true).Order("id asc") }).
		Preload("FileApprovals", func(db *gorm.DB) *gorm.DB { return db.Order("sort_order asc, id asc") }).
		Where("order_book_id = ?", orderBook.ID).
		First(&costSheet).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return out, nil
	}
	if err != nil {
		return out, err
	}
	// A material's price is approved by the CEO through the bid quotation
	// flow. The canonical timestamp is bid_quotations.approved_at; the bidding
	// event's lines connect that quotation to every cost-sheet item, including
	// a quotation approved without supplier award rows. Decorate the response
	// from that source instead of relying on items.price_approved_at, which
	// the quotation workflow does not write. Newest-first selection handles
	// an approved re-bid.
	type itemPriceApproval struct {
		ItemID     uint       `gorm:"column:item_id"`
		ApprovedAt *time.Time `gorm:"column:approved_at"`
	}
	itemIDs := make([]uint, 0, len(costSheet.Items))
	for i := range costSheet.Items {
		itemIDs = append(itemIDs, costSheet.Items[i].ID)
	}
	if len(itemIDs) > 0 {
		var approvals []itemPriceApproval
		if err := db.Table("bid_quotations AS q").
			Select("bei.item_id, q.approved_at AS approved_at").
			Joins("JOIN bidding_event_items AS bei ON bei.bidding_event_id = q.bidding_event_id").
			Where("bei.item_id IN ?", itemIDs).
			Where("bei.deleted_at IS NULL AND q.deleted_at IS NULL").
			Where("q.status = ? AND q.approved_at IS NOT NULL", models.BidQuotationStatusApproved).
			Order("q.approved_at DESC, q.id DESC").
			Scan(&approvals).Error; err != nil {
			return out, err
		}
		approvedByItem := make(map[uint]time.Time, len(approvals))
		for _, approval := range approvals {
			if approval.ApprovedAt != nil {
				if _, exists := approvedByItem[approval.ItemID]; exists {
					continue
				}
				approvedByItem[approval.ItemID] = *approval.ApprovedAt
			}
		}
		for i := range costSheet.Items {
			if approvedAt, ok := approvedByItem[costSheet.Items[i].ID]; ok {
				costSheet.Items[i].PriceApprovedAt = approvedAt.Format(time.RFC3339Nano)
			}
		}
		// A query CAD raised and the merchandiser has not answered: the row
		// shows "Query" and the merchandiser may edit the field it names.
		var open []models.ItemQuery
		if err := db.Select("item_id", "title").
			Where("item_id IN ? AND answered_at IS NULL", itemIDs).
			Order("id ASC").Find(&open).Error; err != nil {
			return out, err
		}
		firstOpen := make(map[uint]string, len(open))
		for _, q := range open {
			if _, ok := firstOpen[q.ItemID]; !ok {
				firstOpen[q.ItemID] = q.Title
			}
		}
		for i := range costSheet.Items {
			costSheet.Items[i].OpenCadQuery = firstOpen[costSheet.Items[i].ID]
		}
	}
	detail := dto.ToCostSheetDetailDTO(costSheet)
	out.CostSheet = &detail
	return out, nil
}

// applyOrderToCostSheet copies the order's own fields onto the sheet on
// every save, so the sheet follows later edits to the order or its POs.
func applyOrderToCostSheet(p *models.CostSheet, o models.OrderBook, purchaseOrders []models.PoOrderBook) {
	if p.Status == models.CostSheetStatusCeoApproved || p.Status == models.CostSheetStatusApproved {
		return
	}
	p.Buyer = o.BuyerName
	if o.BuyerID > 0 {
		buyerID := o.BuyerID
		p.BuyerID = &buyerID
	}
	p.Style = o.StyleNum
	p.Item = o.Department
	p.Plannedline = o.PlanedLine
	p.SMV = o.Smv
	p.NoOfColor = ""
	if n := jsonArrayLen(o.Colour); n > 0 {
		p.NoOfColor = strconv.Itoa(n)
	}

	qty := 0
	p.Pcddate, p.Shipment, p.SalesContract = "", "", ""
	for _, po := range purchaseOrders {
		qty += poOrderQty(po.Matrix)
		if p.Pcddate == "" {
			p.Pcddate = po.Pcd
		}
		if p.Shipment == "" {
			p.Shipment = po.ShipDate
		}
		if p.SalesContract == "" {
			p.SalesContract = po.SalesContractNumber
		}
	}
	p.Qty = qty
}

func applySaveSummary(p *models.CostSheet, s costSheetSaveSummary) {
	f := p.Financials.Data()
	if p.Status == models.CostSheetStatusCeoApproved || p.Status == models.CostSheetStatusApproved {
		phaseTwo := &models.CostSheetPhaseTwoSummary{
			Fob: s.Fob, Cm: s.Cm, CmPercent: s.CmPercent,
			PerPcsCm: s.PerPcsCm, PerDznCm: s.PerDznCm,
			TotalRawMat: s.TotalRawMat, TotalCost: s.TotalCost,
			TotalCmValue: s.TotalCmValue, ProductionDays: s.ProductionDays,
			AvgProduction: s.AvgProduction, TotalMC: s.TotalMC,
			McEarningPerDay: s.McEarningPerDay,
			Commercial:      f.Commercial, Buying: f.Buying,
		}
		if s.Commercial != nil {
			phaseTwo.Commercial = *s.Commercial
		}
		if s.Buying != nil {
			phaseTwo.Buying = *s.Buying
		}
		if s.PhaseTwoComparison != nil {
			comparison := *s.PhaseTwoComparison
			phaseTwo.Comparison = &comparison
		}
		f.PhaseTwo = phaseTwo
		p.Financials = datatypes.NewJSONType(f)
		return
	}
	if p.Status != models.CostSheetStatusCeoApproved &&
		p.Status != models.CostSheetStatusApproved && s.PhaseOneComparison != nil {
		snapshot := *s.PhaseOneComparison
		f.PhaseOneComparison = &snapshot
	}
	f.Fob = s.Fob
	f.Cm = s.Cm
	f.CmPercent = s.CmPercent
	f.PerPcsCm = s.PerPcsCm
	f.PerDznCm = s.PerDznCm
	f.TotalRawMat = s.TotalRawMat
	f.TotalCost = s.TotalCost
	f.TotalCmValue = s.TotalCmValue
	f.ProductionDays = s.ProductionDays
	f.AvgProduction = s.AvgProduction
	f.TotalMC = s.TotalMC
	f.McEarningPerDay = s.McEarningPerDay
	if s.CommercialPercent != nil {
		f.CommercialPercent = s.CommercialPercent
	}
	if s.BuyingCommissionPercent != nil {
		f.BuyingCommissionPercent = s.BuyingCommissionPercent
	}
	if s.Commercial != nil {
		f.Commercial = *s.Commercial
	}
	if s.Buying != nil {
		f.Buying = *s.Buying
	}
	p.Financials = datatypes.NewJSONType(f)
}

// poOrderQty is one PO's quantity (costing.OrderQty, shared with the PO
// write hooks that keep stored cost sheet quantities current).
func poOrderQty(raw datatypes.JSON) int { return costing.OrderQty(raw) }

func jsonArrayLen(raw datatypes.JSON) int {
	var items []any
	if len(raw) == 0 || json.Unmarshal(raw, &items) != nil {
		return 0
	}
	return len(items)
}

// costSheetMaxPack is the largest pack the Cost Details page's Pack
// dropdown offers (1–4 pieces per pack); 0 means not chosen yet.
const costSheetMaxPack = 4

func checkPack(pack int) error {
	if pack < 0 || pack > costSheetMaxPack {
		return dbmodel.Invalid("pack must be between 1 and %d", costSheetMaxPack)
	}
	return nil
}

func checkUniqueItemSetNames(rows []costSheetSaveItemSet) error {
	seen := map[string]bool{}
	for _, r := range rows {
		name := strings.TrimSpace(r.ItemName)
		if name == "" {
			return dbmodel.Invalid("every Operational Breakdown row needs an item name")
		}
		key := strings.ToLower(name)
		if seen[key] {
			return dbmodel.Invalid("Operational Breakdown has %q more than once", name)
		}
		seen[key] = true
	}
	return nil
}

func syncCostSheetItemSets(ctx context.Context, tx *gorm.DB, costSheetID uint, rows []costSheetSaveItemSet, origin dbmodel.Origin) error {
	var existing []models.ItemSets
	if err := tx.Where("cost_sheet_id = ? AND visibility = ?", costSheetID, true).Find(&existing).Error; err != nil {
		return err
	}
	byID := map[uint]*models.ItemSets{}
	for i := range existing {
		byID[existing[i].ID] = &existing[i]
	}

	kept := map[uint]bool{}
	for _, r := range rows {
		if r.ID != 0 {
			if byID[r.ID] == nil {
				return dbmodel.Invalid("operational breakdown row %d is not on this cost sheet", r.ID)
			}
			kept[r.ID] = true
		}
	}
	// Rows left out are soft-deleted (deleted_at stamped).
	var removed []uint
	for id := range byID {
		if !kept[id] {
			removed = append(removed, id)
		}
	}
	if len(removed) > 0 {
		if err := deleteItemSets(tx, removed); err != nil {
			return err
		}
	}

	for _, r := range rows {
		row := &models.ItemSets{CostSheetID: costSheetID}
		if r.ID != 0 {
			row = byID[r.ID]
		}
		row.Department = r.Department
		row.ProductType = r.ProductType
		row.ItemName = strings.TrimSpace(r.ItemName)
		row.SetSMV = r.SetSMV
		row.SetMC = r.SetMC
		row.HelperPerLine = r.HelperPerLine
		row.TargetPercent = r.TargetPercent
		row.Target = r.Target
		row.ReqDays = r.ReqDays
		row.ReqCM = r.ReqCM
		row.TargetEff = r.TargetEff
		row.TargetCM = r.TargetCM
		row.EPM = r.EPM
		row.TotalCM = r.TotalCM
		row.RevenuePerMC = r.RevenuePerMC
		if hasJSON(r.Extra) {
			row.Extra = datatypes.JSON(r.Extra)
		}
		if r.ID == 0 {
			row.Revision = r.Revision
			row.SetOrigin(origin)
			if err := tx.Create(row).Error; err != nil {
				return err
			}
			continue
		}
		if err := dbmodel.SaveVersioned[models.ItemSets](rowWriteCtx(ctx, r.Version), tx, itemSetsResource, row, row.Version, nil); err != nil {
			return err
		}
	}
	return nil
}

func syncCostSheetItems(ctx context.Context, tx *gorm.DB, costSheetID uint, rows []costSheetSaveItem, origin dbmodel.Origin) error {
	var existing []models.Item
	if err := tx.Where("cost_sheet_id = ? AND visibility = ?", costSheetID, true).Find(&existing).Error; err != nil {
		return err
	}
	byID := map[uint]*models.Item{}
	// The usns already on the sheet, for the revision_old rows that reuse
	// one (see revisionOldUsn) — taken from the rows just loaded rather
	// than queried again.
	usnsOnSheet := map[string]bool{}
	for i := range existing {
		byID[existing[i].ID] = &existing[i]
		if existing[i].Usn != "" {
			usnsOnSheet[existing[i].Usn] = true
		}
	}

	kept := map[uint]bool{}
	// Rows a save must leave exactly as they are (see revisionLocked).
	locked := map[uint]bool{}
	for _, r := range rows {
		if r.ID == 0 {
			continue
		}
		stored := byID[r.ID]
		if stored == nil {
			return dbmodel.Invalid("item %d is not on this cost sheet", r.ID)
		}
		if stored.Category != r.Category {
			return dbmodel.Invalid("item %d is a %s line and cannot become %s", r.ID, stored.Category, r.Category)
		}
		kept[r.ID] = true
		// A revision that has left the merchant — submitted to Audit, or
		// accepted — is not theirs to rewrite. The row stays exactly as
		// stored rather than failing the whole save: it is kept above, so
		// it is not deleted either.
		if revisionLocked(stored.RevisionStatus) {
			locked[r.ID] = true
		}
	}
	var removed []uint
	for id := range byID {
		// A locked revision left out of the payload is not dropped
		// either: only Audit settles one, and an accepted one never goes.
		if !kept[id] && !revisionLocked(byID[id].RevisionStatus) {
			removed = append(removed, id)
		}
	}
	if len(removed) > 0 {
		if err := deleteItems(tx, removed); err != nil {
			return err
		}
	}

	for _, r := range rows {
		if r.ID != 0 && locked[r.ID] {
			continue
		}
		item := &models.Item{CostSheetID: costSheetID, Category: r.Category}
		if r.ID != 0 {
			item = byID[r.ID]
		}
		item.ItemName = strings.TrimSpace(r.ItemName)
		item.ItemType = r.ItemType
		item.Description = r.Description
		item.Source = r.Source
		item.Gsm = r.Gsm
		item.Um = r.Um
		item.Yy = r.Yy
		item.Wastage = r.Wastage
		item.Price = r.Price
		item.Total = r.Total
		item.Cost = r.Cost
		item.PerPcsValue = r.PerPcsValue
		item.Comment = r.Comment
		item.YarnCount = r.YarnCount
		item.LoopLength = r.LoopLength
		item.Gauge = r.Gauge
		item.ShrinkageLength = r.ShrinkageLength
		item.ShrinkageWidth = r.ShrinkageWidth
		item.FinishType = r.FinishType
		item.DevelopSupplier = r.DevelopSupplier
		item.ItemImage = r.ItemImage
		if len(r.Extra) > 0 && string(r.Extra) != "null" {
			item.Extra = datatypes.JSON(r.Extra)
		}
		applyRevisionFields(item, r)
		// A revision_old row's usn is the usn of the line it changes, on
		// create and on every save after — editing one can point it at a
		// different line.
		if r.Category == models.ItemCategoryRevisionOld {
			usn, err := revisionOldUsn(r.Extra, usnsOnSheet)
			if err != nil {
				return err
			}
			// One pending revision per usn, the row itself excepted.
			if err := ensureSinglePendingRevision(tx, costSheetID, usn, item.ID); err != nil {
				return err
			}
			item.Usn = usn
		}
		if r.ID == 0 {
			item.Status = "pending"
			item.Revision = r.Revision
			item.MaterialsList = r.MaterialsList
			item.SetOrigin(origin)
			if err := tx.Omit(clause.Associations).Create(item).Error; err != nil {
				return err
			}
			continue
		}
		if err := dbmodel.SaveVersioned[models.Item](rowWriteCtx(ctx, r.Version), tx, itemResource, item, item.Version, nil); err != nil {
			return err
		}
	}
	return nil
}

// costSheetOrderNoFor formats the number a cost sheet / its order is known
// by: G<yy>-<id>, where yy is the year the row it's numbered from was
// created in.
//
// The year is read in UTC so it doesn't depend on the driver's or the
// server's timezone — migration 0040, which backfills the same numbers in
// SQL, matches that with `AT TIME ZONE 'UTC'`.
func costSheetOrderNoFor(id uint, createdAt time.Time) string {
	return models.OrderBookNoFor(id, createdAt)
}

// OrderBookOAN is the default OAN of an order-book row — and therefore the number
// its cost sheet carries (CostSheetOrderNo below writes exactly this when
// the sheet is created). Numbered from the ORDER's id and creation year,
// so the Order Book can show an order's OAN from the moment it's booked,
// before anyone has saved its cost sheet, and the number never changes
// when that sheet finally appears.
func OrderBookOAN(orderBookID uint, orderCreatedAt time.Time) string {
	return costSheetOrderNoFor(orderBookID, orderCreatedAt)
}

// CostSheetOrderNo is the order number to stamp on a newly created cost
// sheet (see AfterCreateCostSheet): its order's OAN for a sheet started
// from an order-book row, or G<yy>-<its own id> for a development sheet
// that has no order.
//
// The order's own created_at is read here rather than using time.Now(), so
// a sheet saved in January for an order booked the previous December is
// numbered under the order's year — the one the Order Book already shows.
func CostSheetOrderNo(tx *gorm.DB, costSheet *models.CostSheet) (string, error) {
	if costSheet.OrderBookID == nil {
		return costSheetOrderNoFor(costSheet.ID, costSheet.CreatedAt), nil
	}
	var order struct {
		ID        uint
		CreatedAt time.Time
		OrderNo   string
	}
	if err := tx.Table("orderbook").Select("id, created_at, order_no").
		Where("id = ?", *costSheet.OrderBookID).Take(&order).Error; err != nil {
		return "", err
	}
	// The order's stored number wins — an order imported from Excel keeps
	// the number it came with, which isn't derived from its id.
	if order.OrderNo != "" {
		return order.OrderNo, nil
	}
	return OrderBookOAN(order.ID, order.CreatedAt), nil
}

// GetCostSheetOrderNumbers handles GET /api/v0.1/cost-sheets/order-numbers
// — one row per order-book row the caller can see, carrying that order's
// OAN and the id of its cost sheet (0 while no sheet has been saved yet).
// See dto.CostSheetOrderNumberDTO.
//
// Driven by the order-book rows rather than the cost sheets, because an
// order has an OAN from the moment it's booked while its cost sheet row
// doesn't exist until someone saves one. A sheet that exists is still the
// authority on its own number: its stored order_no is returned as-is, so
// this can never contradict what the Cost Details page shows, and only an
// order without a sheet falls back to the derived OrderBookOAN.
//
// ?orderBookId= narrows it to a single order (the Order Book Details
// page's OAN No header) — resolved server-side rather than by filtering
// the whole list client-side.
//
// Deliberately not paginated, same reasoning as
// GetPoOrderBookOrderSummaries: the response is bounded by how many
// orders the caller can see, and paging it would silently blank the OAN
// of any order that fell outside the page. Three small columns per row.
//
// Scoped like every other cost-sheet list (scopeCostSheetTable, here over
// orderbook): the caller's own orders by default, ?scope=all with
// costsheet:view.all.
func GetCostSheetOrderNumbers(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	// LEFT JOIN: an order with no cost sheet yet still needs its OAN. The
	// join is restricted to the live sheet — a soft-deleted one frees the
	// order up for a new sheet (see migration 0028's unique index).
	query := config.DB.Table("orderbook").
		Select("orderbook.id, orderbook.created_at, orderbook.order_no AS order_book_no, cost_sheets.id AS cost_sheet_id, cost_sheets.order_no, cost_sheets.status AS cost_sheet_status").
		Joins("LEFT JOIN cost_sheets ON cost_sheets.order_book_id = orderbook.id AND cost_sheets.deleted_at IS NULL").
		Where("orderbook.deleted_at IS NULL").
		Order("orderbook.id desc")
	query, ok = scopeCostSheetTable(c, claims, query, "orderbook", "", "orderbook.ou_id")
	if !ok {
		return
	}
	if s := c.Query("orderBookId"); s != "" {
		id, err := strconv.ParseUint(s, 10, 64)
		if err != nil || id == 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_order_book_id", "orderBookId must be a positive integer")
			return
		}
		query = query.Where("orderbook.id = ?", uint(id))
	}

	var rows []struct {
		ID              uint
		CreatedAt       time.Time
		OrderBookNo     *string
		CostSheetID     uint
		OrderNo         *string
		CostSheetStatus *string
	}
	if err := query.Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	out := make([]dto.CostSheetOrderNumberDTO, 0, len(rows))
	for _, r := range rows {
		orderNo := ""
		if r.OrderNo != nil {
			orderNo = *r.OrderNo
		}
		if orderNo == "" && r.OrderBookNo != nil {
			orderNo = *r.OrderBookNo
		}
		if orderNo == "" {
			orderNo = OrderBookOAN(r.ID, r.CreatedAt)
		}
		status := ""
		if r.CostSheetStatus != nil {
			status = *r.CostSheetStatus
		}
		out = append(out, dto.CostSheetOrderNumberDTO{
			OrderBookID:     r.ID,
			CostSheetID:     r.CostSheetID,
			OrderNo:         orderNo,
			CostSheetStatus: status,
		})
	}
	httpx.OK(c, out)
}

// --- Revision Log workflow ---------------------------------------------

// costSheetRevisionStatusRequest is the body of
// PATCH /cost-sheets/order-book/:id/revisions/:itemId.
type costSheetRevisionStatusRequest struct {
	Summary *costSheetSaveSummary `json:"summary"`
	// Status is where the revision is being moved to, one of
	// models.RevisionStatus* — 501 to submit it to Audit, 600 to accept
	// it, 520 to send it back.
	Status string `json:"revisionStatus"`
	// Comment is why, kept on the row (Audit's reason for sending a
	// revision back is the useful case). Optional.
	Comment string `json:"comment"`
}

// UpdateCostSheetRevisionStatus handles
// PATCH /api/v0.1/cost-sheets/order-book/:id/revisions/:itemId — the
// Revision Log's own little workflow, which runs on a single row rather
// than the sheet: the merchant submits a revision to Audit (500/520 ->
// 501), Audit accepts it (-> 600) or sends it back (-> 520). Accepting is
// what finally lets the revision count towards the sheet's figures, and
// an accepted revision can no longer be deleted.
func UpdateCostSheetRevisionStatus(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return
	}
	itemID, err := strconv.ParseUint(c.Param("itemId"), 10, 64)
	if err != nil || itemID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "item id must be a positive number")
		return
	}
	var req costSheetRevisionStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	next := strings.TrimSpace(req.Status)
	if next == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "revisionStatus is required")
		return
	}
	// A send-back always says why: the merchant has to know what to fix.
	if next == models.RevisionStatusRejected && strings.TrimSpace(req.Comment) == "" {
		httpx.Fail(c, http.StatusBadRequest, "comment_required",
			"a comment is required to send a revision back")
		return
	}

	var costSheet models.CostSheet
	if err := config.DB.Where("order_book_id = ?", orderBookID).First(&costSheet).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var item models.Item
	if err := config.DB.Where("id = ? AND cost_sheet_id = ? AND visibility = ?",
		uint(itemID), costSheet.ID, true).First(&item).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if !models.IsRevisionCategory(item.Category) && !item.Revision {
		httpx.Fail(c, http.StatusBadRequest, "not_a_revision",
			"only a Revision Log row has a revision status")
		return
	}

	from := item.RevisionStatus
	if from == "" {
		from = models.RevisionStatusRaised
	}
	if !models.CanTransitionRevision(from, next) {
		httpx.Fail(c, http.StatusConflict, "illegal_transition",
			"a revision cannot move from "+from+" to "+next)
		return
	}
	if err := checkRevisionDecision(c, claims, &costSheet, item.OUId, from, next); err != nil {
		writeServiceError(c, err)
		return
	}

	before := item
	item.RevisionStatus = next
	if comment := strings.TrimSpace(req.Comment); comment != "" {
		item.Comment = comment
	}
	// Who settled it, and when: set the moment it leaves the merchant's
	// hands for good (accepted or sent back), cleared on a resubmit so the
	// row never claims a decision it is waiting for.
	switch next {
	case models.RevisionStatusApproved, models.RevisionStatusRejected:
		now := time.Now()
		item.RevisionDecidedBy = claims.Name
		item.RevisionDecidedAt = &now
	case models.RevisionStatusSubmitted:
		item.RevisionDecidedBy = ""
		item.RevisionDecidedAt = nil
	}
	// Rows raised before "Add New Item" was tagged by its section carry
	// an RN… usn; accepting one is where it catches up with the rest
	// (models.Item.UsnCategory tags every new row this way from the
	// start, so this does nothing for them).
	if next == models.RevisionStatusApproved {
		if err := retagApprovedNewItem(&item); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	if err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Omit(clause.Associations).Save(&item).Error; err != nil {
			return err
		}
		if next == models.RevisionStatusApproved && req.Summary != nil &&
			(costSheet.Status == models.CostSheetStatusCeoApproved || costSheet.Status == models.CostSheetStatusApproved) {
			current := costSheet.Version
			applySaveSummary(&costSheet, *req.Summary)
			return dbmodel.SaveVersioned[models.CostSheet](actorContext(c, claims), tx, costSheetResource, &costSheet, current, []string{"financials.phaseTwo"})
		}
		return nil
	}); err != nil {
		writeServiceError(c, err)
		return
	}

	logRequestActivity(c, activityEntry{
		EntityType: costSheetResource, EntityID: costSheet.ID,
		Action:       activity.ActionUpdate,
		BeforeJSON:   activity.Snapshot(gin.H{"items": []models.Item{before}}),
		After:        gin.H{"items": []models.Item{item}},
		OwnerID:      costSheet.OUId,
		OwnerGroupID: costSheet.OUGid,
	})
	// The cost sheet boards show pending revisions: they refetch (#1464).
	publishResourceChange("costsheet", costSheet.ID, costSheet.OUId, "patch", nil)
	notifyRevisionStep(&costSheet, "Revision "+item.Usn, next, strings.TrimSpace(req.Comment), claims.Name)
	httpx.OK(c, item)
}

// retagApprovedNewItem gives an accepted "Add New Item" row the usn of
// the section it belongs to, for the rows raised before that was done at
// creation: those carry an RN… tag, and this is where they catch up
// (see models.SectionUsn). Every row raised since is already tagged with
// its section (models.Item.UsnCategory), so the RN check leaves it — and
// every other kind of row — exactly as it is.
func retagApprovedNewItem(item *models.Item) error {
	if !strings.HasPrefix(item.Usn, "RN") {
		return nil
	}
	section := item.RevisionSectionCategory()
	if section == "" {
		return nil
	}
	usn, err := models.SectionUsn(config.DB, item.CostSheetID, section)
	if err != nil {
		return err
	}
	item.Usn = usn
	return nil
}

// checkRevisionDecision says who may make a given move: submitting is the
// merchant's (whoever may edit this sheet's rows), while accepting and
// sending back are Audit's, behind the same permissions as its decision on
// the sheet itself.
func checkRevisionDecision(c *gin.Context, claims *authn.Claims, costSheet *models.CostSheet, raisedBy uint, from, next string) error {
	role := strings.TrimSpace(claims.Role)
	// Admin is management: it may take Audit's and the CEO's decisions
	// as well (Pass to CEO, Approve, Send Back), as supplier approval
	// already lets it — on a revision somebody else raised, never its own.
	if strings.EqualFold(role, rbac.PermissionBypassRole) {
		switch next {
		case models.RevisionStatusCeo, models.RevisionStatusApproved, models.RevisionStatusRejected:
			if raisedBy != 0 && raisedBy == claims.UserID {
				return dbmodel.ErrForbidden
			}
			return nil
		}
	}
	switch next {
	case models.RevisionStatusCeo:
		// Audit passing the revision on to the CEO.
		if !strings.EqualFold(role, "audit") {
			return dbmodel.ErrForbidden
		}
		return requireCostSheetPermission(claims.Role, rbac.PermCostSheetAuditApprove)
	case models.RevisionStatusApproved:
		// The CEO's approval, and the CEO's alone.
		if !strings.EqualFold(role, "ceo") {
			return dbmodel.ErrForbidden
		}
		return requireCostSheetPermission(claims.Role, rbac.PermCostSheetCeoApprove)
	case models.RevisionStatusRejected:
		// A send-back is made by whichever stage holds the revision: Audit
		// while it is with Audit, the CEO while it is with the CEO. The
		// role has to be that stage, not merely hold a key it was granted
		// along the way — a merchant settling their own revision would
		// make submitting it meaningless.
		if from == models.RevisionStatusCeo {
			if !strings.EqualFold(role, "ceo") {
				return dbmodel.ErrForbidden
			}
			return requireCostSheetPermission(claims.Role, rbac.PermCostSheetCeoSendBack)
		}
		if !strings.EqualFold(role, "audit") {
			return dbmodel.ErrForbidden
		}
		return requireCostSheetPermission(claims.Role, rbac.PermCostSheetAuditSendBack)
	default:
		policy := costSheetAccessPolicy()
		if !dbmodel.AllowRow(c.Request.Context(), policy,
			dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine,
			costSheetRef(costSheet), claims.UserID, claims.Role) {
			return dbmodel.ErrForbidden
		}
		return nil
	}
}
