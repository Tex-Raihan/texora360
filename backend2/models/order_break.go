package models

import (
	"encoding/json"
	"fmt"

	"gorm.io/gorm"
)

type SizeQtyPair struct {
	Size string `json:"size" validate:"required"`
	Qty  int    `json:"qty" validate:"gte=0"`
}

type OrderBreak struct {
	CostSheetID uint   `json:"costSheetId" gorm:"uniqueIndex:ux_orderbreak_cs_po_color,where:deleted_at IS NULL" validate:"required"`
	Po          string `json:"po"        gorm:"uniqueIndex:ux_orderbreak_cs_po_color,where:deleted_at IS NULL" validate:"required"`
	Color       string `json:"color"     gorm:"uniqueIndex:ux_orderbreak_cs_po_color,where:deleted_at IS NULL" validate:"required"`
	// Remove Size and Qty from unique index since they'll be in the array now
	Size string `json:"size"      gorm:"-"`   // Deprecated, kept for backward compatibility
	Qty  int    `json:"qty" validate:"gte=0"` // Total quantity

	// SizeBreakdown is a JSON-encoded []SizeQtyPair string (not
	// datatypes.JSON, per the existing gorm:"type:text" column) — struct
	// tags can't validate its contents, so Validate() below decodes and
	// checks it manually.
	SizeBreakdown string `json:"sizeBreakdown" gorm:"type:text" validate:"-"`

	PCDDate      string `json:"pcdDate"`
	ShipmentDate string `json:"shipmentDate"`
	ImagePO      string `json:"imagePO" validate:"omitempty,url"`
	UploadeSales string `json:"uploadeSales" validate:"omitempty,url"`

	// Status freezes whatever the CS status (CostSheet.Status, from the
	// cost sheet) is the first time it becomes non-empty. Once set it is
	// never overwritten again, no matter how the CS status later changes.
	Status string `json:"status"`

	BaseModel
}

// ImmutableFields: costSheetId is chosen once at creation and never
// changed afterward — see registry.go's CheckCreate wiring for the
// parent-exists check.
func (o *OrderBreak) ImmutableFields() []string { return []string{"costSheetId"} }

// Validate runs OrderBreak's own tags, then decodes SizeBreakdown (when
// present) to confirm it's valid JSON matching []SizeQtyPair, since the
// column is a plain text field rather than datatypes.JSON.
func (o *OrderBreak) Validate() error {
	structErr := validateStruct(o)

	var breakdownErr error
	if o.SizeBreakdown != "" {
		var pairs []SizeQtyPair
		if err := json.Unmarshal([]byte(o.SizeBreakdown), &pairs); err != nil {
			breakdownErr = &ValidationErrors{Errors: []FieldValidationError{{
				Field:   "sizeBreakdown",
				Tag:     "json",
				Message: "sizeBreakdown must be a JSON array of {size, qty} objects",
			}}}
		} else {
			var fieldErrs []FieldValidationError
			for i, p := range pairs {
				if err := validateStruct(p); err != nil {
					if ve, ok := AsValidationErrors(err); ok {
						for _, fe := range ve.Errors {
							fieldErrs = append(fieldErrs, FieldValidationError{
								Field:   fmt.Sprintf("sizeBreakdown[%d].%s", i, fe.Field),
								Tag:     fe.Tag,
								Message: fe.Message,
							})
						}
					}
				}
			}
			if len(fieldErrs) > 0 {
				breakdownErr = &ValidationErrors{Errors: fieldErrs}
			}
		}
	}

	return mergeValidationErrors(structErr, breakdownErr)
}

func (o *OrderBreak) BeforeCreate(_ *gorm.DB) error { return o.Validate() }
func (o *OrderBreak) BeforeUpdate(_ *gorm.DB) error { return o.Validate() }
