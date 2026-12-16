package controllers

import (
	"errors"
	"fmt"
	"math"
	"net/http"
	"sort"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// bid_quotation_controller.go backs the Complete Bid List and the Approved
// Quotation List (models.BidQuotation): the two lists, the detail both open,
// Sourcing's Save Draft / Send for CEO Approval / Re-Launch Bidding, and the
// Audit and CEO decisions. See docs/bid-quotations.md.
//
// Any staff token reads. Save, submit and re-launch need
// rbac.PermSourcingBidWrite; each Audit / CEO decision its own
// rbac.PermQuotation* (routes.go).

var bidQuotationResource = dbmodel.ResourceName[models.BidQuotation]()

var (
	errQuotationNotAllowed = errors.New("the quotation's status doesn't allow this")
	errQuotationStale      = errors.New("this quotation was changed by someone else; reload and try again")
	errQuotationNotClosed  = errors.New("only a completed (closed) bid has a quotation")
	errQuotationNoBids     = errors.New("a bid with no supplier offers cannot be sent for approval")
	errQuotationReason     = errors.New("say why it is sent back (comment), or set a target price")
)

// writeQuotationError answers the quotation's own errors, else bidding's.
func writeQuotationError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, sourcing.ErrInvalidAwards):
		httpx.Fail(c, http.StatusBadRequest, "invalid_awards", err.Error())
	case errors.Is(err, errQuotationReason):
		httpx.Fail(c, http.StatusBadRequest, "reason_required", err.Error())
	case errors.Is(err, errQuotationNoBids):
		httpx.Fail(c, http.StatusConflict, "no_bids", err.Error())
	case errors.Is(err, errQuotationStale):
		httpx.Fail(c, http.StatusConflict, "version_conflict", err.Error())
	case errors.Is(err, errQuotationNotAllowed), errors.Is(err, errQuotationNotClosed), errors.Is(err, sourcing.ErrRelaunch):
		httpx.Fail(c, http.StatusConflict, "illegal_transition", err.Error())
	default:
		writeBiddingError(c, err)
	}
}

// ---- Lists -------------------------------------------------------------

