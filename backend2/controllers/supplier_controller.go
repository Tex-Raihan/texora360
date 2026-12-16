package controllers

import (
	"context"
	"encoding/json"
	"errors"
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
	"backend2/internal/sourcing"
	"backend2/models"
	"backend2/utils"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// supplier_controller.go backs the frontend's Add Supplier page and
// Suppliers List (lib/pages/dev/supplier_list). It is Buyer's controller
// (buyer_controller.go) for models.Supplier: the same group-scoped access,
// versioned writes, SSE events and activity log, with PUT reconciling the
// three child grids and PATCH touching only the supplier's own fields.

// preloadSupplier lists every child grid a full Supplier response needs.
func preloadSupplier(db *gorm.DB) *gorm.DB {
	return db.
		Preload("BusinessConfigs").
		Preload("Certifications").
		Preload("Nominations")
}

// supplierResource is the key supplier revisions are stored under.
var supplierResource = dbmodel.ResourceName[models.Supplier]()

// supplierConflictRecord attaches the latest supplier (every grid loaded)
// to a version conflict, same as buyerConflictRecord.
func supplierConflictRecord(ctx context.Context, id uint, err error) error {
	ce, ok := dbmodel.AsVersionConflict(err)
	if !ok {
		return err
	}
	var latest models.Supplier
	if preloadSupplier(config.DB.WithContext(ctx)).First(&latest, id).Error == nil {
		ce.Details.CurrentVersion = latest.Version
		ce.Details.Record = latest
	}
	return ce
}

// requireSupplierAccess is requireGroupRowAccess for suppliers, plus: a
// submitted external supplier (not a portal draft) is open to all staff,
// since its row belongs to the supplier's own login rather than a staff
// group. Used for viewing, reviewing, approving and deleting — not for
// editing, which requires a separate Source check for external suppliers.
func requireSupplierAccess(c *gin.Context, claims *authn.Claims, id uint) bool {
	var row struct {
		SupplierType string `gorm:"column:supplier_type"`
		Status       string `gorm:"column:status"`
	}
	if err := config.DB.Model(&models.Supplier{}).Select("supplier_type", "status").
		Where("id = ?", id).Take(&row).Error; err != nil {
		writeServiceError(c, err)
		return false
	}
	if row.SupplierType == models.SupplierTypeExternal && row.Status != models.SupplierStatusDraft {
		return true
	}
	return requireGroupRowAccess(c, claims, &models.Supplier{}, id)
}

// Source may correct a submitted external supplier even though the portal
// owns its row. Other edits still follow the owning group's access rules.
func requireSupplierEditAccess(c *gin.Context, claims *authn.Claims, id uint) bool {
	if claims.Role == "Source" {
		var row struct {
			SupplierType string `gorm:"column:supplier_type"`
			Status       string `gorm:"column:status"`
		}
		if err := config.DB.Model(&models.Supplier{}).Select("supplier_type", "status").
			Where("id = ?", id).Take(&row).Error; err != nil {
			writeServiceError(c, err)
			return false
		}
		if row.SupplierType == models.SupplierTypeExternal && row.Status != models.SupplierStatusDraft {
			return true
		}
	}
	return requireGroupRowAccess(c, claims, &models.Supplier{}, id)
}

// scopeVisibleSuppliers keeps the suppliers the caller may see: those in
// their visible groups or created by them. External suppliers sit outside
// every staff group (ou_gid 0), so once one has submitted its application
// it is listed for all staff; a portal draft still being filled in stays
// hidden. Callers without group scoping see every supplier.
func scopeVisibleSuppliers(c *gin.Context, claims *authn.Claims, query *gorm.DB) *gorm.DB {
	if ids, scoped := buyerVisibleGroups(c, claims); scoped {
		query = query.Where("(ou_gid IN ? OR ou_id = ? OR (supplier_type = ? AND status <> ?))",
			ids, claims.UserID, models.SupplierTypeExternal, models.SupplierStatusDraft)
	}
	return query
}

// GetSupplierSummaries handles GET /api/v0.1/suppliers/summary — the
// Suppliers List page's rows. Optional ?status= / ?country= /
// ?type=internal|external narrow it, and ?itemIds=1,2 keeps the active
// suppliers dealing in those items' Item Category
// (sourcing.SuppliersForItems) — Source's manual Add Supplier picker.
func GetSupplierSummaries(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	itemIDs, ok := idListQuery(c, "itemIds")
	if !ok {
		return
	}
	var suppliers []models.Supplier

	query := config.DB.
		Select("id, version, supplier_name, email, phone_number, employee_count, country, factory_type, status, " +
			"supplier_type, rejection_reason, submitted_at").
		Order("id ASC")

	if supplierType := c.Query("type"); supplierType != "" {
		if supplierType != models.SupplierTypeInternal && supplierType != models.SupplierTypeExternal {
			httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "type must be internal or external")
			return
		}
		query = query.Where("supplier_type = ?", supplierType)
	}

	query = scopeVisibleSuppliers(c, claims, query)
	if status := c.Query("status"); status != "" {
		query = query.Where("status = ?", status)
	}
	if country := c.Query("country"); country != "" {
		query = query.Where("country = ?", country)
	}
	if itemIDs != nil {
		ids, err := sourcing.SuppliersForItems(config.DB, itemIDs, "")
		if err != nil {
			writeServiceError(c, err)
			return
		}
		if len(ids) == 0 {
			c.JSON(http.StatusOK, dto.ToSupplierSummaryDTOs(nil))
			return
		}
		query = query.Where("id IN ?", ids)
	}

	if err := query.Find(&suppliers).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, dto.ToSupplierSummaryDTOs(suppliers))
}

