package controllers

import (
	"errors"
	"fmt"
	"log"
	"net/http"
	"reflect"

	"strings"
	"time"

	"crud-api/config"
	models "crud-api/model"

	"github.com/go-playground/validator/v10"
	"golang.org/x/crypto/bcrypt"

	"github.com/badoux/checkmail"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var validate = validator.New()

type BaseController[T any] struct {
	DB *gorm.DB
}

func (c *BaseController[T]) Create(ctx *gin.Context) {
	var entity T
	if err := ctx.ShouldBindJSON(&entity); err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	// Validate entity using validator.v10
	if err := validate.Struct(entity); err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"validation_error": err.Error()})
		return
	}

	// Skip the userId extraction for user creation (no authentication needed here)
	if userIDStr, exists := ctx.Get("userId"); exists {
		if userUUID, err := uuid.Parse(userIDStr.(string)); err == nil {
			if settable, ok := any(&entity).(interface{ SetUserId(uuid.UUID) }); ok {
				settable.SetUserId(userUUID)
			}
		} else {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid userId UUID"})
			return
		}
	}

	// Generate and assign UUID manually
	userID := uuid.New()
	role := ""

	if r, exists := ctx.Get("role"); exists {
		role = r.(string)
	}

	// Check for User type
	switch e := any(&entity).(type) {
	case *models.User:
		//e.ID = id
		//e.BaseModel.UserId = id.String()
		e.BaseModel.UserId = userID

		hashedPassword, err := bcrypt.GenerateFromPassword([]byte(e.Password), bcrypt.DefaultCost)
		if err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to hash password"})
			return
		}

		//Validate email format
		if err := checkmail.ValidateFormat(e.Email); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid email format"})
			return
		}

		//Validate that the email domain exists
		// if err := checkmail.ValidateHost(e.Email); err != nil {
		// 	ctx.JSON(http.StatusBadRequest, gin.H{"error": "Email domain does not exist"})
		// 	return
		// }

		e.Password = string(hashedPassword)

	case *models.Product:
		// Create product first (to get auto ID)
		if err := c.DB.Create(&entity).Error; err != nil {
			ac := NewActivityController(c.DB)
			ac.LogActivity(
				getEntityType(entity),
				0,
				ActivityTypeCreate,
				ActivityStatusFailed,
				fmt.Sprintf("Failed to create %s: %s", getEntityType(entity), err.Error()),
				userID,
				role,
				nil,
				map[string]interface{}{"error": err.Error()},
			)
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		// Determine prefix based on request origin
		prefix := "G"
		origin := ctx.Request.Header.Get("Origin")
		referer := ctx.Request.Header.Get("Referer")
		host := ctx.Request.Host

		if strings.Contains(origin, "progress-apparel.texora360.com") ||
			strings.Contains(referer, "progress-apparel.texora360.com") ||
			strings.Contains(host, "progress-apparel.texora360.com") {
			prefix = "P"
		}

		// Generate order number: [P/G]YY-ID
		yearSuffix := time.Now().Year() % 100
		orderNo := fmt.Sprintf("%s%d-%d", prefix, yearSuffix, e.ID)
		// Update and log
		if err := c.DB.Model(e).Update("order_no", orderNo).Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "failed to update order number"})
			return
		}

		NewActivityController(c.DB).LogActivity(
			getEntityType(entity),
			getEntityID(entity),
			ActivityTypeCreate,
			ActivityStatusSuccess,
			fmt.Sprintf("Created new %s with orderNo %s", getEntityType(entity), orderNo),
			userID,
			role,
			nil,
			map[string]interface{}{"created_at": time.Now()},
		)

		ctx.JSON(http.StatusCreated, e)
		return
	}

	// Save to DB
	if err := c.DB.Create(&entity).Error; err != nil {
		// Log failed creation - ID will still be 0 here since creation failed
		if _, ok := any(&entity).(*models.Activity); !ok {
			ac := NewActivityController(c.DB)
			ac.LogActivity(
				getEntityType(entity),
				0, // Use 0 for failed creation since no ID was assigned
				ActivityTypeCreate,
				ActivityStatusFailed,
				fmt.Sprintf("Failed to create %s: %s", getEntityType(entity), err.Error()),
				userID,
				role,
				nil,
				map[string]interface{}{"error": err.Error()},
			)
		}
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// Log successful creation - NOW the entity has an ID assigned by the database
	if _, ok := any(&entity).(*models.Activity); !ok {
		ac := NewActivityController(c.DB)
		ac.LogActivity(
			getEntityType(entity),
			getEntityID(entity), // This should now return the actual ID
			ActivityTypeCreate,
			ActivityStatusSuccess,
			fmt.Sprintf("Created new %s", getEntityType(entity)),
			userID,
			role,
			nil,
			map[string]interface{}{"created_at": time.Now()},
		)
	}

	ctx.JSON(http.StatusCreated, entity)
}

func (c *BaseController[T]) AddOrderBreak(ctx *gin.Context) {
    var ob models.OrderBreak
    if err := ctx.ShouldBindJSON(&ob); err != nil {
        ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
        return
    }

    // ProductID comes from request body, not URL param
    if ob.ProductID == 0 {
        ctx.JSON(http.StatusBadRequest, gin.H{"error": "productId is required"})
        return
    }

    // Check for existing (including soft-deleted)
    var existing models.OrderBreak
    err := c.DB.Unscoped().Where(
        "product_id = ? AND po = ? AND color = ?",
        ob.ProductID, ob.Po, ob.Color,
    ).First(&existing).Error

    if err == nil {
        ob.ID = existing.ID
        ob.CreatedAt = existing.CreatedAt
        ob.DeletedAt = gorm.DeletedAt{Valid: false}
        if err := c.DB.Unscoped().Save(&ob).Error; err != nil {
            ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
            return
        }
    } else if errors.Is(err, gorm.ErrRecordNotFound) {
        // Freeze CS status: whatever the CS status is at creation time
        // (if any) becomes the permanent frozen value.
        var product models.Product
        if err := c.DB.Select("status").First(&product, ob.ProductID).Error; err == nil && product.Status != "" {
            ob.Status = product.Status
        }
        if err := c.DB.Create(&ob).Error; err != nil {
            ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
            return
        }
    } else {
        ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
        return
    }

    ctx.JSON(http.StatusOK, ob)
}

func (c *BaseController[T]) GetAllByUser(ctx *gin.Context) {

	userIDStr := ctx.MustGet("userId").(string)
	userId, err := uuid.Parse(userIDStr)

	if err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid user ID format"})
		return
	}

	var entities []T
	// Check type name to differentiate behavior
	//typeName := fmt.Sprintf("%T", *new(T))
	var query string

	query = "user_id = ?" // or "userid = ?" depending on your DB column name

	if err := c.DB.Where(query, userId).Where("visibility = ?", true).Find(&entities).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to retrieve entities"})
		return
	}

	ctx.JSON(http.StatusOK, entities)
}