func listQuotations(c *gin.Context, kind sourcing.QuotationListKind) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if c.Query("pageSize") == "" {
		pageSize = 25
	}
	dates, ok := datesQuery(c)
	if !ok {
		return
	}
	out, err := sourcing.ListQuotations(config.DB, kind, sourcing.QuotationFilter{
		Category: c.Query("category"), Buyer: c.Query("buyer"), Style: c.Query("style"), Search: c.Query("search"),
		TabSearch: c.Query("tabSearch"), Factory: c.Query("factory"), Dates: dates,
	}, page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// GetCompleteBids handles
// GET /api/v0.1/bid-quotations/complete?category=&buyer=&style=&search=&tabSearch=&factory=&dates=&page=&pageSize=
// — the Complete Bid List: closed bids not re-launched whose quotation is
// not approved yet, latest completed first.
func GetCompleteBids(c *gin.Context) { listQuotations(c, sourcing.CompleteBids) }

// GetApprovedQuotations handles
// GET /api/v0.1/bid-quotations/approved?category=&buyer=&style=&search=&tabSearch=&factory=&dates=&page=&pageSize=
// — the Approved Quotation List, latest approved first.
func GetApprovedQuotations(c *gin.Context) { listQuotations(c, sourcing.ApprovedQuotations) }

// ---- Detail ------------------------------------------------------------

// quotationCostSheetRow is one line of the detail's "Cost Sheets" table.
type quotationCostSheetRow struct {
	ItemID      uint    `json:"itemId"`
	Usn         string  `json:"usn"`
	CostSheetID uint    `json:"costSheetId"`
	CsNumber    string  `json:"csNumber"`
	StyleNumber string  `json:"styleNumber"`
	Buyer       string  `json:"buyer"`
	ItemName    string  `json:"itemName"`
	Consumption float64 `json:"consumption"`
	RequiredQty float64 `json:"requiredQty"`
	Unit        string  `json:"unit"`
	BudgetPrice float64 `json:"budgetPrice"`
	BudgetValue float64 `json:"budgetValue"`
}

// quotationMerchant is a "Concern Merchant": who created a line's cost
// sheet. Department / team leader aren't recorded on users yet.
type quotationMerchant struct {
	UserID      uint     `json:"userId"`
	Name        string   `json:"name"`
	Role        string   `json:"role"`
	Email       string   `json:"email"`
	PhoneNumber string   `json:"phoneNumber"`
	CsNumbers   []string `json:"csNumbers"`
}

// quotationOfferView is an offer on the detail's supplier table. Offers are
// entered by staff, so Method is "manual" and AddedBy who entered it.
type quotationOfferView struct {
	sourcing.OfferView
	Method  string `json:"method"`
	AddedBy string `json:"addedBy"`
}

// quotationView is the quotation with its awards and approval timeline.
type quotationView struct {
	models.BidQuotation
	StatusLabel   string                     `json:"statusLabel"`
	Awards        []models.BidQuotationAward `json:"awards"`
	Steps         []models.BidQuotationStep  `json:"steps"`
	AwardedQty    float64                    `json:"awardedQty"`
	AwardedValue  float64                    `json:"awardedValue"`
	ApprovedPrice float64                    `json:"approvedPrice"` // AwardedValue ÷ AwardedQty
}

// quotationActions say which buttons the caller may use now.
type quotationActions struct {
	CanSaveDraft     bool `json:"canSaveDraft"`
	CanSubmit        bool `json:"canSubmit"`
	CanRelaunch      bool `json:"canRelaunch"`
	CanAuditApprove  bool `json:"canAuditApprove"`
	CanAuditSendBack bool `json:"canAuditSendBack"`
	CanCeoApprove    bool `json:"canCeoApprove"`
	CanCeoSendBack   bool `json:"canCeoSendBack"`
}

// bidQuotationDetailDTO is GET /bidding-events/:id/quotation: the bid
// details (as GET /bidding-events/:id/details) plus the quotation.
type bidQuotationDetailDTO struct {
	biddingDetailsDTO
	Offers           []quotationOfferView    `json:"offers"`
	CostSheets       []quotationCostSheetRow `json:"costSheets"`
	ConcernMerchants []quotationMerchant     `json:"concernMerchants"`
	// Quotation is nil until one is saved; Status / StatusLabel are then
	// models.BidQuotationStatusNone / "Bid Completed".
	Quotation   *quotationView   `json:"quotation"`
	Status      string           `json:"status"`
	StatusLabel string           `json:"statusLabel"`
	Actions     quotationActions `json:"actions"`
}

// eventQuotation is event eventID's quotation, nil if none.
func eventQuotation(db *gorm.DB, eventID uint) (*models.BidQuotation, error) {
	var q models.BidQuotation
	err := db.Where("bidding_event_id = ?", eventID).First(&q).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &q, nil
}

func loadQuotationView(db *gorm.DB, q *models.BidQuotation) (*quotationView, error) {
	if q == nil {
		return nil, nil
	}
	v := &quotationView{
		BidQuotation: *q, StatusLabel: models.BidQuotationStatusLabel(q.Status, q.SentBackByStage, q.TargetPrice),
		Awards: []models.BidQuotationAward{}, Steps: []models.BidQuotationStep{},
	}
	if err := db.Where("bid_quotation_id = ?", q.ID).Order("id ASC").Find(&v.Awards).Error; err != nil {
		return nil, err
	}
	if err := db.Where("bid_quotation_id = ?", q.ID).Order("at ASC, id ASC").Find(&v.Steps).Error; err != nil {
		return nil, err
	}
	for _, a := range v.Awards {
		v.AwardedQty += a.Qty
		v.AwardedValue += a.Value
	}
	if v.AwardedQty > 0 {
		v.ApprovedPrice = v.AwardedValue / v.AwardedQty
	}
	return v, nil
}

// quotationActionsFor is what role may do with event e's quotation q now.
func quotationActionsFor(role string, e *models.BiddingEvent, q *models.BidQuotation, hasOffers bool) quotationActions {
	has := func(key string) bool { return rbac.Cache != nil && rbac.Cache.Has(role, key) }
	open := e.Status == models.BiddingStatusClosed && e.RelaunchedEventID == nil
	editable := open && (q == nil || q.Editable())
	status := ""
	if q != nil {
		status = q.Status
	}
	// With Audit or the CEO: only the CEO can re-bid it, and nobody edits it.
	inReview := status == models.BidQuotationStatusAuditReview || status == models.BidQuotationStatusCeoReview
	return quotationActions{
		CanSaveDraft:     editable && hasOffers && has(rbac.PermSourcingBidWrite),
		CanSubmit:        editable && hasOffers && has(rbac.PermSourcingBidWrite),
		CanRelaunch:      open && has(rbac.PermSourcingBidWrite) && (q == nil || q.Editable() || (inReview && has(rbac.PermQuotationCeoSendBack))),
		CanAuditApprove:  status == models.BidQuotationStatusAuditReview && has(rbac.PermQuotationAuditApprove),
		CanAuditSendBack: status == models.BidQuotationStatusAuditReview && has(rbac.PermQuotationAuditSendBack),
		CanCeoApprove:    status == models.BidQuotationStatusCeoReview && has(rbac.PermQuotationCeoApprove),
		CanCeoSendBack:   status == models.BidQuotationStatusCeoReview && has(rbac.PermQuotationCeoSendBack),
	}
}

// quotationCostSheets is the "Cost Sheets" table: every line with its
// sheet's style and the line's consumption.
func quotationCostSheets(db *gorm.DB, lines []sourcing.EventLine) ([]quotationCostSheetRow, error) {
	out := make([]quotationCostSheetRow, 0, len(lines))
	if len(lines) == 0 {
		return out, nil
	}
	itemIDs := make([]uint, len(lines))
	sheetIDs := make([]uint, len(lines))
	for i, l := range lines {
		itemIDs[i], sheetIDs[i] = l.ItemID, l.CostSheetID
	}
	var yy []struct {
		ID uint
		Yy float64
	}
	if err := db.Table("items").Select("id, COALESCE(yy, 0) AS yy").Where("id IN ?", itemIDs).Scan(&yy).Error; err != nil {
		return nil, err
	}
	consumption := map[uint]float64{}
	for _, r := range yy {
		consumption[r.ID] = r.Yy
	}
	var styles []struct {
		ID    uint
		Style string
	}
	if err := db.Table("cost_sheets").Select("id, COALESCE(style, '') AS style").Where("id IN ?", sheetIDs).Scan(&styles).Error; err != nil {
		return nil, err
	}
	style := map[uint]string{}
	for _, r := range styles {
		style[r.ID] = r.Style
	}
	for _, l := range lines {
		out = append(out, quotationCostSheetRow{
			ItemID: l.ItemID, Usn: l.Usn, CostSheetID: l.CostSheetID, CsNumber: l.CsNumber,
			StyleNumber: style[l.CostSheetID], Buyer: l.Buyer, ItemName: l.ItemName,
			Consumption: consumption[l.ItemID], RequiredQty: l.Qty, Unit: l.Unit,
			BudgetPrice: l.Price, BudgetValue: l.TotalValue,
		})
	}
	return out, nil
}

// quotationMerchants is who created the lines' cost sheets, first sheet
// first.
func quotationMerchants(db *gorm.DB, lines []sourcing.EventLine) ([]quotationMerchant, error) {
	out := []quotationMerchant{}
	if len(lines) == 0 {
		return out, nil
	}
	var sheets []struct {
		ID      uint
		OrderNo string
		OUId    uint `gorm:"column:ou_id"`
	}
	ids := make([]uint, len(lines))
	for i, l := range lines {
		ids[i] = l.CostSheetID
	}
	if err := db.Table("cost_sheets").Select("id, order_no, ou_id").Where("id IN ?", ids).Order("id ASC").Scan(&sheets).Error; err != nil {
		return nil, err
	}
	userIDs := []uint{}
	sheetsOf := map[uint][]string{}
	for _, s := range sheets {
		if s.OUId == 0 {
			continue
		}
		if _, ok := sheetsOf[s.OUId]; !ok {
			userIDs = append(userIDs, s.OUId)
		}
		sheetsOf[s.OUId] = append(sheetsOf[s.OUId], s.OrderNo)
	}
	if len(userIDs) == 0 {
		return out, nil
	}
	var users []models.User
	if err := db.Select("id", "name", "role", "email", "phone_number").Where("id IN ?", userIDs).Find(&users).Error; err != nil {
		return nil, err
	}
	byID := map[uint]models.User{}
	for _, u := range users {
		byID[u.ID] = u
	}
	for _, id := range userIDs {
		u, ok := byID[id]
		if !ok {
			continue
		}
		out = append(out, quotationMerchant{
			UserID: u.ID, Name: u.Name, Role: u.Role, Email: u.Email, PhoneNumber: u.PhoneNumber,
			CsNumbers: sheetsOf[id],
		})
	}
	return out, nil
}

// GetBidQuotation handles GET /api/v0.1/bidding-events/:id/quotation — the
// Complete Bid / Approved Quotation detail.
func GetBidQuotation(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	out, err := loadBidQuotationDetail(c, claims, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

func loadBidQuotationDetail(c *gin.Context, claims *authn.Claims, eventID uint) (bidQuotationDetailDTO, error) {
	details, err := loadBiddingDetails(c.Request.Context(), claims, eventID)
	if err != nil {
		return bidQuotationDetailDTO{}, err
	}
	out := bidQuotationDetailDTO{biddingDetailsDTO: details, Status: models.BidQuotationStatusNone}
	offers, err := sourcing.EventOffers(config.DB, eventID)
	if err != nil {
		return out, err
	}
	out.Offers = make([]quotationOfferView, len(offers))
	for i, o := range offers {
		out.Offers[i] = quotationOfferView{OfferView: o, Method: "manual", AddedBy: o.CreatedByName}
	}
	if out.CostSheets, err = quotationCostSheets(config.DB, details.Event.Items); err != nil {
		return out, err
	}
	if out.ConcernMerchants, err = quotationMerchants(config.DB, details.Event.Items); err != nil {
		return out, err
	}
	q, err := eventQuotation(config.DB, eventID)
	if err != nil {
		return out, err
	}
	if out.Quotation, err = loadQuotationView(config.DB, q); err != nil {
		return out, err
	}
	if q != nil {
		out.Status = q.Status
		out.StatusLabel = out.Quotation.StatusLabel
	} else {
		out.StatusLabel = models.BidQuotationStatusLabel(models.BidQuotationStatusNone, "", 0)
	}
	if len(offers) == 0 {
		out.StatusLabel = "Closed – No Bids"
	}
	out.Actions = quotationActionsFor(claims.Role, &details.Event.BiddingEvent, q, len(offers) > 0)
	return out, nil
}

// ---- Sourcing: save, submit, re-launch -----------------------------------

// quotationWriteBody is PUT /bidding-events/:id/quotation and the submit:
// Version is the quotation's version as loaded (0 before the first save);
// Awards, when sent, replace every award.
type quotationWriteBody struct {
	Version int                    `json:"version"`
	Awards  *[]sourcing.AwardInput `json:"awards"`
	Comment string                 `json:"comment"`
	// SkipAudit (submit only) sends the quotation straight to the CEO, past
	// the Audit stage.
	SkipAudit bool `json:"skipAudit"`
}

// writeQuotationStep records a step and moves the quotation to "to",
// checking it is still at version expect.
func writeQuotationStep(tx *gorm.DB, q *models.BidQuotation, claims *authn.Claims, action, to, comment string, targetPrice float64, expect int, changes map[string]any) error {
	from := q.Status
	now := biddingNow()
	if changes == nil {
		changes = map[string]any{}
	}
	changes["status"] = to
	changes["version"] = q.Version + 1
	changes["updated_by_name"], changes["updated_by_role"], changes["updated_at"] = claims.Name, claims.Role, now
	res := tx.Model(&models.BidQuotation{}).Where("id = ? AND version = ?", q.ID, expect).UpdateColumns(changes)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return errQuotationStale
	}
	if err := sourcing.UpdateEventItemSourcingStatus(tx, q.BiddingEventID, to); err != nil {
		return err
	}
	step := models.BidQuotationStep{
		BidQuotationID: q.ID, Action: action, FromStatus: from, ToStatus: to,
		Comment: strings.TrimSpace(comment), TargetPrice: targetPrice,
		ByName: claims.Name, ByRole: claims.Role, At: now,
	}
	step.OUId, step.OUName, step.OUGid = q.OUId, q.OUName, q.OUGid
	step.Visibility = true
	step.CreatedByName, step.CreatedByRole = claims.Name, claims.Role
	step.UpdatedByName, step.UpdatedByRole = claims.Name, claims.Role
	if err := tx.Create(&step).Error; err != nil {
		return err
	}
	return tx.First(q, q.ID).Error
}

// saveQuotation is Save Draft, and the first half of a submit: it creates
// the event's quotation if it has none, replaces its awards when body has
// them, and checks them (complete for a submit). It answers the quotation,
// with Version already moved on by the "save" step.
func saveQuotation(tx *gorm.DB, c *gin.Context, claims *authn.Claims, eventID uint, body quotationWriteBody, complete bool) (*models.BidQuotation, error) {
	var e models.BiddingEvent
	if err := tx.First(&e, eventID).Error; err != nil {
		return nil, err
	}
	if e.Status != models.BiddingStatusClosed || e.RelaunchedEventID != nil {
		return nil, errQuotationNotClosed
	}
	q, err := eventQuotation(tx, eventID)
	if err != nil {
		return nil, err
	}
	if q == nil {
		if body.Version != 0 {
			return nil, errQuotationStale
		}
		q = &models.BidQuotation{BiddingEventID: e.ID, Status: models.BidQuotationStatusDraft, Currency: e.Currency}
		q.Version = 1
		stampNew(&q.BaseModel, c, claims)
		// The quotation follows its event's visibility.
		q.OUId, q.OUName, q.OUGid = e.OUId, e.OUName, e.OUGid
		if err := tx.Create(q).Error; err != nil {
			if errors.Is(err, gorm.ErrDuplicatedKey) {
				return nil, errQuotationStale
			}
			return nil, err
		}
		q.Code = models.BidQuotationCode(q.ID)
		if err := tx.Model(q).UpdateColumn("code", q.Code).Error; err != nil {
			return nil, err
		}
		body.Version = q.Version
	} else if body.Version != q.Version {
		return nil, errQuotationStale
	}
	if !q.Editable() {
		return nil, errQuotationNotAllowed
	}

	byEvent, err := sourcing.EventLines(tx, []uint{eventID})
	if err != nil {
		return nil, err
	}
	var offers []models.BiddingOffer
	if err := tx.Where("bidding_event_id = ?", eventID).Find(&offers).Error; err != nil {
		return nil, err
	}
	if complete && len(offers) == 0 {
		return nil, errQuotationNoBids
	}
	var awards []sourcing.AwardInput
	if body.Awards != nil {
		awards = *body.Awards
	} else {
		var stored []models.BidQuotationAward
		if err := tx.Where("bid_quotation_id = ?", q.ID).Find(&stored).Error; err != nil {
			return nil, err
		}
		for _, a := range stored {
			awards = append(awards, sourcing.AwardInput{
				ItemID: a.ItemID, SupplierID: a.SupplierID, OfferID: a.OfferID, Qty: a.Qty, ApprovedPrice: a.ApprovedPrice,
			})
		}
	}
	names, err := sourcing.ValidateAwards(byEvent[eventID], offers, awards, complete)
	if err != nil {
		return nil, err
	}
	if body.Awards != nil {
		if err := tx.Where("bid_quotation_id = ?", q.ID).Delete(&models.BidQuotationAward{}).Error; err != nil {
			return nil, err
		}
		for _, a := range awards {
			row := models.BidQuotationAward{
				BidQuotationID: q.ID, ItemID: a.ItemID, SupplierID: a.SupplierID, SupplierName: names[a.SupplierID],
				OfferID: a.OfferID, Qty: a.Qty, ApprovedPrice: a.ApprovedPrice, Value: a.Qty * a.ApprovedPrice,
			}
			row.OUId, row.OUName, row.OUGid = q.OUId, q.OUName, q.OUGid
			row.Visibility = true
			row.CreatedByName, row.CreatedByRole = claims.Name, claims.Role
			row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
			if err := tx.Create(&row).Error; err != nil {
				return nil, err
			}
		}
	}
	if err := writeQuotationStep(tx, q, claims, models.BidQuotationActionSave, q.Status, body.Comment, 0, body.Version, nil); err != nil {
		return nil, err
	}
	return q, nil
}

// respondQuotation answers a write with the refreshed detail, logs it and
// tells live pages.
func respondQuotation(c *gin.Context, claims *authn.Claims, eventID uint, q *models.BidQuotation, before []byte, action string) {
	out, err := loadBidQuotationDetail(c, claims, eventID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: bidQuotationResource, EntityID: q.ID, Action: activity.ActionUpdate,
		BeforeJSON: before, After: q, OwnerID: q.OUId, OwnerGroupID: q.OUGid, RecordVersion: q.Version,
		Metadata: map[string]any{"step": action, "biddingEventId": eventID},
	})
	publishResourceChange("bid_quotation", q.ID, 0, "update", out.Quotation)
	if action != models.BidQuotationActionSave {
		notifyQuotationStep(q, claims.Name)
	}
	c.JSON(http.StatusOK, out)
}

func bindQuotationBody(c *gin.Context) (quotationWriteBody, bool) {
	var body quotationWriteBody
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&body); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return body, false
		}
	}
	return body, true
}

