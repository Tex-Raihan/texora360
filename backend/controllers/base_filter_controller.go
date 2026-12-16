package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"reflect"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// =============================================================================
// MODEL REGISTRY - Define all models that support dynamic filtering
// =============================================================================

// Helper to extract user context from Gin context
type UserContext struct {
	ID       uint
	UUID     string
	Role     string
	ChildIDs []string
}

type JoinConfig struct {
	Table     string   // e.g., "products"
	Condition string   // JOIN condition
	Fields    []string // Fields available from joined table
}

type ModelConfig struct {
	Factory       func() interface{}
	TableName     string
	Preloader     func(*gorm.DB) *gorm.DB
	ChildTables   []ChildTableConfig // For models with child relationships
	JoinRelations []JoinConfig
}

type ChildTableConfig struct {
	Name       string      // e.g., "fabrics"
	Model      interface{} // e.g., &models.Fabric{}
	ForeignKey string      // e.g., "product_id"
	Children   []ChildTableConfig
}

var ModelRegistry = map[string]ModelConfig{
	"products": {
		Factory:   func() interface{} { return &models.Product{} },
		TableName: "products",
		Preloader: preloadProductRelations,
		ChildTables: []ChildTableConfig{
			{
				Name:       "fabrics",
				Model:      &models.Fabric{},
				ForeignKey: "product_id",
				Children: []ChildTableConfig{
					{
						Name:       "supplierdatamodel", // TODO: need to update name in both models preloads and here 
						Model:      &models.PriceQuotation{},
						ForeignKey: "fabric_id",
					},
					{
						Name:       "pi",
						Model:      &models.PI{},
						ForeignKey: "fabric_id",
					},
					{
						Name:       "pidata",
						Model:      &models.PIData{},
						ForeignKey: "fabric_id",
					},
				},
			},
			{Name: "trims",
				Model:      &models.Trim{},
				ForeignKey: "product_id",
				Children: []ChildTableConfig{
					{
						Name:       "supplierdatamodel",
						Model:      &models.PriceQuotation{},
						ForeignKey: "trim_id",
					},
					{
						Name:       "pi",
						Model:      &models.PI{},
						ForeignKey: "trim_id",
					},
					{
						Name:       "pidata",
						Model:      &models.PIData{},
						ForeignKey: "trim_id",
					},
				}},
			{Name: "packing",
				Model:      &models.Packing{},
				ForeignKey: "product_id",
				Children: []ChildTableConfig{
					{
						Name:       "supplierdatamodel",
						Model:      &models.PriceQuotation{},
						ForeignKey: "packing_id",
					},
					{
						Name:       "pi",
						Model:      &models.PI{},
						ForeignKey: "packing_id",
					},
					{
						Name:       "pidata",
						Model:      &models.PIData{},
						ForeignKey: "packing_id",
					},
				}},
			{Name: "mis",
				Model:      &models.Mis{},
				ForeignKey: "product_id",
				Children: []ChildTableConfig{
					{
						Name:       "supplierdatamodel",
						Model:      &models.PriceQuotation{},
						ForeignKey: "mis_id",
					},
					{
						Name:       "pi",
						Model:      &models.PI{},
						ForeignKey: "mis_id",
					},
					{
						Name:       "pidata",
						Model:      &models.PIData{},
						ForeignKey: "mis_id",
					},
				}},
			{Name: "other",
				Model:      &models.Other{},
				ForeignKey: "product_id",
				Children: []ChildTableConfig{
					{
						Name:       "supplierdatamodel",
						Model:      &models.PriceQuotation{},
						ForeignKey: "other_id",
					},
					{
						Name:       "pi",
						Model:      &models.PI{},
						ForeignKey: "mis_id",
					},
					{
						Name:       "pidata",
						Model:      &models.PIData{},
						ForeignKey: "mis_id",
					},
				}},
		}},
	"users": {
		Factory:   func() interface{} { return &models.User{} },
		TableName: "users",
	},
	"buyers": {
		Factory:   func() interface{} { return &models.BuyerAllInfo{} },
		TableName: "buyer_all_infos",
	},
	"suppliers": {
		Factory:   func() interface{} { return &models.Supplier{} },
		TableName: "suppliers",
	},
	"fabrics": {
		Factory:   func() interface{} { return &models.Fabric{} },
		TableName: "fabrics",
	},
	"trims": {
		Factory:   func() interface{} { return &models.Trim{} },
		TableName: "trims",
	},
	"packing": {
		Factory:   func() interface{} { return &models.Packing{} },
		TableName: "packing",
	},
	"mis": {
		Factory:   func() interface{} { return &models.Mis{} },
		TableName: "mis",
	},
	"other": {
		Factory:   func() interface{} { return &models.Other{} },
		TableName: "other",
	},
	"supplier_data": {
		Factory:   func() interface{} { return &models.PriceQuotation{} },
		TableName: "price_quotations",
	},
	"pi_data": {
		Factory:   func() interface{} { return &models.PIData{} },
		TableName: "pi_data",
		//ADD: Define relationships to Product table
		JoinRelations: []JoinConfig{
			{
				Table:     "products",
				Condition: "products.id IN (SELECT jsonb_array_elements_text(pi_data.order_no::jsonb)::int)",
				Fields:    []string{"buyer", "style", "order_no"},
			},
		},
	},
	"materials": {
		Factory:   func() interface{} { return &models.SapMaterialMasterModel{} },
		TableName: "sap_material_master",
	},
	"bom": {
		Factory:   func() interface{} { return &models.SapBomModel{} },
		TableName: "sap_bom",
	},
	"supplier_matching": {
		Factory:   func() interface{} { return &models.GroupItem{} },
		TableName: "supplier_matching_cs",
	},

	//TODO: Add more models as needed (pi etc.)
}

