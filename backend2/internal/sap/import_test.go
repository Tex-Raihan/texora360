package sap_test

import (
	"bytes"
	"testing"

	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"

	"backend2/internal/platform/testutil"
	"backend2/internal/sap"
	"backend2/models"
)

var importer = sap.Actor{UserID: 7, Name: "Sap User", Role: "ACC_SAP"}

// xlsx builds a one-sheet workbook from rows, as an upload would carry it.
func xlsx(t *testing.T, rows [][]any) *bytes.Reader {
	t.Helper()
	f := excelize.NewFile()
	defer f.Close()
	for i, row := range rows {
		cell, err := excelize.CoordinatesToCellName(1, i+1)
		require.NoError(t, err)
		require.NoError(t, f.SetSheetRow("Sheet1", cell, &row))
	}
	var buf bytes.Buffer
	require.NoError(t, f.Write(&buf))
	return bytes.NewReader(buf.Bytes())
}

func readRows(t *testing.T, rows [][]any) [][]string {
	t.Helper()
	out, err := sap.ReadRows(xlsx(t, rows))
	require.NoError(t, err)
	return out
}

var bomHeader = []any{"FG/SFG MATERIAL", "PLANT", "BOM USAGE", "VALID FROM", "COMPONENT", "CONSUMPTION QTY", "Wsatage %"}

func TestImportBom_InsertsAndSkipsDuplicates(t *testing.T) {
	db := testutil.SetupDB(t, &models.SapBom{})

	rows := readRows(t, [][]any{
		bomHeader,
		{"FG-1", "P100", "1", "2026-01-01", "C-1", "1.5", "3"},
		{"FG-1", "P100", "1", "2026-01-01", "C-2", "2", ""},
		{"FG-1", "P100", "1", "2026-01-01", "C-1", "1.5", "3"}, // repeated in the file
		{}, // blank row: ignored
		{"FG-2", "P100", "1", "2026-01-01", "C-3", "abc", ""}, // bad number
	})
	res, err := sap.ImportBom(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 4, res.TotalRecords)
	require.Equal(t, 2, res.Inserted)
	require.Equal(t, 1, res.Skipped)
	require.Equal(t, 1, res.Failed)
	require.Len(t, res.Errors, 1)
	require.Contains(t, res.Errors[0], "Row 6")

	var stored []models.SapBom
	require.NoError(t, db.Order("id").Find(&stored).Error)
	require.Len(t, stored, 2)
	require.Equal(t, 1.5, *stored[0].ConsumptionQty)
	require.Equal(t, 3.0, *stored[0].WastagePercent)
	require.Nil(t, stored[1].WastagePercent)
	require.Equal(t, uint(7), stored[0].OUId)
	require.Equal(t, "Sap User", stored[0].CreatedByName)

	// Uploading the same file again changes nothing.
	res, err = sap.ImportBom(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 0, res.Inserted)
	require.Equal(t, 3, res.Skipped)
}

func TestImportBom_HeadersMatchLoosely(t *testing.T) {
	db := testutil.SetupDB(t, &models.SapBom{})
	rows := readRows(t, [][]any{
		{" fg/sfg  material ", "Plant", "bom usage", "Valid From", "component", "Consumption Qty", "Wastage %"},
		{"FG-1", "P100", "1", "2026-01-01", "C-1", "1", "2"},
	})
	res, err := sap.ImportBom(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 1, res.Inserted)
}

func TestImport_MissingColumnsIsAFileError(t *testing.T) {
	db := testutil.SetupDB(t, &models.SapBom{}, &models.SapMaterial{})
	rows := readRows(t, [][]any{{"PLANT", "COMPONENT"}, {"P100", "C-1"}})

	_, err := sap.ImportBom(db, rows, importer)
	fe, ok := sap.AsFileError(err)
	require.True(t, ok)
	require.Contains(t, fe.Message, "FG/SFG MATERIAL")
	require.Contains(t, fe.Message, "CONSUMPTION QTY")

	_, err = sap.ImportMaterials(db, rows, importer)
	_, ok = sap.AsFileError(err)
	require.True(t, ok)
}

func TestReadRows_RejectsNonExcel(t *testing.T) {
	_, err := sap.ReadRows(bytes.NewReader([]byte("plant,material\nP1,M1\n")))
	_, ok := sap.AsFileError(err)
	require.True(t, ok)

	_, err = sap.ReadRows(xlsx(t, [][]any{bomHeader}))
	_, ok = sap.AsFileError(err)
	require.True(t, ok, "a header row alone has no data")
}

