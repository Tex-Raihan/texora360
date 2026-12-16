package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// Request structure for progressive filtering
type FilterRequest struct {
	OrderNos    []string `json:"order_nos,omitempty"`
	Category    string   `json:"category,omitempty"`
	Buyer       string   `json:"buyer,omitempty"`
	Style       string   `json:"style,omitempty"`
	Item        string   `json:"item,omitempty"`
	Description string   `json:"description,omitempty"`
	DateField   string   `json:"date_field,omitempty"` // "submitdate", "pcddate", or "shipdate"
	From        string   `json:"from,omitempty"`       // Date from (if date_field is set)
	To          string   `json:"to,omitempty"`         // Date to (if date_field is set)
}

// Response structure for product details
type ProductDetail struct {
	ID           int     `json:"id"`
	Category     string  `json:"category"`
	OrderNo      string  `json:"order_no"`
	CSId         int     `json:"cs_id"`
	Usn          string  `json:"usn"`
	Buyer        string  `json:"buyer"`
	Source       string  `json:"source"`
	Style        string  `json:"style"`
	Item         string  `json:"item"`
	Description  string  `json:"description"`
	Consumption  float32 `json:"consumption"`
	Price        float32 `json:"price"`
	Quantity     float32 `json:"quantity"`
	QuantityUnit string  `json:"quantity_unit"`
	Amount       float32 `json:"amount"`
	SubmitDate   string  `json:"submit_date,omitempty"`
	PCDDate      string  `json:"pcd_date,omitempty"`
	ShipDate     string  `json:"ship_date,omitempty"`
	ItemStatus   string  `json:"itemStatus"`
	PQId         int     `json:"pq_id"`
}

// Main handler for progressive filtering
// POST /products/filter
func GetFilteredProductsHandler(c *gin.Context) {
	var filters FilterRequest
	if err := c.BindJSON(&filters); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request format"})
		return
	}

	products, err := GetFilteredProducts(filters)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"products": products,
		"count":    len(products),
		"filters":  filters,
	})
}

// Get available filter options based on current selections
// POST /products/filter-options
func GetAvailableFilterOptionsHandler(c *gin.Context) {
	var filters FilterRequest
	if err := c.BindJSON(&filters); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request format"})
		return
	}

	options, err := GetAvailableOptions(filters)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Database error"})
		return
	}

	c.JSON(http.StatusOK, options)
}

// Fetch filtered products based on progressive filters
func GetFilteredProducts(filters FilterRequest) ([]ProductDetail, error) {
	query := config.DB.Model(&models.GroupItem{}).
    Table("group_items gi").  // ← add alias here
    Select(`gi.id, gi.category, gi.order_no, gi.cs_id, gi.usn, gi.buyer, 
            gi.source, gi.style, gi.item, gi.description, gi.consumption, 
            gi.price, gi.quantity, gi.quantity_unit, gi.amount, gi.item_status, 
            gi.status, gi.submitdate AS submit_date, gi.pcddate AS pcd_date, 
            gi.shipdate AS ship_date,
            COALESCE(pq.pq_id, 0) AS pq_id`).
    Joins("LEFT JOIN price_quotations pq ON pq.group_id = gi.id AND pq.deleted_at IS NULL").
    Group("gi.id, pq.pq_id")

	// Apply progressive filters
	query = applyProgressiveFilters(query, filters)

	results := make([]ProductDetail, 0)
	err := query.Order("category ASC, buyer ASC, style ASC, item ASC, order_no ASC").
		Scan(&results).Error

	if err != nil {
		fmt.Printf("Error fetching filtered products: %v\n", err)
		return make([]ProductDetail, 0), err
	}

	fmt.Printf("Found %d products with filters: %+v\n", len(results), filters)
	return results, nil
}