// GetSupplier handles GET /api/v0.1/suppliers/:id — full supplier detail
// with every grid preloaded. Like GetBuyer, the model's JSON already
// matches the form, so it's returned directly.
func GetSupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}

	var supplier models.Supplier
	if err := preloadSupplier(config.DB).First(&supplier, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	fillSupplierCreator(&supplier)

	c.JSON(http.StatusOK, supplier)
}

// fillSupplierCreator backfills the creator's name/role on a supplier
// saved before CreateSupplier stamped them, from the users row its origin
// (OUId/OUName) points at. Display-only: nothing is written back.
func fillSupplierCreator(supplier *models.Supplier) {
	if supplier.CreatedByName == "" {
		supplier.CreatedByName = supplier.OUName
	}
	if supplier.CreatedByRole != "" || supplier.OUId == 0 {
		return
	}
	var user models.User
	if err := config.DB.Select("role").First(&user, supplier.OUId).Error; err == nil {
		supplier.CreatedByRole = user.Role
	}
}

// CreateSupplier handles POST /api/v0.1/suppliers — the Add Supplier
// form's Submit (status 31_supplier_add) and Save as Draft
// (30_supplier_draft), with every grid in the one request body.
func CreateSupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var supplier models.Supplier
	if err := c.ShouldBindJSON(&supplier); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// Never trust a client-supplied id/version/owner on create, for the
	// supplier or any of its grid rows.
	// Grid rows share the supplier's owner.
	origin := dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)}
	supplier.BaseModel = models.BaseModel{}
	supplier.SetOrigin(origin)
	// Who created it, by name and role, for the details page's Supplier
	// Activity.
	supplier.CreatedByName, supplier.CreatedByRole = claims.Name, claims.Role
	supplier.UpdatedByName, supplier.UpdatedByRole = claims.Name, claims.Role
	// Staff-added, so always internal; only the supplier portal's sign-up
	// creates external suppliers (and their review fields).
	supplier.SupplierType = models.SupplierTypeInternal
	// The portal login comes when the CEO approves it (FinalApproveSupplier).
	supplier.PortalUserID, supplier.PortalInvitedAt = nil, nil
	supplier.RejectionReason, supplier.SubmittedAt, supplier.ReviewedAt = "", nil, nil
	supplier.CheckedByName, supplier.CheckedByRole, supplier.CheckedAt = "", "", nil
	supplier.ApprovedByName, supplier.ApprovedByRole, supplier.ApprovedAt = "", "", nil
	supplier.SourceReviewedByName, supplier.SourceReviewedByRole, supplier.SourceReviewedAt = "", "", nil
	supplier.SourceComment = ""
	if !staffMaySetStatus("", supplier.Status) {
		httpx.Fail(c, http.StatusConflict, "status_locked", errStatusApprovalOnly.Error())
		return
	}
	if err := models.ValidateBusinessConfigs(supplier.BusinessConfigs); err != nil {
		writeServiceError(c, err)
		return
	}
	for i := range supplier.BusinessConfigs {
		supplier.BusinessConfigs[i].BaseModel = models.BaseModel{}
		supplier.BusinessConfigs[i].SetOrigin(origin)
	}
	for i := range supplier.Certifications {
		supplier.Certifications[i].BaseModel = models.BaseModel{}
		supplier.Certifications[i].SetOrigin(origin)
	}
	for i := range supplier.Nominations {
		supplier.Nominations[i].BaseModel = models.BaseModel{}
		supplier.Nominations[i].SetOrigin(origin)
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		// Created first, so missing or invalid fields are reported before a
		// duplicate; a duplicate rolls the row back.
		if err := tx.Create(&supplier).Error; err != nil {
			return err
		}
		return checkDuplicateInternalSupplier(tx, supplier.SupplierName,
			supplier.Email, supplier.PhoneCountryCode, supplier.PhoneNumber, supplier.ID)
	})
	if failDuplicateSupplier(c, err) {
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}

	if err := preloadSupplier(config.DB).First(&supplier, supplier.ID).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("supplier", supplier.ID, 0, "create", dto.ToSupplierSummaryDTO(supplier))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: supplier.ID,
		Action: activity.ActionCreate, After: &supplier,
		OwnerID: supplier.OUId, OwnerGroupID: supplier.OUGid, RecordVersion: supplier.Version,
	})

	c.JSON(http.StatusCreated, supplier)
}

