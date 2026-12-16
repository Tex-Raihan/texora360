package models

import (
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// BaseModel is embedded by every domain model. Unlike backend3's leaner
// dbmodel.Base, it keeps backend2's existing richer audit fields
// (Version/ChangeReason/UpdatedByName/UpdatedByRole are already used by
// controllers/buyer_controller.go's PatchBuyer and are genuinely useful for
// a multi-user merchandising ERP) rather than dropping them to match
// backend3's shape.
//
// The identity/owner field used to be UserId (a uuid.UUID) — in practice it
// was never actually set on anything but User itself (see
// controllers/*.go's TODOs: "UserId is left as the zero UUID below — wire
// this up..."), so there was no real ownership data to migrate. It's
// replaced here with OUId/OUName/OUGid ("original user id/name/group id"),
// a numeric owner reference stamped once at creation (see
// dbmodel.GenericService.Create/SetOrigin) — matching backend3's Base and
// giving every model auto-eligibility for group/role-scoped access
// (requirement #4) without a later migration. User's own external identity
// (the uuid it hands out in JWTs/refresh tokens) now lives directly on
// models.User as its own UserId field — see models/user.go — since that is
// a different concept (a user's public identifier) from OUId (who created
// this particular row).
type BaseModel struct {
	ID uint `gorm:"primaryKey;autoIncrement" json:"id"`

	OUId   uint   `json:"ouId" gorm:"column:ou_id;index;not null;default:0"`
	OUName string `json:"ouName" gorm:"column:ou_name"`
	OUGid  uint   `json:"ouGid" gorm:"column:ou_gid;index"`

	CreatedAt     time.Time      `json:"created_at"`
	UpdatedAt     time.Time      `json:"updated_at"`
	DeletedAt     gorm.DeletedAt `gorm:"index" json:"deleted_at,omitempty"`
	Visibility    bool           `json:"visibility" default:"true"`
	CreatedByName string         `json:"createdByName"   gorm:"column:created_by_name"`
	CreatedByRole string         `json:"createdByRole"   gorm:"column:created_by_role"`
	UpdatedByName string         `json:"updatedByName"   gorm:"column:updated_by_name"`
	UpdatedByRole string         `json:"updatedByRole"   gorm:"column:updated_by_role"`
	Version       int            `json:"version"         gorm:"not null;default:1"`
	ChangeReason  string         `json:"changeReason"    gorm:"column:change_reason"`
}

// GetID/GetOUId/GetOrigin/SetOrigin/BumpVersion exist so that any *Model
// embedding BaseModel automatically satisfies dbmodel.Model[T] (see
// internal/platform/dbmodel/service.go) via Go's method promotion — this is
// what lets the generic base controller (requirement #1) work across all
// 14+ models with zero per-model boilerplate, no reflection, and no type
// switching the way backend's BaseController[T] needs.
func (b *BaseModel) GetID() uint   { return b.ID }
func (b *BaseModel) SetID(id uint) { b.ID = id }
func (b *BaseModel) GetOUId() uint { return b.OUId }
func (b *BaseModel) GetOrigin() dbmodel.Origin {
	return dbmodel.Origin{UserID: b.OUId, Name: b.OUName, GroupID: b.OUGid}
}
func (b *BaseModel) SetOrigin(o dbmodel.Origin) {
	b.OUId = o.UserID
	b.OUName = o.Name
	b.OUGid = o.GroupID
}
func (b *BaseModel) BumpVersion() { b.Version++ }
func (b *BaseModel) GetVersion() int {
	return b.Version
}
func (b *BaseModel) SetVersion(v int) { b.Version = v }
