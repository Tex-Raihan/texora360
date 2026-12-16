package controllers

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// supplier_business_change_controller.go lets an approved supplier keep its
// own Business Configuration up to date from the portal Profile. Each add,
// edit or delete is a SupplierBusinessConfigChange that goes
// Source -> Audit -> CEO; only the CEO's approval writes the live row, so
// bid invitations and System Suggest Suppliers (internal/sourcing) keep
// matching the last approved rows until then. Any step may reject, with a
// reason the supplier sees.

// businessChangeActivity is the activity log action of every change step.
const businessChangeActivity = "business_config_change"

// roleSource is the role a supplier's Business Configuration change waits
// on first.
const roleSource = "Source"

// businessChangeRequest is POST /supplier-portal/me/business-config-changes'
// body. ConfigID names the live row an edit or delete is about.
type businessChangeRequest struct {
	Action             string `json:"action"`
	ConfigID           *uint  `json:"configId"`
	ItemCategory       string `json:"itemCategory"`
	ItemSubCategory    string `json:"itemSubCategory"`
	ItemType           string `json:"itemType"`
	ItemName           string `json:"itemName"`
	MonthlyCapacityQty int    `json:"monthlyCapacityQty"`
	Unit               string `json:"unit"`
}

// businessChangeReview is POST /suppliers/:id/business-config-changes/review's
// body.
type businessChangeReview struct {
	IDs []uint `json:"ids"`
	// "approve" or "reject".
	Decision string `json:"decision"`
	// Required on reject: the reason the supplier sees.
	Comment string `json:"comment"`
}

// businessChangeLabel names a change's item for messages: "Woven Fabric –
// 1,000,000 Yard".
func businessChangeLabel(ch *models.SupplierBusinessConfigChange) string {
	label := strings.TrimSpace(ch.ItemName)
	if label == "" {
		label = strings.TrimSpace(ch.ItemSubCategory)
	}
	if ch.MonthlyCapacityQty > 0 {
		label += " – " + noticeQty(float64(ch.MonthlyCapacityQty))
		if ch.Unit != "" {
			label += " " + ch.Unit
		}
	}
	return label
}

// businessChangeVerb is what a change does, for messages.
func businessChangeVerb(action string) string {
	switch action {
	case models.BusinessChangeAdd:
		return "add"
	case models.BusinessChangeDelete:
		return "remove"
	}
	return "change"
}

// businessChangeNextRole is the role a change in status waits on.
func businessChangeNextRole(status string) string {
	switch status {
	case models.BusinessChangePendingSource:
		return roleSource
	case models.BusinessChangePendingAudit:
		return roleAudit
	case models.BusinessChangePendingCeo:
		return roleCEO
	}
	return ""
}

// businessChangeStageRoles is who may act on a change in status, and what
// approving it records.
func businessChangeStage(status string) (roles []string, next, step string) {
	switch status {
	case models.BusinessChangePendingSource:
		return supplierSourceRoles, models.BusinessChangePendingAudit, models.BusinessStepSourceApproved
	case models.BusinessChangePendingAudit:
		return supplierCheckerRoles, models.BusinessChangePendingCeo, models.BusinessStepAuditApproved
	case models.BusinessChangePendingCeo:
		return supplierApproverRoles, models.BusinessChangeApproved, models.BusinessStepCeoApproved
	}
	return nil, "", ""
}

// notifyBusinessChange tells the role a supplier's change now waits on.
func notifyBusinessChange(s *models.Supplier, ch *models.SupplierBusinessConfigChange, byName string) {
	role := businessChangeNextRole(ch.Status)
	if role == "" {
		return
	}
	notifyRole(role, gin.H{
		"kind": "supplier.business_change",
		"message": fmt.Sprintf("%s asks to %s %s in its business configuration%s",
			s.SupplierName, businessChangeVerb(ch.Action), businessChangeLabel(ch), by(byName)),
		"supplierId": s.ID,
		"changeId":   ch.ID,
		"status":     ch.Status,
	})
}

