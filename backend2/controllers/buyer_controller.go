package controllers

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"sort"
	"strconv"
	"strings"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// buyer_controller.go: the Buyer CRUD. Related handlers:
//   - buyer_section_controller.go: per-section saves, section owners, setup
//   - buyer_workflow_controller.go: activate / deactivate (no approval step)
//   - buyer_lookup_controller.go: duplicate check and order context
//
// Server-owned fields: Status and the deactivation fields, BuyerCode and
// SectionOwners can't be set from a POST/PUT/PATCH body. They change only
// through the activate/deactivate and section-owner endpoints.

// preloadBuyer loads every grid of a buyer (models.BuyerGrids).
func preloadBuyer(db *gorm.DB) *gorm.DB { return models.PreloadBuyerGrids(db) }

// buyerResource is the key buyer revisions are stored under.
var buyerResource = dbmodel.ResourceName[models.Buyer]()

// buyerConflictRecord attaches the latest buyer (every grid loaded) to a
// version conflict, so the client can refresh itself from the 409 alone.
// Any other error passes through unchanged.
func buyerConflictRecord(ctx context.Context, id uint, err error) error {
	ce, ok := dbmodel.AsVersionConflict(err)
	if !ok {
		return err
	}
	var latest models.Buyer
	if preloadBuyer(config.DB.WithContext(ctx)).First(&latest, id).Error == nil {
		ce.Details.CurrentVersion = latest.Version
		ce.Details.Record = latest
	}
	return ce
}

// writeBuyerError answers a buyer write error. A hard duplicate gets 409
// duplicate_buyer naming the existing buyers. Anything else goes through
// writeServiceError, with the latest record attached to a version conflict.
func writeBuyerError(c *gin.Context, ctx context.Context, id uint, err error) {
	if dup, ok := asDuplicateBuyerError(err); ok {
		httpx.FailWithDetails(c, http.StatusConflict, "duplicate_buyer", dup.Error(), gin.H{"possibleDuplicates": dup.Matches})
		return
	}
	if id != 0 {
		err = buyerConflictRecord(ctx, id, err)
	}
	writeServiceError(c, err)
}

// buyerVisibleGroups returns the groups whose buyers the caller may see.
// scoped=false means the caller has no group memberships yet and keeps the
// pre-group behaviour (every buyer).
func buyerVisibleGroups(c *gin.Context, claims *authn.Claims) (ids []uint, scoped bool) {
	if rbac.Auth == nil {
		return nil, false
	}
	return rbac.Auth.VisibleGroups(c.Request.Context(), claims.UserID)
}

// requireBuyerAccess loads the buyer's owner and group and answers 404/403
// itself unless the caller's groups reach it (or they created it). Buyers
// live in the group of whoever created them, so a merchant sees its own
// buyers and a super merchant sees every merchant's below it.
func requireBuyerAccess(c *gin.Context, claims *authn.Claims, id uint) bool {
	return requireGroupRowAccess(c, claims, &models.Buyer{}, id)
}

// requireGroupRowAccess is requireBuyerAccess for any model whose rows are
// owned by their creator's group (Buyer, Supplier): model names the table,
// and the row's ou_id/ou_gid decide access the same way.
func requireGroupRowAccess(c *gin.Context, claims *authn.Claims, model any, id uint) bool {
	var row struct {
		OUId  uint `gorm:"column:ou_id"`
		OUGid uint `gorm:"column:ou_gid"`
	}
	if err := config.DB.Model(model).Select("ou_id", "ou_gid").Where("id = ?", id).Take(&row).Error; err != nil {
		writeServiceError(c, err)
		return false
	}
	if groupRowVisible(c, claims, row.OUId, row.OUGid) {
		return true
	}
	forbidCostSheetAction(c)
	return false
}

// groupRowVisible reports whether the caller reaches a row owned by ouID in
// group ouGid: they created it, or one of their groups sees that group.
func groupRowVisible(c *gin.Context, claims *authn.Claims, ouID, ouGid uint) bool {
	ids, scoped := buyerVisibleGroups(c, claims)
	if !scoped || ouID == claims.UserID {
		return true
	}
	for _, g := range ids {
		if g == ouGid {
			return true
		}
	}
	return false
}

