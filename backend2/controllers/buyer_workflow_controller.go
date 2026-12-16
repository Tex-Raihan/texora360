package controllers

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// buyer_workflow_controller.go: buyer status changes (models/buyer_status.go).
// There is no approval step: anyone who may edit the buyer (buyer:write and
// access to its group) activates or deactivates it.
//
//	activate    Draft or Inactive -> Active   minimum setup complete
//	deactivate  Active -> Inactive            reason required

// buyerStatusRequest is the optional body of a status change.
type buyerStatusRequest struct {
	// Reason: required to deactivate.
	Reason string `json:"reason"`
}

// buyerStateError is a status change refused because of the buyer's state
// (409).
type buyerStateError struct {
	status  int
	code    string
	message string
}

func (e *buyerStateError) Error() string { return e.message }

func illegalBuyerStep(b *models.Buyer, step string) error {
	return &buyerStateError{http.StatusConflict, "illegal_transition",
		"this buyer is " + models.BuyerStatusLabel(b.Status) + " and can't be " + step}
}

// buyerStep is one status change: it checks b's state and moves it on. db
// is the step's transaction.
type buyerStep func(db *gorm.DB, b *models.Buyer, claims *authn.Claims, req *buyerStatusRequest, now time.Time) error

// buyerWorkflowKeys are the fields a status change may set: its versioned
// save names them, so it merges with a concurrent edit of the form.
var buyerWorkflowKeys = []string{"status", "inactiveReason", "deactivatedByName", "deactivatedAt"}

// advanceBuyer runs one status change as a versioned save, then logs it,
// broadcasts it and answers with the buyer detail.
func advanceBuyer(c *gin.Context, step buyerStep) {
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
	var req buyerStatusRequest
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}

	var beforeJSON []byte
	err := dbmodel.WithRetry(func() error {
		buyer, err := loadBuyerDetail(config.DB, id)
		if err != nil {
			return err
		}
		current := buyer.Version
		beforeJSON = activity.Snapshot(&buyer)
		buyer.Status = models.NormalizeBuyerStatus(buyer.Status)
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := step(tx, &buyer, claims, &req, time.Now()); err != nil {
				return err
			}
			buyer.UpdatedByName, buyer.UpdatedByRole = claims.Name, claims.Role
			return dbmodel.SaveVersioned[models.Buyer](ctx, tx, buyerResource, &buyer, current, buyerWorkflowKeys)
		})
	})
	var stateErr *buyerStateError
	if errors.As(err, &stateErr) {
		httpx.Fail(c, stateErr.status, stateErr.code, stateErr.message)
		return
	}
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
		EntityType: buyerResource, EntityID: updated.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &updated, ChangedKeys: buyerWorkflowKeys,
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, updated))
}

// ActivateBuyer handles POST /api/v0.1/buyers/:id/activate: Draft or
// Inactive -> Active (the form's "Add Now"). It is refused with the missing
// items as a 422 field list while the minimum setup is incomplete.
func ActivateBuyer(c *gin.Context) {
	advanceBuyer(c, func(db *gorm.DB, b *models.Buyer, _ *authn.Claims, _ *buyerStatusRequest, _ time.Time) error {
		if !models.CanBuyerTransition(b.Status, models.BuyerStatusActive) {
			return illegalBuyerStep(b, "activated")
		}
		if err := buyerSetup(db, b).MissingError(); err != nil {
			return err
		}
		b.Status = models.BuyerStatusActive
		b.InactiveReason, b.DeactivatedByName, b.DeactivatedAt = "", "", nil
		return nil
	})
}

// DeactivateBuyer handles POST /api/v0.1/buyers/:id/deactivate {reason}:
// Active -> Inactive. An inactive buyer is no longer selectable.
func DeactivateBuyer(c *gin.Context) {
	advanceBuyer(c, func(_ *gorm.DB, b *models.Buyer, claims *authn.Claims, req *buyerStatusRequest, now time.Time) error {
		if !models.CanBuyerTransition(b.Status, models.BuyerStatusInactive) {
			return illegalBuyerStep(b, "deactivated")
		}
		reason := strings.TrimSpace(req.Reason)
		if reason == "" {
			return &models.ValidationErrors{Errors: []models.FieldValidationError{{
				Field: "reason", Tag: "required", Message: "a reason is required to deactivate a buyer",
			}}}
		}
		b.Status = models.BuyerStatusInactive
		b.InactiveReason, b.DeactivatedByName, b.DeactivatedAt = reason, claims.Name, &now
		return nil
	})
}