// =============================================================================
// ENDPOINT 1: GET DISTINCT VALUES FOR DROPDOWN
// GET /api/filter/dropdown?model=product&field=buyer&search=john
// GET /api/filter/dropdown?model=product&field=fabrics.status&search=pending
// =============================================================================

func GetDropdownValuesHandler(c *gin.Context) {
	modelName := strings.ToLower(c.Query("model"))
	field := c.Query("field")
	search := c.Query("search")

	if modelName == "" || field == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "model and field are required"})
		return
	}
	userCtx, err := getUserContext(c)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	modelConfig, ok := ModelRegistry[modelName]
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "unknown model: " + modelName})
		return
	}

	// Parent field
	if !strings.Contains(field, ".") {
		values, err := getDistinctValues(modelConfig, field, search, userCtx)
		if err != nil {
			c.JSON(500, gin.H{"error": err.Error()})
			return
		}
		c.JSON(200, gin.H{"values": values})
		return
	}

	// Child / nested field
	parts := strings.Split(field, ".")
	root := parts[0]

	for _, ct := range modelConfig.ChildTables {
		if ct.Name == root {
			values, err := resolveChildDistinct(ct, parts[1:], nil, search, userCtx)
			if err != nil {
				c.JSON(500, gin.H{"error": err.Error()})
				return
			}
			c.JSON(200, gin.H{"values": values})
			return
		}
	}

	c.JSON(400, gin.H{"error": "invalid child path"})
}

