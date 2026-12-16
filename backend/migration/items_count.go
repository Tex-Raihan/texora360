// file: migration/report_item_children_count.go
package migration

import (
	"fmt"

	models "crud-api/model"
	"gorm.io/gorm"
)

type TotalCounts struct {
	TotalProducts int `json:"total_products"`

	// Items counts
	TotalFabrics        int `json:"total_fabrics"`
	TotalTrims          int `json:"total_trims"`
	TotalPacking        int `json:"total_packing"`
	TotalMIS            int `json:"total_mis"`
	TotalOther          int `json:"total_other"`
	TotalItemSets       int `json:"total_item_sets"`
	TotalOrderBreak     int `json:"total_order_break"`
	TotalFeasibility    int `json:"total_feasibility"`
	TotalFeasibilitySub int `json:"total_feasibility_sub"`

	// Children totals (from nested JSON arrays)
	TotalSuppliers int `json:"total_suppliers"`
	TotalCAD       int `json:"total_cad"`
	TotalIE        int `json:"total_ie"`
	TotalPI        int `json:"total_pi"`
}

func ReportItemChildrenCount(db *gorm.DB) (TotalCounts, error) {
	var totals TotalCounts

	// Count products with at least one item
	var totalProductsCount int64
	db.Model(&models.Product{}).
		Where("fabrics <> '[]' OR trims <> '[]' OR packing <> '[]' OR mis <> '[]' OR other <> '[]'").
		Where("deleted_at IS NULL").
		Count(&totalProductsCount)
	totals.TotalProducts = int(totalProductsCount)


	// Count Fabrics using jsonb_array_length
	type CountResult struct {
		Total int
	}

	// Fabrics
	var fabricResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(fabrics)), 0)::int as total
		FROM products 
		WHERE fabrics <> '[]' 
		AND fabrics IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&fabricResult)
	totals.TotalFabrics = fabricResult.Total

	// Trims
	var trimResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(trims)), 0)::int as total
		FROM products 
		WHERE trims <> '[]' 
		AND trims IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&trimResult)
	totals.TotalTrims = trimResult.Total

	// Packing
	var packingResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(packing)), 0)::int as total
		FROM products 
		WHERE packing <> '[]' 
		AND packing IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&packingResult)
	totals.TotalPacking = packingResult.Total

	// MIS
	var misResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(mis)), 0)::int as total
		FROM products 
		WHERE mis <> '[]' 
		AND mis IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&misResult)
	totals.TotalMIS = misResult.Total

	// Other
	var otherResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(other)), 0)::int as total
		FROM products 
		WHERE other <> '[]' 
		AND other IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&otherResult)
	totals.TotalOther = otherResult.Total

	// ItemSets
	var itemSetsResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(item_sets)), 0)::int as total
		FROM products 
		WHERE item_sets <> '[]' 
		AND item_sets IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&itemSetsResult)
	totals.TotalItemSets = itemSetsResult.Total

	// OrderBreak
	var orderBreakResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(order_break)), 0)::int as total
		FROM products 
		WHERE order_break <> '[]' 
		AND order_break IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&orderBreakResult)
	totals.TotalOrderBreak = orderBreakResult.Total

	// Feasibility
	var feasibilityResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(feasibility)), 0)::int as total
		FROM products 
		WHERE feasibility <> '[]' 
		AND feasibility IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&feasibilityResult)
	totals.TotalFeasibility = feasibilityResult.Total

	// FeasibilitySub
	var feasibilitySubResult CountResult
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(feasibility_sub)), 0)::int as total
		FROM products 
		WHERE feasibility_sub <> '[]' 
		AND feasibility_sub IS NOT NULL 
		AND deleted_at IS NULL
	`).Scan(&feasibilitySubResult)
	totals.TotalFeasibilitySub = feasibilitySubResult.Total

	// Count nested children (suppliers, CAD, IE, PI) from all item types
	// Fabrics children
	db.Raw(`
		SELECT COALESCE(SUM(
			jsonb_array_length(fabric_item->'supplierDataModel') +
			jsonb_array_length(fabric_item->'cadInformationModel') +
			jsonb_array_length(fabric_item->'ieInformationModel') +
			jsonb_array_length(fabric_item->'piList')
		), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.fabrics) as fabric_item
		WHERE p.fabrics <> '[]' 
		AND p.fabrics IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&fabricResult)

	var fabricSuppliers, fabricCAD, fabricIE, fabricPI CountResult

	// Fabric Suppliers
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(fabric_item->'supplierDataModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.fabrics) as fabric_item
		WHERE p.fabrics <> '[]' 
		AND p.fabrics IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&fabricSuppliers)
	totals.TotalSuppliers += fabricSuppliers.Total

	// Fabric CAD
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(fabric_item->'cadInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.fabrics) as fabric_item
		WHERE p.fabrics <> '[]' 
		AND p.fabrics IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&fabricCAD)
	totals.TotalCAD += fabricCAD.Total

	// Fabric IE
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(fabric_item->'ieInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.fabrics) as fabric_item
		WHERE p.fabrics <> '[]' 
		AND p.fabrics IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&fabricIE)
	totals.TotalIE += fabricIE.Total

	// Fabric PI
	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(fabric_item->'piList')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.fabrics) as fabric_item
		WHERE p.fabrics <> '[]' 
		AND p.fabrics IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&fabricPI)
	totals.TotalPI += fabricPI.Total

	// Trims children
	var trimSuppliers, trimCAD, trimIE, trimPI CountResult

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(trim_item->'supplierDataModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.trims) as trim_item
		WHERE p.trims <> '[]' 
		AND p.trims IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&trimSuppliers)
	totals.TotalSuppliers += trimSuppliers.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(trim_item->'cadInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.trims) as trim_item
		WHERE p.trims <> '[]' 
		AND p.trims IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&trimCAD)
	totals.TotalCAD += trimCAD.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(trim_item->'ieInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.trims) as trim_item
		WHERE p.trims <> '[]' 
		AND p.trims IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&trimIE)
	totals.TotalIE += trimIE.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(trim_item->'piList')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.trims) as trim_item
		WHERE p.trims <> '[]' 
		AND p.trims IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&trimPI)
	totals.TotalPI += trimPI.Total

	// Packing children
	var packingSuppliers, packingCAD, packingIE, packingPI CountResult

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(packing_item->'supplierDataModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.packing) as packing_item
		WHERE p.packing <> '[]' 
		AND p.packing IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&packingSuppliers)
	totals.TotalSuppliers += packingSuppliers.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(packing_item->'cadInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.packing) as packing_item
		WHERE p.packing <> '[]' 
		AND p.packing IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&packingCAD)
	totals.TotalCAD += packingCAD.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(packing_item->'ieInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.packing) as packing_item
		WHERE p.packing <> '[]' 
		AND p.packing IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&packingIE)
	totals.TotalIE += packingIE.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(packing_item->'piList')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.packing) as packing_item
		WHERE p.packing <> '[]' 
		AND p.packing IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&packingPI)
	totals.TotalPI += packingPI.Total

	// MIS children
	var misSuppliers, misCAD, misIE, misPI CountResult

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(mis_item->'supplierDataModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.mis) as mis_item
		WHERE p.mis <> '[]' 
		AND p.mis IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&misSuppliers)
	totals.TotalSuppliers += misSuppliers.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(mis_item->'cadInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.mis) as mis_item
		WHERE p.mis <> '[]' 
		AND p.mis IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&misCAD)
	totals.TotalCAD += misCAD.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(mis_item->'ieInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.mis) as mis_item
		WHERE p.mis <> '[]' 
		AND p.mis IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&misIE)
	totals.TotalIE += misIE.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(mis_item->'piList')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.mis) as mis_item
		WHERE p.mis <> '[]' 
		AND p.mis IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&misPI)
	totals.TotalPI += misPI.Total

	// Other children
	var otherSuppliers, otherCAD, otherIE, otherPI CountResult

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(other_item->'supplierDataModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.other) as other_item
		WHERE p.other <> '[]' 
		AND p.other IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&otherSuppliers)
	totals.TotalSuppliers += otherSuppliers.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(other_item->'cadInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.other) as other_item
		WHERE p.other <> '[]' 
		AND p.other IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&otherCAD)
	totals.TotalCAD += otherCAD.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(other_item->'ieInformationModel')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.other) as other_item
		WHERE p.other <> '[]' 
		AND p.other IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&otherIE)
	totals.TotalIE += otherIE.Total

	db.Raw(`
		SELECT COALESCE(SUM(jsonb_array_length(other_item->'piList')), 0)::int as total
		FROM products p,
		jsonb_array_elements(p.other) as other_item
		WHERE p.other <> '[]' 
		AND p.other IS NOT NULL 
		AND p.deleted_at IS NULL
	`).Scan(&otherPI)
	totals.TotalPI += otherPI.Total

	fmt.Printf("\n=== MIGRATION REPORT ===\n")
	fmt.Printf("Total Products: %d\n", totals.TotalProducts)
	fmt.Printf("\nItem Counts:\n")
	fmt.Printf("  - Fabrics: %d\n", totals.TotalFabrics)
	fmt.Printf("  - Trims: %d\n", totals.TotalTrims)
	fmt.Printf("  - Packing: %d\n", totals.TotalPacking)
	fmt.Printf("  - MIS: %d\n", totals.TotalMIS)
	fmt.Printf("  - Other: %d\n", totals.TotalOther)
	fmt.Printf("  - ItemSets: %d\n", totals.TotalItemSets)
	fmt.Printf("  - OrderBreak: %d\n", totals.TotalOrderBreak)
	fmt.Printf("  - Feasibility: %d\n", totals.TotalFeasibility)
	fmt.Printf("  - FeasibilitySub: %d\n", totals.TotalFeasibilitySub)
	fmt.Printf("\nNested Children Counts:\n")
	fmt.Printf("  - Suppliers: %d\n", totals.TotalSuppliers)
	fmt.Printf("  - CAD: %d\n", totals.TotalCAD)
	fmt.Printf("  - IE: %d\n", totals.TotalIE)
	fmt.Printf("  - PI: %d\n", totals.TotalPI)
	fmt.Printf("========================\n\n")

	return totals, nil
}