package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// GET /dropdown_filter?type=buyer&q=John&category=fabrics
func FilterDistinct(c *gin.Context) {
	filterType := c.Query("type")
	q := c.Query("q")
	status := c.Query("status")
	category := c.Query("category") // Optional: fabrics, trims, packing, mis, other

	if filterType == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "type is required"})
		return
	}

	// Map for standard product columns
	columnMap := map[string]string{
		"buyer":          "buyer",
		"status":         "status",
		"style":          "style",
		"order_no":       "order_no",
		"lead_time":      "lead_time",
		"available_days": "available_days",
	}

	// Map for item table fields - supports category filtering
	itemFieldMap := map[string]bool{
		"item_status":    true,
		"item_name":      true,
		"price":          true,
		"totalReq":       true,
		"wastage":        true,
		"yy":             true,
		"target":         true,
		"supplier":       true,
		"itemsubmitdate": true,
	}

	var results []string
	var err error

	// Handle item table fields
	if itemFieldMap[filterType] {
		results, err = filterItemField(filterType, q, category)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}
		c.JSON(http.StatusOK, gin.H{"values": results})
		return
	}

	// Handle standard product columns
	if column, ok := columnMap[filterType]; ok {
		query := config.DB.Model(&models.Product{}).Distinct().Select(column)

		if status != "" && column != "status" {
			query = query.Where("status = ?", status)
		}

		if q != "" {
			query = query.Where(column+" ILIKE ?", "%"+q+"%")
		}

		if err := query.Pluck(column, &results).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "database error"})
			return
		}

		c.JSON(http.StatusOK, gin.H{"values": results})
		return
	}

	c.JSON(http.StatusBadRequest, gin.H{"error": "invalid type"})
}

// filterItemField handles filtering for fields in item tables (Fabrics, Trims, etc.)
func filterItemField(filterType, q, category string) ([]string, error) {
	var results []string

	// Define which categories to query
	categories := []string{"fabrics", "trims", "packing", "mis", "other"}
	if category != "" {
		// Filter only the specified category
		categories = []string{category}
	}

	// Build queries for each category
	for _, cat := range categories {
		var categoryResults []string
		var err error

		switch filterType {
		case "item_name":
			categoryResults, err = filterItemName(cat, q)
		case "item_status", "status":
			categoryResults, err = filterField(cat, "status", q)
		case "price":
			categoryResults, err = filterField(cat, "price", q)
		case "totalReq", "total_req":
			categoryResults, err = filterField(cat, "total_req", q)
		case "wastage":
			categoryResults, err = filterField(cat, "wastage", q)
		case "yy":
			categoryResults, err = filterField(cat, "yy", q)
		case "target":
			categoryResults, err = filterField(cat, "target", q)
		case "itemsubmitdate":
			categoryResults, err = filterField(cat, "itemsubmitdate", q)
		case "supplier":
			categoryResults, err = filterSupplierName(cat, q)
		default:
			continue
		}

		if err != nil {
			return nil, err
		}

		results = append(results, categoryResults...)
	}

	// Remove duplicates
	results = removeDuplicates(results)

	return results, nil
}

// filterItemName gets distinct item names from specified category
func filterItemName(category, q string) ([]string, error) {
	var results []string
	var query interface{}

	switch category {
	case "fabrics":
		query = config.DB.Model(&models.Fabric{}).
			Distinct().
			Select("fabric_name").
			Where("fabric_name IS NOT NULL AND fabric_name != ''")
		if q != "" {
			query = query.(*gorm.DB).Where("fabric_name ILIKE ?", "%"+q+"%")
		}
		err := query.(*gorm.DB).Pluck("fabric_name", &results).Error
		return results, err

	case "trims":
		query = config.DB.Model(&models.Trim{}).
			Distinct().
			Select("item").
			Where("item IS NOT NULL AND item != ''")
		if q != "" {
			query = query.(*gorm.DB).Where("item ILIKE ?", "%"+q+"%")
		}
		err := query.(*gorm.DB).Pluck("item", &results).Error
		return results, err

	case "packing":
		query = config.DB.Model(&models.Packing{}).
			Distinct().
			Select("item").
			Where("item IS NOT NULL AND item != ''")
		if q != "" {
			query = query.(*gorm.DB).Where("item ILIKE ?", "%"+q+"%")
		}
		err := query.(*gorm.DB).Pluck("item", &results).Error
		return results, err

	case "mis":
		query = config.DB.Model(&models.Mis{}).
			Distinct().
			Select("item_type").
			Where("item_type IS NOT NULL AND item_type != ''")
		if q != "" {
			query = query.(*gorm.DB).Where("item_type ILIKE ?", "%"+q+"%")
		}
		err := query.(*gorm.DB).Pluck("item_type", &results).Error
		return results, err

	case "other":
		query = config.DB.Model(&models.Other{}).
			Distinct().
			Select("item_type").
			Where("item_type IS NOT NULL AND item_type != ''")
		if q != "" {
			query = query.(*gorm.DB).Where("item_type ILIKE ?", "%"+q+"%")
		}
		err := query.(*gorm.DB).Pluck("item_type", &results).Error
		return results, err
	}

	return results, nil
}