var materialHeader = []any{"Plant", "Purchasing Group", "MRP Type", "Material Group", "Material",
	"Material Description", "Price", "Material Type", "Valuation Class", "Price control", "Price Unit",
	"Base Unit of Measure", "Currency", "Valuation Type", "ABC Indicator", "Created by", "Last Change"}

func materialRow(code, description, price string) []any {
	return []any{"P100", "G01", "PD", "FAB", code, description, price, "ROH", "3000", "S", "1",
		"M", "USD", "", "A", "SAPUSER", "2026-01-01"}
}

func TestImportMaterials_Upserts(t *testing.T) {
	db := testutil.SetupDB(t, &models.SapMaterial{})

	res, err := sap.ImportMaterials(db, readRows(t, [][]any{
		materialHeader,
		materialRow("M-1", "Cotton twill", "1,250.5"),
		materialRow("M-2", "Poly lining", "3"),
		materialRow("", "No code", "1"),
	}), importer)
	require.NoError(t, err)
	require.Equal(t, 2, res.Inserted)
	require.Equal(t, 1, res.Failed)

	var m1 models.SapMaterial
	require.NoError(t, db.Where("material = ?", "M-1").First(&m1).Error)
	require.Equal(t, 1250.5, *m1.Price)
	require.Equal(t, "SAPUSER", m1.SapCreatedBy)
	require.Equal(t, 1, m1.Version)

	// M-1 changes (a field the old backend never compared), M-2 doesn't,
	// M-3 is new; M-3 repeated keeps its last row.
	changed := materialRow("M-1", "Cotton twill", "1250.5")
	changed[11] = "YD"
	res, err = sap.ImportMaterials(db, readRows(t, [][]any{
		materialHeader,
		changed,
		materialRow("M-2", "Poly lining", "3"),
		materialRow("M-3", "First", "1"),
		materialRow("M-3", "Second", "2"),
	}), importer)
	require.NoError(t, err)
	require.Equal(t, 1, res.Updated)
	require.Equal(t, 1, res.Inserted)
	require.Equal(t, 2, res.Skipped, "M-2 unchanged, and the first M-3 row")

	require.NoError(t, db.Where("material = ?", "M-1").First(&m1).Error)
	require.Equal(t, "YD", m1.BaseUnitOfMeasure)
	require.Equal(t, 2, m1.Version)

	var m3 models.SapMaterial
	require.NoError(t, db.Where("material = ?", "M-3").First(&m3).Error)
	require.Equal(t, "Second", m3.MaterialDescription)

	var count int64
	require.NoError(t, db.Model(&models.SapMaterial{}).Count(&count).Error)
	require.Equal(t, int64(3), count)
}

// The material master list: a sheet replaces the whole list; sections are
// mapped from the sheet's names; bad rows fail and repeats are skipped.
func TestImportMaterialMasterList_PreservesTheList(t *testing.T) {
	db := testutil.SetupDB(t, &models.MaterialMasterList{})
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "OLD-1", Section: "trim", Category: "Old"}).Error)

	rows := readRows(t, [][]any{
		{"Material Code", "Section", "Group", "Category", "Type", "Construction / Count", "UOM", "Merged Codes"},
		{"BT-01-002", "Stiching Trim", "Buttons & Metal Trims", "Button", "", "Shank", "PCS", "BT-01-005, BT-01-009"},
		{"PK-01-001", "Finishing & Packing Trims", "Packing", "Poly Bag", "LDPE", "", "PCS", ""},
		{"BT-01-002", "stitching trims", "Buttons & Metal Trims", "Button", "", "Shank", "PCS", ""}, // repeat
		{"XX-01-001", "Fabric", "", "Twill", "", "", "", ""},                                        // unknown section
		{"", "trim", "", "Zipper", "", "", "", ""},                                                  // no code
		{"ZP-01-001", "trim", "", "", "", "", "", ""},                                               // no category
		{"", "", "", "", "", "", "", ""},                                                            // blank
	})
	res, err := sap.ImportMaterialMasterList(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 6, res.TotalRecords)
	require.Equal(t, 2, res.Inserted)
	require.Equal(t, 1, res.Skipped)
	require.Equal(t, 3, res.Failed)
	require.Len(t, res.Errors, 3)
	require.Contains(t, res.Message, "Imported 2 new rows")

	var stored []models.MaterialMasterList
	require.NoError(t, db.Order("material_code").Find(&stored).Error)
	require.Len(t, stored, 3, "the old row is preserved")
	require.Equal(t, "OLD-1", stored[1].MaterialCode)
	require.Equal(t, "BT-01-002", stored[0].MaterialCode)
	require.Equal(t, "trim", stored[0].Section)
	require.Equal(t, "Shank", stored[0].Construction)
	require.Equal(t, "BT-01-005, BT-01-009", stored[0].MergedCodes)
	require.Equal(t, "Buttons & Metal Trims", stored[0].GroupName)
	require.Equal(t, "packing", stored[2].Section)
	require.Equal(t, "LDPE", stored[2].Type)
	require.Equal(t, uint(7), stored[2].OUId)
}

