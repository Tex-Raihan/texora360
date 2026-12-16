package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"strconv"
	"strings"

	"encoding/json"
	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
)

type OrderItemResponse struct {
	OrderNo string   `json:"orderNo"`
	Style   string   `json:"style"`
	RowData []string `json:"rowData"`
}

// GET /suppliers/list
// Returns distinct supplier id and name pairs
func GetSupplierList(c *gin.Context) {
	q := strings.TrimSpace(c.Query("q"))

	type SupplierItem struct {
		ID   uint   `json:"id"`
		Name string `json:"name"`
	}

	var suppliers []SupplierItem

	query := config.DB.Model(&models.Supplier{}).
		Select("id, name").
		Where("deleted_at IS NULL").
		Where("name IS NOT NULL AND name != ''").
		Order("name ASC")

	if q != "" {
		query = query.Where("name ILIKE ?", "%"+q+"%")
	}

	err := query.Scan(&suppliers).Error
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"suppliers": suppliers,
		"count":     len(suppliers),
	})
}

// GET /pq/orderno
// Returns a list of all distinct order numbers
func GetOrderNoList(c *gin.Context) {
	//supplierName := strings.TrimSpace(c.Query("supplier"))
	supplierID := strings.TrimSpace(c.Query("supplier_id"))

	var orderNos []string

	query := config.DB.Model(&models.PriceQuotation{}).
		Distinct().
		Select("cs_order_id").
		Where("cs_order_id IS NOT NULL AND cs_order_id != ''").
		Where("status = ?", "6700_pq_ceo_approved").
		Where("deleted_at IS NULL")

	if supplierID != "" {
		query = query.Where("supplier_id = ?", supplierID)
	}
	//  else if supplierName != "" {
	// 	query = query.Where("TRIM(LOWER(supplier)) = TRIM(LOWER(?))", supplierName)
	// }

	err := query.Order("cs_order_id").Pluck("cs_order_id", &orderNos).Error
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"order_numbers": orderNos})
}

func GetStyleNoList(c *gin.Context) {
	supplierName := strings.TrimSpace(c.Query("supplier"))
	supplierID := strings.TrimSpace(c.Query("supplier_id"))

	var styleNos []string

	query := config.DB.Model(&models.PriceQuotation{}).
		Distinct().
		Select("csstyle").
		Where("csstyle IS NOT NULL AND csstyle != ''").
		Where("status = ?", "6700_pq_ceo_approved").
		Where("deleted_at IS NULL")

	if supplierID != "" {
		query = query.Where("supplier_id = ?", supplierID)
	} else if supplierName != "" {
		query = query.Where("TRIM(LOWER(supplier)) = TRIM(LOWER(?))", supplierName)
	}

	err := query.Order("csstyle").Pluck("csstyle", &styleNos).Error
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"style_numbers": styleNos})
}

func itemHasSupplier(suppliers []models.PriceQuotation, supplier string) bool {
	if supplier == "" {
		return true // no filtering
	}

	// Normalize the search supplier (lowercase, trim spaces)
	normalizedSupplier := strings.ToLower(strings.TrimSpace(supplier))

	for _, s := range suppliers {
		// Normalize the database supplier name
		normalizedName := strings.ToLower(strings.TrimSpace(s.Supplier))

		if normalizedName == normalizedSupplier {
			return true
		}
	}
	return false
}

