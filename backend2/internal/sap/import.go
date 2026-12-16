// Package sap imports the SAP team's Excel exports — the Bill of Materials
// and the Material Master — into models.SapBom / models.SapMaterial. Ported
// from the old backend's services/sap_service.go (the texora_accsap app),
// with the same required columns and duplicate rules, but reading the
// upload straight from memory, matching headers loosely, and checking for
// existing rows in batches instead of one query per Excel row.
package sap

import (
	"errors"
	"fmt"
	"io"
	"strconv"
	"strings"

	"github.com/xuri/excelize/v2"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// MaxUploadBytes caps one Excel upload, the same 10 MB as the old backend.
const MaxUploadBytes = 10 << 20

// lookupBatch is how many keys go into one "already stored?" query.
const lookupBatch = 500

// FileError is a problem with the uploaded file itself (not an Excel file,
// no data, missing columns) — the client's to fix, answered with 400.
type FileError struct{ Message string }

func (e *FileError) Error() string { return e.Message }

// AsFileError reports whether err is a *FileError.
func AsFileError(err error) (*FileError, bool) {
	var fe *FileError
	ok := errors.As(err, &fe)
	return fe, ok
}

// Result is what one import did, row by row.
type Duplicate struct {
	Row          int    `json:"row"`
	MaterialCode string `json:"materialCode"`
	Reason       string `json:"reason"`
}

type Result struct {
	Eligible       int         `json:"eligible"`
	DuplicateCount int         `json:"duplicateCount"`
	Duplicates     []Duplicate `json:"duplicates"`
	TotalRecords   int         `json:"totalRecords"`
	Inserted       int         `json:"inserted"`
	Updated        int         `json:"updated"`
	Skipped        int         `json:"skipped"`
	Failed         int         `json:"failed"`
	Message        string      `json:"message"`
	Errors         []string    `json:"errors"`
}

// Actor is who is importing: stamped as the owner and author of new rows
// and the updater of changed ones.
type Actor struct {
	UserID  uint
	Name    string
	Role    string
	GroupID uint
}

func (a Actor) origin() dbmodel.Origin {
	return dbmodel.Origin{UserID: a.UserID, Name: a.Name, GroupID: a.GroupID}
}

// ReadRows reads the first sheet of an .xlsx file: a header row and at
// least one data row.
func ReadRows(r io.Reader) ([][]string, error) {
	f, err := excelize.OpenReader(r)
	if err != nil {
		return nil, &FileError{"the file is not a readable .xlsx workbook (save it as .xlsx and try again)"}
	}
	defer f.Close()
	rows, err := f.GetRows(f.GetSheetName(0))
	if err != nil {
		return nil, &FileError{"could not read the first sheet: " + err.Error()}
	}
	if len(rows) < 2 {
		return nil, &FileError{"the sheet must have a header row and at least one data row"}
	}
	return rows, nil
}

// headerKey normalises a column header for matching: case, surrounding and
// repeated spaces don't matter.
func headerKey(s string) string {
	return strings.ToLower(strings.Join(strings.Fields(s), " "))
}

// column is one required column: the header the SAP export uses, plus any
// other spelling accepted for it.
type column struct {
	header  string
	aliases []string
}

// indexColumns maps each required column to its position in headers, or
// fails listing every missing one.
func indexColumns(headers []string, required []column) (map[string]int, error) {
	at := make(map[string]int, len(headers))
	for i, h := range headers {
		if k := headerKey(h); k != "" {
			if _, dup := at[k]; !dup {
				at[k] = i
			}
		}
	}
	index := make(map[string]int, len(required))
	var missing []string
	for _, col := range required {
		found := false
		for _, name := range append([]string{col.header}, col.aliases...) {
			if i, ok := at[headerKey(name)]; ok {
				index[col.header] = i
				found = true
				break
			}
		}
		if !found {
			missing = append(missing, col.header)
		}
	}
	if len(missing) > 0 {
		return nil, &FileError{"missing required columns: " + strings.Join(missing, ", ")}
	}
	return index, nil
}

// indexOptional adds to index the position of each optional column found in
// headers; a missing one is simply absent (its cells read as "").
func indexOptional(headers []string, optional []column, index map[string]int) {
	at := make(map[string]int, len(headers))
	for i, h := range headers {
		if k := headerKey(h); k != "" {
			if _, dup := at[k]; !dup {
				at[k] = i
			}
		}
	}
	for _, col := range optional {
		for _, name := range append([]string{col.header}, col.aliases...) {
			if i, ok := at[headerKey(name)]; ok {
				index[col.header] = i
				break
			}
		}
	}
}

// cells reads one data row by column header.
type cells struct {
	row   []string
	index map[string]int
}

func (c cells) text(header string) string {
	i, ok := c.index[header]
	if !ok || i >= len(c.row) {
		return ""
	}
	return strings.TrimSpace(c.row[i])
}

// number parses a numeric cell ("1,250.5" too); nil when empty, an error
// when it isn't a number.
func (c cells) number(header string) (*float64, error) {
	s := strings.ReplaceAll(c.text(header), ",", "")
	if s == "" {
		return nil, nil
	}
	v, err := strconv.ParseFloat(s, 64)
	if err != nil {
		return nil, fmt.Errorf("%s %q is not a number", header, c.text(header))
	}
	return &v, nil
}

func blankRow(row []string) bool {
	for _, v := range row {
		if strings.TrimSpace(v) != "" {
			return false
		}
	}
	return true
}

func (r *Result) fail(rowNumber int, err error) {
	r.Failed++
	r.Errors = append(r.Errors, fmt.Sprintf("Row %d: %v", rowNumber, err))
}

func (r *Result) finish() {
	if r.Failed > 0 {
		r.Message = fmt.Sprintf("Imported %d, updated %d, skipped %d, %d rows failed",
			r.Inserted, r.Updated, r.Skipped, r.Failed)
		return
	}
	r.Message = fmt.Sprintf("Imported %d, updated %d, skipped %d unchanged or duplicate rows",
		r.Inserted, r.Updated, r.Skipped)
}

// chunks splits keys into lookupBatch-sized slices.
func chunks(keys []string) [][]string {
	var out [][]string
	for len(keys) > lookupBatch {
		out = append(out, keys[:lookupBatch])
		keys = keys[lookupBatch:]
	}
	if len(keys) > 0 {
		out = append(out, keys)
	}
	return out
}

// ── Bill of Materials ────────────────────────────────────────────────────

var bomColumns = []column{
	{header: "FG/SFG MATERIAL"},
	{header: "PLANT"},
	{header: "BOM USAGE"},
	{header: "VALID FROM"},
	{header: "COMPONENT"},
	{header: "CONSUMPTION QTY"},
	// The SAP export's own spelling; the correct one is accepted too.
	{header: "Wsatage %", aliases: []string{"Wastage %"}},
}

func bomKey(b *models.SapBom) string {
	return strings.Join([]string{b.FgSfgMaterial, b.Plant, b.Component, b.BomUsage, b.ValidFrom}, "\x1f")
}

// ImportBom imports a BOM sheet (rows from ReadRows) in one transaction. A
// line already stored with the same material, plant, component, usage and
// valid-from date — or repeated earlier in the same file — is skipped.
func ImportBom(db *gorm.DB, rows [][]string, by Actor) (Result, error) {
	index, err := indexColumns(rows[0], bomColumns)
	if err != nil {
		return Result{}, err
	}
	res := Result{Errors: []string{}}

	var parsed []*models.SapBom
	seen := map[string]bool{}
	for i, row := range rows[1:] {
		rowNumber := i + 2
		if blankRow(row) {
			continue
		}
		res.TotalRecords++
		c := cells{row: row, index: index}
		bom := &models.SapBom{
			FgSfgMaterial: c.text("FG/SFG MATERIAL"),
			Plant:         c.text("PLANT"),
			BomUsage:      c.text("BOM USAGE"),
			ValidFrom:     c.text("VALID FROM"),
			Component:     c.text("COMPONENT"),
		}
		if bom.ConsumptionQty, err = c.number("CONSUMPTION QTY"); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if bom.WastagePercent, err = c.number("Wsatage %"); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if bom.FgSfgMaterial == "" || bom.Component == "" {
			res.fail(rowNumber, errors.New("FG/SFG MATERIAL and COMPONENT are required"))
			continue
		}
		if err := bom.Validate(); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if seen[bomKey(bom)] {
			res.Skipped++
			continue
		}
		seen[bomKey(bom)] = true
		parsed = append(parsed, bom)
	}

	err = db.Transaction(func(tx *gorm.DB) error {
		materials := map[string]bool{}
		for _, b := range parsed {
			materials[b.FgSfgMaterial] = true
		}
		names := make([]string, 0, len(materials))
		for m := range materials {
			names = append(names, m)
		}
		stored := map[string]bool{}
		for _, batch := range chunks(names) {
			var existing []models.SapBom
			if err := tx.Select("fg_sfg_material", "plant", "component", "bom_usage", "valid_from").
				Where("fg_sfg_material IN ?", batch).Find(&existing).Error; err != nil {
				return err
			}
			for i := range existing {
				stored[bomKey(&existing[i])] = true
			}
		}

		var fresh []*models.SapBom
		for _, b := range parsed {
			if stored[bomKey(b)] {
				res.Skipped++
				continue
			}
			b.SetOrigin(by.origin())
			b.Visibility = true
			b.CreatedByName, b.CreatedByRole = by.Name, by.Role
			b.UpdatedByName, b.UpdatedByRole = by.Name, by.Role
			fresh = append(fresh, b)
		}
		if len(fresh) > 0 {
			if err := tx.CreateInBatches(fresh, 200).Error; err != nil {
				return err
			}
		}
		res.Inserted = len(fresh)
		return nil
	})
	if err != nil {
		return Result{}, err
	}
	res.finish()
	return res, nil
}

// ── Material Master ──────────────────────────────────────────────────────

var materialColumns = []column{
	{header: "Plant"},
	{header: "Purchasing Group"},
	{header: "MRP Type"},
	{header: "Material Group"},
	{header: "Material"},
	{header: "Material Description"},
	{header: "Price"},
	{header: "Material Type"},
	{header: "Valuation Class"},
	{header: "Price control"},
	{header: "Price Unit"},
	{header: "Base Unit of Measure"},
	{header: "Currency"},
	{header: "Valuation Type"},
	{header: "ABC Indicator"},
	{header: "Created by"},
	{header: "Last Change"},
}

// copySapFields copies the Excel-sourced fields of src onto dst, leaving
// dst's id, ownership and version alone.
func copySapFields(dst, src *models.SapMaterial) {
	dst.Plant = src.Plant
	dst.PurchasingGroup = src.PurchasingGroup
	dst.MrpType = src.MrpType
	dst.MaterialGroup = src.MaterialGroup
	dst.Material = src.Material
	dst.MaterialDescription = src.MaterialDescription
	dst.Price = src.Price
	dst.MaterialType = src.MaterialType
	dst.ValuationClass = src.ValuationClass
	dst.PriceControl = src.PriceControl
	dst.PriceUnit = src.PriceUnit
	dst.BaseUnitOfMeasure = src.BaseUnitOfMeasure
	dst.Currency = src.Currency
	dst.ValuationType = src.ValuationType
	dst.AbcIndicator = src.AbcIndicator
	dst.SapCreatedBy = src.SapCreatedBy
	dst.LastChange = src.LastChange
}

// SameMaterial reports whether every Excel-sourced field matches. (The old
// backend compared only five fields, so other changes were never saved.)
func SameMaterial(a, b *models.SapMaterial) bool {
	var x, y models.SapMaterial
	copySapFields(&x, a)
	copySapFields(&y, b)
	samePrice := (x.Price == nil) == (y.Price == nil) && (x.Price == nil || *x.Price == *y.Price)
	x.Price, y.Price = nil, nil
	return samePrice && x == y
}

// ImportMaterials imports a Material Master sheet (rows from ReadRows) in
// one transaction, keyed by material code: a new code is inserted, a
// stored one is updated when any field changed and skipped when none did.
// A code repeated in the file keeps its last row.
func ImportMaterials(db *gorm.DB, rows [][]string, by Actor) (Result, error) {
	index, err := indexColumns(rows[0], materialColumns)
	if err != nil {
		return Result{}, err
	}
	res := Result{Errors: []string{}}

	byCode := map[string]*models.SapMaterial{}
	var order []string
	for i, row := range rows[1:] {
		rowNumber := i + 2
		if blankRow(row) {
			continue
		}
		res.TotalRecords++
		c := cells{row: row, index: index}
		m := &models.SapMaterial{
			Plant:               c.text("Plant"),
			PurchasingGroup:     c.text("Purchasing Group"),
			MrpType:             c.text("MRP Type"),
			MaterialGroup:       c.text("Material Group"),
			Material:            c.text("Material"),
			MaterialDescription: c.text("Material Description"),
			MaterialType:        c.text("Material Type"),
			ValuationClass:      c.text("Valuation Class"),
			PriceControl:        c.text("Price control"),
			PriceUnit:           c.text("Price Unit"),
			BaseUnitOfMeasure:   c.text("Base Unit of Measure"),
			Currency:            c.text("Currency"),
			ValuationType:       c.text("Valuation Type"),
			AbcIndicator:        c.text("ABC Indicator"),
			SapCreatedBy:        c.text("Created by"),
			LastChange:          c.text("Last Change"),
		}
		if m.Price, err = c.number("Price"); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if err := m.Validate(); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if _, dup := byCode[m.Material]; dup {
			res.Skipped++
		} else {
			order = append(order, m.Material)
		}
		byCode[m.Material] = m
	}

	err = db.Transaction(func(tx *gorm.DB) error {
		stored := map[string]*models.SapMaterial{}
		for _, batch := range chunks(order) {
			var existing []models.SapMaterial
			if err := tx.Where("material IN ?", batch).Order("id ASC").Find(&existing).Error; err != nil {
				return err
			}
			for i := range existing {
				if _, ok := stored[existing[i].Material]; !ok {
					stored[existing[i].Material] = &existing[i]
				}
			}
		}

		var fresh []*models.SapMaterial
		for _, code := range order {
			m := byCode[code]
			current, ok := stored[code]
			if !ok {
				m.SetOrigin(by.origin())
				m.Visibility = true
				m.CreatedByName, m.CreatedByRole = by.Name, by.Role
				m.UpdatedByName, m.UpdatedByRole = by.Name, by.Role
				fresh = append(fresh, m)
				continue
			}
			if SameMaterial(current, m) {
				res.Skipped++
				continue
			}
			copySapFields(current, m)
			current.Version++
			current.UpdatedByName, current.UpdatedByRole = by.Name, by.Role
			current.ChangeReason = "SAP Material Master import"
			if err := tx.Save(current).Error; err != nil {
				return err
			}
			res.Updated++
		}
		if len(fresh) > 0 {
			if err := tx.CreateInBatches(fresh, 200).Error; err != nil {
				return err
			}
		}
		res.Inserted = len(fresh)
		return nil
	})
	if err != nil {
		return Result{}, err
	}
	res.finish()
	return res, nil
}

// ── Material master list (the cost sheet's trims catalogue) ──────────────

var materialMasterListColumns = []column{
	{header: "Material Code", aliases: []string{"Code", "Material"}},
	{header: "Section", aliases: []string{"Cost Sheet Section"}},
	{header: "Category"},
}

var materialMasterListOptional = []column{
	{header: "Group", aliases: []string{"Group Name", "Material Group"}},
	{header: "Type"},
	{header: "Construction", aliases: []string{"Construction / Count", "Construction/Count", "Count"}},
	{header: "UoM", aliases: []string{"UOM", "Unit", "Unit of Measure"}},
	{header: "Merged Codes", aliases: []string{"Merged", "Merged Code"}},
}

// masterListSection maps a sheet's Section cell to the cost sheet category
// the row belongs to: "trim" (Stitching Trims), "packing" (Finishing &
// Packing Trims) or "mis" (Value Addition). The sheet's own "Stiching
// Trim" spelling is accepted. Each section feeds its own cost sheet popup
// and supplier sub-categories (GET /material-master-list?section=).
func masterListSection(s string) (string, bool) {
	switch headerKey(s) {
	case "trim", "trims", "stitching trim", "stitching trims", "stiching trim", "stiching trims":
		return string(models.ItemCategoryTrim), true
	case "packing", "packing trim", "packing trims", "finishing & packing trim", "finishing & packing trims",
		"finishing and packing trim", "finishing and packing trims":
		return string(models.ItemCategoryPacking), true
	case "value addition", "value additions", "va", "mis":
		return string(models.ItemCategoryMis), true
	}
	return "", false
}

func masterListKey(m *models.MaterialMasterList) string {
	return strings.ToLower(strings.TrimSpace(m.MaterialCode))
}

// ImportMaterialMasterList adds new codes and preserves existing records.
func ImportMaterialMasterList(db *gorm.DB, rows [][]string, by Actor) (Result, error) {
	return processMaterialMasterList(db, rows, by, false)
}

// PreviewMaterialMasterList validates without writing any records.
func PreviewMaterialMasterList(db *gorm.DB, rows [][]string, by Actor) (Result, error) {
	return processMaterialMasterList(db, rows, by, true)
}

func processMaterialMasterList(db *gorm.DB, rows [][]string, by Actor, preview bool) (Result, error) {
	if len(rows) < 2 {
		return Result{}, &FileError{"the sheet must have a header and data rows"}
	}
	index, err := indexColumns(rows[0], materialMasterListColumns)
	if err != nil {
		return Result{}, err
	}
	indexOptional(rows[0], materialMasterListOptional, index)
	res := Result{Errors: []string{}, Duplicates: []Duplicate{}}
	rowNumbers := map[string]int{}
	duplicate := func(row int, code, reason string) {
		res.Skipped++
		res.DuplicateCount++
		res.Duplicates = append(res.Duplicates, Duplicate{Row: row, MaterialCode: code, Reason: reason})
	}

	var parsed []*models.MaterialMasterList
	seen := map[string]bool{}
	for i, row := range rows[1:] {
		rowNumber := i + 2
		if blankRow(row) {
			continue
		}
		res.TotalRecords++
		c := cells{row: row, index: index}
		m := &models.MaterialMasterList{
			MaterialCode: c.text("Material Code"),
			GroupName:    c.text("Group"),
			Category:     c.text("Category"),
			Type:         c.text("Type"),
			Construction: c.text("Construction"),
			Uom:          c.text("UoM"),
			MergedCodes:  c.text("Merged Codes"),
		}
		section, ok := masterListSection(c.text("Section"))
		switch {
		case m.MaterialCode == "":
			res.fail(rowNumber, errors.New("Material Code is required"))
			continue
		case m.Category == "":
			res.fail(rowNumber, errors.New("Category is required"))
			continue
		case !ok:
			res.fail(rowNumber, fmt.Errorf("Section %q must be Stitching Trims, Finishing & Packing Trims or Value Addition", c.text("Section")))
			continue
		}
		m.Section = section
		if err := m.Validate(); err != nil {
			res.fail(rowNumber, err)
			continue
		}
		if seen[masterListKey(m)] {
			duplicate(rowNumber, m.MaterialCode, "Repeated in this file")
			continue
		}
		seen[masterListKey(m)] = true
		rowNumbers[masterListKey(m)] = rowNumber
		parsed = append(parsed, m)
	}

	if !preview && len(parsed) == 0 && res.DuplicateCount == 0 {
		return Result{}, &FileError{"the sheet has no valid rows, so the material list was not changed"}
	}

	err = db.Transaction(func(tx *gorm.DB) error {
		// Serialize commits with other table writers before checking existing codes.
		if !preview && tx.Dialector.Name() == "postgres" {
			if err := tx.Exec("LOCK TABLE material_master_list IN SHARE ROW EXCLUSIVE MODE").Error; err != nil {
				return err
			}
		}
		var codes []string
		if err := tx.Model(&models.MaterialMasterList{}).Pluck("material_code", &codes).Error; err != nil {
			return err
		}
		stored := map[string]bool{}
		for _, code := range codes {
			stored[strings.ToLower(strings.TrimSpace(code))] = true
		}
		fresh := make([]*models.MaterialMasterList, 0, len(parsed))
		for _, m := range parsed {
			if stored[masterListKey(m)] {
				duplicate(rowNumbers[masterListKey(m)], m.MaterialCode, "Already exists in the material list")
				continue
			}
			fresh = append(fresh, m)
		}
		res.Eligible = len(fresh)
		if preview || len(fresh) == 0 {
			return nil
		}
		parsed = fresh
		for _, m := range parsed {
			m.SetOrigin(by.origin())
			m.Visibility = true
			m.CreatedByName, m.CreatedByRole = by.Name, by.Role
			m.UpdatedByName, m.UpdatedByRole = by.Name, by.Role
		}
		if err := tx.CreateInBatches(parsed, 200).Error; err != nil {
			return err
		}
		res.Inserted = len(parsed)
		return nil
	})
	if err != nil {
		return Result{}, err
	}
	res.Message = fmt.Sprintf("Imported %d new rows; %d duplicate rows skipped; %d invalid rows", res.Inserted, res.DuplicateCount, res.Failed)
	if preview {
		res.Message = fmt.Sprintf("%d rows ready to import. %d duplicate rows will not be imported. %d invalid rows will not be imported.", res.Eligible, res.DuplicateCount, res.Failed)
	}
	return res, nil
}
