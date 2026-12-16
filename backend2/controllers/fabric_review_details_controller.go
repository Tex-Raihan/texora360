package controllers

import (
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// FabricReviewDetailsDTO is the Fabric Review Details page's header and its
// item information card for one fabric line of a cost sheet.
type FabricReviewDetailsDTO struct {
	ItemID       uint   `json:"itemId"`
	CostSheetID  uint   `json:"costSheetId"`
	OrderBookID  uint   `json:"orderBookId"` // 0 when the sheet has no order
	Usn          string `json:"usn"`
	CsNumber     string `json:"csNumber"`
	Buyer        string `json:"buyer"`
	Style        string `json:"style"`
	Factory      string `json:"factory"`
	Merchant     string `json:"merchant"`
	ItemName     string `json:"itemName"`
	ShipmentDate string `json:"shipmentDate"` // YYYY-MM-DD, "" with none
	// Status is "cad_approved" once the line is submitted, else the cost
	// sheet's status code; CostSheetStatus is always the sheet's code.
	Status          string `json:"status"`
	CostSheetStatus string `json:"costSheetStatus"`
	// CanEdit is whether the caller may change the sheet (patch on it).
	CanEdit bool `json:"canEdit"`

	Info FabricReviewInfoDTO `json:"info"`
	// Fields is Info as the card lays it out: its rows in order, each in
	// the "left" or "right" column. A value is "" when the line records
	// nothing for it (the card shows a dash); Chips is set instead of
	// Value on the requirement rows.
	Fields []FabricReviewFieldDTO `json:"fields"`

	// Submitted is whether a CAD user has submitted this fabric line's
	// review; SubmittedAt / SubmittedByName say when and who.
	Submitted       bool       `json:"submitted"`
	SubmittedAt     *time.Time `json:"submittedAt"`
	SubmittedByName string     `json:"submittedByName"`
	// ReviewStatus is "cad_approved" once submitted, "" before.
	ReviewStatus string `json:"reviewStatus"`

	// FinalConsumption is the Final Consumption card: the submitted values
	// once Submitted, else the line's costed figures to start from.
	FinalConsumption FabricFinalConsumptionDTO `json:"finalConsumption"`

	History          []FabricReviewHistoryStepDTO `json:"history"`
	CompletedThrough int                          `json:"completedThrough"`

	// QueryTitles are the "Queries with merchant" Title dropdown's options:
	// every field of the fabric's category, as the USN status popup offers. A user may still type a new title
	// (POST /fabric-reviews/:id/queries takes any).
	QueryTitles []string `json:"queryTitles"`
	// QueryCount is every query raised on the line; OpenQueryCount those
	// the merchandiser hasn't answered yet; UnreadResponseCount answers
	// the asker hasn't opened (the blue dots).
	QueryCount          int `json:"queryCount"`
	OpenQueryCount      int `json:"openQueryCount"`
	UnreadResponseCount int `json:"unreadResponseCount"`
	SupportingDocuments FabricReviewDocumentsDTO `json:"supportingDocuments"`
}

// FabricFinalConsumptionDTO is the Final Consumption card.
//
// Before the line is submitted the fields are pre-filled from the cost
// sheet line: ApprovedConsumption is the item's approved consumption when
// one is recorded, else its costed consumption (yy); Unit is its UM when
// that is one of Units; Wastage and the shrinkages are the costed ones.
// Comments is empty. After the submit they are the values submitted.
type FabricFinalConsumptionDTO struct {
	ApprovedConsumption float64  `json:"approvedConsumption"`
	Unit                string   `json:"unit"` // one of Units, "" when unknown
	Wastage             float64  `json:"wastage"`
	ShrinkageLength     float64  `json:"shrinkageLength"`
	ShrinkageWidth      float64  `json:"shrinkageWidth"`
	Comments            string   `json:"comments"`
	Units               []string `json:"units"` // the unit dropdown's options
}

// fabricConsumptionUnits are the Final Consumption unit options.
var fabricConsumptionUnits = []string{"YRD", "MTR", "KG"}

// fabricConsumptionUnit maps a UM as typed on a cost sheet onto one of
// fabricConsumptionUnits; "" when it is none of them.
func fabricConsumptionUnit(um string) string {
	switch strings.ToUpper(strings.TrimSpace(strings.TrimSuffix(strings.TrimSpace(um), "."))) {
	case "YRD", "YRDS", "YD", "YDS", "YARD", "YARDS":
		return "YRD"
	case "MTR", "MTRS", "M", "METER", "METERS", "METRE", "METRES":
		return "MTR"
	case "KG", "KGS", "KILOGRAM", "KILOGRAMS":
		return "KG"
	}
	return ""
}

// fabricFinalConsumption is the card for item: review's values once
// submitted, else the line's costed figures (see FabricFinalConsumptionDTO).
func fabricFinalConsumption(item models.Item, review *models.FabricReview) FabricFinalConsumptionDTO {
	out := FabricFinalConsumptionDTO{
		ApprovedConsumption: item.ApprovedConsumption,
		Unit:                fabricConsumptionUnit(item.Um),
		Wastage:             item.Wastage,
		ShrinkageLength:     item.ShrinkageLength,
		ShrinkageWidth:      item.ShrinkageWidth,
		Units:               fabricConsumptionUnits,
	}
	if out.ApprovedConsumption == 0 {
		out.ApprovedConsumption = item.Yy
	}
	if review == nil || review.SubmittedAt == nil {
		return out
	}
	val := func(p *float64) float64 {
		if p == nil {
			return 0
		}
		return *p
	}
	out.ApprovedConsumption = val(review.ApprovedConsumption)
	out.Unit = review.ConsumptionUnit
	out.Wastage = val(review.Wastage)
	out.ShrinkageLength = val(review.ShrinkageLength)
	out.ShrinkageWidth = val(review.ShrinkageWidth)
	out.Comments = review.Comments
	return out
}

// FabricReviewSubmitRequest is the optional body of POST
// /fabric-reviews/:id/submit: the Final Consumption card. A field left out
// takes the card's pre-filled value (FabricFinalConsumptionDTO), so a
// submit with no body keeps the costed figures.
type FabricReviewSubmitRequest struct {
	ApprovedConsumption *float64 `json:"approvedConsumption"`
	Unit                *string  `json:"unit"`
	Wastage             *float64 `json:"wastage"`
	ShrinkageLength     *float64 `json:"shrinkageLength"`
	ShrinkageWidth      *float64 `json:"shrinkageWidth"`
	Comments            *string  `json:"comments"`
}

// fabricCommentsMaxLen caps the Final Consumption comment.
const fabricCommentsMaxLen = 2000

// finalConsumption validates req over the pre-filled card start and
// returns the values to save, or the error code and message for a 400.
func (req FabricReviewSubmitRequest) finalConsumption(start FabricFinalConsumptionDTO) (FabricFinalConsumptionDTO, string, string) {
	out := start
	if req.ApprovedConsumption != nil {
		out.ApprovedConsumption = *req.ApprovedConsumption
	}
	if req.Unit != nil {
		out.Unit = fabricConsumptionUnit(*req.Unit)
		if out.Unit == "" {
			return out, "invalid_unit", "unit must be one of " + strings.Join(fabricConsumptionUnits, ", ")
		}
	}
	if req.Wastage != nil {
		out.Wastage = *req.Wastage
	}
	if req.ShrinkageLength != nil {
		out.ShrinkageLength = *req.ShrinkageLength
	}
	if req.ShrinkageWidth != nil {
		out.ShrinkageWidth = *req.ShrinkageWidth
	}
	if req.Comments != nil {
		out.Comments = strings.TrimSpace(*req.Comments)
	}
	if out.ApprovedConsumption < 0 {
		return out, "invalid_approved_consumption", "approvedConsumption cannot be negative"
	}
	for _, p := range []struct {
		name string
		v    float64
	}{{"wastage", out.Wastage}, {"shrinkageLength", out.ShrinkageLength}, {"shrinkageWidth", out.ShrinkageWidth}} {
		if p.v < 0 || p.v > 100 {
			return out, "invalid_percentage", p.name + " must be between 0 and 100"
		}
	}
	if len([]rune(out.Comments)) > fabricCommentsMaxLen {
		return out, "invalid_comments", "comments must be at most " + strconv.Itoa(fabricCommentsMaxLen) + " characters"
	}
	return out, "", ""
}

// FabricReviewHistoryStepDTO is one step of the Task history card.
//
//   - created:  the cost sheet's CEO approval. Name is the CEO who approved
//     it, At when (for a sheet approved before the exact time was recorded,
//     the approval day at midnight).
//   - assigned: the CAD users Head of CAD assigned the sheet's buyer to.
//     Label is "Assigned to <names>", Name who made the assignment, At the
//     later of the assignment and the CEO approval — a buyer assigned
//     beforehand gets this task the moment it is created.
//   - reviewed: the CAD user who submitted the line's review, and when.
//
// A step not done yet has Done false and At null; Label and Name still say
// as much as is known.
type FabricReviewHistoryStepDTO struct {
	Key   string     `json:"key"`
	Label string     `json:"label"`
	Name  string     `json:"name"`
	At    *time.Time `json:"at"`
	Done  bool       `json:"done"`
}

// FabricReviewInfoDTO is the item information card, field by field, as
// display text ("" when not recorded).
type FabricReviewInfoDTO struct {
	Quantity                string   `json:"quantity"`     // "5,000.00 Mtr"
	Compositions            string   `json:"compositions"` // fiber composition
	CountWarp               string   `json:"countWarp"`
	CountWeft               string   `json:"countWeft"`
	Construction            string   `json:"construction"` // "EPI: 120, PPI: 80"
	Gsm                     string   `json:"gsm"`          // "BW 170 | AW 180" or the plain GSM
	CuttableWidth           string   `json:"cuttableWidth"`
	DyeType                 string   `json:"dyeType"`
	FinishType              string   `json:"finishType"`
	Shrinkage               string   `json:"shrinkage"` // "Length: 75, Width: 40"
	YarnCount               string   `json:"yarnCount"` // "WARP: 40S, WEFT: 40S", or a knit's yarn count
	Um                      string   `json:"um"`
	TestRequirements        []string `json:"testRequirements"`
	CertificateRequirements []string `json:"certificateRequirements"`
	// DeliveryDate is the line's own delivery date, else the sheet's
	// shipment date, as "7 Jul, 2026" when it is a readable date.
	DeliveryDate string `json:"deliveryDate"`
}

// FabricReviewFieldDTO is one row of the item information card.
type FabricReviewFieldDTO struct {
	Key   string   `json:"key"`
	Label string   `json:"label"`
	Value string   `json:"value"`
	Chips []string `json:"chips"`
	Side  string   `json:"side"` // "left" or "right"
}

// GetFabricReviewDetails handles GET /api/v0.1/fabric-reviews/:id — the
// Fabric Review Details page for fabric line :id (the list row's itemId):
// the USN / CS number header and the item information card.
//
// Governed by the cost sheet's own permissions, CAD buyer assignments
// included (costSheetAccessPolicy), like the Trims And Others details.
// 404 when :id is not a visible fabric line.
func GetFabricReviewDetails(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	item, h, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	writeFabricReviewDetails(c, item, h, canEdit)
}

// SubmitFabricReview handles POST /api/v0.1/fabric-reviews/:id/submit — a
// CAD user submits their review of fabric line :id, the Task history's
// "Reviewed By" step, with the Final Consumption card
// (FabricReviewSubmitRequest; the body is optional). The card's values are
// saved on the review, and its approved consumption also on the cost sheet
// line (items.approved_consumption), which the Cost Details item popup
// shows. Answers with the refreshed details (as GetFabricReviewDetails).
//
// The Supporting documents rows become read-only with the submit; rows
// left with neither a document name nor a file are dropped.
//
// 400 on an invalid card value. Needs patch on the cost sheet, like
// submitting Trims And Others. 409
// task_not_created while the sheet is not CEO-approved yet (the task only
// exists from then), 409 fabric_review_submitted when the line has
// already been submitted.
func SubmitFabricReview(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req FabricReviewSubmitRequest
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	item, h, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	if !canEdit {
		forbidCostSheetAction(c)
		return
	}
	final, code, msg := req.finalConsumption(fabricFinalConsumption(item, nil))
	if code != "" {
		httpx.Fail(c, http.StatusBadRequest, code, msg)
		return
	}
	approval, err := loadFabricReviewApproval(c, h.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if _, done := approval.createdAt(); !done {
		httpx.Fail(c, http.StatusConflict, "task_not_created", "the cost sheet is not CEO-approved yet")
		return
	}

	name, err := callerName(c, claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	err = config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		var review models.FabricReview
		err := tx.Where("item_id = ?", item.ID).Take(&review).Error
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
			review = models.FabricReview{ItemID: item.ID, CostSheetID: item.CostSheetID}
		case err != nil:
			return err
		}
		if review.SubmittedAt != nil {
			return errFabricReviewSubmitted
		}
		now := time.Now()
		review.SubmittedAt = &now
		review.SubmittedByID, review.SubmittedByName = claims.UserID, name
		review.Status = models.ReviewStatusCadApproved
		review.ApprovedConsumption = &final.ApprovedConsumption
		review.ConsumptionUnit = final.Unit
		review.Wastage = &final.Wastage
		review.ShrinkageLength = &final.ShrinkageLength
		review.ShrinkageWidth = &final.ShrinkageWidth
		review.Comments = final.Comments
		if err := tx.Save(&review).Error; err != nil {
			return err
		}
		// Blank Supporting documents rows (+ pressed, nothing filled in).
		if err := tx.Where("item_id = ? AND COALESCE(document_name, '') = '' AND COALESCE(file_url, '') = ''", item.ID).
			Delete(&models.FabricReviewDocument{}).Error; err != nil {
			return err
		}
		// The cost sheet line's Approved Consumption, written alone without
		// hooks or a version bump, like the trims review does.
		return tx.Model(&models.Item{}).Where("id = ?", item.ID).
			UpdateColumn("approved_consumption", final.ApprovedConsumption).Error
	})
	if errors.Is(err, errFabricReviewSubmitted) {
		httpx.Fail(c, http.StatusConflict, "fabric_review_submitted", "this fabric line is already submitted")
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	writeFabricReviewDetails(c, item, h, canEdit)
}

var errFabricReviewSubmitted = errors.New("fabric review already submitted")

// loadFabricReviewLine reads visible fabric line id and its cost sheet's
// header, checking the caller may view the sheet; it writes the 404 / 403
// itself. canEdit reports patch on the sheet.
func loadFabricReviewLine(c *gin.Context, claims *authn.Claims, id uint) (item models.Item, h trimsSheetHeader, canEdit, ok bool) {
	err := config.DB.WithContext(c.Request.Context()).
		Where("id = ? AND category = ? AND visibility = ?", id, models.ItemCategoryFabric, true).
		Take(&item).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		httpx.Fail(c, http.StatusNotFound, "not_found", "fabric line not found")
		return item, h, false, false
	}
	if err != nil {
		writeServiceError(c, err)
		return item, h, false, false
	}
	h, canEdit, ok = loadTrimsSheet(c, claims, item.CostSheetID)
	return item, h, canEdit, ok
}