// buyerOwnerGroup is the group a new buyer belongs to: the caller's first
// group, or whatever the claims say when they have none.
func buyerOwnerGroup(c *gin.Context, claims *authn.Claims) uint {
	if rbac.Auth != nil {
		if ms, err := rbac.Auth.Memberships(c.Request.Context(), claims.UserID); err == nil && len(ms) > 0 {
			return ms[0].GroupID
		}
	}
	return claims.GroupID
}

// buyerSetup is models.BuyerSetup with the payer looked up. b must have its
// grids loaded.
func buyerSetup(db *gorm.DB, b *models.Buyer) models.BuyerSetupResult {
	return models.BuyerSetup(b, models.BuyerPayerReady(db, b))
}

// toBuyerDetail shapes a fully loaded buyer for GET /buyers/:id and for
// every write response.
func toBuyerDetail(db *gorm.DB, b models.Buyer) dto.BuyerDetailDTO {
	b.Status = models.NormalizeBuyerStatus(b.Status)
	return dto.BuyerDetailDTO{Buyer: b, StatusLabel: models.BuyerStatusLabel(b.Status), Setup: buyerSetup(db, &b)}
}

// buyerSummary shapes a fully loaded buyer as its list row, for SSE.
func buyerSummary(db *gorm.DB, b models.Buyer) dto.BuyerSummaryDTO {
	return dto.ToBuyerSummaryDTO(b, buyerSetup(db, &b).Selectable)
}

// loadBuyerDetail reloads a buyer with every grid.
func loadBuyerDetail(db *gorm.DB, id uint) (models.Buyer, error) {
	var b models.Buyer
	if err := preloadBuyer(db).First(&b, id).Error; err != nil {
		return b, err
	}
	// The exposure is worked out from the payer's open POs, not stored.
	err := models.FillCurrentExposures(db, &b)
	return b, err
}

// clearBuyerServerFields resets what a request body may not set on a new
// buyer.
func clearBuyerServerFields(b *models.Buyer) {
	b.BaseModel = models.BaseModel{}
	b.BuyerCode = ""
	b.Status = models.BuyerStatusDraft
	b.InactiveReason, b.DeactivatedByName, b.DeactivatedAt = "", "", nil
	b.SectionOwners = models.Buyer{}.SectionOwners
}

// keepBuyerServerFields carries the server-owned fields of existing onto a
// full-replace body.
func keepBuyerServerFields(req *models.Buyer, existing *models.Buyer) {
	req.BaseModel = existing.BaseModel
	req.BuyerCode = existing.BuyerCode
	req.Status = existing.Status
	req.InactiveReason, req.DeactivatedByName, req.DeactivatedAt = existing.InactiveReason, existing.DeactivatedByName, existing.DeactivatedAt
	req.SectionOwners = existing.SectionOwners
}

// prepareBuyerWrite runs every check that needs the database, plus the
// model's own normalisation and validation. It runs before a buyer is
// stored, inside the write's transaction:
//   - the bill-to and payer entities must be other buyers in the same
//     buyer group;
//   - nominated items must name approved suppliers, and their "approved
//     by" fields are filled from those suppliers;
//   - an exact registration number or tax ID match with another buyer in
//     the same country is refused as a duplicate.
func prepareBuyerWrite(tx *gorm.DB, b *models.Buyer) error {
	b.Normalize()
	if err := b.Validate(); err != nil {
		return err
	}
	return mergeBuyerErrors(
		validateBuyerLinks(tx, b),
		fillNominatedItems(tx, b),
		checkHardBuyerDuplicates(tx, b),
	)
}

// mergeBuyerErrors keeps a duplicate or database error as it is. Validation
// errors are merged into one list.
func mergeBuyerErrors(errs ...error) error {
	var verrs []error
	for _, err := range errs {
		if err == nil {
			continue
		}
		if _, ok := models.AsValidationErrors(err); ok {
			verrs = append(verrs, err)
			continue
		}
		return err
	}
	if len(verrs) == 0 {
		return nil
	}
	return models.MergeValidationErrors(verrs...)
}