// SaveBidQuotation handles PUT /api/v0.1/bidding-events/:id/quotation —
// "Save Draft": {version, awards:[{itemId, supplierId, offerId?, qty,
// approvedPrice}], comment?}. A line may be split between suppliers; a
// draft may leave quantities unawarded.
func SaveBidQuotation(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	body, ok := bindQuotationBody(c)
	if !ok {
		return
	}
	var q *models.BidQuotation
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		q, err = saveQuotation(tx, c, claims, id, body, false)
		return err
	})
	if err != nil {
		writeQuotationError(c, err)
		return
	}
	respondQuotation(c, claims, id, q, nil, models.BidQuotationActionSave)
}

// SubmitBidQuotation handles POST /api/v0.1/bidding-events/:id/quotation/submit
// — "Send for CEO Approval": saves the awards sent (if any), checks every
// line is fully split between suppliers, and sends it to Audit.
func SubmitBidQuotation(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	body, ok := bindQuotationBody(c)
	if !ok {
		return
	}
	var q *models.BidQuotation
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		if q, err = saveQuotation(tx, c, claims, id, body, true); err != nil {
			return err
		}
		now := biddingNow()
		next := models.BidQuotationStatusAuditReview
		if body.SkipAudit {
			next = models.BidQuotationStatusCeoReview
		}
		return writeQuotationStep(tx, q, claims, models.BidQuotationActionSubmit, next,
			body.Comment, 0, q.Version, map[string]any{"submitted_at": now, "submitted_by_name": claims.Name})
	})
	if err != nil {
		writeQuotationError(c, err)
		return
	}
	respondQuotation(c, claims, id, q, nil, models.BidQuotationActionSubmit)
}

