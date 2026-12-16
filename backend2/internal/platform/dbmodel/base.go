// Package dbmodel is backend2's shared generic-CRUD infrastructure, ported
// from backend3's internal/platform/dbmodel (see that package's comments
// for the original design rationale) and extended with a Patch method
// backend3 doesn't have (see service.go).
//
// backend2's 14 existing models keep embedding models.BaseModel (which now
// implements the Model[T] contract below via method promotion, same as
// backend3's Base does) rather than switching to the Base struct in this
// file — BaseModel already carries backend2-specific audit fields
// (Version, ChangeReason, UpdatedByName/Role) that are genuinely used
// (e.g. PatchBuyer) and worth keeping. Base here exists for net-new
// domains added under internal/ (e.g. the RBAC tables) that don't need
// that legacy shape and can use the leaner mixin directly. Both carry the
// same Version column, so every model takes part in conflict detection.
package dbmodel

import (
	"time"

	"gorm.io/gorm"
)

// Base is the lean identity/audit/soft-delete mixin for new domains that
// don't need models.BaseModel's legacy fields. See package doc.
type Base struct {
	ID uint `json:"id" gorm:"primaryKey;autoIncrement"`

	OUId   uint   `json:"ouId" gorm:"column:ou_id;index;not null"`
	OUName string `json:"ouName" gorm:"column:ou_name"`
	OUGid  uint   `json:"ouGid" gorm:"column:ou_gid;index"`

	// Version is the optimistic-concurrency counter: 1 on create, +1 on every
	// successful write (see concurrency.go). Clients send the version they
	// loaded in If-Match so a stale write is detected instead of overwriting.
	Version int `json:"version" gorm:"not null;default:1"`

	CreatedAt time.Time      `json:"createdAt"`
	UpdatedAt time.Time      `json:"updatedAt"`
	DeletedAt gorm.DeletedAt `json:"-" gorm:"index"`
}

// Origin is the immutable creator snapshot stamped onto a row exactly once,
// at creation (see GenericService.Create / SetOrigin). It is never
// re-derived from the current state of the user who created the row.
type Origin struct {
	UserID  uint
	Name    string
	GroupID uint
}

// GetID/GetOUId/GetOrigin/SetOrigin/BumpVersion exist so that any *Model
// embedding Base automatically satisfies the Model[T] constraint (see
// service.go) via Go's method promotion — no per-domain boilerplate, and no
// reflection or type-switching the way backend's generic BaseController[T]
// special-cases individual models internally.
func (b *Base) GetID() uint   { return b.ID }
func (b *Base) SetID(id uint) { b.ID = id }
func (b *Base) GetOUId() uint { return b.OUId }
func (b *Base) GetOrigin() Origin {
	return Origin{UserID: b.OUId, Name: b.OUName, GroupID: b.OUGid}
}
func (b *Base) SetOrigin(o Origin) {
	b.OUId = o.UserID
	b.OUName = o.Name
	b.OUGid = o.GroupID
}
func (b *Base) BumpVersion()     { b.Version++ }
func (b *Base) GetVersion() int  { return b.Version }
func (b *Base) SetVersion(v int) { b.Version = v }