// validateBuyerLinks checks BillToBuyerID and PayerBuyerID. A link to the
// buyer itself is stored as nil (meaning "this buyer").
func validateBuyerLinks(tx *gorm.DB, b *models.Buyer) error {
	var errs []models.FieldValidationError
	check := func(field string, link **uint) {
		if *link == nil || **link == 0 || (b.ID != 0 && **link == b.ID) {
			*link = nil
			return
		}
		var other models.Buyer
		if err := tx.Select("id", "buyer_group").Where("id = ?", **link).Take(&other).Error; err != nil {
			errs = append(errs, models.FieldValidationError{Field: field, Tag: "exists", Message: field + " is not an existing buyer"})
			return
		}
		if strings.TrimSpace(b.BuyerGroup) == "" || !strings.EqualFold(strings.TrimSpace(other.BuyerGroup), strings.TrimSpace(b.BuyerGroup)) {
			errs = append(errs, models.FieldValidationError{Field: field, Tag: "same_group",
				Message: field + " must be a buyer in the same buyer group"})
		}
	}
	check("billToBuyerId", &b.BillToBuyerID)
	check("payerBuyerId", &b.PayerBuyerID)
	if len(errs) == 0 {
		return nil
	}
	return &models.ValidationErrors{Errors: errs}
}

// fillNominatedItems checks that each nominated item names a supplier on
// the approved supplier list (status 32_supplier_active), and copies that
// supplier's name and final approval (who, role, when) onto the row.
func fillNominatedItems(tx *gorm.DB, b *models.Buyer) error {
	if len(b.NominatedItems) == 0 {
		return nil
	}
	ids := make([]uint, 0, len(b.NominatedItems))
	for _, n := range b.NominatedItems {
		if n.NominatedSupplierID != nil {
			ids = append(ids, *n.NominatedSupplierID)
		}
	}
	var suppliers []models.Supplier
	if len(ids) > 0 {
		if err := tx.Select("id", "supplier_name", "status", "approved_by_name", "approved_by_role", "approved_at").
			Where("id IN ?", ids).Find(&suppliers).Error; err != nil {
			return err
		}
	}
	byID := make(map[uint]*models.Supplier, len(suppliers))
	for i := range suppliers {
		byID[suppliers[i].ID] = &suppliers[i]
	}
	var errs []models.FieldValidationError
	for i := range b.NominatedItems {
		n := &b.NominatedItems[i]
		field := "nominatedItems[" + strconv.Itoa(i) + "].nominatedSupplierId"
		if n.NominatedSupplierID == nil {
			errs = append(errs, models.FieldValidationError{Field: field, Tag: "required", Message: "a nominated supplier is required"})
			continue
		}
		s, ok := byID[*n.NominatedSupplierID]
		if !ok {
			errs = append(errs, models.FieldValidationError{Field: field, Tag: "exists", Message: "the nominated supplier does not exist"})
			continue
		}
		if s.Status != models.SupplierStatusActive {
			errs = append(errs, models.FieldValidationError{Field: field, Tag: "approved_supplier",
				Message: "the nominated supplier (" + s.SupplierName + ") is not on the approved supplier list"})
			continue
		}
		n.FillFromSupplier(s)
	}
	if len(errs) == 0 {
		return nil
	}
	return &models.ValidationErrors{Errors: errs}
}

// GetBuyerSummaries handles GET /api/v0.1/buyers/summary: the light list
// for the Buyer List page and the order form's buyer picker.
//
// Optional query params: ?buyerGroup= / ?country= / ?status= narrow the
// list. ?selectable=true keeps only Active buyers whose minimum setup is
// complete, which are the ones Order Book and Costing may use.
func GetBuyerSummaries(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var buyers []models.Buyer

	// The grids preloaded here are the ones the summary shows plus the ones
	// BuyerSetup's blocking checks read, so Selectable is exact without
	// loading every grid.
	query := config.DB.
		Select("id, version, buyer_code, buyer_name, client_legal_name, client_type, label, buyer_group, "+
			"country, region, registered_address, billing_address, billing_same_as_registered, payer_buyer_id, "+
			"status, inactive_reason").
		Preload("Brands", func(tx *gorm.DB) *gorm.DB { return tx.Order("id ASC") }).
		Preload("Contacts").
		Preload("ShippingDestinations", func(tx *gorm.DB) *gorm.DB { return tx.Order("id ASC") }).
		Preload("SizeList", func(tx *gorm.DB) *gorm.DB { return tx.Order("id ASC") }).
		Preload("Currencies").
		Preload("PaymentTerms").
		Order("id ASC")

	if ids, scoped := buyerVisibleGroups(c, claims); scoped {
		query = query.Where("(ou_gid IN ? OR ou_id = ?)", ids, claims.UserID)
	}
	// Buyer groups: a partial user lists only the buyers of their groups.
	query, err := rbac.RestrictQueryToUserBuyers(c.Request.Context(), config.DB, query, claims.UserID, "buyers.id")
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if group := c.Query("buyerGroup"); group != "" {
		query = query.Where("buyer_group = ?", group)
	}
	if country := c.Query("country"); country != "" {
		query = query.Where("country = ?", country)
	}
	if status := c.Query("status"); status != "" {
		query = query.Where("status = ?", models.NormalizeBuyerStatus(status))
	}
	if err := query.Find(&buyers).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	activePayers := activeBuyerIDs(config.DB, buyers)
	onlySelectable := c.Query("selectable") == "true"
	out := make([]dto.BuyerSummaryDTO, 0, len(buyers))
	for i := range buyers {
		b := &buyers[i]
		payer := b.PayerID()
		payerReady := payer == b.ID || activePayers[payer]
		row := dto.ToBuyerSummaryDTO(*b, models.BuyerSetup(b, payerReady).Selectable)
		if onlySelectable && !row.Selectable {
			continue
		}
		out = append(out, row)
	}
	c.JSON(http.StatusOK, out)
}