// RelaunchBiddingEvent handles POST /api/v0.1/bidding-events/:id/relaunch —
// "Re-Launch Bidding" / the CEO's "Re-Bid": the closed bid goes back to draft
// as the same event (answered, to open on Launch Bidding): its bidding id,
// lines and suppliers (offers and invites) stay, and it leaves the Complete
// Bid List. Its old quotation is dropped. Refused once the quotation is
// approved.
func RelaunchBiddingEvent(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	// A bid whose quotation is with Audit or the CEO is re-bid by the CEO only.
	var sent models.BidQuotation
	if err := config.DB.Where("bidding_event_id = ?", id).Limit(1).Find(&sent).Error; err == nil &&
		(sent.Status == models.BidQuotationStatusAuditReview || sent.Status == models.BidQuotationStatusCeoReview) &&
		(rbac.Cache == nil || !rbac.Cache.Has(claims.Role, rbac.PermQuotationCeoSendBack)) {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "only the CEO can re-bid a bid that is with Audit or the CEO")
		return
	}
	// The CEO's re-bid note is optional: no body at all is fine.
	var body struct {
		Comment string `json:"comment"`
	}
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&body); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	comment := strings.TrimSpace(body.Comment)
	if len(comment) > 2000 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "the note is too long (2000 characters at most)")
		return
	}
	var dto biddingEventDTO
	var old models.BiddingEvent
	var before []byte
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&old, id).Error; err != nil {
			return err
		}
		before = activity.Snapshot(&old)
		// The same event goes back to draft: its bidding id and suppliers stay.
		if err := sourcing.Relaunch(tx, &old, comment); err != nil {
			return err
		}
		var err error
		dto, err = loadBiddingEventDTO(tx, old.ID)
		return err
	})
	if err != nil {
		writeQuotationError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: dto.ID, Action: activity.ActionUpdate,
		BeforeJSON: before, After: &dto.BiddingEvent, RecordVersion: dto.Version,
		Metadata: map[string]any{"relaunched": true},
	})
	publishBiddingChange("update", dto, dto.ID)
	publishResourceChange("bid_quotation", 0, 0, "update", nil)
	c.JSON(http.StatusOK, dto)
}

