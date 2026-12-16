package models

import (
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// SupplierBusinessConfigChange is a supplier's own request, from the portal
// Profile, to add, edit or delete one of its Business Configuration rows.
// The live rows (SupplierBusinessConfig) are not touched until the CEO
// approves the change, so bid matching (internal/sourcing/invites.go) keeps
// using the last approved rows meanwhile:
//
//	pending_source ─Source─▶ pending_audit ─Audit─▶ pending_ceo ─CEO─▶ approved
//	(any step may reject, with a reason the supplier sees)
//
// A change the supplier replaces with a newer one, or cancels while Source
// hasn't looked at it, is withdrawn; a rejection it has read and hidden is
// dismissed.
type SupplierBusinessConfigChange struct {
	BaseModel
	SupplierID uint `json:"supplierId" gorm:"not null;index" validate:"required"`
	// The live row an edit or delete is about; nil for an add.
	ConfigID *uint  `json:"configId" gorm:"index"`
	Action   string `json:"action" gorm:"size:10;not null" validate:"oneof=add edit delete"`

	// The proposed row (for a delete, the row being deleted).
	ItemCategory       string `json:"itemCategory" validate:"required,max=100"`
	ItemSubCategory    string `json:"itemSubCategory" validate:"omitempty,max=100"`
	ItemType           string `json:"itemType" validate:"omitempty,max=100"`
	ItemName           string `json:"itemName" validate:"required,max=150"`
	MonthlyCapacityQty int    `json:"monthlyCapacityQty" validate:"gte=0"`
	Unit               string `json:"unit" validate:"omitempty,max=50"`

	// The live row as it was when the change was requested (edit/delete).
	Before datatypes.JSON `json:"before" gorm:"type:jsonb" validate:"-"`

	Status          string     `json:"status" gorm:"size:20;not null;index"`
	RejectionReason string     `json:"rejectionReason"`
	DecidedAt       *time.Time `json:"decidedAt"`

	Steps []SupplierBusinessConfigChangeStep `json:"steps" gorm:"foreignKey:ChangeID" validate:"-"`
}

// Change actions.
const (
	BusinessChangeAdd    = "add"
	BusinessChangeEdit   = "edit"
	BusinessChangeDelete = "delete"
)

// Change statuses.
const (
	BusinessChangePendingSource = "pending_source"
	BusinessChangePendingAudit  = "pending_audit"
	BusinessChangePendingCeo    = "pending_ceo"
	BusinessChangeApproved      = "approved"
	BusinessChangeRejected      = "rejected"
	BusinessChangeWithdrawn     = "withdrawn"
	BusinessChangeDismissed     = "dismissed"
)

// BusinessChangeOpenStatuses are the statuses still waiting on someone.
var BusinessChangeOpenStatuses = []string{
	BusinessChangePendingSource, BusinessChangePendingAudit, BusinessChangePendingCeo,
}

// IsOpen reports whether the change still waits on an approver.
func (c *SupplierBusinessConfigChange) IsOpen() bool {
	for _, s := range BusinessChangeOpenStatuses {
		if c.Status == s {
			return true
		}
	}
	return false
}

func (SupplierBusinessConfigChange) TableName() string { return "supplier_business_config_changes" }

func (c *SupplierBusinessConfigChange) Validate() error               { return validateStruct(c) }
func (c *SupplierBusinessConfigChange) BeforeCreate(_ *gorm.DB) error { return c.Validate() }
func (c *SupplierBusinessConfigChange) BeforeUpdate(_ *gorm.DB) error { return c.Validate() }

// SupplierBusinessConfigChangeStep is one step of a change's trail: who
// requested, approved, rejected or withdrew it, and when.
type SupplierBusinessConfigChangeStep struct {
	BaseModel
	ChangeID   uint      `json:"changeId" gorm:"not null;index"`
	Action     string    `json:"action" gorm:"size:30;not null"`
	FromStatus string    `json:"fromStatus" gorm:"size:20"`
	ToStatus   string    `json:"toStatus" gorm:"size:20"`
	Comment    string    `json:"comment"`
	ByName     string    `json:"byName"`
	ByRole     string    `json:"byRole"`
	At         time.Time `json:"at" gorm:"not null"`
}

func (SupplierBusinessConfigChangeStep) TableName() string {
	return "supplier_business_config_change_steps"
}

// Step actions.
const (
	BusinessStepRequested      = "requested"
	BusinessStepSourceApproved = "source_approved"
	BusinessStepAuditApproved  = "audit_approved"
	BusinessStepCeoApproved    = "ceo_approved"
	BusinessStepRejected       = "rejected"
	BusinessStepWithdrawn      = "withdrawn"
	BusinessStepDismissed      = "dismissed"
)