// UpdateSupplier handles PUT /api/v0.1/suppliers/:id — a full replace:
// the supplier's own fields are overwritten and every grid is reconciled
// to exactly the rows in the body, in one transaction (see UpdateBuyer).
func UpdateSupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierEditAccess(c, claims, id) {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var body models.Supplier
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// Preloaded, so the audit diff compares grids against grids.
	var beforeJSON []byte
	var beforeSupplier models.Supplier
	if err := preloadSupplier(config.DB).First(&beforeSupplier, id).Error; err == nil {
		beforeJSON = activity.Snapshot(&beforeSupplier)
	}

	err := dbmodel.WithRetry(func() error {
		var existing models.Supplier
		if err := config.DB.First(&existing, id).Error; err != nil {
			return err
		}
		if existing.SupplierType == models.SupplierTypeExternal && body.Status != "" && body.Status != existing.Status {
			return errExternalStatusLocked
		}
		if !staffMaySetStatus(existing.Status, body.Status) {
			return errStatusApprovalOnly
		}

		req := body
		req.BaseModel = existing.BaseModel
		req.ID = id
		keepSupplierServerFields(&req, &existing)

		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := checkChangedSupplier(tx, &existing, &req); err != nil {
				return err
			}
			if err := dbmodel.SaveVersioned[models.Supplier](ctx, tx, supplierResource, &req, existing.Version, nil); err != nil {
				return err
			}
			// A supplier that signs in to the portal signs in with this email.
			if err := syncPortalLoginEmail(tx, &req); err != nil {
				return err
			}
			return replaceSupplierChildren(tx, &req)
		})
	})
	if errors.Is(err, errExternalStatusLocked) || errors.Is(err, errStatusApprovalOnly) {
		httpx.Fail(c, http.StatusConflict, "status_locked", err.Error())
		return
	}
	if failDuplicateSupplier(c, err) {
		return
	}
	if errors.Is(err, errInviteEmailInUse) {
		httpx.Fail(c, http.StatusConflict, "email_in_use", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, id, err))
		return
	}

	var updated models.Supplier
	if err := preloadSupplier(config.DB).First(&updated, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("supplier", updated.ID, 0, "update", dto.ToSupplierSummaryDTO(updated))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: updated.ID,
		Action: activity.ActionUpdate, BeforeJSON: beforeJSON, After: &updated,
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})

	c.JSON(http.StatusOK, updated)
}