// logBusinessChange records one change step on the supplier's activity
// feed.
func logBusinessChange(c *gin.Context, s *models.Supplier, message string, changes []models.SupplierBusinessConfigChange) {
	ids := make([]uint, len(changes))
	for i := range changes {
		ids[i] = changes[i].ID
	}
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: s.ID, EntityLabel: s.SupplierName,
		Action: businessChangeActivity, After: changes,
		OwnerID: s.OUId, OwnerGroupID: s.OUGid,
		Message:  message,
		Metadata: map[string]any{"businessConfigChangeIds": ids},
	})
}

// loadBusinessChanges is every change of supplierID, newest first, steps
// in order.
func loadBusinessChanges(db *gorm.DB, supplierID uint) ([]models.SupplierBusinessConfigChange, error) {
	changes := []models.SupplierBusinessConfigChange{}
	err := db.Preload("Steps", func(q *gorm.DB) *gorm.DB { return q.Order("at ASC, id ASC") }).
		Where("supplier_id = ?", supplierID).Order("id DESC").Limit(500).Find(&changes).Error
	return changes, err
}

// newBusinessStep is a trail step taken by claims now.
func newBusinessStep(ch *models.SupplierBusinessConfigChange, action, from, comment string,
	claims *authn.Claims, now time.Time) models.SupplierBusinessConfigChangeStep {
	step := models.SupplierBusinessConfigChangeStep{
		ChangeID: ch.ID, Action: action, FromStatus: from, ToStatus: ch.Status,
		Comment: comment, ByName: claims.Name, ByRole: claims.Role, At: now,
	}
	step.SetOrigin(ch.GetOrigin())
	step.CreatedByName, step.CreatedByRole = claims.Name, claims.Role
	return step
}

// loadActivePortalSupplier is the caller's own supplier, which must be
// approved: an application still in progress edits its grid on Commercial
// Information instead.
func loadActivePortalSupplier(c *gin.Context) (*authn.Claims, models.Supplier, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, models.Supplier{}, false
	}
	supplier, err := loadMySupplier(claims)
	if err != nil {
		writeServiceError(c, err)
		return nil, models.Supplier{}, false
	}
	if supplier.Status != models.SupplierStatusActive {
		httpx.Fail(c, http.StatusConflict, "supplier_not_active",
			"business configuration changes are requested once the supplier is approved")
		return nil, models.Supplier{}, false
	}
	return claims, supplier, true
}