// filterField gets distinct values for a specific field from specified category
func filterField(category, fieldName, q string) ([]string, error) {
	var results []string
	var query interface{}

	// Check if field is numeric
	numericFields := map[string]bool{
		"price": true, "yy": true, "wastage": true, "total_req": true,
	}

	whereClause := fieldName + " IS NOT NULL"
	if !numericFields[fieldName] {
		whereClause += " AND " + fieldName + " != ''"
	}

	switch category {
	case "fabrics":
		query = config.DB.Model(&models.Fabric{}).
			Distinct().
			Select(fieldName).
			Where(whereClause)
		if q != "" {
			if numericFields[fieldName] {
				// Cast to text for search on numeric columns
				query = query.(*gorm.DB).Where("CAST("+fieldName+" AS TEXT) LIKE ?", "%"+q+"%")
			} else {
				query = query.(*gorm.DB).Where(fieldName+" ILIKE ?", "%"+q+"%")
			}
		}
		err := query.(*gorm.DB).Pluck(fieldName, &results).Error
		return results, err

	case "trims":
		query = config.DB.Model(&models.Trim{}).
			Distinct().
			Select(fieldName).
			Where(whereClause)
		if q != "" {
			if numericFields[fieldName] {
				// Cast to text for search on numeric columns
				query = query.(*gorm.DB).Where("CAST("+fieldName+" AS TEXT) LIKE ?", "%"+q+"%")
			} else {
				query = query.(*gorm.DB).Where(fieldName+" ILIKE ?", "%"+q+"%")
			}
		}
		err := query.(*gorm.DB).Pluck(fieldName, &results).Error
		return results, err

	case "packing":
		query = config.DB.Model(&models.Packing{}).
			Distinct().
			Select(fieldName).
			Where(whereClause)
		if q != "" {
			if numericFields[fieldName] {
				// Cast to text for search on numeric columns
				query = query.(*gorm.DB).Where("CAST("+fieldName+" AS TEXT) LIKE ?", "%"+q+"%")
			} else {
				query = query.(*gorm.DB).Where(fieldName+" ILIKE ?", "%"+q+"%")
			}
		}
		err := query.(*gorm.DB).Pluck(fieldName, &results).Error
		return results, err

	case "mis":
		query = config.DB.Model(&models.Mis{}).
			Distinct().
			Select(fieldName).
			Where(whereClause)
		if q != "" {
			if numericFields[fieldName] {
				// Cast to text for search on numeric columns
				query = query.(*gorm.DB).Where("CAST("+fieldName+" AS TEXT) LIKE ?", "%"+q+"%")
			} else {
				query = query.(*gorm.DB).Where(fieldName+" ILIKE ?", "%"+q+"%")
			}
		}
		err := query.(*gorm.DB).Pluck(fieldName, &results).Error
		return results, err

	case "other":
		query = config.DB.Model(&models.Other{}).
			Distinct().
			Select(fieldName).
			Where(whereClause)
		if q != "" {
			if numericFields[fieldName] {
				// Cast to text for search on numeric columns
				query = query.(*gorm.DB).Where("CAST("+fieldName+" AS TEXT) LIKE ?", "%"+q+"%")
			} else {
				query = query.(*gorm.DB).Where(fieldName+" ILIKE ?", "%"+q+"%")
			}
		}
		err := query.(*gorm.DB).Pluck(fieldName, &results).Error
		return results, err
	}

	return results, nil
}

// filterSupplierName gets distinct supplier names from SupplierDataModel for specified category
func filterSupplierName(category, q string) ([]string, error) {
	var results []string
	var query *gorm.DB

	switch category {
	case "fabrics":
		query = config.DB.Model(&models.PriceQuotation{}).
			Distinct().
			Select("supplier").
			Where("item_id IS NOT NULL AND supplier IS NOT NULL AND supplier != ''").
			Order("supplier ASC")

	case "trims":
		query = config.DB.Model(&models.PriceQuotation{}).
			Distinct().
			Select("supplier").
			Where("item_id IS NOT NULL AND supplier IS NOT NULL AND supplier != ''").
			Order("supplier ASC")

	case "packing":
		query = config.DB.Model(&models.PriceQuotation{}).
			Distinct().
			Select("supplier").
			Where("item_id IS NOT NULL AND supplier IS NOT NULL AND supplier != ''").
			Order("supplier ASC")

	case "mis":
		query = config.DB.Model(&models.PriceQuotation{}).
			Distinct().
			Select("supplier").
			Where("item_id IS NOT NULL AND supplier IS NOT NULL AND supplier != ''").
			Order("supplier ASC")

	case "other":
		query = config.DB.Model(&models.PriceQuotation{}).
			Distinct().
			Select("supplier").
			Where("item_id IS NOT NULL AND supplier IS NOT NULL AND supplier != ''").
			Order("supplier ASC")

	default:
		return results, nil
	}

	if q != "" {
		query = query.Where("supplier ILIKE ?", "%"+q+"%")
	}

	err := query.Pluck("supplier", &results).Error
	return results, err
}

// removeDuplicates removes duplicate strings from a slice
func removeDuplicates(slice []string) []string {
	seen := make(map[string]bool)
	result := []string{}

	for _, val := range slice {
		if val != "" && !seen[val] {
			seen[val] = true
			result = append(result, val)
		}
	}

	return result
}