// checkChangedSupplier refuses an update that gives a supplier a name, email
// or phone another one already has. When none of them changed it passes, so a
// supplier that already shares one can still save its other details.
func checkChangedSupplier(tx *gorm.DB, stored, next *models.Supplier) error {
	if next.SupplierName == stored.SupplierName &&
		strings.EqualFold(next.Email, stored.Email) &&
		next.PhoneNumber == stored.PhoneNumber &&
		next.PhoneCountryCode == stored.PhoneCountryCode {
		return nil
	}
	return checkDuplicateInternalSupplier(tx, next.SupplierName,
		next.Email, next.PhoneCountryCode, next.PhoneNumber, stored.ID)
}

// failDuplicateSupplier answers err with a 409 when it is a taken name,
// email or phone, and reports whether it did.
func failDuplicateSupplier(c *gin.Context, err error) bool {
	var dup *duplicateSupplierError
	if !errors.As(err, &dup) {
		return false
	}
	failTakenFields(c, "duplicate_supplier", dup.Error(), dup.fields)
	return true
}

// keepSupplierServerFields copies the fields only the server sets (type,
// portal login link, review state) from the stored row onto a full-replace
// body, so a PUT can never change them.
func keepSupplierServerFields(req, existing *models.Supplier) {
	req.SupplierType = existing.SupplierType
	if req.Status == "" {
		req.Status = existing.Status
	}
	// An external supplier's status only moves through the portal's submit
	// and approve/reject, never through a staff edit.
	if existing.SupplierType == models.SupplierTypeExternal {
		req.Status = existing.Status
	}
	// Sent-for-approval/active are reached only through the approval trail.
	if !staffMaySetStatus(existing.Status, req.Status) {
		req.Status = existing.Status
	}
	req.PortalUserID = existing.PortalUserID
	req.PortalInvitedAt = existing.PortalInvitedAt
	req.RejectionReason = existing.RejectionReason
	req.SubmittedAt = existing.SubmittedAt
	req.ReviewedAt = existing.ReviewedAt
	// The creator is fixed at create time.
	req.CreatedByName = existing.CreatedByName
	req.CreatedByRole = existing.CreatedByRole
	// The approval trail only moves through send-for-approval/final-approve.
	req.CheckedByName = existing.CheckedByName
	req.CheckedByRole = existing.CheckedByRole
	req.CheckedAt = existing.CheckedAt
	req.ApprovedByName = existing.ApprovedByName
	req.ApprovedByRole = existing.ApprovedByRole
	req.ApprovedAt = existing.ApprovedAt
	req.SourceReviewedByName = existing.SourceReviewedByName
	req.SourceReviewedByRole = existing.SourceReviewedByRole
	req.SourceReviewedAt = existing.SourceReviewedAt
	req.SourceComment = existing.SourceComment
}