// GET /products/product_info?order_no=12345&supplier=SupplierName
// Returns style and item names with categories for a specific order number
func GetProductInfoList(c *gin.Context) {
	orderNo := strings.TrimSpace(c.Query("order_no"))
	style := strings.TrimSpace(c.Query("style"))
	supplier := strings.TrimSpace(c.Query("supplier"))
	supplierID := strings.TrimSpace(c.Query("supplier_id"))

	if orderNo == "" && style == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "either order_no or style is required"})
		return
	}

	if supplier == "" && supplierID == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "supplier or supplier_id is required"})
		return
	}

	type ItemWithUSN struct {
		Name     string `json:"name"`
		USN      string `json:"usn"`
		Category string `json:"category"`
	}

	// --- build PQ query ---
	query := config.DB.Model(&models.PriceQuotation{}).
		Where("deleted_at IS NULL").
		Where("status = ?", "6700_pq_ceo_approved").
		Where("item  IS NOT NULL AND item  != ''").
		Where("usn   IS NOT NULL AND usn   != ''")

	// filter by order_no OR style via cs_order_id / cs_style
	if orderNo != "" {
		query = query.Where("cs_order_id = ?", orderNo)
	} else {
		query = query.Where("csstyle = ?", style)
	}

	// filter by supplier — prefer ID match
	if supplierID != "" {
		query = query.Where("supplier_id = ?", supplierID)
	} else {
		query = query.Where("TRIM(LOWER(supplier)) = TRIM(LOWER(?))", supplier)
	}

	type PQRow struct {
		Item      string `gorm:"column:item"`
		Usn       string `gorm:"column:usn"`
		Category  string `gorm:"column:category"`
		CSOrderId string `gorm:"column:cs_order_id"`
		CSStyle   string `gorm:"column:csstyle"`
	}

	var pqRows []PQRow
	err := query.
		Distinct("item, usn, category, cs_order_id, csstyle").
		Select("item, usn, category, cs_order_id, csstyle").
		Scan(&pqRows).Error

	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "database error: " + err.Error()})
		return
	}

	if len(pqRows) == 0 {
		c.JSON(http.StatusNotFound, gin.H{
			"error":   "no items found",
			"message": "No CEO-approved items found for this order and supplier combination",
		})
		return
	}

	// build response
	var itemsWithUSN []ItemWithUSN
	for _, row := range pqRows {
		itemsWithUSN = append(itemsWithUSN, ItemWithUSN{
			Name:     strings.TrimSpace(row.Item),
			USN:      strings.TrimSpace(row.Usn),
			Category: strings.TrimSpace(row.Category),
		})
	}

	// get order_no and style from first row
	responseOrderNo := pqRows[0].CSOrderId
	responseStyle := pqRows[0].CSStyle

	c.JSON(http.StatusOK, gin.H{
		"order_no": responseOrderNo,
		"style":    responseStyle,
		"items":    itemsWithUSN,
		"count":    len(itemsWithUSN),
	})
}

//Helper function remains same
// func itemHasSupplier(suppliers []models.SupplierDataModel, targetSupplier string) bool {
// 	if targetSupplier == "" {
// 		return true
// 	}
// 	for _, s := range suppliers {
// 		if strings.EqualFold(strings.TrimSpace(s.SupplierName), targetSupplier) {
// 			return true
// 		}
// 	}
// 	return false
// }


// ─────────────────────────────────────────────────────────────────────────────
// Shared flat result structs (used by raw JOIN queries per category)
// ─────────────────────────────────────────────────────────────────────────────

type itemQueryResult struct {
	// common fields across all categories
	ItemID               uint    `gorm:"column:item_id"`
	Um                   string  `gorm:"column:um"`
	Usn                  string  `gorm:"column:usn"`
	Yy                   float64 `gorm:"column:yy"`
	Price                float64 `gorm:"column:price"`
	Wastage              float64 `gorm:"column:wastage"`
	TotalReq             float64 `gorm:"column:total_req"`
	TotalProjectedAmount float64 `gorm:"column:total_projected_amount"`
	TotalPiQty           float64 `gorm:"column:total_pi_qty"`
	TotalPiPrice         float64 `gorm:"column:total_pi_price"`
	TotalPiValue         float64 `gorm:"column:total_pi_value"`
	ReviseConsumption    string  `gorm:"column:revise_consumption"` // from CAD
	// fabric-only
	Construction            string   `gorm:"column:construction"`
	Count                   string   `gorm:"column:count"`
	SolidAop                string   `gorm:"column:solid_aop"`
	ApprovedPrices          *float64 `gorm:"column:approved_prices"`
	FinalizedSupplier       string   `gorm:"column:finalized_supplier"`
	// generic item name (fabrics uses fabric_name, others use item)
	ItemName                string  `gorm:"column:item_name"`
	// product fields
	ProductStyle   string  `gorm:"column:style"`
	ProductOrderNo string  `gorm:"column:order_no"`
	ProductQty     int     `gorm:"column:qty"`
	// description (trims/packing/mis/other)
	Description string `gorm:"column:description"`
}