// activeBuyerIDs returns which of the payers named by buyers are Active,
// in one query.
func activeBuyerIDs(db *gorm.DB, buyers []models.Buyer) map[uint]bool {
	var ids []uint
	for i := range buyers {
		if p := buyers[i].PayerID(); p != buyers[i].ID {
			ids = append(ids, p)
		}
	}
	out := map[uint]bool{}
	if len(ids) == 0 {
		return out
	}
	var rows []struct {
		ID     uint
		Status string
	}
	if db.Model(&models.Buyer{}).Select("id", "status").Where("id IN ?", ids).Find(&rows).Error != nil {
		return out
	}
	for _, r := range rows {
		out[r.ID] = models.NormalizeBuyerStatus(r.Status) == models.BuyerStatusActive
	}
	return out
}

// GetBuyer handles GET /api/v0.1/buyers/:id: the full buyer with every
// grid, its status label and its setup (section completion, owners and
// what is missing before it can be activated).
func GetBuyer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	buyer, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, buyer))
}

// CreateBuyer handles POST /api/v0.1/buyers: the Add Buyer form, with every
// grid in one body. A new buyer is always a Draft, whatever status the body
// sends. It gets its Texora360 Buyer ID (BY-0007) and brand codes inside
// the same transaction.
func CreateBuyer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	ctx := actorContext(c, claims)

	var buyer models.Buyer
	if err := c.ShouldBindJSON(&buyer); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	clearBuyerServerFields(&buyer)
	buyer.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	buyer.Visibility = true
	buyer.CreatedByName, buyer.CreatedByRole = claims.Name, claims.Role
	buyer.UpdatedByName, buyer.UpdatedByRole = claims.Name, claims.Role

	err := config.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := prepareBuyerWrite(tx, &buyer); err != nil {
			return err
		}
		// The grids are inserted by the registry, after AfterCreate has
		// given the buyer its code (brand codes are built from it).
		if err := tx.Omit(clause.Associations).Create(&buyer).Error; err != nil {
			return err
		}
		buyer.AssignBrandCodes()
		return models.ReplaceBuyerGrids(tx, &buyer, nil)
	})
	if err != nil {
		writeBuyerError(c, ctx, 0, err)
		return
	}

	created, err := loadBuyerDetail(config.DB, buyer.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("buyer", created.ID, 0, "create", buyerSummary(config.DB, created))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: created.ID,
		Action: activity.ActionCreate, After: &created,
		OwnerID: created.OUId, OwnerGroupID: created.OUGid, RecordVersion: created.Version,
	})
	c.JSON(http.StatusCreated, toBuyerDetail(config.DB, created))
}