// replaceSupplierChildren reconciles the supplier's grids to exactly what
// req holds, so rows the frontend removed are really gone. Business
// Configuration rows are kept by id (see replaceBusinessConfigs); the other
// two grids are deleted and re-inserted. New rows inherit the supplier's
// owner, like the supplier's own create.
func replaceSupplierChildren(tx *gorm.DB, req *models.Supplier) error {
	if err := models.ValidateBusinessConfigs(req.BusinessConfigs); err != nil {
		return err
	}
	if err := replaceBusinessConfigs(tx, req); err != nil {
		return err
	}
	for _, model := range []any{&models.SupplierCertification{}, &models.SupplierNomination{}} {
		if err := tx.Where("supplier_id = ?", req.ID).Delete(model).Error; err != nil {
			return err
		}
	}

	origin := req.GetOrigin()
	for i := range req.Certifications {
		row := &req.Certifications[i]
		row.BaseModel, row.SupplierID = models.BaseModel{}, req.ID
		row.SetOrigin(origin)
	}
	for i := range req.Nominations {
		row := &req.Nominations[i]
		row.BaseModel, row.SupplierID = models.BaseModel{}, req.ID
		row.SetOrigin(origin)
	}

	if len(req.Certifications) > 0 {
		if err := tx.Create(&req.Certifications).Error; err != nil {
			return err
		}
	}
	if len(req.Nominations) > 0 {
		if err := tx.Create(&req.Nominations).Error; err != nil {
			return err
		}
	}
	return nil
}

// businessConfigColumns are the Business Configuration fields a save may
// change on a kept row.
var businessConfigColumns = []string{
	"item_category", "item_sub_category", "item_type", "item_name", "monthly_capacity_qty", "unit",
	"updated_by_name", "updated_by_role", "updated_at",
}

// replaceBusinessConfigs reconciles the supplier's Business Configuration
// rows to req's by id: a row whose id is one of the supplier's is updated in
// place, any other row is created, and the supplier's rows left out are
// deleted. Keeping ids keeps a supplier's pending changes
// (SupplierBusinessConfigChange.ConfigID) pointing at their rows, and lets
// the activity log show field changes rather than every row replaced.
func replaceBusinessConfigs(tx *gorm.DB, req *models.Supplier) error {
	var existing []models.SupplierBusinessConfig
	if err := tx.Where("supplier_id = ?", req.ID).Find(&existing).Error; err != nil {
		return err
	}
	live := make(map[uint]models.SupplierBusinessConfig, len(existing))
	for _, e := range existing {
		live[e.ID] = e
	}

	origin := req.GetOrigin()
	kept := map[uint]bool{}
	var created []*models.SupplierBusinessConfig
	for i := range req.BusinessConfigs {
		row := &req.BusinessConfigs[i]
		row.SupplierID = req.ID
		old, ok := live[row.ID]
		if !ok || row.ID == 0 || kept[row.ID] {
			row.BaseModel = models.BaseModel{}
			row.SetOrigin(origin)
			created = append(created, row)
			continue
		}
		kept[row.ID] = true
		row.BaseModel = old.BaseModel
		row.UpdatedByName, row.UpdatedByRole = req.UpdatedByName, req.UpdatedByRole
		if err := tx.Model(row).Select(businessConfigColumns).Updates(row).Error; err != nil {
			return err
		}
	}

	var gone []uint
	for id := range live {
		if !kept[id] {
			gone = append(gone, id)
		}
	}
	if len(gone) > 0 {
		if err := tx.Where("id IN ?", gone).Delete(&models.SupplierBusinessConfig{}).Error; err != nil {
			return err
		}
	}
	for _, row := range created {
		if err := tx.Create(row).Error; err != nil {
			return err
		}
	}
	return nil
}

// errExternalStatusLocked: a staff PATCH tried to change an external
// supplier's status, which only the portal's submit and approve/reject do.
var errExternalStatusLocked = errors.New("an external supplier's status changes only through submit, approve or reject")

// errStatusApprovalOnly: a staff create/PATCH tried to set a status only the
// approval trail (send-for-approval / final-approve) may set.
var errStatusApprovalOnly = errors.New("a supplier is sent for approval or approved only through its approval buttons")

