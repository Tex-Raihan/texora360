package controllers

// import (
// 	"crud-api/config"
// 	models "crud-api/model"
// 	"fmt"
// 	"log"
// 	"net/http"
// 	"strconv"
// 	"strings"

// 	"github.com/gin-gonic/gin"
// )

// func BulkUpdateSupplierAcrossProducts() gin.HandlerFunc {
// 	return func(ctx *gin.Context) {

// 		var requestData map[string]interface{}
// 		if err := ctx.ShouldBindJSON(&requestData); err != nil {
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
// 			return
// 		}

// 		// Get user metadata for logging
// 		metadata := getUserMetadata(ctx)

// 		// Extract parameters
// 		var selectedOrderNos []string
// 		if orders, ok := requestData["selected_order_nos"].([]interface{}); ok {
// 			for _, order := range orders {
// 				if orderStr, ok := order.(string); ok {
// 					selectedOrderNos = append(selectedOrderNos, orderStr)
// 				}
// 			}
// 		}

// 		category, _ := requestData["category"].(string)
// 		itemName, _ := requestData["item_name"].(string)
// 		supplierName, _ := requestData["supplier_name"].(string)

// 		log.Printf("🔍 Bulk Update Request:")
// 		log.Printf("   Orders: %v", selectedOrderNos)
// 		log.Printf("   Supplier: %s", supplierName)
// 		log.Printf("   Category: %s", category)
// 		log.Printf("   Item: %s", itemName)

// 		// Extract product IDs from order numbers (G25-106 → 106)
// 		var productIDs []uint
// 		for _, orderNo := range selectedOrderNos {
// 			parts := strings.Split(orderNo, "-")
// 			if len(parts) == 2 {
// 				if id, err := strconv.Atoi(parts[1]); err == nil {
// 					productIDs = append(productIDs, uint(id))
// 				}
// 			}
// 		}

// 		log.Printf("📦 Product IDs: %v", productIDs)

// 		if len(productIDs) == 0 {
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid order numbers"})
// 			return
// 		}

// 		// 🛡️ Strip forbidden FK and system fields from requestData
// 		forbiddenFields := []string{
// 			"fabricId", "trimId", "packingId", "misId", "otherId",
// 			"fabric_id", "trim_id", "packing_id", "mis_id", "other_id",
// 			"id", "ID", "product_id", "productId",
// 			"created_at", "updated_at", "deleted_at",
// 			"createdAt", "updatedAt", "deletedAt",  "usn", "USN",
// 		}
// 		for _, field := range forbiddenFields {
// 			delete(requestData, field)
// 		}

// 		// Build explicit update map — camelCase (Flutter) → snake_case (DB column)
// 		fieldMappings := map[string]string{
// 			"name":                    "name",
// 			"qty":                     "qty",
// 			"uom":                     "uom",
// 			"supOfferPrice":           "sup_offer_price",
// 			"offerPrice":              "offer_price",
// 			"totalValue":              "total_value",
// 			"remarks":                 "remarks",
// 			"priceReceiveDate":        "price_receive_date",
// 			"comment":                 "comment",
// 			"role":                    "role",
// 			"target":                  "target",
// 			"ceoComment":              "ceo_comment",
// 			"qualityRequi":            "quality_requi",
// 			"testRequi":               "test_requi",
// 			"certificateRequi":        "certificate_requi",
// 			"nominatedStatus":         "nominated_status",
// 			"buyerReqDocs":            "buyer_req_docs",
// 			"traceabilityDocs":        "traceability_docs",
// 			"repeatedItems":           "repeated_items",
// 			"repeatedStyle":           "repeated_style",
// 			"userrole":                "user_role",
// 			"username":                "user_name",
// 			"deliveryDate":            "delivery_date",
// 			"rating":                  "rating",
// 			"auditprice":              "audit_price",
// 			"auditcomment":            "audit_comment",
// 			"status":                  "status",
// 			"approvedPrice":           "approved_price",
// 			"uploadMaterialPhoto":     "upload_material_photo",
// 			"uploadBuyerCom":          "upload_buyer_com",
// 			"uploadDataSheet":         "upload_data_sheet",
// 			"uploadDevBooking":        "upload_dev_booking",
// 			"uploadItemsRef":          "upload_items_ref",
// 			"uploadQuotationImageUrl": "upload_quotation_image_url",
// 		}