// fabricReviewApproval is the cost sheet's CEO approval as stored.
type fabricReviewApproval struct {
	ApprovedDate  string
	CeoApprovedAt string
	CeoApprovedBy string
}

func loadFabricReviewApproval(c *gin.Context, costSheetID uint) (fabricReviewApproval, error) {
	var a fabricReviewApproval
	err := config.DB.WithContext(c.Request.Context()).Table("cost_sheets").
		Where("id = ?", costSheetID).
		Select("COALESCE(approved_date, '') AS approved_date, COALESCE(ceo_approved_at, '') AS ceo_approved_at, COALESCE(ceo_approved_by, '') AS ceo_approved_by").
		Take(&a).Error
	return a, err
}

// createdAt is when the CEO approved the sheet: the exact time when it was
// recorded, else the approval day at midnight. done is false while the
// sheet has never been CEO-approved.
func (a fabricReviewApproval) createdAt() (at time.Time, done bool) {
	if t, err := time.Parse(time.RFC3339, strings.TrimSpace(a.CeoApprovedAt)); err == nil {
		return t, true
	}
	if d := strings.TrimSpace(a.ApprovedDate); len(d) >= 10 {
		if t, err := time.ParseInLocation("2006-01-02", d[:10], time.Local); err == nil {
			return t, true
		}
	}
	return time.Time{}, false
}