// UpdateBuyer handles PUT /api/v0.1/buyers/:id: a full replace of the
// buyer's editable fields and every grid. Grid rows the frontend removed
// are deleted. The server-owned fields are kept (see the file comment).
// It runs in one transaction, so a failure can't leave half-replaced grids.
func UpdateBuyer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var body models.Buyer
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// The audit snapshot is taken with the grids loaded, because the
	// response is loaded the same way. Diffing a bare row against a loaded
	// one would report every grid as newly added.
	var beforeJSON []byte
	if before, err := loadBuyerDetail(config.DB, id); err == nil {
		beforeJSON = activity.Snapshot(&before)
	}

	err := dbmodel.WithRetry(func() error {
		var existing models.Buyer
		if err := config.DB.First(&existing, id).Error; err != nil {
			return err
		}
		req := body
		keepBuyerServerFields(&req, &existing)
		req.ID = id
		req.UpdatedByName, req.UpdatedByRole = claims.Name, claims.Role

		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := prepareBuyerWrite(tx, &req); err != nil {
				return err
			}
			req.AssignBrandCodes()
			// A PUT replaces the whole buyer, so it names no changed fields:
			// a stale one always conflicts (see dbmodel.CheckVersion).
			if err := dbmodel.SaveVersioned[models.Buyer](ctx, tx, buyerResource, &req, existing.Version, nil); err != nil {
				return err
			}
			return models.ReplaceBuyerGrids(tx, &req, nil)
		})
	})
	if err != nil {
		writeBuyerError(c, ctx, id, err)
		return
	}

	updated, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("buyer", updated.ID, 0, "update", buyerSummary(config.DB, updated))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: updated.ID,
		Action: activity.ActionUpdate, BeforeJSON: beforeJSON, After: &updated,
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, updated))
}

// buyerPatchRequest carries the buyer's own editable scalars. Grids go
// through PUT or the section save. Status and the other server-owned
// fields are not patchable. Pointers throughout, so an omitted field means
// "leave unchanged". billToBuyerId/payerBuyerId are cleared by sending
// null (key presence is checked).
type buyerPatchRequest struct {
	ClientType              *string `json:"clientType"`
	ClientLegalName         *string `json:"clientLegalName"`
	BuyerName               *string `json:"buyerName"`
	Label                   *string `json:"label"`
	BuyerGroup              *string `json:"buyerGroup"`
	Country                 *string `json:"country"`
	Region                  *string `json:"region"`
	RegistrationNo          *string `json:"registrationNo"`
	TaxID                   *string `json:"taxId"`
	VendorCodeAtBuyer       *string `json:"vendorCodeAtBuyer"`
	ManagementTeam          *string `json:"managementTeam"`
	Website                 *string `json:"website"`
	RegisteredAddress       *string `json:"registeredAddress"`
	BillingAddress          *string `json:"billingAddress"`
	BillingSameAsRegistered *bool   `json:"billingSameAsRegistered"`
	BuyerPictureURL         *string `json:"buyerPictureUrl"`
	BillToBuyerID           *uint   `json:"billToBuyerId"`
	PayerBuyerID            *uint   `json:"payerBuyerId"`

	// ChangeReason feeds BaseModel.ChangeReason.
	ChangeReason *string `json:"changeReason"`
}

// buyerPatchServerKeys are body keys a PATCH refuses: they change only
// through the activate/deactivate and section-owner endpoints.
var buyerPatchServerKeys = map[string]bool{
	"status": true, "buyerCode": true, "sectionOwners": true,
	"inactiveReason": true, "deactivatedByName": true, "deactivatedAt": true,
}

// PatchBuyer handles PATCH /api/v0.1/buyers/:id: a partial update of the
// buyer's own fields that leaves every grid untouched. Only fields present
// in the body change.
func PatchBuyer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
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
	var req buyerPatchRequest
	if err := json.Unmarshal(raw, &req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var keys map[string]json.RawMessage
	_ = json.Unmarshal(raw, &keys)
	changed := make([]string, 0, len(keys))
	for k := range keys {
		if buyerPatchServerKeys[k] {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body",
				k+" can't be patched: it changes only through the activate/deactivate or section-owner endpoints")
			return
		}
		changed = append(changed, k)
	}
	sort.Strings(changed)

	var buyer models.Buyer
	var beforeJSON []byte
	err = dbmodel.WithRetry(func() error {
		// No preload: empty grids are a no-op for the save, which omits
		// associations anyway. Loaded on every attempt, so the patch lands
		// on the latest stored state and a stale but disjoint patch merges.
		buyer = models.Buyer{}
		if err := config.DB.First(&buyer, id).Error; err != nil {
			return err
		}
		current := buyer.Version
		beforeJSON = activity.Snapshot(&buyer)
		applyBuyerPatch(&buyer, &req, keys)
		buyer.UpdatedByName, buyer.UpdatedByRole = claims.Name, claims.Role

		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := prepareBuyerWrite(tx, &buyer); err != nil {
				return err
			}
			return dbmodel.SaveVersioned[models.Buyer](ctx, tx, buyerResource, &buyer, current, changed)
		})
	})
	if err != nil {
		writeBuyerError(c, ctx, id, err)
		return
	}

	updated, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("buyer", updated.ID, 0, "patch", buyerSummary(config.DB, updated))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: buyer.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &buyer, ChangedKeys: changed,
		OwnerID: buyer.OUId, OwnerGroupID: buyer.OUGid, RecordVersion: buyer.Version,
	})
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, updated))
}