type pqQueryResult struct {
	Supplier      string  `gorm:"column:supplier"`
	ApprovedPrice float64 `gorm:"column:approved_price"`
}

// ─────────────────────────────────────────────────────────────────────────────
// category → (table, item name column, pq category string)
// ─────────────────────────────────────────────────────────────────────────────
type categoryMeta struct {
	table       string // e.g. "fabrics"
	nameCol     string // e.g. "fabric_name" or "item" or "item_type"
	pqCategory  string // as stored in price_quotations.category
	displaySuffix string // appended to item name in row output
}

var categoryMap = map[string]categoryMeta{
	"fabrics":         {table: "fabrics",  nameCol: "fabric_name", pqCategory: "fabric",        displaySuffix: "fabrics"},
	"fabric":          {table: "fabrics",  nameCol: "fabric_name", pqCategory: "fabric",        displaySuffix: "fabrics"},
	"trims":           {table: "trims",    nameCol: "item",        pqCategory: "stitching trim", displaySuffix: "trims"},
	"trim":            {table: "trims",    nameCol: "item",        pqCategory: "stitching trim", displaySuffix: "trims"},
	"stitching trim":  {table: "trims",    nameCol: "item",        pqCategory: "stitching trim", displaySuffix: "trims"},
	"packing":         {table: "packings", nameCol: "item",        pqCategory: "packing",        displaySuffix: "packing"},
	"packings":        {table: "packings", nameCol: "item",        pqCategory: "packing",        displaySuffix: "packing"},
	"mis":             {table: "mis",      nameCol: "item_type",   pqCategory: "subcontracting", displaySuffix: "mis"},
	"subcontracting":  {table: "mis",      nameCol: "item_type",   pqCategory: "subcontracting", displaySuffix: "mis"},
	"other":           {table: "others",   nameCol: "item_type",   pqCategory: "other charge",   displaySuffix: "other"},
	"others":          {table: "others",   nameCol: "item_type",   pqCategory: "other charge",   displaySuffix: "other"},
	"other charge":    {table: "others",   nameCol: "item_type",   pqCategory: "other charge",   displaySuffix: "other"},
}