// staffMaySetStatus reports whether an ordinary staff save may move a
// supplier from [from] to [to]. An ordinary edit may only submit a draft;
// approval states are reachable through their role-protected endpoints.
func staffMaySetStatus(from, to string) bool {
	return to == from || to == "" ||
		(from == "" && (to == models.SupplierStatusDraft || to == models.SupplierStatusAdd)) ||
		(from == models.SupplierStatusDraft && to == models.SupplierStatusAdd)
}

// supplierPatchRequest carries only what a PATCH may touch: the supplier's
// own fields and its three single-record blocks, each replaced as a whole.
// Grids are PUT-only, same as Buyer. Pointers so an omitted field means
// "leave unchanged".
type supplierPatchRequest struct {
	SupplierName     *string `json:"supplierName"`
	Email            *string `json:"email"`
	PhoneCountryCode *string `json:"phoneCountryCode"`
	PhoneNumber      *string `json:"phoneNumber"`
	Website          *string `json:"website"`
	EmployeeCount    *int    `json:"employeeCount"`
	Country          *string `json:"country"`
	City             *string `json:"city"`
	FactoryType      *string `json:"factoryType"`
	YearEstablished  *int    `json:"yearEstablished"`
	Address          *string `json:"address"`
	Status           *string `json:"status"`

	Payment   *models.SupplierPayment   `json:"payment"`
	Bank      *models.SupplierBank      `json:"bank"`
	Documents *models.SupplierDocuments `json:"documents"`

	ChangeReason *string `json:"changeReason"`
}

func (r *supplierPatchRequest) applyTo(s *models.Supplier) {
	setIf := func(dst *string, src *string) {
		if src != nil {
			*dst = *src
		}
	}
	setIf(&s.SupplierName, r.SupplierName)
	setIf(&s.Email, r.Email)
	setIf(&s.PhoneCountryCode, r.PhoneCountryCode)
	setIf(&s.PhoneNumber, r.PhoneNumber)
	setIf(&s.Website, r.Website)
	setIf(&s.Country, r.Country)
	setIf(&s.City, r.City)
	setIf(&s.FactoryType, r.FactoryType)
	setIf(&s.Address, r.Address)
	setIf(&s.Status, r.Status)
	setIf(&s.ChangeReason, r.ChangeReason)
	if r.EmployeeCount != nil {
		s.EmployeeCount = *r.EmployeeCount
	}
	if r.YearEstablished != nil {
		s.YearEstablished = *r.YearEstablished
	}
	if r.Payment != nil {
		s.Payment = *r.Payment
	}
	if r.Bank != nil {
		s.Bank = *r.Bank
	}
	if r.Documents != nil {
		s.Documents = *r.Documents
	}
}

