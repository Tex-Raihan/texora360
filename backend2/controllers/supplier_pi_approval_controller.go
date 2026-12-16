package controllers

import (
	"net/http"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// The approval of suppliers' PIs (models/supplier_pi.go): Audit first, then
// the CEO. Either can return one with a reason; it is then corrected by who
// made it and starts over at Audit.
//
//	GET  /supplier-pis/approvals          the PIs waiting for the caller, oldest first
//	POST /supplier-pis/:id/audit/approve  {revision, comment?}: on to the CEO
//	POST /supplier-pis/:id/audit/return   {revision, comment}
//	POST /supplier-pis/:id/ceo/approve    {revision, comment?}: approved
//	POST /supplier-pis/:id/ceo/return     {revision, comment}
//
// revision is the PI's as the caller saw it: a PI that was corrected since is
// a 409.

func mountPiApproval(protected gin.IRoutes) {
	protected.GET("/supplier-pis/approvals", GetPiApprovals)
	for _, d := range piDecisions {
		protected.POST("/supplier-pis/:id/"+d.path, rbac.RequirePermission(rbac.Cache, d.permission),
			func(c *gin.Context) { decidePi(c, d) })
	}
}

// A PI's status, as staff see it.
const (
	staffPiPendingAudit = "Pending Audit"
	staffPiPendingCEO   = "Pending CEO"
	staffPiApproved     = "Approved"
	staffPiReturned     = "Returned"
)

func staffPiStatus(status string) string {
	switch status {
	case models.SupplierPIStatusSubmitted:
		return staffPiPendingAudit
	case models.SupplierPIStatusPendingCEO:
		return staffPiPendingCEO
	case models.SupplierPIStatusApproved:
		return staffPiApproved
	case models.SupplierPIStatusReturned:
		return staffPiReturned
	}
	return portalPiDraft
}

// piDecision is one of the four things an approver can do: it takes a PI from
// one status to another.
type piDecision struct {
	path, permission string
	from, to         string
	action           string
}

var piDecisions = []piDecision{
	{"audit/approve", rbac.PermPiAuditApprove, models.SupplierPIStatusSubmitted, models.SupplierPIStatusPendingCEO, models.SupplierPIActionAuditApprove},
	{"audit/return", rbac.PermPiAuditReturn, models.SupplierPIStatusSubmitted, models.SupplierPIStatusReturned, models.SupplierPIActionAuditReturn},
	{"ceo/approve", rbac.PermPiCeoApprove, models.SupplierPIStatusPendingCEO, models.SupplierPIStatusApproved, models.SupplierPIActionCeoApprove},
	{"ceo/return", rbac.PermPiCeoReturn, models.SupplierPIStatusPendingCEO, models.SupplierPIStatusReturned, models.SupplierPIActionCeoReturn},
}

// supplierPiReview is what staff see of a PI besides the PI.
type supplierPiReview struct {
	Revision int `json:"revision"`
	// Steps is its history, oldest first.
	Steps []models.SupplierPIStep `json:"steps"`
	// ApprovePath and ReturnPath are the caller's decisions, to POST to
	// /supplier-pis/:id/<path>; "" when not the caller's to take now.
	ApprovePath string `json:"approvePath"`
	ReturnPath  string `json:"returnPath"`
	// CanCorrect: returned, and entered by staff (PUT /supplier-pis/:id).
	CanCorrect bool `json:"canCorrect"`
}

// writeStaffPi answers pi as staff see it.
func writeStaffPi(c *gin.Context, status int, pi models.SupplierPI) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	out, err := staffPiView(config.DB, claims.Role, pi)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(status, out)
}

func staffPiView(db *gorm.DB, role string, pi models.SupplierPI) (supplierPiJSON, error) {
	out, err := supplierPiView(db, pi)
	if err != nil {
		return out, err
	}
	out.Status = staffPiStatus(pi.Status)
	review := &supplierPiReview{Revision: pi.Revision, Steps: []models.SupplierPIStep{},
		CanCorrect: pi.Status == models.SupplierPIStatusReturned && pi.ReceivedVia != ""}
	out.supplierPiReview = review
	if err := db.Where("supplier_pi_id = ?", pi.ID).Order("id").Find(&review.Steps).Error; err != nil {
		return out, err
	}
	if n := len(review.Steps); n > 0 && pi.Status == models.SupplierPIStatusReturned {
		out.ReturnReason = review.Steps[n-1].Comment
	}
	for _, d := range piDecisions {
		if d.from != pi.Status || rbac.Cache == nil || !rbac.Cache.Has(role, d.permission) {
			continue
		}
		if d.to == models.SupplierPIStatusReturned {
			review.ReturnPath = d.path
		} else {
			review.ApprovePath = d.path
		}
	}

	itemIDs := make([]uint, len(out.Lines))
	for i, l := range out.Lines {
		itemIDs[i] = l.ItemID
	}
	var sheetIDs []uint
	if err := db.Model(&models.Item{}).Where("id IN ?", itemIDs).
		Distinct("cost_sheet_id").Pluck("cost_sheet_id", &sheetIDs).Error; err != nil {
		return out, err
	}
	rows, err := materialsBookingRows(db, sheetIDs, nil, false)
	if err != nil {
		return out, err
	}
	for i := range out.Lines {
		at := slices.IndexFunc(rows, func(r materialsBookingRow) bool { return r.ItemID == out.Lines[i].ItemID })
		if at >= 0 && rows[at].BalanceQty < -1e-4 {
			out.Lines[i].OverRequiredQty = roundPi(-rows[at].BalanceQty)
		}
	}
	return out, nil
}

