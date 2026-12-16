package dto

import "backend2/models"

// CostSheetDetailDTO is the full cost sheet plus four convenience arrays
// (fabrics/trims/packing/mis/other), filtered from Items by category, so
// callers that used to receive those as separate top-level arrays (before
// Fabric/Trim/Packing/Mis/Other were merged into Item) still get keys with
// those names.
//
// IMPORTANT — this is NOT a byte-for-byte match of the old per-category
// shape: each entry here is a models.Item, whose field names differ from
// the old Fabric struct (e.g. "itemName" instead of "fabricName"). If your
// Flutter FabricItem/TremItem/PackingModel/etc. fromJson() expect the old
// field names, they will not parse these correctly yet. Say the word and
// I'll build a proper per-category flattening/renaming layer — that's a
// bigger, well-defined follow-up, not done here to avoid guessing at
// frontend model shapes I haven't seen.
type CostSheetDetailDTO struct {
	models.CostSheet
	Fabrics []models.Item `json:"fabrics"`
	Trims   []models.Item `json:"trims"`
	Packing []models.Item `json:"packing"`
	Mis     []models.Item `json:"mis"`
	Other   []models.Item `json:"other"`
}

// ToCostSheetDetailDTO expects p.Items to already be loaded (e.g. via
// Preload("Items")) — see GetCostSheet in the controller.
func ToCostSheetDetailDTO(p models.CostSheet) CostSheetDetailDTO {
	return CostSheetDetailDTO{
		CostSheet: p,
		Fabrics:   p.Fabrics(),
		Trims:     p.Trims(),
		Packing:   p.Packings(),
		Mis:       p.Miss(),
		Other:     p.Others(),
	}
}