// Get distinct values from parent table
func getDistinctValues(modelConfig ModelConfig, field, search string, userCtx *UserContext) ([]string, error) {

	// query := config.DB.Model(modelConfig.Factory()).
	// 	Where("deleted_at IS NULL").
	// 	Where(field+" IS NOT NULL").
	// 	Distinct().
	// 	Select(field)

	var query *gorm.DB
	needsJoin := false

	if modelConfig.TableName == "sap_material_master" && field == "material" {
		query = config.DB.Table("sap_material_master").
			Select("DISTINCT CONCAT(material, ' - ', material_description) AS value").
			Where("deleted_at IS NULL").
			Where("material IS NOT NULL AND material != ''")

		if search != "" {
			query = query.Where(
				"material ILIKE ? OR material_description ILIKE ?",
				"%"+search+"%",
				"%"+search+"%",
			)
		}

		var results []string
		err := query.Pluck("value", &results).Error
		return filterEmpty(results), err
	}

	//Check if field requires JOIN with products table
	for _, joinConfig := range modelConfig.JoinRelations {
		for _, joinField := range joinConfig.Fields {
			if joinField == field {
				needsJoin = true

				if field == "order_no" {
					//Use subquery to ensure truly distinct values
					query = config.DB.Raw(`
        SELECT DISTINCT order_elem::text AS order_no 
        FROM ` + modelConfig.TableName + `, 
        LATERAL jsonb_array_elements_text(order_no) AS order_elem
        WHERE deleted_at IS NULL 
        AND order_elem::text IS NOT NULL 
        AND order_elem::text != ''
        ORDER BY order_no
    `)
				} else {
					//For buyer/style: JOIN with products and get distinct values
					query = config.DB.Table(modelConfig.TableName).
						Select("DISTINCT products." + field).
						Joins("CROSS JOIN jsonb_array_elements_text(" + modelConfig.TableName + ".order_no) AS order_elem").
						Joins("INNER JOIN products ON products.order_no = order_elem::text").
						Where(modelConfig.TableName + ".deleted_at IS NULL").
						Where("products." + field + " IS NOT NULL AND products." + field + " != ''")
				}
				break
			}
		}
		if needsJoin {
			break
		}
	}

	if modelConfig.TableName == "pi_data" && !needsJoin {
		fmt.Println("🔒 Special handling for pi_data - filtering by accessible products")

		// Get allowed product order numbers for this user
		productQuery := config.DB.Table("products").
			Select("order_no").
			Where("deleted_at IS NULL")

		productQuery = applyRoleBasedFilter(productQuery, "products", userCtx)

		var allowedOrderNos []string
		productQuery.Pluck("order_no", &allowedOrderNos)

		fmt.Printf("✅ User has access to %d products\n", len(allowedOrderNos))

		if len(allowedOrderNos) > 0 {
			// Build query that checks if pi_data.order_no array overlaps with allowed order numbers
			query = config.DB.Model(modelConfig.Factory()).
				Where("deleted_at IS NULL").
				Where("EXISTS (SELECT 1 FROM jsonb_array_elements_text(order_no) AS elem WHERE elem::text IN ?)", allowedOrderNos).
				Where(field + " IS NOT NULL").
				Distinct().
				Select(field)
		} else {
			// User has no accessible products - return empty
			query = config.DB.Model(modelConfig.Factory()).
				Where("1 = 0").
				Select(field)
		}

		// Skip the regular query logic
		needsJoin = true // Set this to skip the regular query section below
	}

	//Regular query (no JOIN needed)
	if !needsJoin {
		query = config.DB.Model(modelConfig.Factory()).
			Where("deleted_at IS NULL").
			Where(field + " IS NOT NULL").
			Distinct().
			Select(field)

		query = applyRoleBasedFilter(query, modelConfig.TableName, userCtx)

		// Exclude empty strings for non-numeric fields
		if !isNumericField(field) {
			query = query.Where(field + " != ''")
		}
	}

	//Apply search filter
	if search != "" {
		if needsJoin && field != "order_no" {
			query = query.Where("products."+field+" ILIKE ?", "%"+search+"%")
		} else if field == "order_no" {
			query = query.Where("order_elem::text ILIKE ?", "%"+search+"%")
		} else {
			query = query.Where(field+" ILIKE ?", "%"+search+"%")
		}
	}

	var results []string
	err := query.Pluck(field, &results).Error

	// Remove duplicates and empty values
	filtered := removeDuplicates(results)

	return filtered, err
}

func isNumericField(field string) bool {
	return strings.Contains(field, "qty") ||
		strings.Contains(field, "value") ||
		strings.Contains(field, "price") ||
		strings.Contains(field, "amount") ||
		strings.Contains(field, "consumption")
}

// =============================================================================
// ENDPOINT 2: FILTER RECORDS WITH DYNAMIC CONDITIONS (AND OPERATIONS)
// POST /api/filter
// Body: {
//   "model": "product",
//   "filters": {
//     "buyer": "Nike",
//     "status": "Active",
//     "fabrics.status": "Approved"
//   },
//   "limit": 50,
//   "offset": 0
// }
// =============================================================================

type DynamicFilterRequest struct {
	Model   string                 `json:"model" binding:"required"`
	Filters map[string]interface{} `json:"filters"`
	Limit   int                    `json:"limit"`
	Offset  int                    `json:"offset"`
}

func FilterRecordsHandler(c *gin.Context) {
	var req DynamicFilterRequest
	if err := c.BindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userCtx, err := getUserContext(c)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	modelName := strings.ToLower(req.Model)
	modelConfig, ok := ModelRegistry[modelName]
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "unknown model: " + modelName})
		return
	}

	// Set defaults
	if req.Limit == 0 {
		req.Limit = 100
	}

	records, total, err := filterRecords(modelConfig, req.Filters, req.Limit, req.Offset, userCtx)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"data":   records,
		"total":  total,
		"limit":  req.Limit,
		"offset": req.Offset,
	})
}