// Get available options for each filter field based on current selections
func GetAvailableOptions(currentFilters FilterRequest) (map[string]interface{}, error) {
	baseQuery := config.DB.Model(&models.GroupItem{}).
		Where("status = ?", "working_on")

	options := make(map[string]interface{})

	// Get available categories (always available)
	categories, err := getDistinctValuesWithFilters(baseQuery, "category", FilterRequest{})
	if err != nil {
		return nil, err
	}
	options["categories"] = categories

	// Get available buyers (filtered by category if selected)
	buyers, err := getDistinctValuesWithFilters(baseQuery, "buyer", FilterRequest{
		Category: currentFilters.Category,
	})
	if err != nil {
		return nil, err
	}
	options["buyers"] = buyers

	// Get available styles (filtered by category and buyer if selected)
	styles, err := getDistinctValuesWithFilters(baseQuery, "style", FilterRequest{
		Category: currentFilters.Category,
		Buyer:    currentFilters.Buyer,
	})
	if err != nil {
		return nil, err
	}
	options["styles"] = styles

	// Get available items (filtered by category, buyer, style if selected)
	items, err := getDistinctValuesWithFilters(baseQuery, "item", FilterRequest{
		Category: currentFilters.Category,
		Buyer:    currentFilters.Buyer,
		Style:    currentFilters.Style,
	})
	if err != nil {
		return nil, err
	}
	options["items"] = items

	// Get available descriptions (filtered by all previous selections)
	descriptions, err := getDistinctValuesWithFilters(baseQuery, "description", FilterRequest{
		Category: currentFilters.Category,
		Buyer:    currentFilters.Buyer,
		Style:    currentFilters.Style,
		Item:     currentFilters.Item,
	})
	if err != nil {
		return nil, err
	}
	options["descriptions"] = descriptions

	return options, nil
}

// Helper function to get distinct values with filters applied
func getDistinctValuesWithFilters(baseQuery *gorm.DB, column string, filters FilterRequest) ([]string, error) {
	query := baseQuery.Session(&gorm.Session{})
	query = applyProgressiveFilters(query, filters)

	results := make([]string, 0)
	err := query.Distinct().
		Pluck(column, &results).Error

	if err != nil {
		return make([]string, 0), err
	}
	// Remove empty strings and nulls
	filtered := make([]string, 0)
	for _, v := range results {
		if v != "" {
			filtered = append(filtered, v)
		}
	}

	return filtered, nil
}

// Apply progressive filters to query
func applyProgressiveFilters(query *gorm.DB, filters FilterRequest) *gorm.DB {
    if len(filters.OrderNos) > 0 {
        query = query.Where("gi.order_no IN ?", filters.OrderNos)
    }
    if filters.Category != "" {
        query = query.Where("gi.category = ?", filters.Category)
    }
    if filters.Buyer != "" {
        query = query.Where("gi.buyer = ?", filters.Buyer)
    }
    if filters.Style != "" {
        query = query.Where("gi.style = ?", filters.Style)
    }
    if filters.Item != "" {
        query = query.Where("gi.item = ?", filters.Item)
    }
    if filters.Description != "" {
        query = query.Where("gi.description ILIKE ?", "%"+filters.Description+"%")
    }
    if filters.DateField != "" && filters.From != "" && filters.To != "" {
        if filters.DateField == "submitdate" ||
            filters.DateField == "pcddate" ||
            filters.DateField == "shipdate" {
            query = query.Where("gi."+filters.DateField+" BETWEEN ? AND ?", filters.From, filters.To)
        }
    }
    return query
}

// Handler for GET with query parameters (alternative approach)
// GET /products/filter?category=fabric&buyer=redtype
func GetFilteredProductsQueryHandler(c *gin.Context) {
	filters := FilterRequest{
		Category:    c.Query("category"),
		Buyer:       c.Query("buyer"),
		Style:       c.Query("style"),
		Item:        c.Query("item"),
		Description: c.Query("description"),
		DateField:   c.Query("date_field"),
		From:        c.Query("from"),
		To:          c.Query("to"),
	}

	products, err := GetFilteredProducts(filters)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Database error"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"products": products,
		"count":    len(products),
		"filters":  filters,
	})
}