// ---- Audit and CEO -------------------------------------------------------

// quotationDecisionBody is an Audit / CEO decision. TargetPrice is the
// CEO's, on a send-back only.
type quotationDecisionBody struct {
	Version            int     `json:"version"`
	Comment            string  `json:"comment"`
	TargetPrice        float64 `json:"targetPrice"`
	SupplierIDs        *[]uint `json:"supplierIds"`
	LowestPricePerItem bool    `json:"lowestPricePerItem"`
}

// replaceCeoAwards splits every line evenly between the CEO-selected
// suppliers that quoted it. The last supplier receives the rounding remainder.
// Automatic selection compares original OfferPrice per item, including ties,
// and records price approvals even when the required quantity is zero.
// It replaces the draft awards atomically with the CEO approval.
func replaceCeoAwards(tx *gorm.DB, q *models.BidQuotation, claims *authn.Claims, supplierIDs []uint, lowestPricePerItem bool) error {
	selected := map[uint]bool{}
	for _, id := range supplierIDs {
		if id == 0 {
			return fmt.Errorf("%w: supplier id must be above zero", sourcing.ErrInvalidAwards)
		}
		selected[id] = true
	}
	if len(selected) == 0 && !lowestPricePerItem {
		return fmt.Errorf("%w: select at least one supplier", sourcing.ErrInvalidAwards)
	}
	byEvent, err := sourcing.EventLines(tx, []uint{q.BiddingEventID})
	if err != nil {
		return err
	}
	var offers []models.BiddingOffer
	if err := tx.Where("bidding_event_id = ?", q.BiddingEventID).Find(&offers).Error; err != nil {
		return err
	}
	if lowestPricePerItem {
		// Compare all suppliers independently for each item, in stable order.
		supplierIDs = nil
		seen := map[uint]bool{}
		for _, offer := range offers {
			if !seen[offer.SupplierID] {
				supplierIDs = append(supplierIDs, offer.SupplierID)
				seen[offer.SupplierID] = true
			}
		}
		sort.Slice(supplierIDs, func(i, j int) bool { return supplierIDs[i] < supplierIDs[j] })
	}
	inputs := []sourcing.AwardInput{}
	used := map[uint]bool{}
	for _, line := range byEvent[q.BiddingEventID] {
		if line.Qty < 0 || (line.Qty == 0 && !lowestPricePerItem) {
			continue
		}
		eligible := []models.BiddingOffer{}
		added := map[uint]bool{}
		for _, supplierID := range supplierIDs {
			if added[supplierID] {
				continue
			}
			var whole *models.BiddingOffer
			for i := range offers {
				offer := &offers[i]
				if offer.SupplierID != supplierID {
					continue
				}
				if offer.ItemID != nil && *offer.ItemID == line.ItemID {
					eligible = append(eligible, *offer)
					added[supplierID] = true
					break
				}
				if offer.ItemID == nil {
					whole = offer
				}
			}
			if !added[supplierID] && whole != nil {
				eligible = append(eligible, *whole)
				added[supplierID] = true
			}
		}
		if lowestPricePerItem {
			lowest := math.Inf(1)
			for _, offer := range eligible {
				price := offer.OfferPrice
				if price > 0 && !math.IsInf(price, 0) && price < lowest {
					lowest = price
				}
			}
			winners := []models.BiddingOffer{}
			for _, offer := range eligible {
				if offer.OfferPrice == lowest && !math.IsInf(lowest, 0) {
					winners = append(winners, offer)
				}
			}
			eligible = winners
		}
		if len(eligible) == 0 {
			return fmt.Errorf("%w: %s has no eligible positive-priced offer from a selected supplier", sourcing.ErrInvalidAwards, line.Usn)
		}
		share := line.Qty / float64(len(eligible))
		awarded := 0.0
		for i, offer := range eligible {
			qty := share
			if i == len(eligible)-1 {
				qty = line.Qty - awarded
			}
			price := offer.UnitPrice()
			if lowestPricePerItem {
				price = offer.OfferPrice
			}
			offerID := offer.ID
			inputs = append(inputs, sourcing.AwardInput{ItemID: line.ItemID, SupplierID: offer.SupplierID, OfferID: &offerID, Qty: qty, ApprovedPrice: price})
			awarded += qty
			used[offer.SupplierID] = true
		}
	}
	for id := range selected {
		if !lowestPricePerItem && !used[id] {
			return fmt.Errorf("%w: selected supplier %d has no applicable offer", sourcing.ErrInvalidAwards, id)
		}
	}
	names, err := sourcing.ValidateAwards(byEvent[q.BiddingEventID], offers, inputs, true)
	if err != nil {
		return err
	}
	if err := tx.Where("bid_quotation_id = ?", q.ID).Delete(&models.BidQuotationAward{}).Error; err != nil {
		return err
	}
	for _, input := range inputs {
		row := models.BidQuotationAward{BidQuotationID: q.ID, ItemID: input.ItemID, SupplierID: input.SupplierID, SupplierName: names[input.SupplierID], OfferID: input.OfferID, Qty: input.Qty, ApprovedPrice: input.ApprovedPrice, Value: input.Qty * input.ApprovedPrice}
		row.OUId, row.OUName, row.OUGid = q.OUId, q.OUName, q.OUGid
		row.Visibility = true
		row.CreatedByName, row.CreatedByRole = claims.Name, claims.Role
		row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
		if err := tx.Create(&row).Error; err != nil {
			return err
		}
	}
	return nil
}