// ─────────────────────────────────────────────────────────────────────────────
// GET /products/itemdata
// ─────────────────────────────────────────────────────────────────────────────
func GetProductItemData(c *gin.Context) {
	orderNo      := strings.TrimSpace(c.Query("order_no"))
	category     := strings.TrimSpace(c.Query("category"))
	itemName     := strings.TrimSpace(c.Query("item_name"))
	supplierName := strings.TrimSpace(c.Query("supplier"))
	supplierID   := strings.TrimSpace(c.Query("supplier_id"))
	piType       := strings.TrimSpace(c.Query("type"))
	usn          := strings.TrimSpace(c.Query("usn"))

	// --- Input validation ---
	if orderNo == "" || category == "" || itemName == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "order_no, category, and item_name are required",
		})
		return
	}
	if supplierName == "" && supplierID == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "supplier name or supplier_id is required",
		})
		return
	}

	fmt.Printf("\n%s\n🔍 GetProductItemData\n%s\n", strings.Repeat("=", 70), strings.Repeat("=", 70))
	fmt.Printf("   Order No:    %s\n", orderNo)
	fmt.Printf("   Category:    %s\n", category)
	fmt.Printf("   Item Name:   %s\n", itemName)
	fmt.Printf("   USN:         %s (duplicate-check only)\n", usn)
	fmt.Printf("   Supplier:    %s\n", supplierName)
	fmt.Printf("   Supplier ID: %s\n", supplierID)
	fmt.Printf("%s\n", strings.Repeat("=", 70))

	// --- Duplicate check ---
	if existingItemsParam := c.Query("existing_items"); existingItemsParam != "" && usn != "" {
		currentKey := orderNo + ":" + usn
		for _, existing := range strings.Split(existingItemsParam, ",") {
			if strings.TrimSpace(existing) == currentKey {
				c.JSON(http.StatusConflict, gin.H{
					"error":     "duplicate_item",
					"message":   fmt.Sprintf("Item '%s' with USN '%s' from CS '%s' is already added", itemName, usn, orderNo),
					"cs_number": orderNo,
					"item_name": itemName,
					"usn":       usn,
				})
				return
			}
		}
	}

	// --- Resolve category meta ---
	normalize := func(s string) string {
		return strings.ToLower(strings.Join(strings.Fields(strings.TrimSpace(s)), " "))
	}

	meta, ok := categoryMap[normalize(category)]
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid category: " + category})
		return
	}

	// ─────────────────────────────────────────────────────────────────────────
	// Query 1 — item + CAD via JOIN
	// Fetches exactly one item row matched by order + category table + item name,
	// LEFT JOINs CAD to get revise_consumption (null-safe, first record only).
	// ─────────────────────────────────────────────────────────────────────────
	var result itemQueryResult

	err := config.DB.Raw(fmt.Sprintf(`
		SELECT
			t.id            AS item_id,
			t.%s            AS item_name,
			t.usn,
			t.um,
			t.yy,
			t.price,
			t.wastage,
			t.total_req,
			t.total_projected_amount,
			t.total_pi_qty,
			t.total_pi_price,
			t.total_pi_value,
			COALESCE(cd.revise_consumption, '')  AS revise_consumption,
			p.style                              AS style,
			p.order_no                           AS order_no,
			p.qty                                AS qty,
			%s
		FROM %s t
		INNER JOIN products p ON p.id = t.product_id
		LEFT JOIN LATERAL (
			SELECT revise_consumption
			FROM   cad_informations
			WHERE  %s_id = t.id
			LIMIT  1
		) cd ON true
		WHERE p.order_no        = ?
		  AND p.deleted_at      IS NULL
		  AND t.deleted_at      IS NULL
		  AND LOWER(TRIM(t.%s)) = LOWER(TRIM(?))
		LIMIT 1
	`,
		meta.nameCol,
		fabricExtraColumns(meta.table),   // extra SELECT cols for fabrics only
		meta.table,
		singularTable(meta.table),        // cad FK column name e.g. "fabric_id"
		meta.nameCol,
	), orderNo, itemName).Scan(&result).Error

	if err != nil || result.ItemID == 0 {
		c.JSON(http.StatusNotFound, gin.H{
			"error":   "item not found",
			"message": fmt.Sprintf("Item '%s' not found in category '%s' for order '%s'", itemName, category, orderNo),
		})
		return
	}

	fmt.Printf("   ✅ Item matched — ID: %d | Name: %s\n", result.ItemID, result.ItemName)

	// ─────────────────────────────────────────────────────────────────────────
	// Query 2 — approved price from price_quotations
	// Prefers supplier_id match; falls back to supplier name.
	// ─────────────────────────────────────────────────────────────────────────
	var pq pqQueryResult

	pqQuery := config.DB.Model(&models.PriceQuotation{}).
		Select("supplier, approved_price").
		Where("cs_order_id  = ?", orderNo).
		Where("LOWER(TRIM(category)) = LOWER(TRIM(?))", meta.pqCategory).
		Where("LOWER(TRIM(item))     = LOWER(TRIM(?))", itemName).
		Where("status       = ?", "6700_pq_ceo_approved").
		Where("deleted_at   IS NULL")

	if supplierID != "" {
		pqQuery = pqQuery.Where("supplier_id = ?", supplierID)
	} else {
		pqQuery = pqQuery.Where("LOWER(TRIM(supplier)) = LOWER(TRIM(?))", supplierName)
	}

	pqErr := pqQuery.First(&pq).Error

	// Supplier existence check — if no PQ record found, supplier mismatch
	if pqErr != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "supplier_mismatch",
			"message": fmt.Sprintf("Supplier '%s' not found for item '%s'", supplierName, itemName),
		})
		return
	}

	fmt.Printf("   ✅ PQ matched — Supplier: %s | Approved Price: %.4f\n", pq.Supplier, pq.ApprovedPrice)

	// Fabric-only fallbacks
	approvedPrice    := pq.ApprovedPrice
	approvedSupplier := pq.Supplier

	if normalize(category) == "fabrics" || normalize(category) == "fabric" {
		if approvedPrice == 0 && result.ApprovedPrices != nil {
			approvedPrice = *result.ApprovedPrices
		}
		if approvedSupplier == "" && result.FinalizedSupplier != "" {
			approvedSupplier = strings.TrimSpace(result.FinalizedSupplier)
		}
	}

	// ─────────────────────────────────────────────────────────────────────────
	// Build row data
	// ─────────────────────────────────────────────────────────────────────────
	rowData, itemID := buildRowData(result, meta, approvedSupplier, approvedPrice, piType)

	fmt.Printf("✅ Returning row data — Item: %s | Supplier: %s | Item ID: %d\n", itemName, approvedSupplier, itemID)

	c.JSON(http.StatusOK, gin.H{
		"row_data": rowData,
		"item_id":  itemID,
	})
}