// Main filtering logic with AND operations
func filterRecords(cfg ModelConfig, filters map[string]interface{}, limit, offset int, userCtx *UserContext) (interface{}, int64, error) {
	query := config.DB.Model(cfg.Factory())

	parentFilters := map[string]interface{}{}
	childFilters := map[string]interface{}{}
	joinFilters := map[string]interface{}{}

	for k, v := range filters {
		if strings.Contains(k, ".") {
			childFilters[k] = v
		} else {
			// Check if it's a JOIN field
			isJoinField := false
			for _, joinConfig := range cfg.JoinRelations {
				for _, field := range joinConfig.Fields {
					if field == k {
						joinFilters[k] = v
						isJoinField = true
						break
					}
				}
				if isJoinField {
					break
				}
			}
			if !isJoinField {
				parentFilters[k] = v
			}
		}
		if cfg.TableName == "sap_bom" && k == "component" {
			parentFilters["component"] = v
			continue
		}
	}

	if len(joinFilters) > 0 {
		var validIDs []uint

		//NEW: Build subquery that properly validates buyer/style/order_no relationship
		subQuery := config.DB.Table(cfg.TableName).
			Select("DISTINCT " + cfg.TableName + ".id")

			// //For each JOIN filter, add appropriate JOIN and WHERE clauses
			// hasOrderNoFilter := false
			// hasBuyerOrStyleFilter := false

			// for field := range joinFilters {
			//     if field == "order_no" {
			//         hasOrderNoFilter = true
			//     } else if field == "buyer" || field == "style" {
			//         hasBuyerOrStyleFilter = true
			//     }
			// }

		hasBuyerOrStyleFilter := false

		for field := range joinFilters {
			if field == "buyer" || field == "style" {
				hasBuyerOrStyleFilter = true
			}
		}
		//Always need the CROSS JOIN to expand order_no array
		subQuery = subQuery.
			Joins("CROSS JOIN jsonb_array_elements_text(" + cfg.TableName + ".order_no) AS order_elem").
			Where(cfg.TableName + ".deleted_at IS NULL")

		//Only JOIN products if we're filtering by buyer/style
		if hasBuyerOrStyleFilter {
			subQuery = subQuery.Joins("INNER JOIN products ON products.order_no = order_elem::text")
		}

		//Apply each filter
		for field, value := range joinFilters {
			if field == "order_no" {
				// Filter by specific order number
				switch v := value.(type) {
				case string:
					subQuery = subQuery.Where("order_elem::text = ?", v)
				case []interface{}, []string:
					subQuery = subQuery.Where("order_elem::text IN ?", v)
				}
			} else if field == "buyer" || field == "style" {
				// Filter by product fields (buyer/style)
				switch v := value.(type) {
				case string:
					subQuery = subQuery.Where("products."+field+" = ?", v)
				case []interface{}, []string:
					subQuery = subQuery.Where("products."+field+" IN ?", v)
				}
			}
		}

		//Get distinct PI IDs
		subQuery.Pluck(cfg.TableName+".id", &validIDs)

		// Now query main model with those IDs
		query = config.DB.Model(cfg.Factory()).Where("id IN ?", validIDs)
	} else {
		query = config.DB.Model(cfg.Factory()).Where("deleted_at IS NULL")
		query = applyRoleBasedFilter(query, cfg.TableName, userCtx)
	}

	query = applyDynamicFilters(query, parentFilters)

	for path, value := range childFilters {
		parts := strings.Split(path, ".")
		for _, ct := range cfg.ChildTables {
			if ct.Name == parts[0] {
				query = applyNestedFilter(query, ct, parts[1:], value)
			}
		}
	}

	var total int64
	countQuery := query.Session(&gorm.Session{})
	if err := countQuery.Count(&total).Error; err != nil {
		return nil, 0, err
	}

	if cfg.Preloader != nil {
		query = cfg.Preloader(query)
		query = query.Distinct()
	}

	sliceType := reflect.SliceOf(reflect.TypeOf(cfg.Factory()))
	result := reflect.New(sliceType).Interface()

	err := query.Limit(limit).Offset(offset).Find(result).Error
	return result, total, err
}

// Apply child table filters using subqueries
func applyChildTableFilters(query *gorm.DB, modelConfig ModelConfig, childTableName string, filters map[string]interface{}) *gorm.DB {
	// Find child config
	var childConfig *ChildTableConfig
	for _, ct := range modelConfig.ChildTables {
		if ct.Name == childTableName {
			childConfig = &ct
			break
		}
	}

	if childConfig == nil {
		return query
	}

	// Build subquery for child table
	subQuery := config.DB.Model(childConfig.Model).
		Select(childConfig.ForeignKey).
		Where("deleted_at IS NULL")

	// Apply child filters
	subQuery = applyDynamicFilters(subQuery, filters)

	// Add to main query with EXISTS
	query = query.Where("id IN (?)", subQuery)

	return query
}

// =============================================================================
// ENDPOINT 3: PROGRESSIVE FILTERING (Get available options based on selections)
// POST /api/filter/options
// Body: {
//   "model": "product",
//   "filters": {
//     "buyer": "Nike"
//   },
//   "fields": ["status", "style", "fabrics.status"]
// }
// Returns available values for each field given current filters
// =============================================================================

