package controllers

import (
	"net/http"
	"strings"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/models"
	"backend2/utils"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// supplier_approval_controller.go is the approval trail the Supplier Details
// page drives:
//
//	internal: 31_supplier_add ─Audit─▶ 34_sent_for_approval ─CEO─▶ 32_active
//	external: 31_supplier_add ─Source accept (status stays 31, review
//	          stamped)─▶ ─Audit─▶ 34_sent_for_approval ─CEO─▶ 32_active
//	          (Source reject ─▶ 33_rejected with the comment; the supplier
//	          fixes it on the portal and resubmits to 31 again)
//
// Each step stamps who did it (name + role) and when, for the page's
// Supplier Activity.

// Roles allowed to take each step. ADMIN may stand in for any of them.
var (
	supplierSourceRoles   = []string{"Source", "ADMIN"}
	supplierCheckerRoles  = []string{"Audit", "ADMIN"}
	supplierApproverRoles = []string{"CEO", "ADMIN"}
)

func roleIn(role string, allowed []string) bool {
	for _, r := range allowed {
		if strings.EqualFold(strings.TrimSpace(role), r) {
			return true
		}
	}
	return false
}

// supplierSourceReviewRequest is POST /suppliers/:id/source-review's body.
type supplierSourceReviewRequest struct {
	// "accept" or "reject".
	Decision string `json:"decision"`
	// Optional on accept; required on reject (it is the reason the supplier
	// sees).
	Comment string `json:"comment"`
}

// SourceReviewSupplier handles POST /api/v0.1/suppliers/:id/source-review
// {decision, comment} (Source): a submitted external supplier is accepted
// (still Pending, now open to Audit) or rejected back to the supplier with
// the comment (33_supplier_rejected).
func SourceReviewSupplier(c *gin.Context) {
	var req supplierSourceReviewRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.Decision = strings.ToLower(strings.TrimSpace(req.Decision))
	req.Comment = strings.TrimSpace(req.Comment)
	accept := req.Decision == "accept"
	if !accept && req.Decision != "reject" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_decision", "decision must be accept or reject")
		return
	}
	if !accept && req.Comment == "" {
		httpx.Fail(c, http.StatusBadRequest, "comment_required", "a comment is required to reject")
		return
	}

	keys := []string{"status", "sourceReviewedByName", "sourceReviewedByRole", "sourceReviewedAt", "sourceComment"}
	if !accept {
		keys = append(keys, "status", "rejectionReason", "reviewedAt")
	}
	supplier, ok := advanceSupplierApproval(c, supplierSourceRoles, keys,
		func(s *models.Supplier, claims *authn.Claims, now time.Time) *supplierStateError {
			if s.SupplierType != models.SupplierTypeExternal {
				return &supplierStateError{"not_external", "only an external supplier is reviewed by Source"}
			}
			if s.Status != models.SupplierStatusAdd {
				return &supplierStateError{"wrong_status", "only a submitted (pending) supplier can be reviewed"}
			}
			if s.SourceReviewedAt != nil {
				return &supplierStateError{"already_reviewed", "Source has already accepted this supplier"}
			}
			s.SourceReviewedByName, s.SourceReviewedByRole, s.SourceReviewedAt = claims.Name, claims.Role, &now
			s.SourceComment = req.Comment
			if accept {
				s.Status = models.SupplierStatusSourceVerified
			} else {
				s.Status = models.SupplierStatusRejected
				s.RejectionReason = req.Comment
				s.ReviewedAt = &now
			}
			return nil
		})
	if !ok {
		return
	}
	if !accept {
		email, name, reason := supplier.Email, supplier.SupplierName, req.Comment
		sendMailAsync("supplier rejected", func() error {
			return utils.SendSupplierRejectedEmail(email, name, reason)
		})
	}
	c.JSON(http.StatusOK, supplier)
}

// SendSupplierForApproval handles POST /api/v0.1/suppliers/:id/send-for-approval
// (Audit): a pending internal supplier, or an external one Source accepted,
// becomes 34_supplier_sent_for_approval.
func SendSupplierForApproval(c *gin.Context) {
	keys := []string{"status", "checkedByName", "checkedByRole", "checkedAt"}
	supplier, ok := advanceSupplierApproval(c, supplierCheckerRoles, keys,
		func(s *models.Supplier, claims *authn.Claims, now time.Time) *supplierStateError {
			if s.SupplierType == models.SupplierTypeExternal {
				if s.Status != models.SupplierStatusSourceVerified {
					return &supplierStateError{"wrong_status", "an external supplier must be verified by Source first"}
				}
			} else if s.Status != models.SupplierStatusAdd {
				return &supplierStateError{"wrong_status", "only a pending internal supplier can be sent for approval"}
			}
			s.Status = models.SupplierStatusSentForApproval
			s.CheckedByName, s.CheckedByRole, s.CheckedAt = claims.Name, claims.Role, &now
			return nil
		})
	if ok {
		c.JSON(http.StatusOK, supplier)
	}
}

