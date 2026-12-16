package models

import (
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

type Product struct {
	BaseModel
	Order
	OrderExtra

	// PublicID is the stable, non-sequential identifier embedded in hang-tag URLs.
	PublicID uuid.UUID `json:"publicId" gorm:"type:uuid;uniqueIndex"`

	Activities datatypes.JSON `json:"activities" gorm:"type:jsonb"`

	// ChildID accumulates the ids of published child-copy rows created from
	// this product, in publish order. Append-only. The last entry is the
	// currently "live" row that further edits should target — the original
	// row (and earlier child rows) become frozen history once superseded.
	ChildID datatypes.JSON `json:"childId" gorm:"type:jsonb;default:'[]'"`

	// LatestPublicID is the PublicID of the most recently published child
	// row (last entry of ChildID), used for hang-tag/QR generation so a
	// printed code always points at a frozen snapshot instead of this
	// ever-editable parent row. Not persisted; populated on demand via
	// PopulateLatestPublicIDs. Nil if the product has never been published.
	LatestPublicID *uuid.UUID `json:"latestPublicId,omitempty" gorm:"-"`

	// --- Relational Tables After Migration ---
	Fabrics        []Fabric              `json:"fabrics" gorm:"foreignKey:ProductID"`
	Trims          []Trim                `json:"trims" gorm:"foreignKey:ProductID"`
	Packing        []Packing             `json:"packing" gorm:"foreignKey:ProductID"`
	Mis            []Mis                 `json:"mis" gorm:"foreignKey:ProductID"`
	Other          []Other               `json:"other" gorm:"foreignKey:ProductID"`
	ItemSets       []ItemSets            `json:"itemSets" gorm:"foreignKey:ProductID"`
	OrderBreak     []OrderBreak          `json:"orderbreak" gorm:"foreignKey:ProductID"`
	Feasibility    []FeasibilityModel    `json:"feasibility" gorm:"foreignKey:ProductID"`
	FeasibilitySub []FeasibilitySubModel `json:"feasibilitySub" gorm:"foreignKey:ProductID"`

	// --- Many-to-Many ---
	AssignedUsers []User `json:"assignedUsers,omitempty" gorm:"many2many:user_products;"`
}

type UserProduct struct {
	UserID    uint      `json:"userId" gorm:"primaryKey"`
	ProductID uint      `json:"productId" gorm:"primaryKey"`
	Role      string    `json:"role"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

func (p *Product) BeforeCreate(_ *gorm.DB) error {
	if p.PublicID == uuid.Nil {
		p.PublicID = uuid.New()
	}
	return nil
}

// BeforeSave guards ChildID as an append-only ledger owned exclusively by
// PublishProduct (see product_publish_controller.go). Callers such as the
// generic Update handler load-then-Save the full row, and clients only ever
// round-trip whatever childId they last saw — so without this, an ordinary
// edit-save can silently truncate or wipe earlier published child rows.
// Re-reading the current DB value here means every Save (create or update)
// keeps the true history regardless of what the incoming payload contains.
func (p *Product) BeforeSave(tx *gorm.DB) error {
	if p.ID == 0 {
		return nil
	}
	var row struct {
		ChildID datatypes.JSON
	}
	if err := tx.Model(&Product{}).
		Select("child_id").
		Where("id = ?", p.ID).
		Scan(&row).Error; err != nil {
		return err
	}
	if len(row.ChildID) > 0 {
		p.ChildID = row.ChildID
	}
	return nil
}
func (p *Product) SetUserId(id uuid.UUID) {
	p.UserId = id
}

// PopulateLatestPublicIDs resolves and fills in LatestPublicID for each
// product, in one query, from the last entry of each product's ChildID
// array. Products with an empty ChildID are left with a nil LatestPublicID.
func PopulateLatestPublicIDs(db *gorm.DB, products []*Product) error {
	childIDToParent := make(map[uint]*Product)
	for _, p := range products {
		var ids []uint
		if len(p.ChildID) == 0 {
			continue
		}
		if err := json.Unmarshal(p.ChildID, &ids); err != nil || len(ids) == 0 {
			continue
		}
		childIDToParent[ids[len(ids)-1]] = p
	}
	if len(childIDToParent) == 0 {
		return nil
	}

	childIDs := make([]uint, 0, len(childIDToParent))
	for id := range childIDToParent {
		childIDs = append(childIDs, id)
	}

	var rows []struct {
		ID       uint
		PublicID uuid.UUID
	}
	if err := db.Model(&Product{}).
		Select("id, public_id").
		Where("id IN ?", childIDs).
		Find(&rows).Error; err != nil {
		return err
	}

	for _, row := range rows {
		if parent, ok := childIDToParent[row.ID]; ok {
			publicID := row.PublicID
			parent.LatestPublicID = &publicID
		}
	}
	return nil
}