type FilterOptionsRequest struct {
	Model   string                 `json:"model" binding:"required"`
	Filters map[string]interface{} `json:"filters"`
	Fields  []string               `json:"fields" binding:"required"`
}

func GetFilterOptionsHandler(c *gin.Context) {
	var req FilterOptionsRequest
	if err := c.BindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userCtx, err := getUserContext(c)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	modelName := strings.ToLower(req.Model)
	modelConfig, ok := ModelRegistry[modelName]
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "unknown model: " + modelName})
		return
	}

	options := make(map[string][]string)

	for _, field := range req.Fields {
		// Build query with all OTHER filters applied
		filtersExcludingCurrent := make(map[string]interface{})
		for k, v := range req.Filters {
			if k != field {
				filtersExcludingCurrent[k] = v
			}
		}

		var values []string
		var err error

		if strings.Contains(field, ".") {
			// Child table field
			values, err = getChildTableDistinctValuesWithFilters(modelConfig, field, filtersExcludingCurrent, userCtx)
		} else {
			// Parent table field
			values, err = getDynamicDistinctValuesWithFilters(modelConfig, field, filtersExcludingCurrent, userCtx)
		}

		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		options[field] = values
	}

	c.JSON(http.StatusOK, gin.H{"options": options})
}

// Get distinct values with filters applied (for progressive filtering)
func getDynamicDistinctValuesWithFilters(modelConfig ModelConfig, field string, filters map[string]interface{}, userCtx *UserContext) ([]string, error) {
	// Separate parent and child filters
	parentFilters := make(map[string]interface{})
	childFilters := make(map[string]map[string]interface{})

	for key, value := range filters {
		if strings.Contains(key, ".") {
			parts := strings.SplitN(key, ".", 2)
			childTable := parts[0]
			childField := parts[1]

			if childFilters[childTable] == nil {
				childFilters[childTable] = make(map[string]interface{})
			}
			childFilters[childTable][childField] = value
		} else {
			parentFilters[key] = value
		}
	}

	if modelConfig.TableName == "sap_material_master" && field == "material" {
		query := config.DB.Table("sap_material_master").
			Select("DISTINCT CONCAT(material, ' - ', material_description) AS value").
			Where("deleted_at IS NULL")

		query = applyDynamicFilters(query, filters)

		var results []string
		err := query.Pluck("value", &results).Error
		return filterEmpty(results), err
	}

	query := config.DB.Model(modelConfig.Factory()).
		Where("deleted_at IS NULL").
		Distinct().
		Select(field)

	query = applyRoleBasedFilter(query, modelConfig.TableName, userCtx)

	query = applyDynamicFilters(query, parentFilters)

	for childTableName, childFieldFilters := range childFilters {
		query = applyChildTableFilters(query, modelConfig, childTableName, childFieldFilters)
	}

	var results []string
	err := query.Pluck(field, &results).Error

	filtered := make([]string, 0)
	for _, v := range results {
		if v != "" {
			filtered = append(filtered, v)
		}
	}

	return filtered, err
}

// Get distinct child table values with filters applied
func getChildTableDistinctValuesWithFilters(modelConfig ModelConfig, fieldPath string, filters map[string]interface{}, userCtx *UserContext) ([]string, error) {
	parts := strings.SplitN(fieldPath, ".", 2)
	if len(parts) != 2 {
		return nil, fmt.Errorf("invalid child field format: %s", fieldPath)
	}

	childTableName := parts[0]
	childField := parts[1]

	var childConfig *ChildTableConfig
	for _, ct := range modelConfig.ChildTables {
		if ct.Name == childTableName {
			childConfig = &ct
			break
		}
	}

	if childConfig == nil {
		return nil, fmt.Errorf("child table not found: %s", childTableName)
	}

	// Get parent IDs that match parent filters
	parentFilters := make(map[string]interface{})
	for key, value := range filters {
		if !strings.Contains(key, ".") {
			parentFilters[key] = value
		}
	}

	var parentIDs []uint
	if len(parentFilters) > 0 {
		parentQuery := config.DB.Model(modelConfig.Factory()).
			Where("deleted_at IS NULL").
			Select("id")
		parentQuery = applyRoleBasedFilter(parentQuery, modelConfig.TableName, userCtx)
		parentQuery = applyDynamicFilters(parentQuery, parentFilters)
		parentQuery.Pluck("id", &parentIDs)
	}

	// Query child table
	query := config.DB.Model(childConfig.Model).
		Where("deleted_at IS NULL").
		Distinct().
		Select(childField)

	if len(parentIDs) > 0 {
		query = query.Where(childConfig.ForeignKey+" IN ?", parentIDs)
	}

	// Apply other child filters
	for key, value := range filters {
		if strings.HasPrefix(key, childTableName+".") {
			field := strings.TrimPrefix(key, childTableName+".")
			if field != childField {
				query = query.Where(field+" = ?", value)
			}
		}
	}

	var results []string
	err := query.Pluck(childField, &results).Error

	filtered := make([]string, 0)
	for _, v := range results {
		if v != "" {
			filtered = append(filtered, v)
		}
	}

	return filtered, err
}