// piReturnReason is the comment PI id was last returned with.
func piReturnReason(db *gorm.DB, id uint) (string, error) {
	var steps []models.SupplierPIStep
	err := db.Where("supplier_pi_id = ? AND action IN ?", id,
		[]string{models.SupplierPIActionAuditReturn, models.SupplierPIActionCeoReturn}).
		Order("id DESC").Limit(1).Find(&steps).Error
	if err != nil || len(steps) == 0 {
		return "", err
	}
	return steps[0].Comment, nil
}

func addPiStep(tx *gorm.DB, claims *authn.Claims, id uint, action, comment string, at time.Time) error {
	return tx.Create(&models.SupplierPIStep{SupplierPIID: id, Action: action, Comment: comment,
		ByName: claims.Name, ByRole: claims.Role, At: at}).Error
}

// GetPiApprovals is the caller's queue.
func GetPiApprovals(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	statuses := []string{}
	for _, d := range piDecisions {
		if rbac.Cache != nil && rbac.Cache.Has(claims.Role, d.permission) {
			statuses = append(statuses, d.from)
		}
	}
	var pis []models.SupplierPI
	if len(statuses) > 0 {
		if err := config.DB.Where("status IN ?", statuses).Order("submitted_at, id").Find(&pis).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	out := make([]supplierPiJSON, len(pis))
	for i, pi := range pis {
		var err error
		if out[i], err = staffPiView(config.DB, claims.Role, pi); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	httpx.OK(c, out)
}

// decidePi takes decision d on PI :id.
func decidePi(c *gin.Context, d piDecision) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := supplierPiParam(c)
	if !ok {
		return
	}
	var body struct {
		Revision int    `json:"revision"`
		Comment  string `json:"comment"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	body.Comment = strings.TrimSpace(body.Comment)
	returned := d.to == models.SupplierPIStatusReturned
	if returned && body.Comment == "" {
		writePiError(c, piInvalid("write why the PI is returned"))
		return
	}
	if utf8.RuneCountInString(body.Comment) > 2000 {
		writePiError(c, piInvalid("the comment can be at most 2000 characters"))
		return
	}

	var pi models.SupplierPI
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND status <> ?", id, models.SupplierPIStatusDraft).Take(&pi).Error; err != nil {
			return err
		}
		if pi.Status != d.from {
			return piConflict("not_waiting", "this PI is not waiting for you any more: it is %s", staffPiStatus(pi.Status))
		}
		if pi.Revision != body.Revision {
			return piConflict("pi_changed", "this PI was changed since you opened it; check it again")
		}
		now := time.Now()
		pi.Status = d.to
		if err := tx.Model(&models.SupplierPI{}).Where("id = ?", id).UpdateColumns(map[string]any{
			"status": d.to, "updated_at": now, "updated_by_name": claims.Name, "updated_by_role": claims.Role,
		}).Error; err != nil {
			return err
		}
		if err := addPiStep(tx, claims, id, d.action, body.Comment, now); err != nil {
			return err
		}
		return tx.Model(&models.PI{}).Where("pi_id = ? AND supplier_id = ?", id, pi.SupplierID).
			UpdateColumns(piRecordChanges(d, claims, body.Comment, now)).Error
	})
	if err != nil {
		writePiError(c, err)
		return
	}
	writeStaffPi(c, http.StatusOK, pi)
}

// piRecordChanges is decision d on the PI's models.PI records.
func piRecordChanges(d piDecision, claims *authn.Claims, comment string, now time.Time) map[string]any {
	at := now.Format(time.RFC3339)
	changes := map[string]any{"updated_at": now}
	switch d.to {
	case models.SupplierPIStatusPendingCEO:
		changes["status"], changes["audit_submit_date"] = "pending_ceo", at
	case models.SupplierPIStatusApproved:
		changes["status"], changes["approve_date"] = "approved", at
	case models.SupplierPIStatusReturned:
		changes["status"] = "returned"
	}
	if d.from == models.SupplierPIStatusSubmitted {
		changes["audit_user_name"] = claims.Name
	} else {
		changes["ceo_user_name"], changes["ceo_user_role"], changes["pi_ceo_comment"] = claims.Name, claims.Role, comment
	}
	return changes
}