// PatchSupplier handles PATCH /api/v0.1/suppliers/:id — partial update of
// the supplier's own fields, leaving every grid untouched. A stale patch
// whose fields don't overlap newer changes merges (X-Merged-From); an
// overlapping one answers 409 with the latest record.
//
// Submitting a draft (PATCH {"status":"31_supplier_add"}) runs the full
// required-field check against the stored grids, so they're loaded for
// validation; SaveVersioned still omits associations on the write.
func PatchSupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierEditAccess(c, claims, id) {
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
	var req supplierPatchRequest
	if err := json.Unmarshal(raw, &req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var keys map[string]json.RawMessage
	_ = json.Unmarshal(raw, &keys)
	changed := make([]string, 0, len(keys))
	for k := range keys {
		changed = append(changed, k)
	}
	sort.Strings(changed)

	var supplier models.Supplier
	var beforeJSON []byte
	err = dbmodel.WithRetry(func() error {
		// Reloaded on every attempt so the patch lands on the latest state.
		supplier = models.Supplier{}
		if err := preloadSupplier(config.DB).First(&supplier, id).Error; err != nil {
			return err
		}
		current := supplier.Version
		beforeJSON = activity.Snapshot(&supplier)

		if supplier.SupplierType == models.SupplierTypeExternal && req.Status != nil && *req.Status != supplier.Status {
			return errExternalStatusLocked
		}
		if req.Status != nil && !staffMaySetStatus(supplier.Status, *req.Status) {
			return errStatusApprovalOnly
		}
		stored := supplier
		req.applyTo(&supplier)

		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := checkChangedSupplier(tx, &stored, &supplier); err != nil {
				return err
			}
			if err := dbmodel.SaveVersioned[models.Supplier](ctx, tx, supplierResource, &supplier, current, changed); err != nil {
				return err
			}
			// A supplier that signs in to the portal signs in with this email.
			return syncPortalLoginEmail(tx, &supplier)
		})
	})
	if failDuplicateSupplier(c, err) {
		return
	}
	if errors.Is(err, errInviteEmailInUse) {
		httpx.Fail(c, http.StatusConflict, "email_in_use", err.Error())
		return
	}
	if errors.Is(err, errExternalStatusLocked) || errors.Is(err, errStatusApprovalOnly) {
		httpx.Fail(c, http.StatusConflict, "status_locked", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, id, err))
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("supplier", supplier.ID, 0, "patch", dto.ToSupplierSummaryDTO(supplier))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: supplier.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &supplier, ChangedKeys: changed,
		OwnerID: supplier.OUId, OwnerGroupID: supplier.OUGid, RecordVersion: supplier.Version,
	})

	c.JSON(http.StatusOK, supplier)
}

// DeleteSupplier handles DELETE /api/v0.1/suppliers/:id. Soft-deletes the
// supplier and its three grids in one transaction (the same fix aa5cd2e made
// for factories, so no orphaned grid rows are left behind). An external
// supplier's portal login is soft-deleted with it and its refresh tokens
// revoked, so a deleted supplier can no longer sign in.
func DeleteSupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}
	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var deletedJSON []byte
	var deleted models.Supplier
	if err := preloadSupplier(config.DB).First(&deleted, id).Error; err == nil {
		deletedJSON = activity.Snapshot(&deleted)
	}

	err := dbmodel.WithRetry(func() error {
		var supplier models.Supplier
		if err := config.DB.Select("id", "version", "portal_user_id").First(&supplier, id).Error; err != nil {
			return err
		}
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := dbmodel.GuardDelete(ctx, tx, supplierResource, id, supplier.Version); err != nil {
				return err
			}
			// The version predicate makes a delete that raced an edit fail
			// instead of silently discarding that edit.
			res := tx.Where("version = ?", supplier.Version).Delete(&models.Supplier{}, id)
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return dbmodel.ErrStaleWrite
			}
			for _, model := range []any{
				&models.SupplierBusinessConfig{}, &models.SupplierCertification{}, &models.SupplierNomination{},
			} {
				if err := tx.Where("supplier_id = ?", id).Delete(model).Error; err != nil {
					return err
				}
			}
			if supplier.PortalUserID != nil {
				return deleteSupplierPortalUser(tx, *supplier.PortalUserID)
			}
			return nil
		})
	})
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, id, err))
		return
	}
	publishResourceChange("supplier", id, 0, "delete", nil)
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: id,
		Action: activity.ActionDelete, BeforeJSON: deletedJSON,
		OwnerID: deleted.OUId, OwnerGroupID: deleted.OUGid, RecordVersion: deleted.Version,
	})

	c.Status(http.StatusNoContent)
}

// deleteSupplierPortalUser soft-deletes an external supplier's login and
// revokes every refresh token it holds, inside the caller's transaction.
// An access token already issued stays valid until it expires, the same as
// for any other deleted account.
func deleteSupplierPortalUser(tx *gorm.DB, userID uint) error {
	var user models.User
	if err := tx.Select("id", "user_id").First(&user, userID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil
		}
		return err
	}
	if err := tx.Model(&models.RefreshToken{}).
		Where("user_id = ?", user.UserId.String()).
		Update("revoked", true).Error; err != nil {
		return err
	}
	return tx.Delete(&models.User{}, userID).Error
}