// GetMyBusinessConfigChanges handles GET
// /api/v0.1/supplier-portal/me/business-config-changes: the caller's
// changes, newest first, each with its trail.
func GetMyBusinessConfigChanges(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	supplier, err := loadMySupplier(claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	changes, err := loadBusinessChanges(config.DB, supplier.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, changes)
}

// PostMyBusinessConfigChange handles POST
// /api/v0.1/supplier-portal/me/business-config-changes: the caller asks to
// add, edit or delete one row. It waits on Source; an open change of the
// same row is withdrawn in its favour.
func PostMyBusinessConfigChange(c *gin.Context) {
	var req businessChangeRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	claims, supplier, ok := loadActivePortalSupplier(c)
	if !ok {
		return
	}

	ch := models.SupplierBusinessConfigChange{
		SupplierID:         supplier.ID,
		Action:             strings.ToLower(strings.TrimSpace(req.Action)),
		ItemCategory:       strings.TrimSpace(req.ItemCategory),
		ItemSubCategory:    strings.TrimSpace(req.ItemSubCategory),
		ItemType:           strings.TrimSpace(req.ItemType),
		ItemName:           strings.TrimSpace(req.ItemName),
		MonthlyCapacityQty: req.MonthlyCapacityQty,
		Unit:               strings.TrimSpace(req.Unit),
		Status:             models.BusinessChangePendingSource,
	}
	switch ch.Action {
	case models.BusinessChangeAdd, models.BusinessChangeEdit, models.BusinessChangeDelete:
	default:
		httpx.Fail(c, http.StatusBadRequest, "invalid_action", "action must be add, edit or delete")
		return
	}

	// The live row an edit or delete is about.
	var live *models.SupplierBusinessConfig
	if ch.Action != models.BusinessChangeAdd {
		if req.ConfigID == nil {
			httpx.Fail(c, http.StatusBadRequest, "config_required", "configId is required to edit or delete a row")
			return
		}
		for i := range supplier.BusinessConfigs {
			if supplier.BusinessConfigs[i].ID == *req.ConfigID {
				live = &supplier.BusinessConfigs[i]
			}
		}
		if live == nil {
			httpx.Fail(c, http.StatusNotFound, "config_not_found", "that business configuration row was not found")
			return
		}
		id := live.ID
		ch.ConfigID = &id
		before, _ := json.Marshal(live)
		ch.Before = datatypes.JSON(before)
	}
	if ch.Action == models.BusinessChangeDelete {
		ch.ItemCategory, ch.ItemSubCategory, ch.ItemType = live.ItemCategory, live.ItemSubCategory, live.ItemType
		ch.ItemName, ch.MonthlyCapacityQty, ch.Unit = live.ItemName, live.MonthlyCapacityQty, live.Unit
	} else {
		if ch.ItemCategory == "" || ch.ItemSubCategory == "" {
			httpx.Fail(c, http.StatusBadRequest, "incomplete_row", "pick an item category and sub-category")
			return
		}
		if ch.ItemName == "" {
			ch.ItemName = ch.ItemSubCategory
		}
		if ch.MonthlyCapacityQty < 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_capacity", "monthly capacity can't be negative")
			return
		}
	}

	open, err := openBusinessChanges(config.DB, supplier.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if code, msg := checkBusinessChange(&supplier, open, &ch); code != "" {
		httpx.Fail(c, http.StatusConflict, code, msg)
		return
	}

	now := time.Now()
	ch.SetOrigin(supplier.GetOrigin())
	ch.CreatedByName, ch.CreatedByRole = claims.Name, claims.Role
	ch.UpdatedByName, ch.UpdatedByRole = claims.Name, claims.Role
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		// An open change of the same row gives way to this one.
		if ch.ConfigID != nil {
			for i := range open {
				old := &open[i]
				if old.ConfigID == nil || *old.ConfigID != *ch.ConfigID {
					continue
				}
				if err := withdrawBusinessChange(tx, old, models.BusinessChangeWithdrawn, models.BusinessStepWithdrawn,
					"replaced by a newer request", claims, now); err != nil {
					return err
				}
			}
		}
		if err := tx.Create(&ch).Error; err != nil {
			return err
		}
		step := newBusinessStep(&ch, models.BusinessStepRequested, "", "", claims, now)
		if err := tx.Create(&step).Error; err != nil {
			return err
		}
		ch.Steps = []models.SupplierBusinessConfigChangeStep{step}
		return nil
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}

	notifyBusinessChange(&supplier, &ch, claims.Name)
	logBusinessChange(c, &supplier, fmt.Sprintf("%s asked to %s %s in the business configuration",
		claims.Name, businessChangeVerb(ch.Action), businessChangeLabel(&ch)),
		[]models.SupplierBusinessConfigChange{ch})
	c.JSON(http.StatusCreated, ch)
}

// openBusinessChanges is supplierID's changes still waiting on an approver.
func openBusinessChanges(db *gorm.DB, supplierID uint) ([]models.SupplierBusinessConfigChange, error) {
	var open []models.SupplierBusinessConfigChange
	err := db.Where("supplier_id = ? AND status IN ?", supplierID, models.BusinessChangeOpenStatuses).
		Order("id ASC").Find(&open).Error
	return open, err
}