// FinalApproveSupplier handles POST /api/v0.1/suppliers/:id/final-approve
// (CEO): a supplier sent for approval becomes 32_supplier_active. A supplier
// with a portal login (every external one) is then emailed its supplier ID
// and a sign-in link; an internal one is invited to the portal ("Set your
// password", supplier_portal_invite.go).
func FinalApproveSupplier(c *gin.Context) {
	keys := []string{"status", "approvedByName", "approvedByRole", "approvedAt", "reviewedAt"}
	supplier, ok := advanceSupplierApproval(c, supplierApproverRoles, keys,
		func(s *models.Supplier, claims *authn.Claims, now time.Time) *supplierStateError {
			if s.Status != models.SupplierStatusSentForApproval {
				return &supplierStateError{"wrong_status", "only a supplier sent for approval can be approved"}
			}
			s.Status = models.SupplierStatusActive
			s.ApprovedByName, s.ApprovedByRole, s.ApprovedAt = claims.Name, claims.Role, &now
			s.ReviewedAt = &now
			return nil
		})
	if !ok {
		return
	}
	switch {
	case supplier.SupplierType == models.SupplierTypeExternal || supplier.PortalUserID != nil:
		// It already has a login: tell it to sign in.
		email, name, supplierID := supplier.Email, supplier.SupplierName, supplier.ID
		sendMailAsync("supplier approved", func() error {
			return utils.SendSupplierApprovedEmail(email, name, supplierID, supplierLoginURL())
		})
	default:
		// An internal supplier gets its portal login now ("Set your password").
		inviteApprovedInternalSupplier(&supplier)
	}
	c.JSON(http.StatusOK, supplier)
}

// advanceSupplierApproval checks the caller's role, then runs apply (which
// validates the supplier's current state and moves it on) inside a
// versioned save, and logs and broadcasts the change like reviewSupplier
// does. It answers errors itself; ok is false when it did.
func advanceSupplierApproval(c *gin.Context, allowedRoles, changedKeys []string,
	apply func(s *models.Supplier, claims *authn.Claims, now time.Time) *supplierStateError,
) (models.Supplier, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return models.Supplier{}, false
	}
	if !roleIn(claims.Role, allowedRoles) {
		httpx.Fail(c, http.StatusForbidden, "forbidden_role",
			"your role ("+claims.Role+") can't take this approval step")
		return models.Supplier{}, false
	}
	id, ok := parseIDParam(c)
	if !ok {
		return models.Supplier{}, false
	}
	if !requireSupplierAccess(c, claims, id) {
		return models.Supplier{}, false
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return models.Supplier{}, false
	}

	var supplier models.Supplier
	var beforeJSON []byte
	var stateErr *supplierStateError
	err := dbmodel.WithRetry(func() error {
		supplier = models.Supplier{}
		if err := preloadSupplier(config.DB).First(&supplier, id).Error; err != nil {
			return err
		}
		current := supplier.Version
		beforeJSON = activity.Snapshot(&supplier)

		if stateErr = apply(&supplier, claims, time.Now()); stateErr != nil {
			return nil
		}
		supplier.UpdatedByName, supplier.UpdatedByRole = claims.Name, claims.Role

		return config.DB.Transaction(func(tx *gorm.DB) error {
			return dbmodel.SaveVersioned[models.Supplier](ctx, tx, supplierResource, &supplier, current, changedKeys)
		})
	})
	if stateErr != nil {
		httpx.Fail(c, http.StatusConflict, stateErr.code, stateErr.message)
		return models.Supplier{}, false
	}
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, id, err))
		return models.Supplier{}, false
	}

	setMergedHeader(c, info)
	publishResourceChange("supplier", supplier.ID, 0, "patch", dto.ToSupplierSummaryDTO(supplier))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: supplier.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &supplier,
		ChangedKeys: changedKeys,
		OwnerID:     supplier.OUId, OwnerGroupID: supplier.OUGid, RecordVersion: supplier.Version,
	})

	fillSupplierCreator(&supplier)
	return supplier, true
}