// Value Addition rows import as the cost sheet's "mis" section.
func TestImportMaterialMasterList_AcceptsValueAddition(t *testing.T) {
	db := testutil.SetupDB(t, &models.MaterialMasterList{})
	rows := readRows(t, [][]any{
		{"Material Code", "Section", "Category", "Type"},
		{"VA-01-001", "Value Addition", "Embroidery", "Chain Stitch"},
		{"VA-01-002", "value additions", "Print", "Screen"},
		{"BT-01-001", "Stitching Trims", "Button", ""},
	})
	res, err := sap.ImportMaterialMasterList(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 3, res.Inserted)
	require.Zero(t, res.Failed)

	var stored []models.MaterialMasterList
	require.NoError(t, db.Order("material_code").Find(&stored).Error)
	require.Len(t, stored, 3)
	require.Equal(t, "trim", stored[0].Section)
	require.Equal(t, "mis", stored[1].Section)
	require.Equal(t, "Embroidery", stored[1].Category)
	require.Equal(t, "mis", stored[2].Section)
}

func TestImportMaterialMasterList_RefusesBadSheets(t *testing.T) {
	db := testutil.SetupDB(t, &models.MaterialMasterList{})
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "KEEP-1", Section: "trim", Category: "Keep"}).Error)

	// Missing required columns.
	_, err := sap.ImportMaterialMasterList(db, readRows(t, [][]any{
		{"Material Code", "Type"}, {"BT-1", "Shank"},
	}), importer)
	fe, ok := sap.AsFileError(err)
	require.True(t, ok)
	require.Contains(t, fe.Message, "Section")
	require.Contains(t, fe.Message, "Category")

	// No valid row: refused, and the current list stays.
	_, err = sap.ImportMaterialMasterList(db, readRows(t, [][]any{
		{"Code", "Section", "Category"}, {"BT-1", "Fabric", "Button"},
	}), importer)
	fe, ok = sap.AsFileError(err)
	require.True(t, ok)
	require.Contains(t, fe.Message, "was not changed")
	var n int64
	require.NoError(t, db.Model(&models.MaterialMasterList{}).Count(&n).Error)
	require.Equal(t, int64(1), n)
}

func TestMaterialListPreviewAndRecheck(t *testing.T) {
	db := testutil.SetupDB(t, &models.MaterialMasterList{})
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "OLD", Section: "trim", Category: "Keep"}).Error)
	rows := [][]string{{"Material Code", "Section", "Category"}, {" old ", "trim", "Changed"}, {"NEW", "trim", "Button"}, {"new", "packing", "Different"}, {"BAD", "unknown", "Button"}}
	preview, err := sap.PreviewMaterialMasterList(db, rows, importer)
	require.NoError(t, err)
	require.Equal(t, 4, preview.TotalRecords)
	require.Equal(t, 1, preview.Eligible)
	require.Equal(t, 2, preview.DuplicateCount)
	require.Equal(t, 1, preview.Failed)
	require.Zero(t, preview.Inserted)
	require.Len(t, preview.Duplicates, 2)
	var count int64
	require.NoError(t, db.Model(&models.MaterialMasterList{}).Count(&count).Error)
	require.Equal(t, int64(1), count)
	// A record inserted after preview is checked again at commit.
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "NEW", Section: "trim", Category: "Other writer"}).Error)
	result, err := sap.ImportMaterialMasterList(db, rows, importer)
	require.NoError(t, err)
	require.Zero(t, result.Inserted)
	require.Equal(t, 3, result.DuplicateCount)
	var old models.MaterialMasterList
	require.NoError(t, db.Where("material_code = ?", "OLD").First(&old).Error)
	require.Equal(t, "Keep", old.Category)
}