// 		allowedUpdates := map[string]interface{}{}
// 		for flutterKey, dbColumn := range fieldMappings {
// 			if val, exists := requestData[flutterKey]; exists && val != nil {
// 				allowedUpdates[dbColumn] = val
// 			}
// 		}

// 		if len(allowedUpdates) == 0 {
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": "No valid fields to update"})
// 			return
// 		}

// 		log.Printf("📝 Fields to update: %v", allowedUpdates)

// 		// Get item IDs based on category, product IDs, and item name
// 		var itemIDs []uint
// 		var foreignKeyColumn string

// 		switch strings.ToLower(category) {
// 		case "fabric":
// 			foreignKeyColumn = "fabric_id"
// 			var fabrics []models.Fabric
// 			config.DB.Where("product_id IN ? AND TRIM(fabric_name) = TRIM(?)",
// 				productIDs, itemName).Find(&fabrics)
// 			for _, f := range fabrics {
// 				itemIDs = append(itemIDs, f.ID)
// 			}
// 			log.Printf("   ✅ Found %d fabric items", len(fabrics))

// 		case "trim", "stitching trim":
// 			foreignKeyColumn = "trim_id"
// 			var trims []models.Trim
// 			config.DB.Where("product_id IN ? AND TRIM(item) = TRIM(?)",
// 				productIDs, itemName).Find(&trims)
// 			for _, t := range trims {
// 				itemIDs = append(itemIDs, t.ID)
// 			}
// 			log.Printf("   ✅ Found %d trim items", len(trims))

// 		case "packing":
// 			foreignKeyColumn = "packing_id"
// 			var packings []models.Packing
// 			config.DB.Where("product_id IN ? AND TRIM(item) = TRIM(?)",
// 				productIDs, itemName).Find(&packings)
// 			for _, p := range packings {
// 				itemIDs = append(itemIDs, p.ID)
// 			}
// 			log.Printf("   ✅ Found %d packing items", len(packings))

// 		case "mis", "subcontracting":
// 			foreignKeyColumn = "mis_id"
// 			var mis []models.Mis
// 			config.DB.Where("product_id IN ? AND TRIM(item_type) = TRIM(?)",
// 				productIDs, itemName).Find(&mis)
// 			for _, m := range mis {
// 				itemIDs = append(itemIDs, m.ID)
// 			}
// 			log.Printf("   ✅ Found %d mis items", len(mis))

// 		case "other", "other charge":
// 			foreignKeyColumn = "other_id"
// 			var others []models.Other
// 			config.DB.Where("product_id IN ? AND TRIM(item_type) = TRIM(?)",
// 				productIDs, itemName).Find(&others)
// 			for _, o := range others {
// 				itemIDs = append(itemIDs, o.ID)
// 			}
// 			log.Printf("   ✅ Found %d other items", len(others))

// 		default:
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid category"})
// 			return
// 		}

// 		if len(itemIDs) == 0 {
// 			log.Printf("⚠️ No items found")
// 			ctx.JSON(http.StatusOK, gin.H{
// 				"message":           "No items found matching criteria",
// 				"suppliers_updated": 0,
// 			})
// 			return
// 		}

// 		// Find all suppliers with matching foreign key
// 		var suppliersToUpdate []models.PriceQuotation
// 		config.DB.Where(foreignKeyColumn+" IN ? AND TRIM(supplier) = TRIM(?)", itemIDs, supplierName).
// 			Find(&suppliersToUpdate)

// 		log.Printf("🔍 Found %d supplier records to update", len(suppliersToUpdate))