func (c *BaseController[T]) GetAll(ctx *gin.Context) {
	// limitStr := ctx.DefaultQuery("limit", "2")
	// offsetStr := ctx.DefaultQuery("offset", "0")
	// limit, _ := strconv.Atoi(limitStr)
	// offset, _ := strconv.Atoi(offsetStr)

	var total int64
	query := c.DB.Model(new(T))

	var preloadQuery *gorm.DB
	if _, ok := any(new(T)).(*models.Product); ok {
		preloadQuery = preloadProductRelations(c.DB)
	} else {
		preloadQuery = c.DB
	}

	// Dynamic filters
	for key, values := range ctx.Request.URL.Query() {
		if key == "limit" || key == "offset" {
			continue
		}
		query = query.Where(key+" = ?", values[0])
		preloadQuery = preloadQuery.Where(key+" = ?", values[0])
	}

	query = query.Where("visibility = ?", true)
	query.Count(&total)

	var entities []T
	if err := preloadQuery.Where("visibility = ?", true).Find(&entities).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to retrieve entities"})
		return
	}

	ctx.Header("totalCount", fmt.Sprintf("%d", total))
	ctx.Header("Access-Control-Expose-Headers", "totalCount")
	ctx.JSON(http.StatusOK, gin.H{
		"data":       entities,
		"totalCount": total,
	})
}

func (c *BaseController[T]) GetAllRoleBased(ctx *gin.Context) {
	// Get logged-in user info
	userIDVal, exists := ctx.Get("id") // numeric users.id
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User ID not found"})
		return
	}
	userID, ok := userIDVal.(uint)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user ID format"})
		return
	}

	userUUIDVal, exists := ctx.Get("userId") // string UUID
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
		return
	}
	userUUID, ok := userUUIDVal.(string)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user UUID format"})
		return
	}

	userRoleVal, exists := ctx.Get("role")
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
		return
	}
	role, ok := userRoleVal.(string)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid role format"})
		return
	}

	reqStatus := ctx.Query("status")

	var products []models.Product

	//Build query with preloads
	query := preloadProductRelations(config.DB)
	query = query.Where("visibility = ?", true)

	// Special roles: Audit, CEO => see all products
	if role == "Audit" || role == "CEO" || role == "IE" || role == "CAD" || role == "Source" || role == "ACC_SAP" || role == "ADMIN" || role  == "dn_merchant" {
		if reqStatus != "" {
			statusList := strings.Split(reqStatus, ",")
			query = query.Where("status IN ?", statusList)
		}
		query.Order("updated_at DESC").Find(&products)
		ctx.JSON(http.StatusOK, products)
		return
	}

	// Super Merchant with selected merchandisers
	if role == "Head of Merchant" {
		// Get comma-separated user_ids from query param
		selectedUserIDs := ctx.Query("user_ids") // e.g., "uuid1,uuid2,uuid3"

		if selectedUserIDs != "" {
			userIDList := strings.Split(selectedUserIDs, ",")
			if reqStatus != "" {
				statusList := strings.Split(reqStatus, ",")
				query = query.Where("status IN ?", statusList)

			}
			query.Where("user_id IN ?", userIDList).
				Order("updated_at DESC").
				Find(&products)

		} else {
			// No selection = empty list
			products = []models.Product{}
		}

		ctx.JSON(http.StatusOK, products)
		return
	}

	// Regular users: products they own OR are assigned to
	if reqStatus != "" {
		statusList := strings.Split(reqStatus, ",")
		query = query.Where("status IN ?", statusList)
	}
	query.Where("user_id = ? OR id IN (SELECT product_id FROM user_products WHERE user_id = ?)", userUUID, userID).
		Preload("AssignedUsers").
		Order("updated_at DESC").
		Find(&products)

	ctx.JSON(http.StatusOK, products)
}

// func (c *BaseController[T]) GetAllRoleBased(ctx *gin.Context) {
// 	// Get user role from context
// 	userRole, exists := ctx.Get("role")
// 	if !exists {
// 		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
// 		return
// 	}

// 	role, ok := userRole.(string)
// 	if !ok {
// 		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user role format"})
// 		return
// 	}

// 	// Check if role is Merchandiser
// 	if role == "Merchandiser" {
// 		c.GetAllByUser(ctx)
// 	} else {
// 		c.GetAll(ctx)
// 	}
// }

// func (c *BaseController[T]) GetByID(ctx *gin.Context) {
// 	id := ctx.Param("id")
// 	var entity T

// 	query := c.DB
// 	//Preload all child relationships for Product
// 	if _, ok := any(&entity).(*models.Product); ok {
// 		query = preloadProductRelations(query)
// 	}

// 	if err := query.Where("id = ? AND visibility = ?", id, true).First(&entity).Error; err != nil {
// 		ctx.JSON(http.StatusNotFound, gin.H{"error": "Not found"})
// 		return
// 	}

// 	ctx.JSON(http.StatusOK, entity)
// }

func (c *BaseController[T]) GetByID(ctx *gin.Context) {
	id := ctx.Param("id")
	var entity T

	query := c.DB
	if _, ok := any(&entity).(*models.Product); ok {
		query = preloadProductRelations(query)
	}

	if err := query.Where("id = ? AND visibility = ?", id, true).First(&entity).Error; err != nil {
		ctx.JSON(http.StatusNotFound, gin.H{"error": "Not found"})
		return
	}

	// ✅ Owner check for Product
	if product, ok := any(&entity).(*models.Product); ok {
		userUUIDVal, exists := ctx.Get("userId")
		if !exists {
			ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
			return
		}
		userUUID, ok := userUUIDVal.(string)
		if !ok {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user UUID format"})
			return
		}

		roleVal, exists := ctx.Get("role")
		if !exists {
			ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
			return
		}
		role, _ := roleVal.(string)

		// Bypass owner check for privileged roles (same as GetAllRoleBased)
		privilegedRoles := map[string]bool{
			"Audit": true, "CEO": true, "IE": true,
			"CAD": true, "Source": true, "ACC_SAP": true, "ADMIN": true,
			"Head of Merchant": true,
		}

		if !privilegedRoles[role] && product.BaseModel.UserId.String() != userUUID {
			// Not privileged and not the owner — allow if the user is ASSIGNED
			// to this product (present in user_products).
			allowed := false
			if userIDVal, ok := ctx.Get("id"); ok {
				if userID, ok := userIDVal.(uint); ok {
					var count int64
					c.DB.Model(&models.UserProduct{}).
						Where("product_id = ? AND user_id = ?", product.ID, userID).
						Count(&count)
					allowed = count > 0
				}
			}
			if !allowed {
				ctx.JSON(http.StatusForbidden, gin.H{"error": "You're not Owner of this"})
				return
			}
		}
	}

	ctx.JSON(http.StatusOK, entity)
}