// fabricExtraColumns returns additional SELECT expressions for the fabrics table only.
// Other tables return empty string — their description comes from a single "description" column.
func fabricExtraColumns(table string) string {
	if table == "fabrics" {
		return `
			t.construction,
			t.count,
			t.solid_aop,
			t.approved_prices,
			t.finalized_supplier,
			'' AS description`
	}
	return `
		'' AS construction,
		'' AS count,
		'' AS solid_aop,
		NULL AS approved_prices,
		'' AS finalized_supplier,
		t.description AS description`
}

// singularTable returns the singular form used as FK column prefix in cad_informations.
// e.g. "fabrics" → "fabric", "packings" → "packing"
func singularTable(table string) string {
	switch table {
	case "fabrics":
		return "fabric"
	case "trims":
		return "trim"
	case "packings":
		return "packing"
	case "mis":
		return "mis"
	case "others":
		return "other"
	default:
		return strings.TrimSuffix(table, "s")
	}
}

// ─────────────────────────────────────────────────────────────────────────────
// buildRowData — assembles the 27-column row from already-resolved data.
// No DB calls. No type switches. Pure mapping + calculation.
// ─────────────────────────────────────────────────────────────────────────────
func buildRowData(
	r        itemQueryResult,
	meta     categoryMeta,
	approvedSupplier string,
	approvedPrice    float64,
	piType   string, // reserved for future use
) ([]string, uint) {

	// Item display name e.g. "Cotton - fabrics"
	itemDisplayName := r.ItemName + " - " + meta.displaySuffix

	// Item description — fabrics builds from 3 fields, others use description column
	itemDescription := r.Description
	if meta.table == "fabrics" {
		itemDescription = fmt.Sprintf("%s | %s | %s", r.Construction, r.Count, r.SolidAop)
	}

	// Parse revise consumption (stored as string in CAD)
	reviseConsumption := 0.0
	if r.ReviseConsumption != "" {
		if val, err := strconv.ParseFloat(r.ReviseConsumption, 64); err == nil {
			reviseConsumption = val
		}
	}

	// Total allowed qty calculation
	// PC/PCS/PIECE → count-based, use totalReq directly
	// All others   → (order qty × revise consumption) − earlier PI qty
	totalOrderQty   := float64(r.ProductQty)
	totalAllowedQty := 0.0

	switch strings.ToLower(strings.TrimSpace(r.Um)) {
	case "pc", "pcs", "piece":
		totalAllowedQty = r.TotalReq
	default:
		totalAllowedQty = (totalOrderQty * reviseConsumption) - r.TotalPiQty
	}

	if meta.table == "fabrics" {
		fmt.Printf("\n✓ Fabric: %s\n", r.ItemName)
		fmt.Printf("  Approved Supplier:  %s\n",   approvedSupplier)
		fmt.Printf("  Approved Price:     %.4f\n",  approvedPrice)
		fmt.Printf("  Earlier PI Qty:     %.4f\n",  r.TotalPiQty)
		fmt.Printf("  Earlier PI Value:   %.4f\n",  r.TotalPiValue)
		fmt.Printf("  Total PI Price:     %.4f\n",  r.TotalPiPrice)
		fmt.Printf("  Revise Consumption: %.4f\n",  reviseConsumption)
		fmt.Printf("  Total Allowed Qty:  %.4f\n",  totalAllowedQty)
	}

	// 27-column row — indices 0–26
	return []string{
		r.ProductStyle,                          // 0:  Style No
		r.ProductOrderNo,                        // 1:  CS Number
		itemDisplayName,                         // 2:  Item Name
		itemDescription,                         // 3:  Item Description
		r.Usn,                                   // 4:  USN
		r.Um,                                    // 5:  UM
		fmt.Sprintf("%.0f", totalOrderQty),      // 6:  Garments Order Qty
		fmt.Sprintf("%.4f", r.Yy),               // 7:  Costing Consumption
		fmt.Sprintf("$%.4f", r.Price),           // 8:  Costing Price
		fmt.Sprintf("%.4f%%", r.Wastage),        // 9:  Wastage
		fmt.Sprintf("%.4f", r.TotalReq),         // 10: Total Qty as per initial CS
		fmt.Sprintf("$%.4f", r.TotalProjectedAmount), // 11: Costing Value
		fmt.Sprintf("%.10f", approvedPrice),     // 12: Approved Price
		approvedSupplier,                        // 13: Approved Supplier
		fmt.Sprintf("%.4f", reviseConsumption),  // 14: Revise Consumption
		fmt.Sprintf("%.4f", r.TotalPiQty),       // 15: Earlier PI Qty
		fmt.Sprintf("%.4f", r.TotalPiValue),     // 16: Earlier PI Value
		fmt.Sprintf("%.4f", totalAllowedQty),    // 17: Total Allowed Qty
		"",                                      // 18: Item Name As per PI   (frontend fills)
		"",                                      // 19: PI Qty                (frontend fills)
		"",                                      // 20: PI UM                 (frontend fills)
		"",                                      // 21: PI Price              (frontend fills)
		"",                                      // 22: PI Value              (frontend fills)
		fmt.Sprintf("%.4f", r.TotalPiValue),     // 23: Total PI Value
		fmt.Sprintf("%.4f", r.TotalPiQty),       // 24: Total PI Qty As of Now
		"",                                      // 25: Excess/Short          (frontend calculates)
		"",                                      // 26: Excess/Short Value    (frontend calculates)
	}, r.ItemID
}
func parseJSONFloatSlice(data datatypes.JSON) []float64 {
	var result []float64
	if data == nil {
		return result
	}
	_ = json.Unmarshal(data, &result)
	return result
}