// =============================================================================
// INTEGRATION WITH BASE CONTROLLER
// Add this method to your BaseController[T]
// =============================================================================

// Add to BaseController:
func (c *BaseController[T]) GetAllWithFilters(ctx *gin.Context) {
	var req DynamicFilterRequest
	if err := ctx.ShouldBindJSON(&req); err != nil {
		// Fallback to existing GetAll if no filter request
		c.GetAll(ctx)
		return
	}

	//ADD: Get user context
	userCtx, err := getUserContext(ctx)
	if err != nil {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	// Get model name from T
	entity := new(T)
	modelName := strings.ToLower(getEntityType(entity))

	modelConfig, ok := ModelRegistry[modelName]
	if !ok {
		c.GetAll(ctx) // Fallback
		return
	}

	// Set defaults
	if req.Limit == 0 {
		req.Limit = 100
	}

	//CHANGED: Pass userCtx to filterRecords
	records, total, err := filterRecords(modelConfig, req.Filters, req.Limit, req.Offset, userCtx)
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	ctx.JSON(http.StatusOK, gin.H{
		"data":   records,
		"total":  total,
		"limit":  req.Limit,
		"offset": req.Offset,
	})
}

//
// =============================================================================
// FILTER HELPERS
// =============================================================================
//

// Apply filters to parent table (AND operations)
func applyDynamicFilters(query *gorm.DB, filters map[string]interface{}) *gorm.DB {
	for field, value := range filters {
		switch v := value.(type) {
		// case string:
		// 	if strings.Contains(strings.ToLower(v), "%") || strings.Contains(field, "description") {
		// 		query = query.Where(field+" ILIKE ?", v)
		// 	} else {
		// 		query = query.Where(field+" = ?", v)
		// 	}
		case string:
			if strings.Contains(strings.ToLower(v), "%") ||
				strings.Contains(field, "description") ||
				strings.Contains(field, "material") {
				query = query.Where(field+" ILIKE ?", "%"+v+"%")
			} else {
				query = query.Where(field+" = ?", v)
			}
		case []interface{}:
			if len(v) > 0 {
				query = query.Where(field+" IN ?", v)
			}
		case []string:
			if len(v) > 0 {
				query = query.Where(field+" IN ?", v)
			}
		default:
			query = query.Where(field+" = ?", v)
		}
	}
	return query
}

func applyNestedFilter(
	query *gorm.DB,
	cfg ChildTableConfig,
	parts []string,
	value interface{},
) *gorm.DB {

	if len(parts) == 1 {
		sub := config.DB.Model(cfg.Model).
			Select(cfg.ForeignKey).
			Where(parts[0]+" = ?", value)
		return query.Where("id IN (?)", sub)
	}

	var ids []uint
	config.DB.Model(cfg.Model).Pluck("id", &ids)

	for _, c := range cfg.Children {
		if c.Name == parts[0] {
			sub := config.DB.Model(c.Model).
				Select(c.ForeignKey).
				Where(parts[1]+" = ?", value)
			return query.Where("id IN (?)", sub)
		}
	}

	return query
}

func resolveChildDistinct(
	cfg ChildTableConfig,
	parts []string,
	parentIDs []uint,
	search string,
	userCtx *UserContext,
) ([]string, error) {

	if len(parts) == 1 {
		q := config.DB.Model(cfg.Model).
			Where("deleted_at IS NULL").
			Distinct().
			Select(parts[0])

		if len(parentIDs) > 0 {
			q = q.Where(cfg.ForeignKey+" IN ?", parentIDs)
		}
		if search != "" {
			q = q.Where(parts[0]+" ILIKE ?", "%"+search+"%")
		}

		var res []string
		err := q.Pluck(parts[0], &res).Error
		return filterEmpty(res), err
	}

	var ids []uint
	q := config.DB.Model(cfg.Model).
		Where("deleted_at IS NULL") //ADD: Add deleted_at check

	if len(parentIDs) > 0 {
		q = q.Where(cfg.ForeignKey+" IN ?", parentIDs)
	}

	q.Pluck("id", &ids)

	for _, c := range cfg.Children {
		if c.Name == parts[0] {
			return resolveChildDistinct(c, parts[1:], ids, search, userCtx)
		}
	}

	return nil, fmt.Errorf("invalid path")
}

func filterEmpty(in []string) []string {
	out := []string{}
	for _, v := range in {
		if v != "" {
			out = append(out, v)
		}
	}
	return out
}

func getUserContext(ctx *gin.Context) (*UserContext, error) {
	fmt.Println("========== getUserContext START ==========")

	userID, exists := ctx.Get("id")
	if !exists {
		fmt.Println("❌ ERROR: user ID not found in context")
		return nil, fmt.Errorf("user ID not found")
	}
	id, ok := userID.(uint)
	if !ok {
		fmt.Printf("❌ ERROR: invalid user ID format, got type: %T\n", userID)
		return nil, fmt.Errorf("invalid user ID format")
	}
	fmt.Printf("✅ User ID: %d\n", id)

	userUUID, exists := ctx.Get("userId")
	if !exists {
		fmt.Println("❌ ERROR: user UUID not found in context")
		return nil, fmt.Errorf("user UUID not found")
	}
	uuid, ok := userUUID.(string)
	if !ok {
		fmt.Printf("❌ ERROR: invalid user UUID format, got type: %T\n", userUUID)
		return nil, fmt.Errorf("invalid user UUID format")
	}
	fmt.Printf("✅ User UUID: %s\n", uuid)

	userRole, exists := ctx.Get("role")
	if !exists {
		fmt.Println("❌ ERROR: user role not found in context")
		return nil, fmt.Errorf("user role not found")
	}
	role, ok := userRole.(string)
	if !ok {
		fmt.Printf("❌ ERROR: invalid role format, got type: %T\n", userRole)
		return nil, fmt.Errorf("invalid role format")
	}
	fmt.Printf("✅ User Role: %s\n", role)

	// Get child IDs for Head of Merchant
	var childIDs []string
	if role == "Head of Merchant" {
		fmt.Println("🔍 Fetching child IDs for Head of Merchant...")
		var user models.User
		if err := config.DB.Where("id = ?", id).First(&user).Error; err == nil {
			json.Unmarshal(user.ChildIDs, &childIDs)
			fmt.Printf("✅ Child IDs found: %v\n", childIDs)
		} else {
			fmt.Printf("❌ ERROR fetching user: %v\n", err)
		}
	}

	userContext := &UserContext{
		ID:       id,
		UUID:     uuid,
		Role:     role,
		ChildIDs: childIDs,
	}

	fmt.Printf("✅ UserContext created: ID=%d, UUID=%s, Role=%s, ChildIDs=%v\n",
		userContext.ID, userContext.UUID, userContext.Role, userContext.ChildIDs)
	fmt.Println("========== getUserContext END ==========")

	return userContext, nil
}


func applyRoleBasedFilter(query *gorm.DB, tableName string, userCtx *UserContext) *gorm.DB {
	fmt.Println("========== applyRoleBasedFilter START ==========")
	fmt.Printf("📋 Table: %s, Role: %s, UUID: %s\n", tableName, userCtx.Role, userCtx.UUID)

	// Roles that see everything
	if userCtx.Role == "Audit" || userCtx.Role == "CEO" ||
		userCtx.Role == "IE" || userCtx.Role == "CAD" || userCtx.Role == "Source" {
		fmt.Println("✅ Admin role detected - NO FILTERING applied (sees all data)")
		fmt.Println("========== applyRoleBasedFilter END ==========")
		return query
	}

	// ── pi_data table ──────────────────────────────────────────────────────────
	if tableName == "pi_data" {
		fmt.Printf("🔒 Applying role-based filtering on pi_data table for role: %s\n", userCtx.Role)

		switch userCtx.Role {
		case "Merchandiser":
			fmt.Printf("✅ Merchandiser filter on pi_data: user_id = %s\n", userCtx.UUID)
			query = query.Where("user_id = ?", userCtx.UUID)

		case "Head of Merchant":
			if len(userCtx.ChildIDs) > 0 {
				allowedIDs := append([]string{userCtx.UUID}, userCtx.ChildIDs...)
				fmt.Printf("✅ Head of Merchant filter on pi_data: user_id IN %v\n", allowedIDs)
				query = query.Where("user_id IN ?", allowedIDs)
			} else {
				fmt.Printf("✅ Head of Merchant filter on pi_data (no children): user_id = %s\n", userCtx.UUID)
				query = query.Where("user_id = ?", userCtx.UUID)
			}

		default:
			// Any other unlisted role gets full data
			fmt.Printf("✅ Role '%s' on pi_data: NO FILTERING applied\n", userCtx.Role)
		}

		fmt.Println("========== applyRoleBasedFilter END ==========")
		return query
	}

	// ── products table ──────────────────────────────────────────────────────────
	if tableName == "products" {
		fmt.Printf("🔒 Applying role-based filtering on products table for role: %s\n", userCtx.Role)

		if userCtx.Role == "Head of Merchant" {
			if len(userCtx.ChildIDs) > 0 {
				allowedIDs := append([]string{userCtx.UUID}, userCtx.ChildIDs...)
				fmt.Printf("✅ Head of Merchant filter: user_id IN %v\n", allowedIDs)
				query = query.Where("user_id IN ?", allowedIDs)
			} else {
				fmt.Printf("✅ Head of Merchant filter (no children): user_id = %s\n", userCtx.UUID)
				query = query.Where("user_id = ?", userCtx.UUID)
			}
			fmt.Println("========== applyRoleBasedFilter END ==========")
			return query
		}

		// Merchandiser: own data + assigned products
		fmt.Printf("✅ Merchandiser filter on products: user_id = %s OR assigned products\n", userCtx.UUID)
		query = query.Where("user_id = ? OR id IN (SELECT product_id FROM user_products WHERE user_id = ?)",
			userCtx.UUID, userCtx.ID)

		fmt.Println("========== applyRoleBasedFilter END ==========")
		return query
	}

	// Other tables - no filtering
	fmt.Printf("ℹ️  Table '%s' - NO FILTERING applied\n", tableName)
	fmt.Println("========== applyRoleBasedFilter END ==========")
	return query
}

// func applyRoleBasedFilter(query *gorm.DB, tableName string, userCtx *UserContext) *gorm.DB {
// 	fmt.Println("========== applyRoleBasedFilter START ==========")
// 	fmt.Printf("📋 Table: %s, Role: %s, UUID: %s\n", tableName, userCtx.Role, userCtx.UUID)

// 	// Roles that see everything
// 	if userCtx.Role == "Audit" || userCtx.Role == "CEO" ||
// 		userCtx.Role == "IE" || userCtx.Role == "CAD" || userCtx.Role == "Source" {
// 		fmt.Println("✅ Admin role detected - NO FILTERING applied (sees all data)")
// 		fmt.Println("========== applyRoleBasedFilter END ==========")
// 		return query
// 	}

// 	//UPDATED: Apply user_id filtering for both products and pi_data tables
// 	if tableName == "products" || tableName == "pi_data" {
// 		fmt.Printf("🔒 Applying role-based filtering on %s table...\n", tableName)

// 		// Head of Merchant: see child IDs + own data
// 		if userCtx.Role == "Head of Merchant" {
// 			if len(userCtx.ChildIDs) > 0 {
// 				allowedIDs := append([]string{userCtx.UUID}, userCtx.ChildIDs...)
// 				fmt.Printf("✅ Head of Merchant filter: user_id IN %v\n", allowedIDs)
// 				query = query.Where("user_id IN ?", allowedIDs)
// 			} else {
// 				fmt.Printf("✅ Head of Merchant filter (no children): user_id = %s\n", userCtx.UUID)
// 				query = query.Where("user_id = ?", userCtx.UUID)
// 			}
// 			fmt.Println("========== applyRoleBasedFilter END ==========")
// 			return query
// 		}

// 		//UPDATED: For pi_data, only filter by user_id (no assigned products concept)
// 		if tableName == "pi_data" {
// 			fmt.Printf("✅ Merchandiser filter on pi_data: user_id = %s\n", userCtx.UUID)
// 			query = query.Where("user_id = ?", userCtx.UUID)
// 		} else {
// 			// For products table: own data + assigned products
// 			fmt.Printf("✅ Merchandiser filter on products: user_id = %s OR assigned products\n", userCtx.UUID)
// 			query = query.Where("user_id = ? OR id IN (SELECT product_id FROM user_products WHERE user_id = ?)",
// 				userCtx.UUID, userCtx.ID)
// 		}

// 		fmt.Println("========== applyRoleBasedFilter END ==========")
// 		return query
// 	}

// 	// Other tables - no filtering
// 	fmt.Printf("ℹ️  Table '%s' - NO FILTERING applied\n", tableName)
// 	fmt.Println("========== applyRoleBasedFilter END ==========")
// 	return query
// }
