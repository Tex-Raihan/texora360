package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
)

// StyleRowData represents one PO+Color row in the response
type StyleRowData struct {
	// ── Static item info (same for every row) ──────────────────────────────
	StyleNumber     string `json:"style_number"`
	CostingNumber   string `json:"costing_number"`
	ItemName        string `json:"item_name"`
	ItemDescription string `json:"item_description"`
	USN             string `json:"usn"`
	UM              string `json:"um"`
	GSM             string `json:"gsm"`

	// ── Per PO+Color ────────────────────────────────────────────────────────
	BuyerPO string `json:"buyer_po"`
	Color   string `json:"color"`

	// Size-wise Garments Qty  (map: size -> qty)
	SizeWiseGarmentsQty map[string]int `json:"size_wise_garments_qty"`
	GarmentsOrderQty    int            `json:"garments_order_qty"` // sum of all sizes in this PO+Color

	// Derived from item
	ApprovedConsumptionWithAllowance float64 `json:"approved_consumption_with_allowance"` // reviseConsumption
	TotalMaterialsReqQty             float64 `json:"total_materials_req_qty"`             // totalReq

	// Earlier Booked Qty (size-wise, from EarlierPiQty distributed by size ratio or stored separately)
	// For now we store the total earlierPiQty and leave size-wise as zeros unless you have size-wise data
	SizeWiseEarlierBookedQty map[string]float64 `json:"size_wise_earlier_booked_qty"`
	TotalEarlierBookedQty    float64            `json:"total_earlier_booked_qty"`

	// Balance to Book = TotalMaterialsReqQty - TotalEarlierBookedQty
	BalanceToBook float64 `json:"balance_to_book"`

	// New Mat. Booking Qty (size-wise)
	// Formula: (SizeWiseGarmentsQty[size] * ApprovedConsumption) - SizeWiseEarlierBookedQty[size]
	SizeWiseNewMatBookingQty map[string]float64 `json:"size_wise_new_mat_booking_qty"`
	TotalMatQty              float64            `json:"total_mat_qty"` // sum of SizeWiseNewMatBookingQty
}

// itemCommonData holds extracted common fields from any item category
type itemCommonData struct {
	ItemName              string
	ItemDescription       string
	USN                   string
	UM                    string
	GSM                   string
	ReviseConsumption     float64
	TotalReq              float64
	EarlierSizeBreakdown  string
	TotalEarlierBookedQty float64
}