func sumJSONFloatSlice(data datatypes.JSON) float64 {
	total := 0.0
	for _, v := range parseJSONFloatSlice(data) {
		total += v
	}
	return total
}
func appendPIValueEntry(existing datatypes.JSON, piNumber string, value float64) datatypes.JSON {
	var entries []models.PIValueEntry
	if existing != nil {
		_ = json.Unmarshal(existing, &entries)
	}
	entries = append(entries, models.PIValueEntry{
		PINumber: piNumber,
		Value:    value,
	})
	result, _ := json.Marshal(entries)
	return datatypes.JSON(result)
}

func sumPIValueEntries(data datatypes.JSON) float64 {
	var entries []models.PIValueEntry
	if data == nil {
		return 0
	}
	_ = json.Unmarshal(data, &entries)
	total := 0.0
	for _, e := range entries {
		total += e.Value
	}
	return total
}
func updatePIValueEntry(existing datatypes.JSON, piNumber string, value float64) datatypes.JSON {
	var entries []models.PIValueEntry
	if existing != nil {
		_ = json.Unmarshal(existing, &entries)
	}

	found := false
	for i, e := range entries {
		if e.PINumber == piNumber {
			entries[i].Value = value
			found = true
			break
		}
	}

	// Fallback: if this PI number isn't in the array yet, append it
	if !found {
		entries = append(entries, models.PIValueEntry{
			PINumber: piNumber,
			Value:    value,
		})
	}

	result, _ := json.Marshal(entries)
	return datatypes.JSON(result)
}