// decideQuotation moves quotation :id on from status at, for one stage's
// approve or send back.
func decideQuotation(c *gin.Context, at, stage string, approve bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body quotationDecisionBody
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&body); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	if body.TargetPrice < 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "targetPrice can't be negative")
		return
	}
	var q models.BidQuotation
	var before []byte
	action := ""
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&q, id).Error; err != nil {
			return err
		}
		if q.Status != at {
			return errQuotationNotAllowed
		}
		if body.Version != 0 && body.Version != q.Version {
			return errQuotationStale
		}
		before = activity.Snapshot(&q)
		now := biddingNow()
		changes := map[string]any{}
		var to string
		target := 0.0
		switch {
		case stage == models.BidQuotationStageAudit && approve:
			action, to = models.BidQuotationActionAuditApprove, models.BidQuotationStatusCeoReview
			changes["audit_at"], changes["audit_by_name"] = now, claims.Name
		case stage == models.BidQuotationStageCeo && approve:
			if body.SupplierIDs != nil || body.LowestPricePerItem {
				var supplierIDs []uint
				if body.SupplierIDs != nil {
					supplierIDs = *body.SupplierIDs
				}
				if err := replaceCeoAwards(tx, &q, claims, supplierIDs, body.LowestPricePerItem); err != nil {
					return err
				}
			}
			action, to = models.BidQuotationActionCeoApprove, models.BidQuotationStatusApproved
			changes["ceo_at"], changes["ceo_by_name"], changes["approved_at"] = now, claims.Name, now
		default:
			reason := strings.TrimSpace(body.Comment)
			if stage == models.BidQuotationStageCeo {
				target = body.TargetPrice
			}
			if reason == "" && target == 0 {
				return errQuotationReason
			}
			action, to = models.BidQuotationActionAuditSendBack, models.BidQuotationStatusSentBack
			if stage == models.BidQuotationStageCeo {
				action = models.BidQuotationActionCeoSendBack
				changes["ceo_at"], changes["ceo_by_name"] = now, claims.Name
			} else {
				changes["audit_at"], changes["audit_by_name"] = now, claims.Name
			}
			changes["sent_back_by_stage"], changes["sent_back_reason"], changes["target_price"] = stage, reason, target
		}
		return writeQuotationStep(tx, &q, claims, action, to, body.Comment, target, q.Version, changes)
	})
	if err != nil {
		writeQuotationError(c, err)
		return
	}
	respondQuotation(c, claims, q.BiddingEventID, &q, before, action)
}