// GetProductItemStyleData returns style/order-break rows for a given item
//
// Query params:
//
//	order_no   – CS / Costing Number
//	category   – fabrics | trims | packing | mis | other
//	item_name  – item name as stored in DB
//	usn        – USN of the item
func GetProductItemStyleData(c *gin.Context) {
	orderNo := strings.TrimSpace(c.Query("order_no"))
	category := strings.TrimSpace(c.Query("category"))
	itemName := strings.TrimSpace(c.Query("item_name"))
	usn := strings.TrimSpace(c.Query("usn"))

	fmt.Printf("\n%s\n", strings.Repeat("=", 70))
	fmt.Printf("🔍 GetProductItemStyleData Called\n")
	fmt.Printf("%s\n", strings.Repeat("=", 70))
	fmt.Printf("   Order No : %s\n", orderNo)
	fmt.Printf("   Category : %s\n", category)
	fmt.Printf("   Item Name: %s\n", itemName)
	fmt.Printf("   USN      : %s\n", usn)
	fmt.Printf("%s\n", strings.Repeat("=", 70))

	if orderNo == "" || category == "" || itemName == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "order_no, category, and item_name are required"})
		return
	}

	// ── 1. Load Product with OrderBreak + the requested item category ──────
	var product models.Product
	db := config.DB.
		Preload("OrderBreak").
		Where("order_no = ?", orderNo)

	// Preload only the needed category to keep the query lean
	switch category {
	case "fabrics":
		db = db.Preload("Fabrics").Preload("Fabrics.CadInformationModel")
	case "trims":
		db = db.Preload("Trims").Preload("Trims.CadInformationModel")
	case "packing":
		db = db.Preload("Packing").Preload("Packing.CadInformationModel")
	case "mis":
		db = db.Preload("Mis").Preload("Mis.CadInformationModel")
	case "other":
		db = db.Preload("Other").Preload("Other.CadInformationModel")
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid category"})
		return
	}

	if err := db.First(&product).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "order not found"})
		return
	}

	// ── 2. Extract common item fields ──────────────────────────────────────
	common, err := extractItemCommonData(product, category, itemName, usn)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"error":   "item not found",
			"details": err.Error(),
		})
		return
	}

	fmt.Printf("✅ Item found: %s | USN: %s | ReviseConsumption: %.4f | TotalReq: %.4f\n",
		common.ItemName, common.USN, common.ReviseConsumption, common.TotalReq)

	// ── 3. Build one row per PO+Color from OrderBreak ──────────────────────
	if len(product.OrderBreak) == 0 {
		c.JSON(http.StatusOK, gin.H{
			"rows":    []StyleRowData{},
			"message": "no order break data found for this order",
		})
		return
	}

	var rows []StyleRowData

	for _, ob := range product.OrderBreak {
		// Parse size breakdown JSON  e.g. [{"size":"S","qty":2000},{"size":"M","qty":3000}]
		var sizeBreakdown []models.SizeQtyPair
		if ob.SizeBreakdown != "" {
			if jsonErr := json.Unmarshal([]byte(ob.SizeBreakdown), &sizeBreakdown); jsonErr != nil {
				fmt.Printf("⚠️  Failed to parse SizeBreakdown for PO %s Color %s: %v\n", ob.Po, ob.Color, jsonErr)
			}
		}

		// Build size-wise garments qty map & total
		sizeGarmentsQty := make(map[string]int)
		totalGarmentsQty := 0
		for _, sq := range sizeBreakdown {
			normalizedSize := normalizeSizeName(sq.Size)
			sizeGarmentsQty[normalizedSize] += sq.Qty
			totalGarmentsQty += sq.Qty
		}

		// ── Earlier Booked Qty ─────────────────────────────────────────────
		// NOTE: If you have size-wise earlier booked qty stored somewhere (e.g. a
		// separate PIBreak table), load it here. For now we distribute the item's
		// total EarlierPiQty proportionally across sizes based on garments ratio.
		sizeEarlierBooked := make(map[string]float64)
		totalEarlierBooked := 0.0

		if common.EarlierSizeBreakdown != "" {
			var earlierBreakdown []models.SizeQtyPair
			if err := json.Unmarshal([]byte(common.EarlierSizeBreakdown), &earlierBreakdown); err == nil {
				for _, sq := range earlierBreakdown {
					normalizedSize := normalizeSizeName(sq.Size)
					sizeEarlierBooked[normalizedSize] = float64(sq.Qty)
					totalEarlierBooked += float64(sq.Qty)
				}
			}
		}

		// ── Balance to Book ────────────────────────────────────────────────
		balanceToBook := common.TotalReq - totalEarlierBooked

		// ── New Mat. Booking Qty (size-wise) ──────────────────────────────
		// Formula: (sizeGarmentsQty[size] * approvedConsumption) - sizeEarlierBooked[size]
		sizeNewMatBooking := make(map[string]float64)
		totalMatQty := 0.0

		for size, gQty := range sizeGarmentsQty {
			newMatQty := (float64(gQty) * common.ReviseConsumption) - sizeEarlierBooked[size]
			if newMatQty < 0 {
				newMatQty = 0
			}
			sizeNewMatBooking[size] = newMatQty
			totalMatQty += newMatQty
		}

		row := StyleRowData{
			StyleNumber:     product.Style,
			CostingNumber:   product.OrderNo,
			ItemName:        common.ItemName,
			ItemDescription: common.ItemDescription,
			USN:             common.USN,
			UM:              common.UM,
			GSM:             common.GSM,

			BuyerPO: ob.Po,
			Color:   ob.Color,

			SizeWiseGarmentsQty: sizeGarmentsQty,
			GarmentsOrderQty:    totalGarmentsQty,

			ApprovedConsumptionWithAllowance: common.ReviseConsumption,
			TotalMaterialsReqQty:             common.TotalReq,

			SizeWiseEarlierBookedQty: sizeEarlierBooked,
			TotalEarlierBookedQty:    totalEarlierBooked,

			BalanceToBook: balanceToBook,

			SizeWiseNewMatBookingQty: sizeNewMatBooking,
			TotalMatQty:              totalMatQty,
		}

		rows = append(rows, row)

		fmt.Printf("   ✅ Row built → PO: %s | Color: %s | GarmentsQty: %d | TotalMat: %.4f\n",
			ob.Po, ob.Color, totalGarmentsQty, totalMatQty)
	}

	// Collect all unique size keys across all rows, preserving insertion order