// checkBusinessChange refuses a change that would list an item twice — among
// the live rows and the other open adds and edits — or remove the
// supplier's last row. It returns an error code and message, or "".
func checkBusinessChange(s *models.Supplier, open []models.SupplierBusinessConfigChange,
	ch *models.SupplierBusinessConfigChange) (string, string) {
	sameRow := func(id *uint) bool { return ch.ConfigID != nil && id != nil && *id == *ch.ConfigID }

	if ch.Action == models.BusinessChangeDelete {
		remaining := len(s.BusinessConfigs) - 1
		for i := range open {
			if open[i].Action == models.BusinessChangeDelete && !sameRow(open[i].ConfigID) {
				remaining--
			}
		}
		if remaining < 1 {
			return "last_row", "at least one business configuration row must remain"
		}
		return "", ""
	}

	proposed := businessChangeRow(ch)
	for i := range s.BusinessConfigs {
		r := &s.BusinessConfigs[i]
		id := r.ID
		if sameRow(&id) {
			continue
		}
		if models.BusinessConfigsOverlap(&proposed, r) {
			return "duplicate_business_config", fmt.Sprintf(
				"%s is already in your business configuration (%s)", businessChangeLabel(ch), r.ItemName)
		}
	}
	for i := range open {
		o := &open[i]
		if o.Action == models.BusinessChangeDelete || sameRow(o.ConfigID) {
			continue
		}
		other := businessChangeRow(o)
		if models.BusinessConfigsOverlap(&proposed, &other) {
			return "duplicate_business_config", fmt.Sprintf(
				"%s is already waiting for approval (%s)", businessChangeLabel(ch), o.ItemName)
		}
	}
	return "", ""
}

// businessChangeRow is the row a change proposes, for overlap checks.
func businessChangeRow(ch *models.SupplierBusinessConfigChange) models.SupplierBusinessConfig {
	return models.SupplierBusinessConfig{
		ItemCategory: ch.ItemCategory, ItemSubCategory: ch.ItemSubCategory,
		ItemType: ch.ItemType, ItemName: ch.ItemName,
	}
}

// withdrawBusinessChange closes ch as status (withdrawn or dismissed),
// recording step.
func withdrawBusinessChange(tx *gorm.DB, ch *models.SupplierBusinessConfigChange, status, stepAction, comment string,
	claims *authn.Claims, now time.Time) error {
	from := ch.Status
	ch.Status = status
	ch.UpdatedByName, ch.UpdatedByRole = claims.Name, claims.Role
	if err := tx.Model(ch).Select("status", "updated_by_name", "updated_by_role", "updated_at").Updates(ch).Error; err != nil {
		return err
	}
	step := newBusinessStep(ch, stepAction, from, comment, claims, now)
	return tx.Create(&step).Error
}

