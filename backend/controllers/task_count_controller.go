package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"net/http"

	"github.com/gin-gonic/gin"
)

// Define product-level and item-level statuses
var productStatusCodes = []string{
	"100_cs_draft", "101_cs_ie", "120_cs_snd_back_IEToMar", "150_cs_snd_back",
	"200_cs_posted", "201_cs_smv_ie_check", "250_cs_snd_back_audit",
	"300_cs_audit_rv", "350_cs_ceo_snd_back", "400_cs_ceo_approved",
	"000_cs_reject", "520_pi_add_cs",
}

var itemStatusCodes = []string{
	"500_pi_send", "501_pi_rv_audit", "550_pi_send_back", "505_pi_approved", "600_pq_fixing", "507_pi_add",
	"700_cad_approved", "750_cad_sendback", "800_ie_app_pc", "850_ie_sendback_pc",
	"pending", "6200_pq_sp_posted", "6300_pq_sp_audit_rv", "6400_pq_ceo_set_target",
	"6500_pq_sp2_posted", "6600_pq_sp2_audit_rv", "6700_pq_ceo_approved",
	"6001_sp_reject",
}
var piStatusCodes = []string{
	"8000_pi_rv_posted",
	"8001_pi_add__posted",
	"8100_pi_rv_audit",
	"8150_pi_rv_sendback",
	"8180_pi_rv2post_audit",
	"8200_pi_re_ceo",
}
var itemAllowedProductStatuses = []string{
	"400_cs_ceo_approved",
	"520_pi_add_cs",
}

type Result struct {
	Status string `json:"status"`
	Count  int64  `json:"count"`
}

func GetTaskCount(c *gin.Context) {
	countMap := make(map[string]int64)

	// 🔹 Get role
	roleVal, exists := c.Get("role")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "role not found in context"})
		return
	}
	role, ok := roleVal.(string)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid role type"})
		return
	}

	// 🔹 Get userId (only needed for merchant roles)
	userUUIDVal, _ := c.Get("userId")
	userUUIDStr, _ := userUUIDVal.(string)
	userIDVal, exists := c.Get("id")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "id not found in context"})
		return
	}

	var userID uint
	switch v := userIDVal.(type) {
	case uint:
		userID = v
	case int:
		userID = uint(v)
	case int64:
		userID = uint(v)
	case float64:
		userID = uint(v)
	default:
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid id type"})
		return
	}

	type dbResult struct {
		Status string
		Count  int64
	}

	// -----------------------------
	// 1️⃣ Product-level count
	// -----------------------------
	var prodResults []dbResult

	db := config.DB.Model(&models.Product{}).
		Select("status, COUNT(*) AS count").
		Where("status IN ?", productStatusCodes)

	// ✅ Apply filter ONLY for merchant roles
	if role == "Merchandiser" || role == "Head of Merchant" {
		db = db.Where("user_id = ?", userUUIDStr)
	}

	if err := db.Group("status").Scan(&prodResults).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	for _, r := range prodResults {
		countMap[r.Status] = r.Count
	}

	// -----------------------------
	// 2️⃣ Item-level count
	// -----------------------------
	type itemResult struct {
		Status string
		Count  int64
	}

	// helper function for counting item table statuses with frontend-like dedup
	countItemStatuses := func(tableName string, itemNameExpr string, itemCategoryExpr string) error {
		var results []itemResult

		dedupKey := `
		CONCAT_WS('|',
			CASE
			WHEN i.status = 'pending' THEN p.order_no
			ELSE COALESCE(NULLIF(CAST(i.order_no AS text), ''), p.order_no)
			END,
			LOWER(TRIM(` + itemNameExpr + `)),
			LOWER(TRIM(` + itemCategoryExpr + `)),
			i.status
		)
		`

		db := config.DB.Table(tableName+" AS i").
			Select("i.status AS status, COUNT(DISTINCT "+dedupKey+") AS count").
			Where("i.status IN ?", itemStatusCodes).
			Where("i.deleted_at IS NULL").
			Joins("JOIN products p ON p.id = i.product_id AND p.deleted_at IS NULL").
			Where("p.status IN ?", itemAllowedProductStatuses)

		// Apply filter only for merchant roles
		if role == "Merchandiser" || role == "Head of Merchant" {
			db = db.Joins("LEFT JOIN user_products up ON up.product_id = p.id").
				Where("(p.user_id = ? OR up.user_id = ?)", userUUIDStr, userID)
		}

		if err := db.Group("i.status").Scan(&results).Error; err != nil {
			return err
		}

		for _, r := range results {
			countMap[r.Status] += r.Count
		}

		return nil
	}

	if err := countItemStatuses("fabrics", "i.fabric_name", "'fabric'"); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	if err := countItemStatuses("trims", "i.item", "'trim'"); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	if err := countItemStatuses("mis", "i.item_type", "'mis'"); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	if err := countItemStatuses("others", "i.item_type", "'other'"); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	if err := countItemStatuses("packings", "i.item", "'packing'"); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// -----------------------------
	// 2️⃣.1 PI-level count from pi_data
	// -----------------------------
	var piResults []itemResult

	piDB := config.DB.Model(&models.PIData{}).
		Select("pi_data.status AS status, COUNT(DISTINCT pi_data.pi_id) AS count").
		Where("pi_data.status IN ?", piStatusCodes)

	// ✅ Apply filter ONLY for merchant roles
	if role == "Merchandiser" || role == "Head of Merchant" {
		piDB = piDB.Joins(`
			LEFT JOIN fabrics ON fabrics.id = pi_data.fabric_id
			LEFT JOIN trims ON trims.id = pi_data.trim_id
			LEFT JOIN packings ON packings.id = pi_data.packing_id
			LEFT JOIN mis ON mis.id = pi_data.mis_id
			LEFT JOIN others ON others.id = pi_data.other_id
			LEFT JOIN products ON products.id = COALESCE(
				fabrics.product_id,
				trims.product_id,
				packings.product_id,
				mis.product_id,
				others.product_id
			)
		`).Where("products.user_id = ?", userUUIDStr)
	}

	if err := piDB.Group("pi_data.status").Scan(&piResults).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	for _, r := range piResults {
		countMap[r.Status] += r.Count
	}

	// -----------------------------
	// 3️⃣ Final response
	// -----------------------------
	allStatuses := append(productStatusCodes, itemStatusCodes...)
	allStatuses = append(allStatuses, piStatusCodes...)

	var final []Result
	for _, s := range allStatuses {
		final = append(final, Result{
			Status: s,
			Count:  countMap[s],
		})
	}

	c.JSON(http.StatusOK, final)
}
