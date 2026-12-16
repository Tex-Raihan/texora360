package models

import "gorm.io/gorm"

// Factory is a minimal master record — full name, short name and address —
// backing the frontend's Company List page (lib/pages/dev/Company_list).
// Kept deliberately small: unlike Buyer, it has no child grids, so its
// Validate() is just the shared struct-tag validator, no merging of
// separately-validated jsonb blocks.
type Factory struct {
	BaseModel

	FullName  string `json:"fullName" gorm:"index" validate:"required,min=2,max=150"`
	ShortName string `json:"shortName" validate:"omitempty,max=50"`
	Address   string `json:"address" validate:"omitempty,max=500"`
}

func (Factory) TableName() string { return "factories" }

func (f *Factory) Validate() error { return validateStruct(f) }

func (f *Factory) BeforeCreate(_ *gorm.DB) error { return f.Validate() }
func (f *Factory) BeforeUpdate(_ *gorm.DB) error { return f.Validate() }