// DeleteMyBusinessConfigChange handles DELETE
// /api/v0.1/supplier-portal/me/business-config-changes/:id: the caller
// withdraws a change Source hasn't acted on yet, or hides a rejected one.
func DeleteMyBusinessConfigChange(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	supplier, err := loadMySupplier(claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	var ch models.SupplierBusinessConfigChange
	if err := config.DB.Where("id = ? AND supplier_id = ?", id, supplier.ID).First(&ch).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var status, step string
	switch ch.Status {
	case models.BusinessChangePendingSource:
		status, step = models.BusinessChangeWithdrawn, models.BusinessStepWithdrawn
	case models.BusinessChangeRejected:
		status, step = models.BusinessChangeDismissed, models.BusinessStepDismissed
	default:
		httpx.Fail(c, http.StatusConflict, "wrong_status",
			"only a change Source hasn't reviewed yet can be withdrawn, or a rejected one dismissed")
		return
	}
	if err := config.DB.Transaction(func(tx *gorm.DB) error {
		return withdrawBusinessChange(tx, &ch, status, step, "", claims, time.Now())
	}); err != nil {
		writeServiceError(c, err)
		return
	}
	if status == models.BusinessChangeWithdrawn {
		logBusinessChange(c, &supplier, fmt.Sprintf("%s withdrew the request to %s %s",
			claims.Name, businessChangeVerb(ch.Action), businessChangeLabel(&ch)),
			[]models.SupplierBusinessConfigChange{ch})
	}
	c.JSON(http.StatusOK, ch)
}

// GetSupplierBusinessConfigChanges handles GET
// /api/v0.1/suppliers/:id/business-config-changes: every change of the
// supplier, newest first, each with its trail.
func GetSupplierBusinessConfigChanges(c *gin.Context) {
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
	changes, err := loadBusinessChanges(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, changes)
}

// errBusinessReview carries a review refusal out of the transaction.
type errBusinessReview struct {
	status  int
	code    string
	message string
}

func (e *errBusinessReview) Error() string { return e.message }

// ReviewSupplierBusinessConfigChanges handles POST
// /api/v0.1/suppliers/:id/business-config-changes/review {ids, decision,
// comment}: Source, Audit or CEO approves or rejects the changes waiting on
// their step (ADMIN may take any step). The CEO's approval writes the live
// rows. Either every change named moves, or none does.
func ReviewSupplierBusinessConfigChanges(c *gin.Context) {
	var req businessChangeReview
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.Decision = strings.ToLower(strings.TrimSpace(req.Decision))
	req.Comment = strings.TrimSpace(req.Comment)
	approve := req.Decision == "approve"
	if !approve && req.Decision != "reject" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_decision", "decision must be approve or reject")
		return
	}
	if !approve && req.Comment == "" {
		httpx.Fail(c, http.StatusBadRequest, "comment_required", "a reason is required to reject")
		return
	}
	if len(req.IDs) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "ids_required", "name at least one change")
		return
	}

	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	if !roleIn(claims.Role, supplierSourceRoles) && !roleIn(claims.Role, supplierCheckerRoles) &&
		!roleIn(claims.Role, supplierApproverRoles) {
		httpx.Fail(c, http.StatusForbidden, "forbidden_role",
			"your role ("+claims.Role+") can't review business configuration changes")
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
	if err := config.DB.First(&supplier, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	now := time.Now()
	var changes []models.SupplierBusinessConfigChange
	applied := false
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		changes = nil
		if err := tx.Where("supplier_id = ? AND id IN ?", id, req.IDs).Order("id ASC").Find(&changes).Error; err != nil {
			return err
		}
		if len(changes) != len(uniqueIDs(req.IDs)) {
			return &errBusinessReview{http.StatusNotFound, "change_not_found", "a change named was not found"}
		}
		for i := range changes {
			ch := &changes[i]
			roles, next, stepAction := businessChangeStage(ch.Status)
			if roles == nil {
				return &errBusinessReview{http.StatusConflict, "wrong_status",
					"change #" + strconv.FormatUint(uint64(ch.ID), 10) + " is no longer waiting for approval"}
			}
			if !roleIn(claims.Role, roles) {
				return &errBusinessReview{http.StatusConflict, "wrong_step",
					"change #" + strconv.FormatUint(uint64(ch.ID), 10) + " is waiting on " + businessChangeNextRole(ch.Status)}
			}
			from := ch.Status
			if approve {
				ch.Status = next
				if next == models.BusinessChangeApproved {
					if err := applyBusinessChange(tx, &supplier, ch, claims); err != nil {
						return err
					}
					ch.DecidedAt = &now
					applied = true
				}
			} else {
				ch.Status, stepAction = models.BusinessChangeRejected, models.BusinessStepRejected
				ch.RejectionReason, ch.DecidedAt = req.Comment, &now
			}
			ch.UpdatedByName, ch.UpdatedByRole = claims.Name, claims.Role
			if err := tx.Model(ch).Select("status", "rejection_reason", "decided_at",
				"updated_by_name", "updated_by_role", "updated_at").Updates(ch).Error; err != nil {
				return err
			}
			step := newBusinessStep(ch, stepAction, from, req.Comment, claims, now)
			if err := tx.Create(&step).Error; err != nil {
				return err
			}
		}
		if !applied {
			return nil
		}
		// What the CEO approved must still be a valid grid.
		var rows []models.SupplierBusinessConfig
		if err := tx.Where("supplier_id = ?", id).Find(&rows).Error; err != nil {
			return err
		}
		if len(rows) == 0 {
			return &errBusinessReview{http.StatusConflict, "last_row", "at least one business configuration row must remain"}
		}
		if err := models.ValidateBusinessConfigs(rows); err != nil {
			return &errBusinessReview{http.StatusConflict, "duplicate_business_config", err.Error()}
		}
		return nil
	})
	var refusal *errBusinessReview
	if errors.As(err, &refusal) {
		httpx.Fail(c, refusal.status, refusal.code, refusal.message)
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}

	for i := range changes {
		notifyBusinessChange(&supplier, &changes[i], claims.Name)
	}
	verb := "rejected"
	if approve {
		verb = "approved"
	}
	labels := make([]string, len(changes))
	for i := range changes {
		labels[i] = businessChangeVerb(changes[i].Action) + " " + businessChangeLabel(&changes[i])
	}
	message := fmt.Sprintf("%s (%s) %s the business configuration request to %s", claims.Name, claims.Role, verb,
		strings.Join(labels, "; "))
	if !approve {
		message += ": " + req.Comment
	}
	logBusinessChange(c, &supplier, message, changes)
	if applied {
		var fresh models.Supplier
		if err := preloadSupplier(config.DB).First(&fresh, id).Error; err == nil {
			publishResourceChange("supplier", fresh.ID, 0, "patch", dto.ToSupplierSummaryDTO(fresh))
		}
	}

	out, err := loadBusinessChanges(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// applyBusinessChange writes an approved change to the live rows: an add
// creates a row, an edit updates its row in place (or creates it again, if
// staff removed it meanwhile), and a delete removes its row (if still
// there).
func applyBusinessChange(tx *gorm.DB, s *models.Supplier, ch *models.SupplierBusinessConfigChange, claims *authn.Claims) error {
	row := models.SupplierBusinessConfig{
		SupplierID: s.ID, ItemCategory: ch.ItemCategory, ItemSubCategory: ch.ItemSubCategory,
		ItemType: ch.ItemType, ItemName: ch.ItemName, MonthlyCapacityQty: ch.MonthlyCapacityQty, Unit: ch.Unit,
	}
	var existing *models.SupplierBusinessConfig
	if ch.ConfigID != nil {
		var found models.SupplierBusinessConfig
		err := tx.Where("id = ? AND supplier_id = ?", *ch.ConfigID, s.ID).First(&found).Error
		switch {
		case err == nil:
			existing = &found
		case !errors.Is(err, gorm.ErrRecordNotFound):
			return err
		}
	}

	switch ch.Action {
	case models.BusinessChangeDelete:
		if existing == nil {
			return nil
		}
		return tx.Delete(existing).Error
	case models.BusinessChangeEdit:
		if existing != nil {
			row.BaseModel = existing.BaseModel
			row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
			return tx.Model(&row).Select(businessConfigColumns).Updates(&row).Error
		}
	}
	row.SetOrigin(s.GetOrigin())
	row.CreatedByName, row.CreatedByRole = ch.CreatedByName, ch.CreatedByRole
	row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
	if err := tx.Create(&row).Error; err != nil {
		return err
	}
	if ch.Action == models.BusinessChangeAdd || existing == nil {
		id := row.ID
		ch.ConfigID = &id
		return tx.Model(ch).Select("config_id").Updates(ch).Error
	}
	return nil
}