seenSizes := make(map[string]bool)
var orderedSizes []string

for _, row := range rows {
    // Use the canonical order: iterate over the sizeBreakdown from each OrderBreak
    // We re-read from the rows' SizeWiseGarmentsQty keys in stable order
    for size := range row.SizeWiseGarmentsQty {
        if !seenSizes[size] {
            seenSizes[size] = true
            orderedSizes = append(orderedSizes, size)
        }
    }
}

// Sort sizes so frontend always gets a consistent column order
sort.Strings(orderedSizes)

c.JSON(http.StatusOK, gin.H{
    "rows":       rows,
    "size_names": orderedSizes,
})
}

// ── Helpers ────────────────────────────────────────────────────────────────────

// extractItemCommonData finds the matching item across all categories and returns
// the fields needed for the style sheet.
func extractItemCommonData(product models.Product, category, itemName, usn string) (*itemCommonData, error) {
	switch category {
	case "fabrics":
		for _, f := range product.Fabrics {
			if strings.TrimSpace(f.FabricName) == itemName && strings.TrimSpace(f.Usn) == usn {
				revCons := parseReviseConsumption(f.CadInformationModel)
				gsm := ""
				// Add GSM field if it exists in your Fabric model, e.g. f.Gsm
				return &itemCommonData{
					ItemName:              f.FabricName + " - fabrics",
					ItemDescription:       fmt.Sprintf("%s | %s | %s", f.Construction, f.Count, f.SolidAop),
					USN:                   f.Usn,
					UM:                    f.Um,
					GSM:                   gsm,
					ReviseConsumption:     revCons,
					TotalReq:              f.TotalReq,
					EarlierSizeBreakdown:  f.EarlierSizeBreakdown,
					TotalEarlierBookedQty: f.TotalEarlierBookedQty,
				}, nil
			}
		}

	case "trims":
		for _, t := range product.Trims {
			if strings.TrimSpace(t.Item) == itemName && strings.TrimSpace(t.Usn) == usn {
				revCons := parseReviseConsumptionTrim(t.CadInformationModel)
				return &itemCommonData{
					ItemName:              t.Item + " - trims",
					ItemDescription:       t.Description,
					USN:                   t.Usn,
					UM:                    t.Um,
					GSM:                   "",
					ReviseConsumption:     revCons,
					TotalReq:              t.TotalReq,
					EarlierSizeBreakdown:  t.EarlierSizeBreakdown,
					TotalEarlierBookedQty: t.TotalEarlierBookedQty,
				}, nil
			}
		}

	case "packing":
		for _, p := range product.Packing {
			if strings.TrimSpace(p.Item) == itemName && strings.TrimSpace(p.Usn) == usn {
				revCons := parseReviseConsumptionPacking(p.CadInformationModel)
				return &itemCommonData{
					ItemName:              p.Item + " - packing",
					ItemDescription:       p.Description,
					USN:                   p.Usn,
					UM:                    p.Um,
					GSM:                   "",
					ReviseConsumption:     revCons,
					TotalReq:              p.TotalReq,
					EarlierSizeBreakdown:  p.EarlierSizeBreakdown,
					TotalEarlierBookedQty: p.TotalEarlierBookedQty,
				}, nil
			}
		}

	case "mis":
		for _, m := range product.Mis {
			if strings.TrimSpace(m.ItemType) == itemName && strings.TrimSpace(m.Usn) == usn {
				revCons := parseReviseConsumptionMis(m.CadInformationModel)
				return &itemCommonData{
					ItemName:              m.ItemType + " - mis",
					ItemDescription:       m.Description,
					USN:                   m.Usn,
					UM:                    m.Um,
					GSM:                   "",
					ReviseConsumption:     revCons,
					TotalReq:              m.TotalReq,
					EarlierSizeBreakdown:  m.EarlierSizeBreakdown,
					TotalEarlierBookedQty: m.TotalEarlierBookedQty,
				}, nil
			}
		}

	case "other":
		for _, o := range product.Other {
			if strings.TrimSpace(o.ItemType) == itemName && strings.TrimSpace(o.Usn) == usn {
				revCons := parseReviseConsumptionOther(o.CadInformationModel)
				return &itemCommonData{
					ItemName:              o.ItemType + " - other",
					ItemDescription:       o.Description,
					USN:                   o.Usn,
					UM:                    o.Um,
					GSM:                   "",
					ReviseConsumption:     revCons,
					TotalReq:              o.TotalReq,
					EarlierSizeBreakdown:  o.EarlierSizeBreakdown,
					TotalEarlierBookedQty: o.TotalEarlierBookedQty,
				}, nil
			}
		}
	}

	return nil, fmt.Errorf("item '%s' with USN '%s' not found in category '%s'", itemName, usn, category)
}