// supplierReviewRequest is POST /suppliers/:id/reject's body; approve sends
// none.
type supplierReviewRequest struct {
	Reason string `json:"reason"`
}

// ApproveSupplier handles POST /api/v0.1/suppliers/:id/approve: an external
// supplier's submitted application (31_supplier_add) becomes active, and the
// supplier is emailed their supplier ID. Needs supplier:approve.
func ApproveSupplier(c *gin.Context) {
	reviewSupplier(c, models.SupplierStatusActive)
}

// RejectSupplier handles POST /api/v0.1/suppliers/:id/reject {reason}: an
// external supplier's submitted application is sent back with the reason,
// and the supplier can edit it on the portal and submit again. Needs
// supplier:approve.
func RejectSupplier(c *gin.Context) {
	reviewSupplier(c, models.SupplierStatusRejected)
}

// reviewSupplier moves an external supplier's in-review application to
// status (active or rejected) with a versioned save, then logs it and emails
// the supplier.
func reviewSupplier(c *gin.Context, status string) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}

	var req supplierReviewRequest
	if status == models.SupplierStatusRejected {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
		req.Reason = strings.TrimSpace(req.Reason)
		if req.Reason == "" {
			httpx.Fail(c, http.StatusBadRequest, "reason_required", "a rejection reason is required")
			return
		}
	}

	var supplier models.Supplier
	var beforeJSON []byte
	// stateErr is a rule failure found inside the retry loop; it is answered
	// as a 409 of its own rather than through writeServiceError.
	var stateErr *supplierStateError
	err := dbmodel.WithRetry(func() error {
		supplier = models.Supplier{}
		if err := preloadSupplier(config.DB).First(&supplier, id).Error; err != nil {
			return err
		}
		if supplier.SupplierType != models.SupplierTypeExternal {
			stateErr = &supplierStateError{"not_external", "only external supplier applications are reviewed"}
			return nil
		}
		if supplier.Status != models.SupplierStatusAdd {
			stateErr = &supplierStateError{"not_in_review", "only a submitted (in review) application can be approved or rejected"}
			return nil
		}
		current := supplier.Version
		beforeJSON = activity.Snapshot(&supplier)

		now := time.Now()
		supplier.Status = status
		supplier.ReviewedAt = &now
		supplier.RejectionReason = req.Reason
		supplier.ChangeReason = req.Reason

		return config.DB.Transaction(func(tx *gorm.DB) error {
			return dbmodel.SaveVersioned[models.Supplier](ctx, tx, supplierResource, &supplier, current,
				[]string{"status", "reviewedAt", "rejectionReason"})
		})
	})
	if stateErr != nil {
		httpx.Fail(c, http.StatusConflict, stateErr.code, stateErr.message)
		return
	}
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, id, err))
		return
	}

	setMergedHeader(c, info)
	publishResourceChange("supplier", supplier.ID, 0, "patch", dto.ToSupplierSummaryDTO(supplier))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: supplier.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &supplier,
		ChangedKeys: []string{"status", "reviewedAt", "rejectionReason"},
		OwnerID:     supplier.OUId, OwnerGroupID: supplier.OUGid, RecordVersion: supplier.Version,
	})

	email, name, supplierID := supplier.Email, supplier.SupplierName, supplier.ID
	if status == models.SupplierStatusActive {
		sendMailAsync("supplier approved", func() error {
			return utils.SendSupplierApprovedEmail(email, name, supplierID, supplierLoginURL())
		})
	} else {
		sendMailAsync("supplier rejected", func() error {
			return utils.SendSupplierRejectedEmail(email, name, req.Reason)
		})
	}

	c.JSON(http.StatusOK, supplier)
}

// supplierStateError is a supplier workflow rule the request broke (wrong
// type or status for the action), answered as 409 with code.
type supplierStateError struct {
	code    string
	message string
}