// writeFabricReviewDetails answers the details page for item.
func writeFabricReviewDetails(c *gin.Context, item models.Item, h trimsSheetHeader, canEdit bool) {
	ctx := c.Request.Context()
	approval, err := loadFabricReviewApproval(c, h.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	assignments, err := rbac.CadAssignmentsForBuyer(ctx, config.DB, h.Buyer)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	var reviews []models.FabricReview
	if err := config.DB.WithContext(ctx).Where("item_id = ?", item.ID).Limit(1).Find(&reviews).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var review *models.FabricReview
	if len(reviews) > 0 {
		review = &reviews[0]
	}

	out := FabricReviewDetailsDTO{
		ItemID:      item.ID,
		CostSheetID: h.ID,
		Usn:         item.Usn,
		CsNumber:    h.OrderNo,
		Buyer:       h.Buyer,
		Style:       h.Style,
		Factory:     h.Factory,
		Merchant:    h.Merchant,
		ItemName:    item.ItemName,
		Status:      h.Status,
		CanEdit:     canEdit,

		CostSheetStatus: h.Status,
	}
	if h.OrderBookID != nil {
		out.OrderBookID = *h.OrderBookID
	}
	if ship, ok := parseShipmentDate(h.Shipment); ok {
		out.ShipmentDate = ship.Format("2006-01-02")
	}
	out.Info = fabricReviewInfo(item, h.Shipment)
	out.Fields = fabricReviewFields(out.Info)
	// The same options the USN status popup's "Add query" offers for a fabric
	// (every field of its category, in its order), not only the card's fields.
	out.QueryTitles = sourcing.QueryTitles(string(item.Category), item.Extra)
	if len(out.QueryTitles) == 0 {
		for _, f := range out.Fields {
			out.QueryTitles = append(out.QueryTitles, f.Label)
		}
	}
	var counts struct {
		Total, OpenCount, UnreadCount int
	}
	if err := config.DB.WithContext(ctx).Model(&models.ItemQuery{}).
		Select(`COUNT(*) AS total,
			COALESCE(SUM(CASE WHEN answered_at IS NULL THEN 1 ELSE 0 END), 0) AS open_count,
			COALESCE(SUM(CASE WHEN answered_at IS NOT NULL AND answer_read_at IS NULL THEN 1 ELSE 0 END), 0) AS unread_count`).
		Where("item_id = ?", item.ID).Scan(&counts).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out.QueryCount, out.OpenQueryCount, out.UnreadResponseCount = counts.Total, counts.OpenCount, counts.UnreadCount
	if review != nil && review.SubmittedAt != nil {
		out.Submitted = true
		out.SubmittedAt = review.SubmittedAt
		out.SubmittedByName = review.SubmittedByName
		out.ReviewStatus = cadReviewStatus(review.Status, review.SubmittedAt)
		out.Status = cadReviewRowStatus(h.Status, out.ReviewStatus)
	}
	out.FinalConsumption = fabricFinalConsumption(item, review)
	if out.SupportingDocuments, err = loadFabricReviewDocuments(config.DB.WithContext(ctx), item.ID, canEdit); err != nil {
		writeServiceError(c, err)
		return
	}
	out.History, out.CompletedThrough = fabricReviewHistory(approval, assignments, review)
	c.JSON(http.StatusOK, out)
}

// fabricReviewHistory builds the Task history card's three steps (see
// FabricReviewHistoryStepDTO) and the index of the last one done in a row.
func fabricReviewHistory(approval fabricReviewApproval, assignments []rbac.CadBuyerAssignment, review *models.FabricReview) ([]FabricReviewHistoryStepDTO, int) {
	created := FabricReviewHistoryStepDTO{Key: "created", Label: "Task created", Name: "CEO"}
	if name := strings.TrimSpace(approval.CeoApprovedBy); name != "" {
		created.Name = name
	}
	createdAt, createdDone := approval.createdAt()
	if createdDone {
		created.At, created.Done = &createdAt, true
	}

	assigned := FabricReviewHistoryStepDTO{Key: "assigned", Label: "Assigned to", Name: "Head of CAD"}
	if len(assignments) > 0 {
		names := make([]string, 0, len(assignments))
		for _, a := range assignments {
			names = append(names, a.UserName)
		}
		assigned.Label = "Assigned to " + strings.Join(names, ", ")
		// Rows come earliest first: the first one is when the buyer
		// first had a CAD user, and who assigned them.
		first := assignments[0]
		if by := strings.TrimSpace(first.AssignedByName); by != "" {
			assigned.Name = by
		}
		if createdDone {
			at := first.AssignedAt
			if at.Before(createdAt) {
				at = createdAt
			}
			assigned.At, assigned.Done = &at, true
		}
	}

	reviewed := FabricReviewHistoryStepDTO{Key: "reviewed", Label: "Reviewed By"}
	if review != nil && review.SubmittedAt != nil {
		at := *review.SubmittedAt
		reviewed.Name, reviewed.At, reviewed.Done = review.SubmittedByName, &at, true
	}

	steps := []FabricReviewHistoryStepDTO{created, assigned, reviewed}
	through := -1
	for i, s := range steps {
		if !s.Done {
			break
		}
		through = i
	}
	return steps, through
}

// fabricReviewInfo reads the card off the line: its columns plus the Add
// Fabric popup's Extra keys (fiberComposition, countWarp, countWeft, epi,
// ppi, gsmBeforeWash, gsmAfterWash, cuttableWidth, dyeType, …).
func fabricReviewInfo(item models.Item, shipment string) FabricReviewInfoDTO {
	extra := map[string]any{}
	if len(item.Extra) > 0 {
		_ = json.Unmarshal(item.Extra, &extra) // a malformed Extra reads as empty
	}
	ex := func(key string) string { return extraText(extra, key) }
	um := strings.TrimSpace(item.Um)

	info := FabricReviewInfoDTO{
		Compositions:            ex("fiberComposition"),
		CountWarp:               ex("countWarp"),
		CountWeft:               ex("countWeft"),
		CuttableWidth:           ex("cuttableWidth"),
		DyeType:                 ex("dyeType"),
		Um:                      um,
		TestRequirements:        extraList(extra, "testRequirement"),
		CertificateRequirements: extraList(extra, "certificateRequirement"),
	}

	// Quantity is the Total Required Quantity the Cost Details page saves
	// (items.total), falling back to total_req.
	qty := item.Total
	if qty == 0 {
		qty = item.TotalReq
	}
	if qty != 0 {
		info.Quantity = joinNonEmpty(" ", thousands(qty, 2), um)
	}

	info.Construction = joinNonEmpty(", ", labelledText("EPI", ex("epi")), labelledText("PPI", ex("ppi")))
	if info.Construction == "" {
		info.Construction = ex("construction")
	}

	// A fabric's Gsm column holds its GSM AW; the popup also keeps BW.
	bw, aw := ex("gsmBeforeWash"), firstNonEmpty(ex("gsmAfterWash"), strings.TrimSpace(item.Gsm))
	if bw != "" {
		info.Gsm = joinNonEmpty(" | ", "BW "+bw, prefixed("AW ", aw))
	} else {
		info.Gsm = aw
	}

	info.FinishType = firstNonEmpty(strings.TrimSpace(item.FinishType), ex("texFinish"))
	if item.ShrinkageLength != 0 || item.ShrinkageWidth != 0 {
		info.Shrinkage = joinNonEmpty(", ",
			labelledText("Length", numberOrBlank(item.ShrinkageLength)),
			labelledText("Width", numberOrBlank(item.ShrinkageWidth)))
	}
	if item.YarnCount != 0 {
		info.YarnCount = numberOrBlank(item.YarnCount)
	} else {
		info.YarnCount = joinNonEmpty(", ", labelledText("WARP", info.CountWarp), labelledText("WEFT", info.CountWeft))
	}

	delivery := firstNonEmpty(ex("deliveryDate"), strings.TrimSpace(shipment))
	if d, ok := parseShipmentDate(delivery); ok {
		delivery = d.Format("2 Jan, 2006")
	}
	info.DeliveryDate = delivery
	return info
}

// fabricReviewFields is the card's rows in the design's order.
func fabricReviewFields(info FabricReviewInfoDTO) []FabricReviewFieldDTO {
	row := func(key, label, value, side string) FabricReviewFieldDTO {
		return FabricReviewFieldDTO{Key: key, Label: label, Value: value, Chips: []string{}, Side: side}
	}
	chips := func(key, label string, values []string) FabricReviewFieldDTO {
		return FabricReviewFieldDTO{Key: key, Label: label, Chips: values, Side: "right"}
	}
	return []FabricReviewFieldDTO{
		row("quantity", "Quantity", info.Quantity, "left"),
		row("compositions", "Compositions", info.Compositions, "left"),
		row("countWeft", "Count Weft", info.CountWeft, "left"),
		row("construction", "Fabric Construction", info.Construction, "left"),
		row("gsm", "GSM", info.Gsm, "left"),
		row("cuttableWidth", "Cuttable Width (Inch)", info.CuttableWidth, "left"),
		row("dyeType", "Dye Type", info.DyeType, "left"),
		row("finishType", "Finish Type", info.FinishType, "right"),
		row("shrinkage", "Shrinkage", info.Shrinkage, "right"),
		row("yarnCount", "Yarn Count", info.YarnCount, "right"),
		row("um", "UM", info.Um, "right"),
		chips("testRequirement", "Test Requirement", info.TestRequirements),
		chips("certificateRequirement", "Certificate Requirement", info.CertificateRequirements),
		row("deliveryDate", "Delivery Date", info.DeliveryDate, "right"),
	}
}

// extraText is Extra[key] as trimmed text; a number reads as itself, 0 as
// not recorded.
func extraText(extra map[string]any, key string) string {
	switch v := extra[key].(type) {
	case string:
		return strings.TrimSpace(v)
	case float64:
		return numberOrBlank(v)
	}
	return ""
}

// extraList is Extra[key] as chips: a JSON array, or comma-separated text.
// Never nil, so it encodes as [].
func extraList(extra map[string]any, key string) []string {
	out := []string{}
	add := func(s string) {
		if s = strings.TrimSpace(s); s != "" {
			out = append(out, s)
		}
	}
	switch v := extra[key].(type) {
	case string:
		for _, s := range strings.Split(v, ",") {
			add(s)
		}
	case []any:
		for _, e := range v {
			switch s := e.(type) {
			case string:
				add(s)
			case float64:
				add(numberOrBlank(s))
			}
		}
	}
	return out
}

func numberOrBlank(v float64) string {
	if v == 0 {
		return ""
	}
	return strconv.FormatFloat(v, 'f', -1, 64)
}

// thousands is v with decimals digits and thousands separators:
// 5000 -> "5,000.00".
func thousands(v float64, decimals int) string {
	s := strconv.FormatFloat(v, 'f', decimals, 64)
	whole, frac, _ := strings.Cut(s, ".")
	neg := strings.HasPrefix(whole, "-")
	whole = strings.TrimPrefix(whole, "-")
	var b strings.Builder
	if neg {
		b.WriteByte('-')
	}
	for i, r := range whole {
		if i > 0 && (len(whole)-i)%3 == 0 {
			b.WriteByte(',')
		}
		b.WriteRune(r)
	}
	if frac != "" {
		b.WriteByte('.')
		b.WriteString(frac)
	}
	return b.String()
}

func labelledText(label, value string) string {
	if value == "" {
		return ""
	}
	return label + ": " + value
}

func prefixed(prefix, value string) string {
	if value == "" {
		return ""
	}
	return prefix + value
}

func joinNonEmpty(sep string, parts ...string) string {
	kept := parts[:0:0]
	for _, p := range parts {
		if p != "" {
			kept = append(kept, p)
		}
	}
	return strings.Join(kept, sep)
}