func (c *BaseController[T]) Update(ctx *gin.Context) {
	id := ctx.Param("id")
	var entity T

	// Preload product relationships if needed
	query := c.DB
	if _, ok := any(&entity).(*models.Product); ok {
		query = preloadProductRelations(query)
	}

	// Fetch existing entity
	if err := query.Where("id = ?", id).First(&entity).Error; err != nil {
		ctx.JSON(http.StatusNotFound, gin.H{"error": "Not found"})
		return
	}

	// Keep copy for change comparison
	original := entity

	// entity and original share slice backing arrays (shallow copy). Binding
	// incoming JSON into entity below unmarshals in place when capacity
	// allows, silently corrupting original's slices too (e.g. OrderBreak
	// status gets wiped). Deep-copy OrderBreak so original stays untouched.
	if p, ok := any(&entity).(*models.Product); ok {
		copied := make([]models.OrderBreak, len(p.OrderBreak))
		copy(copied, p.OrderBreak)
		if op, ok := any(&original).(*models.Product); ok {
			op.OrderBreak = copied
		}
	}

	// Bind incoming JSON
	if err := ctx.ShouldBindJSON(&entity); err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	// Parse user info
	var userID uuid.UUID
	var userName string
	var role string

	if uid, exists := ctx.Get("userId"); exists {
		if parsed, err := uuid.Parse(uid.(string)); err == nil {
			userID = parsed
		}
	}
	if name, exists := ctx.Get("userName"); exists {
		userName = name.(string)
	}
	if r, exists := ctx.Get("role"); exists {
		role = r.(string)
	}

	// Activity controller
	// ac := NewActivityController(c.DB)
	entityID := getEntityID(entity)
	entityType := getEntityType(entity)

	var saveErr error

	if product, ok := any(&entity).(*models.Product); ok {
		var originalProduct *models.Product
		if p, ok := any(original).(models.Product); ok {
			originalProduct = &p
		}

		if originalProduct != nil {
			if err := validateCADSendbackAgainstPI(*originalProduct, *product); err != nil {
				ctx.JSON(http.StatusConflict, gin.H{"error": err.Error()})
				return
			}
		}

		// ─── STEP 1: Extract ALL child slices before saving product ───────────────
		// This prevents GORM from touching them via auto-association and avoids
		// the stale-preloaded-data bug.

		feasibilitySubs := product.FeasibilitySub
		product.FeasibilitySub = nil

		orderBreaks := product.OrderBreak
		product.OrderBreak = nil

		// ─── STEP 4: ItemSets ─────────────────────────────────────────────────────
		itemSets := product.ItemSets
		product.ItemSets = nil

		log.Printf("🔍 [DEBUG] Received %d ItemSet(s)", len(itemSets))

		for i := range itemSets {
			item := &itemSets[i]
			item.ProductID = product.ID

			if item.ID != 0 {
				// ✅ Row exists — update it directly by ID
				if err := c.DB.Save(item).Error; err != nil {
					log.Printf("❌ [ItemSets] Failed to update ID=%d ItemName=%s: %v", item.ID, item.ItemName, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [ItemSets] Updated ID=%d ItemName=%s", item.ID, item.ItemName)
			} else {
				// ✅ New row — insert
				if err := c.DB.Create(item).Error; err != nil {
					log.Printf("❌ [ItemSets] Failed to create ItemName=%s: %v", item.ItemName, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [ItemSets] Created ItemName=%s", item.ItemName)
			}
		}

		log.Printf("🔍 [DEBUG] Received %d OrderBreak(s)", len(orderBreaks))
		for i, ob := range orderBreaks {
			log.Printf("🔍 [DEBUG] OrderBreak[%d]: PO=%s Color=%s Qty=%d PCDDate=%s ShipmentDate=%s SizeBreakdown=%s",
				i, ob.Po, ob.Color, ob.Qty, ob.PCDDate, ob.ShipmentDate, ob.SizeBreakdown)
		}
		// log.Printf("🔍 [DEBUG] Received %d ItemSet(s)", len(itemSets))
		// for i, it := range itemSets {
		// 	log.Printf("🔍 [DEBUG] ItemSet[%d]: ItemName=%s SetSMV=%v", i, it.ItemName, it.SetSMV)
		// }
		// log.Printf("🔍 [DEBUG] Received %d Feasibility row(s)", len(feasibility))
		log.Printf("🔍 [DEBUG] Received %d FeasibilitySub row(s)", len(feasibilitySubs))

		// ─── STEP 2: Save the Product itself (no associations) ────────────────────
		if err := c.DB.Save(&product).Error; err != nil {
			log.Printf("❌ [Product] Failed to save: %v", err)
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}
		log.Printf("✅ [Product] Saved ID=%d", product.ID)

		// ─── STEP 3: OrderBreak ───────────────────────────────────────────────────
		// The unique index `ux_orderbreak_prod_po_color` is a PARTIAL index
		// (WHERE deleted_at IS NULL). Listing columns in OnConflict won't match a
		// partial index — Postgres requires the constraint NAME instead.
		// ─── OrderBreak ───────────────────────────────────────────────────────────
		for i := range orderBreaks {
			ob := &orderBreaks[i]
			ob.ProductID = product.ID
			if ob.ID != 0 {
				existing, err := findExistingOrderBreakForUpdate(c.DB, product.ID, ob, originalProduct)
				if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
					log.Printf("âŒ [OrderBreak] DB error checking ID=%d PO=%s Color=%s: %v", ob.ID, ob.Po, ob.Color, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				if err == nil {
					// Freeze CS status: set only at row creation time. Existing rows
					// keep whatever status (including empty) they were created with —
					// never touched again on update.
					merged := mergeOrderBreakForSave(existing, ob)
					if err := c.DB.Unscoped().Save(&merged).Error; err != nil {
						log.Printf("âŒ [OrderBreak] Failed to update ID=%d PO=%s Color=%s: %v", merged.ID, merged.Po, merged.Color, err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
					orderBreaks[i] = merged
					log.Printf("âœ… [OrderBreak] Updated ID=%d PO=%s Color=%s Qty=%d", merged.ID, merged.Po, merged.Color, merged.Qty)
					continue
				}
			}

			// ⚠️ Always reset ID — client JSON may send stale/wrong IDs
			ob.ID = 0
			ob.CreatedAt = time.Time{}
			ob.UpdatedAt = time.Time{}

			// Check including soft-deleted rows to avoid PK collision
			var existing models.OrderBreak
			err := c.DB.Unscoped().Where(
				"product_id = ? AND po = ? AND color = ?",
				ob.ProductID, ob.Po, ob.Color,
			).First(&existing).Error

			if err == nil {
				// Row exists (active or soft-deleted) — reuse its ID and restore it
				ob.ID = existing.ID
				ob.CreatedAt = existing.CreatedAt
				ob.DeletedAt = gorm.DeletedAt{Valid: false} // un-delete if soft-deleted

				// Freeze CS status: set only at row creation time. This row already
				// existed (active or soft-deleted), so keep its original status —
				// never overwrite it here, even if it's empty.
				ob.Status = existing.Status

				if err := c.DB.Unscoped().Save(ob).Error; err != nil {
					log.Printf("❌ [OrderBreak] Failed to update PO=%s Color=%s: %v", ob.Po, ob.Color, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [OrderBreak] Updated PO=%s Color=%s Qty=%d", ob.Po, ob.Color, ob.Qty)
			} else if errors.Is(err, gorm.ErrRecordNotFound) {
				// Truly new row — safe to insert
				// Freeze CS status: whatever the CS status is at creation time
				// (if any) becomes the permanent frozen value.
				if product.Status != "" {
					ob.Status = product.Status
				}
				if err := c.DB.Create(ob).Error; err != nil {
					log.Printf("❌ [OrderBreak] Failed to create PO=%s Color=%s: %v", ob.Po, ob.Color, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [OrderBreak] Created PO=%s Color=%s Qty=%d", ob.Po, ob.Color, ob.Qty)
			} else {
				// Unexpected DB error
				log.Printf("❌ [OrderBreak] DB error checking PO=%s Color=%s: %v", ob.Po, ob.Color, err)
				ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
				return
			}
		}

		// // ─── STEP 5: Feasibility (one row per product) ────────────────────────────
		// // FeasibilityModel has uniqueIndex on ProductID alone — one row per product.
		// for i := range feasibility {
		// 	f := &feasibility[i]
		// 	f.ProductID = product.ID

		// 	log.Printf("🔍 [Feasibility] Attempting upsert for ProductID=%d", f.ProductID)

		// 	if err := c.DB.Clauses(clause.OnConflict{
		// 		// GORM generates constraint name as idx_<table>_<column> for single-column uniqueIndex
		// 		// Check your actual DB with: \d feasibility_models  — adjust name if needed
		// 		OnConstraint: "idx_feasibility_models_product_id",
		// 		DoUpdates: clause.AssignmentColumns([]string{
		// 			"dollar_rate", "buyer", "style", "item_des", "plan_prod_factory",
		// 			"season", "target", "req_days", "target_cm", "qty", "machine",
		// 			"helper", "req_smv", "antieff_target", "prod_per_hrs", "work_hrs_day",
		// 			"avr_prod_day", "work_day_month", "prod_cost_machine_per_month",
		// 			"day_machine_cost", "cost_min_tk", "cost_min_dollar",
		// 			"day_line_cost_machine_use", "concern_style",
		// 			"concern_style_machine_use_req_days", "concern_style_prod_day_setup_time",
		// 			"production_cost_incurred_style", "per_piece_unit_cost", "breakeven_cm",
		// 			"req_cm_style", "projected_cm", "profit_loss_per_pc",
		// 			"total_target_eff", "total_production_day", "total_setup_loss_hr",
		// 			"total_utilized_hr", "antisetupdayline", "updated_at",
		// 		}),
		// 	}).Create(f).Error; err != nil {
		// 		log.Printf("❌ [Feasibility] Failed ProductID=%d: %v", f.ProductID, err)
		// 		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		// 		return
		// 	}
		// 	log.Printf("✅ [Feasibility] Upserted ProductID=%d", f.ProductID)
		// }

		// ─── STEP 6: Fabrics ──────────────────────────────────────────────────────
		for i := range product.Fabrics {
			fabric := &product.Fabrics[i]
			fabric.ProductID = product.ID
			if fabric.ID != 0 {
				if err := c.DB.Session(&gorm.Session{FullSaveAssociations: true}).Save(fabric).Error; err != nil {
					log.Printf("❌ [Fabric] Failed ID=%d: %v", fabric.ID, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
			} else {
				// Check if a fabric with this USN already exists for this product
				var existing models.Fabric
				err := c.DB.Unscoped().Where(
					"product_id = ? AND usn = ?",
					fabric.ProductID, fabric.Usn,
				).First(&existing).Error

				if err == nil {
					// Reuse existing ID to avoid duplicate USN
					fabric.ID = existing.ID
					fabric.CreatedAt = existing.CreatedAt
					fabric.DeletedAt = gorm.DeletedAt{Valid: false}
					if err := c.DB.Unscoped().Save(fabric).Error; err != nil {
						log.Printf("❌ [Fabric] Failed to update by USN: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				} else if errors.Is(err, gorm.ErrRecordNotFound) {
					if err := c.DB.Create(fabric).Error; err != nil {
						log.Printf("❌ [Fabric] Failed to create: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				}
			}
			// for j := range fabric.SupplierDataModel {
			// 	supplier := &fabric.SupplierDataModel[j]
			// 	supplier.FabricID = &fabric.ID
			// 	if supplier.ID != 0 {
			// 		c.DB.Save(supplier)
			// 	} else {
			// 		c.DB.Create(supplier)
			// 	}
			// }
		}

		// ─── STEP 7: Trims ────────────────────────────────────────────────────────
		for i := range product.Trims {
			trim := &product.Trims[i]
			trim.ProductID = product.ID
			if trim.ID != 0 {
				if err := c.DB.Session(&gorm.Session{FullSaveAssociations: true}).Save(trim).Error; err != nil {
					log.Printf("❌ [Trim] Failed ID=%d: %v", trim.ID, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
			} else {
				// Check if a trim with this USN already exists for this product
				var existing models.Trim
				err := c.DB.Unscoped().Where(
					"product_id = ? AND usn = ?",
					trim.ProductID, trim.Usn,
				).First(&existing).Error

				if err == nil {
					// Reuse existing ID to avoid duplicate USN
					trim.ID = existing.ID
					trim.CreatedAt = existing.CreatedAt
					trim.DeletedAt = gorm.DeletedAt{Valid: false}
					if err := c.DB.Unscoped().Save(trim).Error; err != nil {
						log.Printf("❌ [Trim] Failed to update by USN: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				} else if errors.Is(err, gorm.ErrRecordNotFound) {
					if err := c.DB.Create(trim).Error; err != nil {
						log.Printf("❌ [Trim] Failed to create: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				}
			}
			// for j := range trim.SupplierDataModel {
			// 	supplier := &trim.SupplierDataModel[j]
			// 	supplier.TrimID = &trim.ID
			// 	if supplier.ID != 0 {
			// 		c.DB.Save(supplier)
			// 	} else {
			// 		c.DB.Create(supplier)
			// 	}
			// }
		}

		// ─── STEP 8: Packing ──────────────────────────────────────────────────────
		for i := range product.Packing {
			packing := &product.Packing[i]
			packing.ProductID = product.ID
			if packing.ID != 0 {
				if err := c.DB.Session(&gorm.Session{FullSaveAssociations: true}).Save(packing).Error; err != nil {
					log.Printf("❌ [Packing] Failed ID=%d: %v", packing.ID, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
			} else {
				// Check if a packing with this USN already exists for this product
				var existing models.Packing
				err := c.DB.Unscoped().Where(
					"product_id = ? AND usn = ?",
					packing.ProductID, packing.Usn,
				).First(&existing).Error

				if err == nil {
					// Reuse existing ID to avoid duplicate USN
					packing.ID = existing.ID
					packing.CreatedAt = existing.CreatedAt
					packing.DeletedAt = gorm.DeletedAt{Valid: false}
					if err := c.DB.Unscoped().Save(packing).Error; err != nil {
						log.Printf("❌ [Packing] Failed to update by USN: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				} else if errors.Is(err, gorm.ErrRecordNotFound) {
					if err := c.DB.Create(packing).Error; err != nil {
						log.Printf("❌ [Packing] Failed to create: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				}
			}
			// for j := range packing.SupplierDataModel {
			// 	supplier := &packing.SupplierDataModel[j]
			// 	supplier.PackingID = &packing.ID
			// 	if supplier.ID != 0 {
			// 		c.DB.Save(supplier)
			// 	} else {
			// 		c.DB.Create(supplier)
			// 	}
			// }
		}

		// ─── STEP 9: Mis ──────────────────────────────────────────────────────────
		for i := range product.Mis {
			mis := &product.Mis[i]
			mis.ProductID = product.ID
			if mis.ID != 0 {
				if err := c.DB.Session(&gorm.Session{FullSaveAssociations: true}).Save(mis).Error; err != nil {
					log.Printf("❌ [Mis] Failed ID=%d: %v", mis.ID, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
			} else {
				// Check if a MIS with this USN already exists for this product
				var existing models.Mis
				err := c.DB.Unscoped().Where(
					"product_id = ? AND usn = ?",
					mis.ProductID, mis.Usn,
				).First(&existing).Error

				if err == nil {
					// Reuse existing ID to avoid duplicate USN
					mis.ID = existing.ID
					mis.CreatedAt = existing.CreatedAt
					mis.DeletedAt = gorm.DeletedAt{Valid: false}
					if err := c.DB.Unscoped().Save(mis).Error; err != nil {
						log.Printf("❌ [Mis] Failed to update by USN: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				} else if errors.Is(err, gorm.ErrRecordNotFound) {
					if err := c.DB.Create(mis).Error; err != nil {
						log.Printf("❌ [Mis] Failed to create: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				}
			}
			// for j := range mis.SupplierDataModel {
			// 	supplier := &mis.SupplierDataModel[j]
			// 	supplier.MisID = &mis.ID
			// 	if supplier.ID != 0 {
			// 		c.DB.Save(supplier)
			// 	} else {
			// 		c.DB.Create(supplier)
			// 	}
			// }
		}

		// ─── STEP 10: Other ───────────────────────────────────────────────────────
		for i := range product.Other {
			other := &product.Other[i]
			other.ProductID = product.ID
			if other.ID != 0 {
				if err := c.DB.Session(&gorm.Session{FullSaveAssociations: true}).Save(other).Error; err != nil {
					log.Printf("❌ [Other] Failed ID=%d: %v", other.ID, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
			} else {
				// Check if an other item with this USN already exists for this product
				var existing models.Other
				err := c.DB.Unscoped().Where(
					"product_id = ? AND usn = ?",
					other.ProductID, other.Usn,
				).First(&existing).Error

				if err == nil {
					// Reuse existing ID to avoid duplicate USN
					other.ID = existing.ID
					other.CreatedAt = existing.CreatedAt
					other.DeletedAt = gorm.DeletedAt{Valid: false}
					if err := c.DB.Unscoped().Save(other).Error; err != nil {
						log.Printf("❌ [Other] Failed to update by USN: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				} else if errors.Is(err, gorm.ErrRecordNotFound) {
					if err := c.DB.Create(other).Error; err != nil {
						log.Printf("❌ [Other] Failed to create: %v", err)
						ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
						return
					}
				}
			}
			// for j := range other.SupplierDataModel {
			// 	supplier := &other.SupplierDataModel[j]
			// 	supplier.OtherID = &other.ID
			// 	if supplier.ID != 0 {
			// 		c.DB.Save(supplier)
			// 	} else {
			// 		c.DB.Create(supplier)
			// 	}
			// }
		}

		// ─── STEP 11: FeasibilitySub ──────────────────────────────────────────────
		// ─── STEP 11: FeasibilitySub ──────────────────────────────────────────────
		for i := range feasibilitySubs {
			feasibilitySubs[i].ProductID = product.ID

			var existing models.FeasibilitySubModel
			err := c.DB.Unscoped().Where(
				"product_id = ? AND days = ?",
				feasibilitySubs[i].ProductID, feasibilitySubs[i].Days,
			).First(&existing).Error

			if err == nil {
				// Update existing
				feasibilitySubs[i].ID = existing.ID
				feasibilitySubs[i].CreatedAt = existing.CreatedAt
				feasibilitySubs[i].DeletedAt = gorm.DeletedAt{Valid: false}
				if err := c.DB.Unscoped().Save(&feasibilitySubs[i]).Error; err != nil {
					log.Printf("❌ [FeasibilitySub] Failed to update Days=%d: %v", feasibilitySubs[i].Days, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [FeasibilitySub] Updated Days=%d", feasibilitySubs[i].Days)
			} else if errors.Is(err, gorm.ErrRecordNotFound) {
				// Create new
				feasibilitySubs[i].ID = 0
				feasibilitySubs[i].CreatedAt = time.Time{}
				feasibilitySubs[i].UpdatedAt = time.Time{}
				if err := c.DB.Create(&feasibilitySubs[i]).Error; err != nil {
					log.Printf("❌ [FeasibilitySub] Failed to create Days=%d: %v", feasibilitySubs[i].Days, err)
					ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
					return
				}
				log.Printf("✅ [FeasibilitySub] Created Days=%d", feasibilitySubs[i].Days)
			} else {
				log.Printf("❌ [FeasibilitySub] DB error Days=%d: %v", feasibilitySubs[i].Days, err)
				ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
				return
			}
		}
		// ─── STEP 12: Restore slices for JSON response ────────────────────────────
		product.FeasibilitySub = feasibilitySubs
		product.OrderBreak = orderBreaks
		product.ItemSets = itemSets
		// product.Feasibility = feasibility

	} else {
    // Handle User special cases
    if user, ok := any(&entity).(*models.User); ok && user.IsGoogleSignIn {
        user.Password = ""
    }

    // ── Protect PriceQuotation identity fields from being wiped ──
    if pq, ok := any(&entity).(*models.PriceQuotation); ok {
        // Only update safe fields — never overwrite category/item/description/order_no
        saveErr = c.DB.Model(pq).Updates(map[string]interface{}{
            "uom":                      pq.Uom,
            "sup_offer_price":          pq.SupOfferPrice,
            "offer_price":              pq.OfferPrice,
            "total_value":              pq.TotalValue,
            "remarks":                  pq.Remarks,
            "price_receive_date":       pq.PriceReceiveDate,
            "comment":                  pq.Comment,
            "quality_requi":            pq.QualityRequi,
            "test_requi":               pq.TestRequi,
            "certificate_requi":        pq.CertificateRequi,
            "nominated_status":         pq.NominatedStatus,
            "buyer_req_docs":           pq.BuyerReqDocs,
            "traceability_docs":        pq.TraceabilityDocs,
            "repeated_items":           pq.RepeatedItems,
            "repeated_style":           pq.RepeatedStyle,
            "user_role":                pq.UserRole,
            "user_name":                pq.UserName,
            "delivery_date":            pq.DeliveryDate,
            "rating":                   pq.Rating,
            "audit_price":              pq.AuditPrice,
            "audit_comment":            pq.AuditComment,
            "status":                   pq.Status,
            "approved_price":           pq.ApprovedPrice,
            "upload_material_photo":    pq.UploadMaterialPhoto,
            "upload_buyer_com":         pq.UploadBuyerCom,
            "upload_data_sheet":        pq.UploadDataSheet,
            "upload_dev_booking":       pq.UploadDevBooking,
            "upload_items_ref":         pq.UploadItemsRef,
            "upload_quotation_image_url": pq.UploadQuotationImageUrl,
        }).Error
    } else {
        saveErr = c.DB.Save(&entity).Error
    }
}

	// ─── LOG UPDATE ───────────────────────────────────────────────────────────────
	log.Println("🔁 Logging entity-level update...")
	if saveErr == nil {
		hasChanges := !reflect.DeepEqual(original, entity)
		if hasChanges {
			metadata := models.UpdateMetadata{
				UserID:   &userID,
				Role:     role,
				UserName: userName,
			}
			entityIDStr := fmt.Sprintf("%d", entityID)
			if err := LogUpdateInternal(entityType, entityIDStr, metadata); err != nil {
				log.Println("❌ Failed to log update:", err)
			} else {
				log.Println("✅ Update logged and broadcasted")
			}
		} else {
			log.Println("⏭️ No changes detected, skipping update log")
		}
	}

	ctx.JSON(http.StatusOK, entity)
}

func validateCADSendbackAgainstPI(original models.Product, incoming models.Product) error {
	if err := validateCADSendbackForFabrics(original.Fabrics, incoming.Fabrics); err != nil {
		return err
	}
	if err := validateCADSendbackForTrims(original.Trims, incoming.Trims); err != nil {
		return err
	}
	if err := validateCADSendbackForPacking(original.Packing, incoming.Packing); err != nil {
		return err
	}
	if err := validateCADSendbackForMis(original.Mis, incoming.Mis); err != nil {
		return err
	}
	if err := validateCADSendbackForOther(original.Other, incoming.Other); err != nil {
		return err
	}
	return nil
}

func validateCADSendbackForFabrics(originalItems, incomingItems []models.Fabric) error {
	originalByID := make(map[uint]models.Fabric, len(originalItems))
	for _, item := range originalItems {
		originalByID[item.ID] = item
	}
	for _, item := range incomingItems {
		originalItem, ok := originalByID[item.ID]
		if !ok {
			continue
		}
		if isNewCADSendback(originalItem.CadInformationModel, item.CadInformationModel) && len(originalItem.PIList) > 0 {
			return fmt.Errorf("item %s already has PI added; you can not reject this item", item.Usn)
		}
	}
	return nil
}

func validateCADSendbackForTrims(originalItems, incomingItems []models.Trim) error {
	originalByID := make(map[uint]models.Trim, len(originalItems))
	for _, item := range originalItems {
		originalByID[item.ID] = item
	}
	for _, item := range incomingItems {
		originalItem, ok := originalByID[item.ID]
		if !ok {
			continue
		}
		if isNewCADSendback(originalItem.CadInformationModel, item.CadInformationModel) && len(originalItem.PIList) > 0 {
			return fmt.Errorf("item %s already has PI added; you can not reject this item", item.Usn)
		}
	}
	return nil
}

func validateCADSendbackForPacking(originalItems, incomingItems []models.Packing) error {
	originalByID := make(map[uint]models.Packing, len(originalItems))
	for _, item := range originalItems {
		originalByID[item.ID] = item
	}
	for _, item := range incomingItems {
		originalItem, ok := originalByID[item.ID]
		if !ok {
			continue
		}
		if isNewCADSendback(originalItem.CadInformationModel, item.CadInformationModel) && len(originalItem.PIList) > 0 {
			return fmt.Errorf("item %s already has PI added; you can not reject this item", item.Usn)
		}
	}
	return nil
}

func validateCADSendbackForMis(originalItems, incomingItems []models.Mis) error {
	originalByID := make(map[uint]models.Mis, len(originalItems))
	for _, item := range originalItems {
		originalByID[item.ID] = item
	}
	for _, item := range incomingItems {
		originalItem, ok := originalByID[item.ID]
		if !ok {
			continue
		}
		if isNewCADSendback(originalItem.CadInformationModel, item.CadInformationModel) && len(originalItem.PIList) > 0 {
			return fmt.Errorf("item %s already has PI added; you can not reject this item", item.Usn)
		}
	}
	return nil
}

func validateCADSendbackForOther(originalItems, incomingItems []models.Other) error {
	originalByID := make(map[uint]models.Other, len(originalItems))
	for _, item := range originalItems {
		originalByID[item.ID] = item
	}
	for _, item := range incomingItems {
		originalItem, ok := originalByID[item.ID]
		if !ok {
			continue
		}
		if isNewCADSendback(originalItem.CadInformationModel, item.CadInformationModel) && len(originalItem.PIList) > 0 {
			return fmt.Errorf("item %s already has PI added; you can not reject this item", item.Usn)
		}
	}
	return nil
}

func isNewCADSendback(originalCads, incomingCads []models.CADInformation) bool {
	return hasCADSendback(incomingCads) && !hasCADSendback(originalCads)
}

func hasCADSendback(cads []models.CADInformation) bool {
	for _, cad := range cads {
		if strings.TrimSpace(cad.Status) == "750_cad_sendback" {
			return true
		}
	}
	return false
}

// Helper to log only when there are changes
func logChanges[T any](ac *ActivityController, oldEntity, newEntity T) {
	changes := ac.CompareEntities(oldEntity, newEntity)
	if len(changes) == 0 {
		return
	}
}

// Helper function to preload relations for entities with associations
func preloadEntityRelations(query *gorm.DB, entity interface{}) *gorm.DB {
	switch entity.(type) {
	case *models.Product:
		return preloadProductRelations(query)
	case *models.Fabric:
		return query.
			Preload("SupplierDataModel", "category = ?", "fabric").
			Preload("PIList").
			Preload("PIData").
			Preload("CadInformationModel").
			Preload("IeInformationModel")
	case *models.Trim:
		return query.
			Preload("SupplierDataModel", "category = ?", "stitching trim").
			Preload("PIList").
			Preload("PIData").
			Preload("CadInformationModel").
			Preload("IeInformationModel")
	case *models.Packing:
		return query.
			Preload("SupplierDataModel", "category = ?", "packing").
			Preload("PIList").
			Preload("PIData").
			Preload("CadInformationModel").
			Preload("IeInformationModel")
	case *models.Mis:
		return query.
			Preload("SupplierDataModel", "category = ?", "subcontracting").
			Preload("PIList").
			Preload("PIData").
			Preload("CadInformationModel").
			Preload("IeInformationModel")
	case *models.Other:
		return query.
			Preload("SupplierDataModel", "category = ?", "other charge").
			Preload("PIList").
			Preload("PIData").
			Preload("CadInformationModel").
			Preload("IeInformationModel")
	}
	return query
}

// Check if entity has associations that need cascade delete
func hasAssociations(entity interface{}) bool {
	switch entity.(type) {
	case *models.Product, *models.Fabric, *models.Trim, *models.Packing, *models.Mis, *models.Other:
		return true
	}
	return false
}

func (c *BaseController[T]) Delete(ctx *gin.Context) {
	id := ctx.Param("id")
	var entity T

	query := preloadEntityRelations(c.DB, &entity)

	// Fetch entity (including soft-deleted)
	if err := query.Where("id = ?", id).First(&entity).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			ctx.JSON(http.StatusNotFound, gin.H{"error": "Record not found"})
			return
		}
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	if isDeleted := checkIfDeleted(entity); isDeleted {
		ctx.JSON(http.StatusGone, gin.H{"error": "Record already deleted"})
		return
	}

	// Parse userID
	var userID uuid.UUID
	var role string
	if uid, exists := ctx.Get("userId"); exists {
		if parsed, err := uuid.Parse(uid.(string)); err == nil {
			userID = parsed
		}
	}
	if r, exists := ctx.Get("role"); exists {
		role = r.(string)
	}

	entityID := getEntityID(entity)
	entityType := getEntityType(entity)
	ac := NewActivityController(c.DB)

	// Perform soft delete
	var err error
	if hasAssociations(&entity) {
		err = c.DB.Select(clause.Associations).Delete(&entity).Error
	} else {
		err = c.DB.Delete(&entity).Error
	}
	if err != nil {
		ac.LogActivity(entityType, entityID, ActivityTypeDelete, ActivityStatusFailed,
			fmt.Sprintf("Failed to delete %s: %s", entityType, err.Error()),
			userID, role, nil, gin.H{"error": err.Error()})

		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// ---------------------------------------------------------
	//        SPECIAL RECALCULATION HANDLING BASED ON TYPE
	// ---------------------------------------------------------
	switch rec := any(entity).(type) {

	case *models.OrderBreak, models.OrderBreak:
		log.Println("🔁 [Delete] OrderBreak detected — running qty recalculation")
		updateProductQty_After_OrderBreak_Delete(c, rec)

	case *models.Fabric, models.Fabric:
		updateProductTotals_After_Fabric_Delete(c, rec)

	case *models.Trim, models.Trim:
		updateProductTotals_After_Trim_Delete(c, rec)

	case *models.Packing, models.Packing:
		updateProductTotals_After_Packing_Delete(c, rec)

	case *models.Mis, models.Mis:
		updateProductTotals_After_Mis_Delete(c, rec)

	case *models.Other, models.Other:
		updateProductTotals_After_Other_Delete(c, rec)

	case *models.ItemSets, models.ItemSets:
		updateProductTotals_After_ItemSets_Delete(c, rec)

	case *models.FeasibilityModel, models.FeasibilityModel:
		updateFeasibilityTotals_After_Delete(c, rec)

	case *models.FeasibilitySubModel, models.FeasibilitySubModel:
		updateFeasibilitySubTotals_After_Delete(c, rec)
	}

	// ---------------------------------------------------------

	ac.LogActivity(entityType, entityID, ActivityTypeDelete, ActivityStatusSuccess,
		fmt.Sprintf("Successfully deleted %s", entityType),
		userID, role, nil, gin.H{"deleted_at": time.Now()})

	ctx.JSON(http.StatusOK, gin.H{"message": "Record deleted successfully"})
}

func updateProductQty_After_OrderBreak_Delete[T any](c *BaseController[T], ob any) {
	var productID uint

	switch v := ob.(type) {
	case *models.OrderBreak:
		productID = v.ProductID
	case models.OrderBreak:
		productID = v.ProductID
	default:
		log.Printf("❌ [OrderBreak Recalc] unexpected type %T, skipping", ob)
		return
	}

	if productID == 0 {
		log.Println("❌ [OrderBreak Recalc] productID is 0, skipping qty update")
		return
	}

	type QtyResult struct{ Total int }
	var res QtyResult

	if err := c.DB.Model(&models.OrderBreak{}).
		Where("product_id = ?", productID).
		Select("COALESCE(SUM(qty), 0) AS total").
		Scan(&res).Error; err != nil {
		log.Printf("❌ [OrderBreak Recalc] SUM query failed for product_id=%d: %v", productID, err)
		return
	}

	log.Printf("🔍 [OrderBreak Recalc] product_id=%d → new total qty=%d", productID, res.Total)

	if err := c.DB.Model(&models.Product{}).
		Where("id = ?", productID).
		Update("qty", res.Total).Error; err != nil {
		log.Printf("❌ [OrderBreak Recalc] failed to update product qty for id=%d: %v", productID, err)
		return
	}

	log.Printf("✅ [OrderBreak Recalc] product id=%d qty updated to %d", productID, res.Total)
}

func findExistingOrderBreakForUpdate(
	db *gorm.DB,
	productID uint,
	incoming *models.OrderBreak,
	originalProduct *models.Product,
) (models.OrderBreak, error) {
	var existing models.OrderBreak

	if incoming.ID != 0 {
		if originalProduct != nil {
			for _, row := range originalProduct.OrderBreak {
				if row.ID == incoming.ID && row.ProductID == productID {
					return row, nil
				}
			}
		}

		err := db.Unscoped().
			Where("id = ? AND product_id = ?", incoming.ID, productID).
			First(&existing).Error
		if err == nil {
			return existing, nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return models.OrderBreak{}, err
		}
	}

	err := db.Unscoped().
		Where("product_id = ? AND po = ? AND color = ?", productID, incoming.Po, incoming.Color).
		First(&existing).Error
	if err != nil {
		return models.OrderBreak{}, err
	}

	return existing, nil
}

func mergeOrderBreakForSave(existing models.OrderBreak, incoming *models.OrderBreak) models.OrderBreak {
	merged := existing

	merged.ProductID = incoming.ProductID
	merged.Po = incoming.Po
	merged.Color = incoming.Color
	merged.Size = incoming.Size
	merged.Qty = incoming.Qty
	merged.SizeBreakdown = incoming.SizeBreakdown
	merged.PCDDate = incoming.PCDDate
	merged.ShipmentDate = incoming.ShipmentDate
	merged.ImagePO = incoming.ImagePO
	merged.UploadeSales = incoming.UploadeSales
	merged.Visibility = incoming.Visibility
	merged.DeletedAt = gorm.DeletedAt{}

	if incoming.UserId != uuid.Nil {
		merged.UserId = incoming.UserId
	}
	if incoming.CreatedByName != "" {
		merged.CreatedByName = incoming.CreatedByName
	}
	if incoming.CreatedByRole != "" {
		merged.CreatedByRole = incoming.CreatedByRole
	}
	if incoming.UpdatedByName != "" {
		merged.UpdatedByName = incoming.UpdatedByName
	}
	if incoming.UpdatedByRole != "" {
		merged.UpdatedByRole = incoming.UpdatedByRole
	}
	if incoming.Version != 0 {
		merged.Version = incoming.Version
	}
	if incoming.ChangeReason != "" {
		merged.ChangeReason = incoming.ChangeReason
	}

	return merged
}

func updateProductTotals_After_Fabric_Delete[T any](c *BaseController[T], f any) {
	var productID uint

	switch v := f.(type) {
	case *models.Fabric:
		productID = v.ProductID
	case models.Fabric:
		productID = v.ProductID
	}

	type Res struct {
		TotalReq float64
		Total    float64
		Cost     float64
	}

	var r Res
	c.DB.Model(&models.Fabric{}).
		Where("product_id = ? AND deleted_at IS NULL", productID).
		Select(`
			COALESCE(SUM(total_req),0) AS total_req,
			COALESCE(SUM(total),0) AS total,
			COALESCE(SUM(cost),0) AS cost
		`).Scan(&r)

	c.DB.Model(&models.Product{}).
		Where("id = ?", productID).
		Updates(map[string]interface{}{
			"fabric_total_req":  r.TotalReq,
			"fabric_total":      r.Total,
			"fabric_total_cost": r.Cost,
		})
}

func updateProductTotals_After_Trim_Delete[T any](c *BaseController[T], t any) {
	var productID uint

	switch v := t.(type) {
	case *models.Trim:
		productID = v.ProductID
	case models.Trim:
		productID = v.ProductID
	}

	type Res struct {
		TotalReq float64
		Total    float64
		Cost     float64
	}

	var r Res
	c.DB.Model(&models.Trim{}).
		Where("product_id = ? AND deleted_at IS NULL", productID).
		Select(`
			COALESCE(SUM(total_req),0) AS total_req,
			COALESCE(SUM(total),0) AS total,
			COALESCE(SUM(cost),0) AS cost
		`).Scan(&r)

	c.DB.Model(&models.Product{}).
		Where("id = ?", productID).
		Updates(map[string]interface{}{
			"trim_total_req":  r.TotalReq,
			"trim_total":      r.Total,
			"trim_total_cost": r.Cost,
		})
}

func updateFeasibilityTotals_After_Delete[T any](c *BaseController[T], f any) {
	var productID uint
	switch v := f.(type) {
	case *models.FeasibilityModel:
		productID = v.ProductID
	case models.FeasibilityModel:
		productID = v.ProductID
	}

	// Example: Recalculate projected CM or cost
	// Apply your formula here

	c.DB.Model(&models.Product{}).
		Where("id = ?", productID).
		Update("feasibility_updated_at", time.Now())
}

func updateFeasibilitySubTotals_After_Delete[T any](c *BaseController[T], fs any) {
	var productID uint
	switch v := fs.(type) {
	case *models.FeasibilitySubModel:
		productID = v.ProductID
	case models.FeasibilitySubModel:
		productID = v.ProductID
	}

	// Your recalc logic here

	c.DB.Model(&models.Product{}).
		Where("id = ?", productID).
		Update("feasibility_sub_updated_at", time.Now())
}

// ---------------------------------------------
// PACKING DELETE → Recalculate Product totals
// ---------------------------------------------
func updateProductTotals_After_Packing_Delete[T any](c *BaseController[T], rec any) {
	var r models.Packing
	switch v := rec.(type) {
	case *models.Packing:
		r = *v
	case models.Packing:
		r = v
	default:
		return
	}

	var total float64
	c.DB.Model(&models.Packing{}).
		Where("product_id = ? AND deleted_at IS NULL", r.ProductID).
		Select("COALESCE(SUM(total),0)").Scan(&total)

	c.DB.Model(&models.Product{}).
		Where("id = ?", r.ProductID).
		Updates(map[string]any{
			"total_packing": total,
		})
}

// ---------------------------------------------
// MIS DELETE → Recalculate Product totals
// ---------------------------------------------
func updateProductTotals_After_Mis_Delete[T any](c *BaseController[T], rec any) {
	var r models.Mis
	switch v := rec.(type) {
	case *models.Mis:
		r = *v
	case models.Mis:
		r = v
	default:
		return
	}

	var total float64
	c.DB.Model(&models.Mis{}).
		Where("product_id = ? AND deleted_at IS NULL", r.ProductID).
		Select("COALESCE(SUM(total),0)").Scan(&total)

	c.DB.Model(&models.Product{}).
		Where("id = ?", r.ProductID).
		Updates(map[string]any{
			"total_mis": total,
		})
}

// ---------------------------------------------
// OTHER DELETE → Recalculate Product totals
// ---------------------------------------------
func updateProductTotals_After_Other_Delete[T any](c *BaseController[T], rec any) {
	var r models.Other
	switch v := rec.(type) {
	case *models.Other:
		r = *v
	case models.Other:
		r = v
	default:
		return
	}

	var total float64
	c.DB.Model(&models.Other{}).
		Where("product_id = ? AND deleted_at IS NULL", r.ProductID).
		Select("COALESCE(SUM(total),0)").Scan(&total)

	c.DB.Model(&models.Product{}).
		Where("id = ?", r.ProductID).
		Updates(map[string]any{
			"total_other": total,
		})
}

// ---------------------------------------------
// ITEMSETS DELETE → Recalculate Product totals
// ---------------------------------------------
func updateProductTotals_After_ItemSets_Delete[T any](c *BaseController[T], rec any) {
	var r models.ItemSets
	switch v := rec.(type) {
	case *models.ItemSets:
		r = *v
	case models.ItemSets:
		r = v
	default:
		return
	}

	var totalSMV float64
	var totalMC float64

	// SUM(SetSMV)
	c.DB.Model(&models.ItemSets{}).
		Where("product_id = ? AND deleted_at IS NULL", r.ProductID).
		Select("COALESCE(SUM(set_smv),0)").Scan(&totalSMV)

	// SUM(SetMC)
	c.DB.Model(&models.ItemSets{}).
		Where("product_id = ? AND deleted_at IS NULL", r.ProductID).
		Select("COALESCE(SUM(set_mc),0)").Scan(&totalMC)

	// Update Product table
	c.DB.Model(&models.Product{}).
		Where("id = ?", r.ProductID).
		Updates(map[string]any{
			"smv":      totalSMV,
			"total_mc": totalMC,
		})
}

// Helper to check if entity is already soft-deleted
func checkIfDeleted(entity interface{}) bool {
	v := reflect.ValueOf(entity)
	if v.Kind() == reflect.Ptr {
		v = v.Elem()
	}

	if deletedAtField := v.FieldByName("DeletedAt"); deletedAtField.IsValid() {
		deletedAt := deletedAtField.Interface().(gorm.DeletedAt)
		return deletedAt.Valid
	}
	return false
}

func (c *BaseController[T]) PermanentDelete(ctx *gin.Context) {
	id := ctx.Param("id")
	var entity T

	query := preloadEntityRelations(c.DB.Unscoped(), &entity)

	if err := query.Where("id = ?", id).First(&entity).Error; err != nil {
		ctx.JSON(http.StatusNotFound, gin.H{"error": "Record not found"})
		return
	}

	var userID uuid.UUID
	var role string
	if uid, exists := ctx.Get("userId"); exists {
		if parsed, err := uuid.Parse(uid.(string)); err == nil {
			userID = parsed
		}
	}
	if r, exists := ctx.Get("role"); exists {
		role = r.(string)
	}

	entityID := getEntityID(entity)
	entityType := getEntityType(entity)
	ac := NewActivityController(c.DB)

	// Permanent delete with Unscoped()
	var err error
	if hasAssociations(&entity) {
		err = c.DB.Unscoped().Select(clause.Associations).Delete(&entity).Error
	} else {
		err = c.DB.Unscoped().Delete(&entity).Error
	}

	if err != nil {
		ac.LogActivity(entityType, entityID, ActivityTypeDelete, ActivityStatusFailed,
			fmt.Sprintf("Failed to permanently delete %s: %s", entityType, err.Error()), userID, role,
			nil, map[string]interface{}{"error": err.Error()})
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	ac.LogActivity(entityType, entityID, ActivityTypeDelete, ActivityStatusSuccess,
		fmt.Sprintf("Permanently deleted %s", entityType), userID, role,
		nil, map[string]interface{}{"deleted_at": time.Now()})

	ctx.JSON(http.StatusNoContent, nil)
}

// Helper functions to get entity type and ID
func getEntityType(entity interface{}) string {
	entityType := reflect.TypeOf(entity)
	if entityType.Kind() == reflect.Ptr {
		entityType = entityType.Elem()
	}
	return strings.ToLower(entityType.Name())
}

func getEntityID(entity interface{}) int {
	val := reflect.ValueOf(entity)
	if val.Kind() == reflect.Ptr {
		val = val.Elem()
	}

	// Try to get ID field (case-insensitive)
	if idField := val.FieldByName("ID"); idField.IsValid() {
		switch id := idField.Interface().(type) {
		case int:
			return id
		case uint:
			return int(id)
		case int64:
			return int(id)
		case uint64:
			return int(id)
		}
	}

	// Try lowercase "id" if "ID" doesn't exist
	if idField := val.FieldByName("id"); idField.IsValid() {
		switch id := idField.Interface().(type) {
		case int:
			return id
		case uint:
			return int(id)
		case int64:
			return int(id)
		case uint64:
			return int(id)
		}
	}

	return 0
}

// Reusable preload function for Product relationships
func preloadProductRelations(query *gorm.DB) *gorm.DB {
	return query.
		Preload("Fabrics", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Fabrics.SupplierDataModel", "category = ?", "fabric").
		Preload("Fabrics.PIList").
		Preload("Fabrics.PIData").
		Preload("Fabrics.CadInformationModel").
		Preload("Fabrics.IeInformationModel").
		Preload("Trims", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Trims.SupplierDataModel", "category IN ?", []string{"trim", "stitching trim"}).
		Preload("Trims.PIList").
		Preload("Trims.PIData").
		Preload("Trims.CadInformationModel").
		Preload("Trims.IeInformationModel").
		Preload("Packing", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Packing.SupplierDataModel", "category = ?", "packing").
		Preload("Packing.PIList").
		Preload("Packing.PIData").
		Preload("Packing.CadInformationModel").
		Preload("Packing.IeInformationModel").
		Preload("Mis", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Mis.SupplierDataModel", "category IN ?", []string{"mis", "subcontracting"}).
		Preload("Mis.PIList").
		Preload("Mis.PIData").
		Preload("Mis.CadInformationModel").
		Preload("Mis.IeInformationModel").
		Preload("Other", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Other.SupplierDataModel", "category IN ?", []string{"other", "other charge"}).
		Preload("Other.PIList").
		Preload("Other.PIData").
		Preload("Other.CadInformationModel").
		Preload("Other.IeInformationModel").
		Preload("ItemSets", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("OrderBreak", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Feasibility").
		Preload("FeasibilitySub").
		Preload("AssignedUsers")
}