// AuditApproveBidQuotation handles POST /api/v0.1/bid-quotations/:id/audit/approve
// {version?, comment?} — on to the CEO.
func AuditApproveBidQuotation(c *gin.Context) {
	decideQuotation(c, models.BidQuotationStatusAuditReview, models.BidQuotationStageAudit, true)
}

// AuditSendBackBidQuotation handles POST /api/v0.1/bid-quotations/:id/audit/send-back
// {version?, comment} — back to Sourcing.
func AuditSendBackBidQuotation(c *gin.Context) {
	decideQuotation(c, models.BidQuotationStatusAuditReview, models.BidQuotationStageAudit, false)
}

// CeoApproveBidQuotation handles POST /api/v0.1/bid-quotations/:id/ceo/approve
// {version?, comment?} — approved: it moves to the Approved Quotation List.
func CeoApproveBidQuotation(c *gin.Context) {
	decideQuotation(c, models.BidQuotationStatusCeoReview, models.BidQuotationStageCeo, true)
}

// CeoSendBackBidQuotation handles POST /api/v0.1/bid-quotations/:id/ceo/send-back
// {version?, comment?, targetPrice?} — back to Sourcing; with a target price
// it reads "CEO set Target".
func CeoSendBackBidQuotation(c *gin.Context) {
	decideQuotation(c, models.BidQuotationStatusCeoReview, models.BidQuotationStageCeo, false)
}