// 		// ✅ Update using Updates(map) — never touches FK or system columns
// 		updatedCount := 0
// 		for _, supplier := range suppliersToUpdate {
// 			result := config.DB.Model(&models.PriceQuotation{}).
// 				Where("id = ?", supplier.ID).
// 				Updates(allowedUpdates)

// 			if result.Error != nil {
// 				log.Printf("❌ Failed to update supplier %d: %v", supplier.ID, result.Error)
// 				continue
// 			}

// 			// LOG SUPPLIER UPDATE
// 			if err := LogUpdateInternal("supplierData", fmt.Sprintf("%d", supplier.ID), metadata); err != nil {
// 				log.Printf("⚠️ Failed to log supplier update: %v", err)
// 			}

// 			updatedCount++
// 		}

// 		log.Printf("✅ Updated %d suppliers", updatedCount)

// 		// LOG AFFECTED ITEMS (Fabric/Trim/Packing/Mis/Other)
// 		entityType := getEntityTypeFromCategory(category)
// 		for _, itemID := range itemIDs {
// 			if err := LogUpdateInternal(entityType, fmt.Sprintf("%d", itemID), metadata); err != nil {
// 				log.Printf("⚠️ Failed to log %s update: %v", entityType, err)
// 			}
// 		}

// 		ctx.JSON(http.StatusOK, gin.H{
// 			"message":           "Suppliers updated successfully",
// 			"suppliers_updated": updatedCount,
// 		})
// 	}
// }

// func BulkDeleteSupplierAcrossProducts() gin.HandlerFunc {
// 	return func(ctx *gin.Context) {

// 		var requestData map[string]interface{}
// 		if err := ctx.ShouldBindJSON(&requestData); err != nil {
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
// 			return
// 		}

// 		// Get user metadata for logging
// 		metadata := getUserMetadata(ctx)

// 		// ------------------ EXTRACT DATA ------------------
// 		var selectedOrderNos []string
// 		if orders, ok := requestData["selected_order_nos"].([]interface{}); ok {
// 			for _, order := range orders {
// 				if orderStr, ok := order.(string); ok {
// 					selectedOrderNos = append(selectedOrderNos, strings.TrimSpace(orderStr))
// 				}
// 			}
// 		}

// 		category := strings.ToLower(strings.TrimSpace(requestData["category"].(string)))
// 		itemName := strings.TrimSpace(requestData["item_name"].(string))
// 		supplierName := strings.TrimSpace(requestData["supplier_name"].(string))

// 		log.Printf("🗑️ Bulk Delete Request")
// 		log.Printf("   Orders: %v", selectedOrderNos)
// 		log.Printf("   Category: %s", category)
// 		log.Printf("   Item: %s", itemName)

// 		// ------------------ PRODUCT IDS ------------------
// 		var productIDs []uint
// 		for _, orderNo := range selectedOrderNos {
// 			parts := strings.Split(strings.TrimSpace(orderNo), "-")
// 			if len(parts) == 2 {
// 				if id, err := strconv.Atoi(parts[1]); err == nil {
// 					productIDs = append(productIDs, uint(id))
// 				}
// 			}
// 		}

// 		if len(productIDs) == 0 {
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid order numbers"})
// 			return
// 		}

// 		// ------------------ FIND ITEM IDS ------------------
// 		var itemIDs []uint
// 		var foreignKeyColumn string

// 		switch category {

// 		case "fabric":
// 			foreignKeyColumn = "fabric_id"
// 			var fabrics []models.Fabric
// 			config.DB.Where(
// 				"product_id IN ? AND TRIM(fabric_name) = TRIM(?)",
// 				productIDs, itemName,
// 			).Find(&fabrics)
// 			for _, f := range fabrics {
// 				itemIDs = append(itemIDs, f.ID)
// 			}

