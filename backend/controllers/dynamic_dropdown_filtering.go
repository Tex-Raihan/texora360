package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// Handler for POST /dynamic_filtering - Get order numbers based on filters
func GetProductIDsHandler(c *gin.Context) {
	var filters map[string]interface{}
	if err := c.BindJSON(&filters); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	orderNos, err := GetOrderNumbers(filters)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{"order_nos": orderNos})
}

// Handler for GET /filter_options - Get distinct values for dynamic filtering
func FilterDistinctHandler(c *gin.Context) {
	filterType := c.Query("type")
	q := c.Query("q")

	// Get existing filters to apply progressive filtering
	if filtersParam := c.Query("filters"); filtersParam != "" {
		// You can parse JSON from query parameter if needed
		// For now, we'll handle it via separate parameters
	}

	if filterType == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "type is required"})
		return
	}

	// Map allowed filter types to DB columns
	columnMap := map[string]string{
		"buyer":       "buyer",
		"category":    "category",
		"style":       "style",
		"item":        "item",
		"description": "description",
		"order_no":    "order_no",
	}

	column, ok := columnMap[filterType]
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid type"})
		return
	}

	// Build progressive filters from query parameters
	filters := make(map[string]interface{})

	if orderNosParam := c.Query("order_nos"); orderNosParam != "" {
		// Parse comma-separated order numbers or JSON array
		// For simplicity, assuming comma-separated
		orderNos := strings.Split(orderNosParam, ",")
		filters["order_nos"] = orderNos
	}
	// Extract filters from query parameters
	if category := c.Query("category"); category != "" {
		filters["category"] = category
	}
	if buyer := c.Query("buyer"); buyer != "" {
		filters["buyer"] = buyer
	}
	if style := c.Query("style"); style != "" {
		filters["style"] = style
	}
	if item := c.Query("item"); item != "" {
		filters["item"] = item
	}
	if description := c.Query("description"); description != "" {
		filters["description"] = description
	}
	if dateField := c.Query("date_field"); dateField != "" {
		filters["date_field"] = dateField
		if from := c.Query("from"); from != "" {
			filters["from"] = from
		}
		if to := c.Query("to"); to != "" {
			filters["to"] = to
		}
	}

	results, err := GetDistinctValues(column, q, filters)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"values": results})
}

// Function to get distinct values with progressive filtering
func GetDistinctValues(column string, searchQuery string, existingFilters map[string]interface{}) ([]string, error) {
	query := config.DB.Model(&models.GroupItem{}).Where("status = ?", "working_on").Distinct().Select(column)

	// Apply existing filters first (progressive filtering)
	query = applyFilters(query, existingFilters)

	// Apply search query for the specific column
	if searchQuery != "" {
		query = query.Where(column+" ILIKE ?", "%"+searchQuery+"%")
	}

	var results []string
	err := query.Pluck(column, &results).Error
	return results, err
}

// Helper function to apply filters to a query
func applyFilters(query *gorm.DB, filters map[string]interface{}) *gorm.DB {
	//Order numbers filter
	if orderNos, ok := filters["order_nos"]; ok {
		switch v := orderNos.(type) {
		case []interface{}:
			if len(v) > 0 {
				query = query.Where("order_no IN ?", orderNos)
			}
		case []string:
			if len(v) > 0 {
				query = query.Where("order_no IN ?", orderNos)
			}
		}
	}

	// Date range filter
	if dateField, ok := filters["date_field"]; ok {
		from, hasFrom := filters["from"]
		to, hasTo := filters["to"]
		if hasFrom && hasTo {
			field := dateField.(string)
			if field == "submitdate" || field == "pcddate" || field == "shipdate" {
				query = query.Where(field+" BETWEEN ? AND ?", from, to)
			}
		}
	}

	// Category filter
	if category, ok := filters["category"]; ok {
		query = query.Where("LOWER(category) = LOWER(?)", category)
	}

	// Item filter
	if item, ok := filters["item"]; ok {
		query = query.Where("LOWER(item) = LOWER(?)", item)
	}

	// Description filter
	if description, ok := filters["description"]; ok {
		query = query.Where("TRIM(description) = TRIM(?)", description.(string))
	}

	// Buyer filter
	if buyer, ok := filters["buyer"]; ok {
		query = query.Where("LOWER(buyer) = LOWER(?)", buyer)
	}

	// Style filter
	if style, ok := filters["style"]; ok {
		query = query.Where("LOWER(style) = LOWER(?)", style)
	}

	// Order numbers filter
	if orderNos, ok := filters["order_nos"]; ok {
		query = query.Where("order_no IN ?", orderNos)
	}

	return query
}

// Enhanced function to get order numbers based on filters
func GetOrderNumbers(filters map[string]interface{}) ([]string, error) {
	query := config.DB.Model(&models.GroupItem{}).Where("status = ?", "working_on")

	// Apply all filters
	query = applyFilters(query, filters)

	// Debug logging
	fmt.Printf("GetOrderNumbers - Applied filters: %+v\n", filters)

	// Get distinct order numbers
	var orderNos []string
	err := query.Distinct().Order("order_no ASC").Pluck("order_no", &orderNos).Error

	if err != nil {
		fmt.Printf("Error getting order numbers: %v\n", err)
		return nil, err
	}

	fmt.Printf("Found %d order numbers: %v\n", len(orderNos), orderNos)
	return orderNos, nil
}

// Handler for POST /group_products/details - Get detailed information
func GetProductDetailsHandler(c *gin.Context) {
	var req struct {
		Items        []string `json:"items"`
		Descriptions []string `json:"descriptions"`
		OrderNos     []string `json:"order_nos"`
	}

	if err := c.BindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	details, err := GetProductDetails(req.Items, req.Descriptions, req.OrderNos)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{"details": details})
}

// Function to fetch details based on items and order numbers
func GetProductDetails(items []string, descriptions []string, orderNos []string) ([]ProductDetail, error) {
	query := config.DB.Model(&models.GroupItem{}).
		Select("id,category, order_no, cs_id, usn, buyer, source, style, item, description, consumption, price, quantity, quantity_unit AS quantityUnit, amount, item_status")

	// Apply filters based on what's provided
	if len(items) > 0 && len(orderNos) > 0 && len(descriptions) > 0 {
		// When both are provided: Filter by items AND order numbers (intersection)
		query = query.Where("TRIM(item) IN ? AND TRIM(description) IN ? AND order_no IN ?", trimAll(items), trimAll(descriptions), orderNos)
	} else if len(items) > 0 && len(orderNos) > 0 {
		// When both are provided: Filter by items AND order numbers (intersection)
		query = query.Where("TRIM(item) IN ? AND order_no IN ?", trimAll(items), orderNos)
	} else if len(items) > 0 {
		// Filter by items only - show all records matching these items
		query = query.Where("TRIM(item) IN ?", trimAll(items))
	} else if len(orderNos) > 0 {
		// Filter by order numbers only
		query = query.Where("order_no IN ?", orderNos)
	}

	var results []ProductDetail
	err := query.Order("category ASC, style ASC, item ASC, order_no ASC").Scan(&results).Error

	return results, err
}

func trimAll(ss []string) []string {
	out := make([]string, len(ss))
	for i, s := range ss {
		out[i] = strings.TrimSpace(s)
	}
	return out
}