// normalizeSizeName maps raw size strings (e.g. "S", "XL", "2XL") to canonical
// column names used in the sheet ("Size-S", "Size-XL", …).
func normalizeSizeName(raw string) string {
	upper := strings.ToUpper(strings.TrimSpace(raw))
	switch upper {
	case "S", "SM", "SMALL":
		return "Size-S"
	case "M", "MD", "MEDIUM":
		return "Size-M"
	case "L", "LG", "LARGE":
		return "Size-L"
	case "XL", "XLARGE", "X-LARGE":
		return "Size-XL"
	case "XXL", "2XL", "XXLARGE":
		return "Size-XXL"
	default:
		// Return as-is with prefix if already formatted
		if strings.HasPrefix(upper, "SIZE-") {
			return "Size-" + strings.TrimPrefix(upper, "SIZE-")
		}
		return "Size-" + upper
	}
}

// parseReviseConsumption helpers — one per category to match your CadInformationModel slice types

func parseReviseConsumption(cads []models.CADInformation) float64 {
	if len(cads) == 0 {
		return 0
	}
	if v, err := strconv.ParseFloat(cads[0].ReviseConsumption, 64); err == nil {
		return v
	}
	return 0
}

// The following are thin wrappers in case each category has its own CadInformationModel type.
// If they all share the same type, collapse into one function.

func parseReviseConsumptionTrim(cads []models.CADInformation) float64 {
	return parseReviseConsumption(cads)
}

func parseReviseConsumptionPacking(cads []models.CADInformation) float64 {
	return parseReviseConsumption(cads)
}

func parseReviseConsumptionMis(cads []models.CADInformation) float64 {
	return parseReviseConsumption(cads)
}

func parseReviseConsumptionOther(cads []models.CADInformation) float64 {
	return parseReviseConsumption(cads)
}
