package dto

import (
	"gorm.io/gorm"
)

// CostSheetFilterSummary is a lightweight projection of CostSheet used to
// populate filter dropdowns/lists (buyer, style, status, order no) without
// loading full CostSheet rows (fabrics, trims, packing, etc). ID and
// PublicID are included so the frontend can resolve a selected filter row
// back to its cost sheet without a second lookup.
type CostSheetFilterSummary struct {
	ID      uint   `json:"id"`
	OrderNo string `json:"orderNo"`
	Buyer   string `json:"buyer"`
	Style   string `json:"style"`
	Status  string `json:"status"`
}

// ListCostSheetFilterSummaries returns filter summaries for all cost sheets
// (optionally further scoped by the caller, e.g. org/tenant filtering
// applied to db before calling this). Uses Select to avoid pulling jsonb
// columns (Activities, ChildID, ImagePath1, etc.) or joining relations.
func ListCostSheetFilterSummaries(db *gorm.DB) ([]CostSheetFilterSummary, error) {
	var rows []CostSheetFilterSummary
	err := db.Table("cost_sheets").
		Select("id, public_id, order_no, buyer, style, status").
		Find(&rows).Error
	return rows, err
}

// DistinctFilterOptions holds the unique values available for each filter
// field, so the frontend can populate dropdown option lists. Empty strings
// (unset rows) are excluded from each list.
type DistinctFilterOptions struct {
	Buyers   []string `json:"buyers"`
	Styles   []string `json:"styles"`
	Statuses []string `json:"statuses"`
	OrderNos []string `json:"orderNos"`
}

// filterColumns maps each DistinctFilterOptions field to its underlying
// cost_sheets column. Add an entry here (and a matching field on
// DistinctFilterOptions) to pull another column into the dynamic loop below
// — no new query block needed.
var filterColumns = []struct {
	column string
	target func(*DistinctFilterOptions) *[]string
}{
	{"buyer", func(o *DistinctFilterOptions) *[]string { return &o.Buyers }},
	{"style", func(o *DistinctFilterOptions) *[]string { return &o.Styles }},
	{"status", func(o *DistinctFilterOptions) *[]string { return &o.Statuses }},
	{"order_no", func(o *DistinctFilterOptions) *[]string { return &o.OrderNos }},
}

// GetDistinctFilterOptions returns the distinct, non-empty values for each
// filter field across all cost sheets, for populating filter UI controls.
// Column list lives in filterColumns above; this loop just executes it, so
// adding/removing a filterable column doesn't require touching this func.
func GetDistinctFilterOptions(db *gorm.DB) (*DistinctFilterOptions, error) {
	opts := &DistinctFilterOptions{}

	for _, f := range filterColumns {
		if err := db.Table("cost_sheets").
			Distinct(f.column).
			Where(f.column+" <> ''").
			Order(f.column).
			Pluck(f.column, f.target(opts)).Error; err != nil {
			return nil, err
		}
	}

	return opts, nil
}