// applyBuyerPatch overlays the present fields of req onto b.
func applyBuyerPatch(b *models.Buyer, req *buyerPatchRequest, keys map[string]json.RawMessage) {
	set := func(dst *string, src *string) {
		if src != nil {
			*dst = *src
		}
	}
	set(&b.ClientType, req.ClientType)
	set(&b.ClientLegalName, req.ClientLegalName)
	set(&b.BuyerName, req.BuyerName)
	set(&b.Label, req.Label)
	set(&b.BuyerGroup, req.BuyerGroup)
	set(&b.Country, req.Country)
	set(&b.Region, req.Region)
	set(&b.RegistrationNo, req.RegistrationNo)
	set(&b.TaxID, req.TaxID)
	set(&b.VendorCodeAtBuyer, req.VendorCodeAtBuyer)
	set(&b.ManagementTeam, req.ManagementTeam)
	set(&b.Website, req.Website)
	set(&b.RegisteredAddress, req.RegisteredAddress)
	set(&b.BillingAddress, req.BillingAddress)
	set(&b.BuyerPictureURL, req.BuyerPictureURL)
	set(&b.ChangeReason, req.ChangeReason)
	if req.BillingSameAsRegistered != nil {
		b.BillingSameAsRegistered = *req.BillingSameAsRegistered
	}
	if _, ok := keys["billToBuyerId"]; ok {
		b.BillToBuyerID = req.BillToBuyerID
	}
	if _, ok := keys["payerBuyerId"]; ok {
		b.PayerBuyerID = req.PayerBuyerID
	}
}

// DeleteBuyer handles DELETE /api/v0.1/buyers/:id. It soft-deletes the
// buyer row only, and only a Draft or Inactive buyer: an Active buyer must
// be deactivated first, and a Pending one returned first. A buyer that
// orders, POs, projections, cost sheets or other buyers still point at is
// refused too (409 buyer_in_use, with the references as details): deleting
// it would make their next save fail with "buyer not found".
func DeleteBuyer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}

	// Snapshot the whole buyer (with its grids) while it still exists, so
	// the activity row records what was deleted.
	var deletedJSON []byte
	deleted, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	deletedJSON = activity.Snapshot(&deleted)
	if !models.BuyerDeletable(deleted.Status) {
		httpx.Fail(c, http.StatusConflict, "buyer_in_use",
			"this buyer is "+models.BuyerStatusLabel(deleted.Status)+"; only a Draft or Inactive buyer can be deleted")
		return
	}

	err = dbmodel.WithRetry(func() error {
		var buyer models.Buyer
		if err := config.DB.Select("id", "version").First(&buyer, id).Error; err != nil {
			return err
		}
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := dbmodel.GuardDelete(ctx, tx, buyerResource, id, buyer.Version); err != nil {
				return err
			}
			// Checked in the transaction, so an order saved meanwhile
			// is seen.
			refs, err := models.BuyerReferences(tx, id)
			if err != nil {
				return err
			}
			if len(refs) > 0 {
				return buyerInUseError{refs}
			}
			// The version predicate makes a delete that raced an edit fail
			// instead of silently discarding that edit.
			res := tx.Where("version = ?", buyer.Version).Delete(&models.Buyer{}, id)
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return dbmodel.ErrStaleWrite
			}
			return nil
		})
	})
	var inUse buyerInUseError
	if errors.As(err, &inUse) {
		httpx.FailWithDetails(c, http.StatusConflict, "buyer_in_use",
			models.BuyerInUseMessage(inUse.refs), gin.H{"references": inUse.refs})
		return
	}
	if err != nil {
		writeBuyerError(c, ctx, id, err)
		return
	}
	publishResourceChange("buyer", id, 0, "delete", nil)
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: id,
		Action: activity.ActionDelete, BeforeJSON: deletedJSON,
		OwnerID: deleted.OUId, OwnerGroupID: deleted.OUGid, RecordVersion: deleted.Version,
	})
	c.Status(http.StatusNoContent)
}

// buyerInUseError stops a delete of a buyer that is still referenced.
type buyerInUseError struct{ refs []models.BuyerReference }

func (e buyerInUseError) Error() string { return models.BuyerInUseMessage(e.refs) }