// 		case "trim", "stitching trim":
// 			foreignKeyColumn = "trim_id"
// 			var trims []models.Trim
// 			config.DB.Where(
// 				"product_id IN ? AND TRIM(item) = TRIM(?)",
// 				productIDs, itemName,
// 			).Find(&trims)
// 			for _, t := range trims {
// 				itemIDs = append(itemIDs, t.ID)
// 			}

// 		case "packing":
// 			foreignKeyColumn = "packing_id"
// 			var packings []models.Packing
// 			config.DB.Where(
// 				"product_id IN ? AND TRIM(item) = TRIM(?)",
// 				productIDs, itemName,
// 			).Find(&packings)
// 			for _, p := range packings {
// 				itemIDs = append(itemIDs, p.ID)
// 			}

// 		case "mis", "subcontracting":
// 			foreignKeyColumn = "mis_id"
// 			var mis []models.Mis
// 			config.DB.Where(
// 				"product_id IN ? AND TRIM(item_type) = TRIM(?)",
// 				productIDs, itemName,
// 			).Find(&mis)
// 			for _, m := range mis {
// 				itemIDs = append(itemIDs, m.ID)
// 			}

// 		case "other", "other charge":
// 			foreignKeyColumn = "other_id"
// 			var others []models.Other
// 			config.DB.Where(
// 				"product_id IN ? AND TRIM(item_type) = TRIM(?)",
// 				productIDs, itemName,
// 			).Find(&others)
// 			for _, o := range others {
// 				itemIDs = append(itemIDs, o.ID)
// 			}

// 		default:
// 			ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid category"})
// 			return
// 		}

// 		if len(itemIDs) == 0 {
// 			ctx.JSON(http.StatusOK, gin.H{
// 				"message":           "No suppliers found to delete",
// 				"suppliers_deleted": 0,
// 			})
// 			return
// 		}

// 		// ------------------ GET SUPPLIERS BEFORE DELETE (for logging) ------------------
// 		var suppliersToDelete []models.PriceQuotation
// 		config.DB.Where(foreignKeyColumn+" IN ? AND TRIM(supplier) = TRIM(?)", itemIDs, supplierName).
// 			Find(&suppliersToDelete)

// 		// ------------------ SOFT DELETE (DeletedAt) ------------------
// 		result := config.DB.
// 			Where(foreignKeyColumn+" IN ? AND TRIM(supplier) = TRIM(?)", itemIDs, supplierName).
// 			Delete(&models.PriceQuotation{})
// 		deletedCount := int(result.RowsAffected)

// 		log.Printf("🗑️ Soft deleted %d suppliers", deletedCount)

// 		// LOG EACH DELETED SUPPLIER
// 		for _, supplier := range suppliersToDelete {
// 			if err := LogUpdateInternal("SupplierData", fmt.Sprintf("%d", supplier.ID), metadata); err != nil {
// 				log.Printf("⚠️ Failed to log supplier deletion: %v", err)
// 			}
// 		}

// 		// LOG AFFECTED ITEMS (Fabric/Trim/Packing/Mis/Other)
// 		entityType := getEntityTypeFromCategory(category)
// 		for _, itemID := range itemIDs {
// 			if err := LogUpdateInternal(entityType, fmt.Sprintf("%d", itemID), metadata); err != nil {
// 				log.Printf("⚠️ Failed to log %s update: %v", entityType, err)
// 			}
// 		}

// 		ctx.JSON(http.StatusOK, gin.H{
// 			"message":           "Suppliers deleted successfully",
// 			"suppliers_deleted": deletedCount,
// 		})
// 	}
// }

// // Helper function to convert category to entity type for logging
// func getEntityTypeFromCategory(category string) string {
// 	switch strings.ToLower(category) {
// 	case "fabric":
// 		return "fabric"
// 	case "trim", "stitching trim":
// 		return "trim"
// 	case "packing":
// 		return "packing"
// 	case "mis", "subcontracting":
// 		return "mis"
// 	case "other", "other charge":
// 		return "other"
// 	default:
// 		return "unknown"
// 	}
// }