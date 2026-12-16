package models

import (
	"fmt"
	"strings"

	"gorm.io/gorm"
)

// item_group.go holds Sourcing's item groups: cost sheet lines (USNs) of the
// same material, gathered from the USN Pool so they can go out to bid
// together. The pool itself is not stored — it is every line of a
// CEO-approved cost sheet that is not in a group yet (internal/sourcing) —
// so the only thing kept here is which group each line sits in.

// ItemGroup is one group: lines of one category and item name — and, for
// nominated lines, one buyer, and for verified ones the buyer profile's
// suppliers too (internal/sourcing/rule.go). Code is its human id,
// BG-<category>-<id>, e.g. BG-FAB-014, set right after insert.
type ItemGroup struct {
	BaseModel
	Code     string `json:"code" gorm:"size:40;index"`
	Category string `json:"category" gorm:"size:40;not null;uniqueIndex:ux_item_groups_open_key,where:deleted_at IS NULL AND status = '6100_group_open'" validate:"required,max=40"`
	ItemName string `json:"itemName" gorm:"size:255" validate:"required,max=255"`
	// ItemNameKey is ItemName trimmed and lowercased: what a USN's item
	// name is matched on. One open group per category, name key, kind,
	// buyer and supplier key, so the suggestion is never ambiguous and two
	// users auto-creating the same group at once end up in one.
	ItemNameKey string `json:"-" gorm:"size:255;not null;uniqueIndex:ux_item_groups_open_key,where:deleted_at IS NULL AND status = '6100_group_open'"`
	// Kind is the nomination kind of its lines (internal/sourcing
	// NominationNonNominated / NominationVerified / NominationNonVerified).
	Kind string `json:"kind" gorm:"size:20;not null;default:'non_nominated';uniqueIndex:ux_item_groups_open_key,where:deleted_at IS NULL AND status = '6100_group_open'"`
	// BuyerID is a nominated group's buyer (lines group Buyer > Item); 0
	// for a non-nominated group, which takes any buyer's lines. BuyerName
	// is its name, for display.
	BuyerID   uint   `json:"buyerId" gorm:"not null;default:0;uniqueIndex:ux_item_groups_open_key,where:deleted_at IS NULL AND status = '6100_group_open'"`
	BuyerName string `json:"buyerName" gorm:"size:150" validate:"max=150"`
	// Nominated is true for a verified or non-verified group. SupplierName
	// is a verified group's buyer-profile suppliers ("Zip Co, Other Zip");
	// "" for the others.
	Nominated    bool   `json:"nominated" gorm:"not null;default:false"`
	SupplierName string `json:"supplierName" gorm:"size:255" validate:"max=255"`
	// SupplierKey is a verified group's buyer-profile supplier ids,
	// sorted ("11,13"); "" for the others. A group saved before kinds were
	// kept may hold a supplier name here.
	SupplierKey string `json:"-" gorm:"size:255;not null;default:'';uniqueIndex:ux_item_groups_open_key,where:deleted_at IS NULL AND status = '6100_group_open'"`
	// Subtitle is the first line's description, shown under the item name.
	Subtitle string `json:"subtitle" gorm:"size:255" validate:"max=255"`
	// Status is ItemGroupStatusOpen while USNs are added and removed, and
	// ItemGroupStatusBidding once its lines are in a bidding event (a draft
	// too): a bidding group is locked, and a USN matching it starts a new
	// open group.
	Status string `json:"status" gorm:"size:20;not null;default:'6100_group_open';index"`
}

// Item group statuses.
const (
	ItemGroupStatusOpen    = "6100_group_open"
	ItemGroupStatusBidding = "6110_group_bidding"
)

func (ItemGroup) TableName() string { return "item_groups" }

func (g *ItemGroup) Validate() error { return validateStruct(g) }
func (g *ItemGroup) BeforeCreate(_ *gorm.DB) error {
	if g.Status == "" {
		g.Status = ItemGroupStatusOpen
	}
	g.ItemNameKey = ItemGroupNameKey(g.ItemName)
	if g.Kind == "" {
		g.Kind = "non_nominated"
	}
	g.Nominated = g.Kind != "non_nominated"
	// Only a verified group is keyed by its suppliers, which its creator
	// sets (internal/sourcing.SupplierSetKey).
	if g.Kind != "verified" {
		g.SupplierKey = ""
	}
	return g.Validate()
}
func (g *ItemGroup) BeforeUpdate(_ *gorm.DB) error { return g.Validate() }

// ItemGroupNameKey is how item names are compared: trimmed, ignoring case.
func ItemGroupNameKey(itemName string) string {
	return strings.ToLower(strings.TrimSpace(itemName))
}

// itemGroupCodePrefix is the category part of a group code.
var itemGroupCodePrefix = map[string]string{
	string(ItemCategoryFabric): "FAB", string(ItemCategoryTrim): "TRM", string(ItemCategoryPacking): "PCK",
	string(ItemCategoryMis): "MIS", string(ItemCategoryOther): "OTH", string(ItemCategoryRevisionNew): "RVN",
}

// ItemGroupCode is BG-<category>-<id padded to 3>, e.g. BG-FAB-014.
func ItemGroupCode(category string, id uint) string {
	prefix, ok := itemGroupCodePrefix[category]
	if !ok {
		prefix = strings.ToUpper(category)
	}
	return fmt.Sprintf("BG-%s-%03d", prefix, id)
}

// ItemGroupMember puts one cost sheet line in a group. A line is in at most
// one group at a time (the partial unique index); removing it soft-deletes
// the row, which returns the line to the pool.
type ItemGroupMember struct {
	BaseModel
	ItemGroupID uint `json:"itemGroupId" gorm:"not null;index"`
	ItemID      uint `json:"itemId" gorm:"not null;uniqueIndex:ux_item_group_members_item,where:deleted_at IS NULL"`
}

func (ItemGroupMember) TableName() string { return "item_group_members" }
