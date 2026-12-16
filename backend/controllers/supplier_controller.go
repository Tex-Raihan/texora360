package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// ─────────────────────────────────────────────────────────────────
// IDEMPOTENCY CACHE
// Rejects duplicate add-supplier requests within 60s window.
// ─────────────────────────────────────────────────────────────────
var (
	idempotencyCache = make(map[string]time.Time)
	idempotencyMu    sync.Mutex
	idempotencyTTL   = 60 * time.Second
)

func checkAndSetIdempotencyKey(key string) bool {
	idempotencyMu.Lock()
	defer idempotencyMu.Unlock()

	// purge expired keys
	now := time.Now()
	for k, t := range idempotencyCache {
		if now.Sub(t) > idempotencyTTL {
			delete(idempotencyCache, k)
		}
	}

	if _, exists := idempotencyCache[key]; exists {
		return false // duplicate
	}
	idempotencyCache[key] = now
	return true // first time
}

// ─────────────────────────────────────────────────────────────────
// STRICT VALIDATOR
// ─────────────────────────────────────────────────────────────────
func validateGroupItemsMatch(
	groupItems []models.GroupItem,
	category string,
	itemName string,
	// itemDescriptions []string,
) error {
	categoriesToMatch := resolveCategoryAliases(category)
	categorySet := make(map[string]bool)
	for _, c := range categoriesToMatch {
		categorySet[strings.ToLower(strings.TrimSpace(c))] = true
	}

	trimmedItem := strings.TrimSpace(itemName)
	// descSet := make(map[string]bool)
	// for _, d := range itemDescriptions {
	// 	descSet[strings.TrimSpace(d)] = true
	// }

	for _, gi := range groupItems {
		giCategory := strings.ToLower(strings.TrimSpace(string(gi.Category)))
		giItem := strings.TrimSpace(gi.Item)

		if !categorySet[giCategory] {
			return fmt.Errorf(
				"STRICT MISMATCH — group_item id=%d has category='%s' but expected one of %v",
				gi.ID, gi.Category, categoriesToMatch,
			)
		}
		if giItem != trimmedItem {
			return fmt.Errorf(
				"STRICT MISMATCH — group_item id=%d has item='%s' but expected '%s'",
				gi.ID, gi.Item, trimmedItem,
			)
		}
		// if len(descSet) > 0 && !descSet[strings.TrimSpace(gi.Description)] {
		// 	return fmt.Errorf(
		// 		"STRICT MISMATCH — group_item id=%d has description='%s' but not in expected list %v",
		// 		gi.ID, gi.Description, itemDescriptions,
		// 	)
		// }
	}
	return nil
}

// ─────────────────────────────────────────────────────────────────
// STRICT GROUP ITEM FETCHER
// ─────────────────────────────────────────────────────────────────
func fetchAndValidateGroupItems(
	category string,
	itemName string,
	// itemDescriptions []string,
	selectedOrderNos []string,
) ([]models.GroupItem, error) {

	if category == "" || itemName == "" {
		return nil, fmt.Errorf("category and item_name are required")
	}
	if len(selectedOrderNos) == 0 {
		return nil, fmt.Errorf("selected_order_nos must not be empty")
	}

	categoriesToMatch := resolveCategoryAliases(category)
	trimmedItem := strings.TrimSpace(itemName)
	// trimmedDescs := make([]string, 0, len(itemDescriptions))
	// for _, d := range itemDescriptions {
	// 	t := strings.TrimSpace(d)
	// 	if t != "" {
	// 		trimmedDescs = append(trimmedDescs, t)
	// 	}
	// }

	var groupItems []models.GroupItem

	err := config.DB.Session(&gorm.Session{NewDB: true}).
		Where("order_no IN ?", selectedOrderNos).
		Where("LOWER(TRIM(category)) IN ?", categoriesToMatch).
		Where("TRIM(item) = TRIM(?)", trimmedItem).
		Where("deleted_at IS NULL").
		Find(&groupItems).Error

	if err != nil {
		return nil, fmt.Errorf("DB error fetching group items: %w", err)
	}

	// if len(trimmedDescs) > 0 {
	// 	descSet := make(map[string]bool)
	// 	for _, d := range trimmedDescs {
	// 		descSet[d] = true
	// 	}
	// 	var filtered []models.GroupItem
	// 	for _, gi := range groupItems {
	// 		if descSet[strings.TrimSpace(gi.Description)] {
	// 			filtered = append(filtered, gi)
	// 		} else {
	// 			log.Printf("🚨 EXCLUDED group_item id=%d — description '%s' not in expected list %v",
	// 				gi.ID, gi.Description, trimmedDescs)
	// 		}
	// 	}
	// 	groupItems = filtered
	// }

	if len(groupItems) == 0 {
		return nil, nil
	}

	if err := validateGroupItemsMatch(groupItems, category, trimmedItem); err != nil {
		log.Printf("🚨 STRICT VALIDATION FAILED: %v", err)
		return nil, err
	}

	for _, gi := range groupItems {
		log.Printf("✅ VALIDATED group_item id=%d cs_id=%d category='%s' item='%s' desc='%s' order_no='%s'",
			gi.ID, gi.CSId, gi.Category, gi.Item, gi.Description, gi.OrderNo)
	}

	return groupItems, nil
}

// ─────────────────────────────────────────────────────────────────
// PER-ROW WRITE GUARD
// ─────────────────────────────────────────────────────────────────
func passesWriteGuard(
	id uint,
	giCategory string,
	giItem string,
	giDesc string,
	giItemId int,
	category string,
	itemName string,
	// itemDescriptions []string,
	expectedItemId int,
	label string,
) bool {
	categoriesToMatch := resolveCategoryAliases(category)
	categorySet := make(map[string]bool)
	for _, c := range categoriesToMatch {
		categorySet[strings.ToLower(strings.TrimSpace(c))] = true
	}

	if !categorySet[strings.ToLower(strings.TrimSpace(giCategory))] {
		log.Printf("🚨 BLOCKED %s id=%d — category='%s' not in %v", label, id, giCategory, categoriesToMatch)
		return false
	}
	if strings.TrimSpace(giItem) != strings.TrimSpace(itemName) {
		log.Printf("🚨 BLOCKED %s id=%d — item='%s' != expected='%s'", label, id, giItem, itemName)
		return false
	}

	// if len(itemDescriptions) > 0 {
	// 	descSet := make(map[string]bool)
	// 	for _, d := range itemDescriptions {
	// 		descSet[strings.TrimSpace(d)] = true
	// 	}
	// 	if !descSet[strings.TrimSpace(giDesc)] {
	// 		log.Printf("🚨 BLOCKED %s id=%d — desc='%s' not in expected list %v",
	// 			label, id, giDesc, itemDescriptions)
	// 		return false
	// 	}
	// }
	// ── item_id must match exactly — no fallback ──────────────
	if giItemId != expectedItemId {
		log.Printf("🚨 BLOCKED %s id=%d — item_id=%d != expected=%d",
			label, id, giItemId, expectedItemId)
		return false
	}

	return true
}

// ─────────────────────────────────────────────────────────────────
// GENERATE NEXT PQ ID
// Gets the current max pq_id and increments by 1.
// Called once per add-supplier request — shared across all rows.
// ─────────────────────────────────────────────────────────────────
func generateNextPQId(tx *gorm.DB) (int, error) {
	var maxPQId int
	row := tx.Model(&models.PriceQuotation{}).
		Select("COALESCE(MAX(pq_id), 0)").
		Row()
	if err := row.Scan(&maxPQId); err != nil {
		return 0, fmt.Errorf("failed to generate pq_id: %w", err)
	}
	return maxPQId + 1, nil
}

// ─────────────────────────────────────────────────────────────────
// GET ITEM ORDER DATA
// Fetches order_no and unorder_no from the source item table.
// ─────────────────────────────────────────────────────────────────
type itemOrderData struct {
	OrderNo   datatypes.JSON
	UnorderNo datatypes.JSON
}

func getItemOrderData(tx *gorm.DB, category string, itemId int) itemOrderData {
	switch strings.ToLower(category) {
	case "fabric":
		var f models.Fabric
		if err := tx.Select("order_no, unorder_no").Where("id = ?", itemId).First(&f).Error; err == nil {
			return itemOrderData{f.OrderNo, f.UnorderNo}
		}
	case "trim", "stitching trim":
		var t models.Trim
		if err := tx.Select("order_no, unorder_no").Where("id = ?", itemId).First(&t).Error; err == nil {
			return itemOrderData{t.OrderNo, t.UnorderNo}
		}
	case "packing":
		var pk models.Packing
		if err := tx.Select("order_no, unorder_no").Where("id = ?", itemId).First(&pk).Error; err == nil {
			return itemOrderData{pk.OrderNo, pk.UnorderNo}
		}
	case "mis", "subcontracting":
		var m models.Mis
		if err := tx.Select("order_no, unorder_no").Where("id = ?", itemId).First(&m).Error; err == nil {
			return itemOrderData{m.OrderNo, m.UnorderNo}
		}
	case "other", "other charge":
		var o models.Other
		if err := tx.Select("order_no, unorder_no").Where("id = ?", itemId).First(&o).Error; err == nil {
			return itemOrderData{o.OrderNo, o.UnorderNo}
		}
	}
	return itemOrderData{}
}

// ─────────────────────────────────────────────────────────────────
// ADD SUPPLIER
// ─────────────────────────────────────────────────────────────────
func AddSupplierToItems() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		var requestData map[string]interface{}
		if err := ctx.ShouldBindJSON(&requestData); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}

		// ── idempotency check ─────────────────────────────────────
		idempotencyKey := ctx.GetHeader("X-Idempotency-Key")
		if idempotencyKey != "" {
			if !checkAndSetIdempotencyKey(idempotencyKey) {
				log.Printf("⚠️ Duplicate request blocked by idempotency key: %s", idempotencyKey)
				ctx.JSON(http.StatusOK, gin.H{
					"message":            "duplicate request ignored",
					"pq_id":              0,
					"suppliers_created":  0,
					"items_updated":      0,
					"skipped_duplicates": 1,
					"affected_item_ids":  []int{},
				})
				return
			}
		}

		metadata := getUserMetadata(ctx)
		category := strings.ToLower(strings.TrimSpace(safeString(requestData["category"])))
		itemName := strings.TrimSpace(safeString(requestData["item_name"]))
		// var itemDescriptions []string
		// if descs, ok := requestData["item_descriptions"].([]interface{}); ok {
		// 	for _, d := range descs {
		// 		if s, ok := d.(string); ok && strings.TrimSpace(s) != "" {
		// 			itemDescriptions = append(itemDescriptions, strings.TrimSpace(s))
		// 		}
		// 	}
		// }

		// // BACKWARD COMPAT: if old single field sent, merge it in
		// if oldDesc := strings.TrimSpace(safeString(requestData["item_description"])); oldDesc != "" {
		// 	found := false
		// 	for _, d := range itemDescriptions {
		// 		if d == oldDesc {
		// 			found = true
		// 			break
		// 		}
		// 	}
		// 	if !found {
		// 		itemDescriptions = append(itemDescriptions, oldDesc)
		// 	}
		// }
		supplierName := strings.TrimSpace(safeString(requestData["name"]))

		var selectedOrderNos []string
		if orders, ok := requestData["selected_order_nos"].([]interface{}); ok {
			for _, o := range orders {
				if s, ok := o.(string); ok {
					selectedOrderNos = append(selectedOrderNos, strings.TrimSpace(s))
				}
			}
		}
		var unselectedOrderNos []string
		if orders, ok := requestData["unselected_order_nos"].([]interface{}); ok {
			for _, o := range orders {
				if s, ok := o.(string); ok {
					unselectedOrderNos = append(unselectedOrderNos, strings.TrimSpace(s))
				}
			}
		}

		// ── combine all order nos for order_no patch ──────────────
		// allOrderNos := append(selectedOrderNos, unselectedOrderNos...)

		log.Printf("➕ AddSupplier REQUEST:")
		log.Printf("   category='%s' item='%s' desc='%s' supplier='%s'", category, itemName, supplierName)
		log.Printf("   selected=%v unselected=%v", selectedOrderNos, unselectedOrderNos)

		if supplierName == "" {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "supplier name is required"})
			return
		}

		// ── STRICT FETCH ──────────────────────────────────────────
		groupItems, err := fetchAndValidateGroupItems(category, itemName, selectedOrderNos)
		if err != nil {
			log.Printf("🚨 AddSupplier BLOCKED: %v", err)
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}
		if len(groupItems) == 0 {
			ctx.JSON(http.StatusOK, gin.H{
				"message": "no matching group items found", "suppliers_created": 0,
				"items_updated": 0, "skipped_duplicates": 0, "affected_item_ids": []int{},
			})
			return
		}

		// ── supplier id lookup ────────────────────────────────────
		var supplierModel models.Supplier
		supplierID := 0
		if err := config.DB.Session(&gorm.Session{NewDB: true}).
			Where("TRIM(name) = TRIM(?)", supplierName).
			Where("deleted_at IS NULL").
			First(&supplierModel).Error; err == nil {
			supplierID = int(supplierModel.ID)
		}

		newOrderNoJSON := buildEpochJSON(selectedOrderNos) // ← all orders
		newUnorderNoJSON := buildEpochJSON(unselectedOrderNos)
		now := time.Now()

		created := 0
		skipped := 0
		affectedIDs := make([]int, 0)
		pqId := 0

		txErr := config.DB.Transaction(func(tx *gorm.DB) error {

			// ── generate ONE pq_id for this entire request ────────
			// Reuse existing pq_id if one already exists for this group+item combo
			pqId, err = resolvePQId(tx, category, itemName, selectedOrderNos)
			if err != nil {
				return err
			}

			// pqId, err = generateNextPQId(tx)
			// if err != nil {
			// 	return err
			// }

			log.Printf("   📌 Generated PQId=%d for this request", pqId)

			for _, gi := range groupItems {

				// ── re-fetch inside transaction ───────────────────
				var freshGI models.GroupItem
				if err := tx.
					Where("id = ? AND deleted_at IS NULL", gi.ID).
					First(&freshGI).Error; err != nil {
					return fmt.Errorf("failed to re-fetch group_item id=%d: %w", gi.ID, err)
				}

				// ── triple write guard ────────────────────────────
				if !passesWriteGuard(
					freshGI.ID,
					string(freshGI.Category), freshGI.Item, freshGI.Description,
					int(freshGI.ItemId), // ← giItemId
					category, itemName,
					int(freshGI.ItemId), // ← expectedItemId (same source, guards PQ write)
					"group_item[ADD]",
				) {
					return fmt.Errorf(
						"ABORT — group_item id=%d failed write guard (category='%s' item='%s' desc='%s')",
						freshGI.ID, freshGI.Category, freshGI.Item, freshGI.Description,
					)
				}

				// ── duplicate check ───────────────────────────────
				var existingCount int64
				q := tx.Unscoped().Model(&models.PriceQuotation{}).
					Where("group_id = ? AND deleted_at IS NULL AND visibility = true", freshGI.ID).
					Where("item_id = ?", freshGI.ItemId).        // ← STRICT: must match item_id
					Where("TRIM(item) = TRIM(?)", freshGI.Item). // ← STRICT: must match item name
					Where("TRIM(supplier) = TRIM(?) OR (supplier_id = ? AND supplier_id != 0)",
						supplierName, supplierID)
				q.Count(&existingCount)

				if existingCount > 0 {
					log.Printf("   ⚠️ Supplier '%s' already exists for group_item %d — skipping",
						supplierName, freshGI.ID)
					skipped++
					continue
				}

				// ── get order_no from source item table ───────────
				// orderData := getItemOrderData(tx, category, freshGI.ItemId)

				// ── resolve supplier add status (sent by client based on role) ──
				supplierAddStatus := strings.TrimSpace(safeString(requestData["status"]))
				if supplierAddStatus == "" {
					supplierAddStatus = "6100_sp_added" // safe default
				}

				// ── build PQ from fresh DB data only ─────────────
				pq := models.PriceQuotation{
					PQId:                    pqId,
					CSId:                    freshGI.CSId,
					CSOrderId:               freshGI.OrderNo,
					GroupId:                 int(freshGI.ID),
					ItemId:                  freshGI.ItemId,
					Category:                string(freshGI.Category),
					Item:                    strings.TrimSpace(freshGI.Item),
					Description:             strings.TrimSpace(freshGI.Description),
					Usn:                     freshGI.Usn,
					CSStyle:                 freshGI.Style,
					Supplier:                supplierName,
					SupplierId:              supplierID,
					OrderNo:                 datatypes.JSON(newOrderNoJSON),
					UnorderNo:               datatypes.JSON(newUnorderNoJSON),
					Uom:                     safeString(requestData["uom"]),
					SupOfferPrice:           safeString(requestData["sup_offer_price"]),
					OfferPrice:              safeString(requestData["offer_price"]),
					TotalValue:              safeString(requestData["total_value"]),
					AuditPrice:              safeString(requestData["auditprice"]),
					AuditComment:            safeString(requestData["auditcomment"]),
					PriceReceiveDate:        safeString(requestData["price_receive_date"]),
					DeliveryDate:            safeString(requestData["delivery_date"]),
					Rating:                  safeString(requestData["rating"]),
					Comment:                 safeString(requestData["comment"]),
					QualityRequi:            safeString(requestData["quality_requi"]),
					TestRequi:               safeString(requestData["test_requi"]),
					CertificateRequi:        safeString(requestData["certificate_requi"]),
					NominatedStatus:         safeString(requestData["nominated_status"]),
					BuyerReqDocs:            safeString(requestData["buyer_req_docs"]),
					TraceabilityDocs:        safeString(requestData["traceability_docs"]),
					RepeatedItems:           safeString(requestData["repeated_items"]),
					RepeatedStyle:           safeString(requestData["repeated_style"]),
					Status:                  supplierAddStatus,
					UserName:                safeString(requestData["user_name"]),
					UserRole:                safeString(requestData["user_role"]),
					UploadMaterialPhoto:     safeStringPtr(requestData["upload_material_photo"]),
					UploadBuyerCom:          safeStringPtr(requestData["upload_buyer_com"]),
					UploadDataSheet:         safeStringPtr(requestData["upload_data_sheet"]),
					UploadDevBooking:        safeStringPtr(requestData["upload_dev_booking"]),
					UploadItemsRef:          safeStringPtr(requestData["upload_items_ref"]),
					UploadQuotationImageUrl: safeStringPtr(requestData["upload_quotation_image_url"]),
					BaseModel: models.BaseModel{
						Visibility: true,
						CreatedAt:  now,
						UpdatedAt:  now,
					},
				}

				// var softDeleted models.PriceQuotation
				// softDeletedErr := tx.Unscoped().
				// 	Where("group_id = ? AND supplier_id = ? AND deleted_at IS NOT NULL",
				// 		freshGI.ID, supplierID).
				// 	First(&softDeleted).Error

				// if softDeletedErr == nil {
				// 	// Restore the soft-deleted row with new data
				// 	if err := tx.Unscoped().Model(&softDeleted).Updates(map[string]interface{}{
				// 		"deleted_at":  nil,
				// 		"supplier":    supplierName,
				// 		"pq_id":       pqId,
				// 		"order_no":    datatypes.JSON(newOrderNoJSON),
				// 		"unorder_no":  datatypes.JSON(newUnorderNoJSON),
				// 		"updated_at":  now,
				// 		"uom":         safeString(requestData["uom"]),
				// 		"offer_price": safeString(requestData["offer_price"]),
				// 		"total_value": safeString(requestData["total_value"]),
				// 		// add other fields you want to refresh
				// 	}).Error; err != nil {
				// 		return fmt.Errorf("failed to restore soft-deleted PQ for group_item %d: %w", freshGI.ID, err)
				// 	}
				// 	log.Printf("   ♻️ RESTORED soft-deleted PQ id=%d for group_item id=%d supplier='%s'",
				// 		softDeleted.ID, freshGI.ID, supplierName)
				// 	created++
				// 	affectedIDs = append(affectedIDs, int(freshGI.ID))
				// 	continue
				// }

				// Always insert fresh — never restore soft-deleted rows
				if err := tx.Create(&pq).Error; err != nil {
					return fmt.Errorf("failed to insert PQ for group_item %d: %w", freshGI.ID, err)
				}

				log.Printf("   ✅ INSERT PQ id=%d pq_id=%d → group_item id=%d category='%s' item='%s'",
					pq.ID, pqId, freshGI.ID, freshGI.Category, freshGI.Item)

				// ── patch order_no on source item table ───────────
				tableName := getTableNameFromCategory(category)
				if tableName != "" {
					patchSQL := `
						UPDATE ` + tableName + `
						SET order_no   = COALESCE(order_no, '[]'::jsonb) || ?::jsonb,
						    unorder_no = COALESCE(unorder_no, '[]'::jsonb) || ?::jsonb,
							status     = ?,
						    updated_at = ?
						WHERE id = ?
					`
					if err := tx.Exec(patchSQL,
						newOrderNoJSON, newUnorderNoJSON, supplierAddStatus, now, freshGI.ItemId,
					).Error; err != nil {
						return fmt.Errorf("failed to patch order_no for item %d: %w", freshGI.ItemId, err)
					}
				}

				// ── patch item_status on group_items ──────────────────────
				if err := tx.Model(&models.GroupItem{}).
					Where("id = ?", freshGI.ID).
					Update("item_status", supplierAddStatus).Error; err != nil {
					return fmt.Errorf("failed to patch group_item status for id %d: %w", freshGI.ID, err)
				}

				created++
				affectedIDs = append(affectedIDs, int(freshGI.ID))
			}

			return nil
		})

		if txErr != nil {
			log.Printf("🚨 AddSupplier Transaction ROLLED BACK: %v", txErr)
			ctx.JSON(http.StatusInternalServerError, gin.H{
				"error": "Transaction aborted — no data was written: " + txErr.Error(),
			})
			return
		}

		entityType := getEntityTypeFromCategory(category)
		for _, gi := range groupItems {
			LogUpdateInternal(entityType, fmt.Sprintf("%d", gi.ItemId), metadata)
		}

		log.Printf("✅ AddSupplier COMMITTED: pq_id=%d created=%d skipped=%d", pqId, created, skipped)

		ctx.JSON(http.StatusOK, gin.H{
			"message":            "supplier added successfully",
			"pq_id":              pqId,
			"suppliers_created":  created,
			"items_updated":      created,
			"skipped_duplicates": skipped,
			"affected_item_ids":  affectedIDs,
		})
	}
}

// ─────────────────────────────────────────────────────────────────
// UPDATE SUPPLIER
// ─────────────────────────────────────────────────────────────────
func BulkUpdateSupplierAcrossProducts() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		var requestData map[string]interface{}
		if err := ctx.ShouldBindJSON(&requestData); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}

		metadata := getUserMetadata(ctx)

		var selectedOrderNos []string
		if orders, ok := requestData["selected_order_nos"].([]interface{}); ok {
			for _, o := range orders {
				if s, ok := o.(string); ok {
					selectedOrderNos = append(selectedOrderNos, s)
				}
			}
		}

		category := strings.ToLower(strings.TrimSpace(safeString(requestData["category"])))
		itemName := strings.TrimSpace(safeString(requestData["item_name"]))
		var itemDescriptions []string
		if descs, ok := requestData["item_descriptions"].([]interface{}); ok {
			for _, d := range descs {
				if s, ok := d.(string); ok && strings.TrimSpace(s) != "" {
					itemDescriptions = append(itemDescriptions, strings.TrimSpace(s))
				}
			}
		}
		if oldDesc := strings.TrimSpace(safeString(requestData["item_description"])); oldDesc != "" {
			found := false
			for _, d := range itemDescriptions {
				if d == oldDesc {
					found = true
					break
				}
			}
			if !found {
				itemDescriptions = append(itemDescriptions, oldDesc)
			}
		}

		supplierName := strings.TrimSpace(safeString(requestData["supplier_name"]))

		log.Printf("🔍 BulkUpdateSupplier: category='%s' item='%s' desc='%s' supplier='%s' orders=%v",
			category, itemName, itemDescriptions, supplierName, selectedOrderNos)

		groupItems, err := fetchAndValidateGroupItems(category, itemName, selectedOrderNos)
		if err != nil {
			log.Printf("🚨 UpdateSupplier BLOCKED: %v", err)
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}
		if len(groupItems) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "no matching group items", "suppliers_updated": 0})
			return
		}

		groupIDs := make([]int, 0, len(groupItems))
		for _, gi := range groupItems {
			if !passesWriteGuard(
				gi.ID,
				string(gi.Category), gi.Item, gi.Description,
				int(gi.ItemId),
				category, itemName,
				int(gi.ItemId),
				"group_item[UPDATE-pre]",
			) {
				continue
			}
			groupIDs = append(groupIDs, int(gi.ID))
		}

		if len(groupIDs) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "all rows blocked by strict validation", "suppliers_updated": 0})
			return
		}

		forbiddenFields := []string{
			"fabricId", "trimId", "packingId", "misId", "otherId",
			"fabric_id", "trim_id", "packing_id", "mis_id", "other_id",
			"id", "ID", "product_id", "productId", "group_id", "groupId",
			"item_id", "itemId", "cs_id", "csId", "pq_id", "pqId",
			"created_at", "updated_at", "deleted_at",
			"createdAt", "updatedAt", "deletedAt", "usn", "USN",
			"item", "Item", "category", "Category",
			"description", "Description",
			"order_no", "orderNo", "unorder_no", "unorderNo",
		}
		for _, f := range forbiddenFields {
			delete(requestData, f)
		}

		fieldMappings := map[string]string{
			"name":                    "supplier",
			"qty":                     "qty",
			"uom":                     "uom",
			"supOfferPrice":           "sup_offer_price",
			"offerPrice":              "offer_price",
			"totalValue":              "total_value",
			"remarks":                 "remarks",
			"priceReceiveDate":        "price_receive_date",
			"comment":                 "comment",
			"role":                    "role",
			"target":                  "target",
			"ceoComment":              "ceo_comment",
			"qualityRequi":            "quality_requi",
			"testRequi":               "test_requi",
			"certificateRequi":        "certificate_requi",
			"nominatedStatus":         "nominated_status",
			"buyerReqDocs":            "buyer_req_docs",
			"traceabilityDocs":        "traceability_docs",
			"repeatedItems":           "repeated_items",
			"repeatedStyle":           "repeated_style",
			"userrole":                "user_role",
			"username":                "user_name",
			"deliveryDate":            "delivery_date",
			"rating":                  "rating",
			"auditprice":              "audit_price",
			"auditcomment":            "audit_comment",
			"status":                  "status",
			"approvedPrice":           "approved_price",
			"uploadMaterialPhoto":     "upload_material_photo",
			"uploadBuyerCom":          "upload_buyer_com",
			"uploadDataSheet":         "upload_data_sheet",
			"uploadDevBooking":        "upload_dev_booking",
			"uploadItemsRef":          "upload_items_ref",
			"uploadQuotationImageUrl": "upload_quotation_image_url",
		}

		allowedUpdates := map[string]interface{}{}
		for flutterKey, dbCol := range fieldMappings {
			if val, exists := requestData[flutterKey]; exists && val != nil {
				// Skip empty strings — never overwrite existing DB values with ""
				if strVal, ok := val.(string); ok && strings.TrimSpace(strVal) == "" {
					continue
				}
				allowedUpdates[dbCol] = val
			}
		}

		delete(allowedUpdates, "category")
		delete(allowedUpdates, "item")
		delete(allowedUpdates, "description")
		delete(allowedUpdates, "cs_id")
		delete(allowedUpdates, "item_id")
		delete(allowedUpdates, "group_id")
		delete(allowedUpdates, "usn")

		if len(allowedUpdates) == 0 {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "no valid fields to update"})
			return
		}

		updatedCount := 0

		txErr := config.DB.Transaction(func(tx *gorm.DB) error {
			var pqRows []models.PriceQuotation
			if err := tx.
				Where("group_id IN ? AND TRIM(supplier) = TRIM(?) AND deleted_at IS NULL AND visibility = true",
					groupIDs, supplierName).
				Find(&pqRows).Error; err != nil {
				return fmt.Errorf("failed to fetch PQ rows: %w", err)
			}

			log.Printf("   Found %d PQ rows to update", len(pqRows))

			// ── ADD THESE DEBUG PRINTS ──
			log.Printf("   🔍 groupIDs used for PQ fetch: %v", groupIDs)
			for _, pq := range pqRows {
				log.Printf("   🔍 PQ row: id=%d group_id=%d category='%s' item='%s' desc='%s' supplier='%s'",
					pq.ID, pq.GroupId, pq.Category, pq.Item, pq.Description, pq.Supplier)
			}
			// ───────────────────────────

			for _, pq := range pqRows {

				if !passesWriteGuard(
					pq.ID,
					pq.Category, pq.Item, pq.Description,
					int(pq.ItemId),
					category, itemName,
					int(pq.ItemId), // expectedItemId (same source, guards against item_id changes)
					"PQ[UPDATE]",
				) {
					return fmt.Errorf(
						"ABORT — PQ id=%d failed write guard (category='%s' item='%s' desc='%s')",
						pq.ID, pq.Category, pq.Item, pq.Description,
					)
				}

				if err := tx.Model(&models.PriceQuotation{}).
					Where("id = ?", pq.ID).
					Updates(allowedUpdates).Error; err != nil {
					return fmt.Errorf("failed to update PQ id=%d: %w", pq.ID, err)
				}

				log.Printf("   ✅ UPDATED PQ id=%d pq_id=%d item='%s'", pq.ID, pq.PQId, pq.Item)
				updatedCount++
			}
			return nil
		})

		if txErr != nil {
			log.Printf("🚨 UpdateSupplier Transaction ROLLED BACK: %v", txErr)
			ctx.JSON(http.StatusInternalServerError, gin.H{
				"error": "Transaction aborted — no data was written: " + txErr.Error(),
			})
			return
		}

		entityType := getEntityTypeFromCategory(category)
		for _, gi := range groupItems {
			LogUpdateInternal(entityType, fmt.Sprintf("%d", gi.ItemId), metadata)
		}

		log.Printf("✅ BulkUpdateSupplier COMMITTED: updated=%d", updatedCount)

		ctx.JSON(http.StatusOK, gin.H{
			"message":           "suppliers updated successfully",
			"suppliers_updated": updatedCount,
		})
	}
}

// ─────────────────────────────────────────────────────────────────
// DELETE SUPPLIER
// ─────────────────────────────────────────────────────────────────
func BulkDeleteSupplierAcrossProducts() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		var requestData map[string]interface{}
		if err := ctx.ShouldBindJSON(&requestData); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}

		metadata := getUserMetadata(ctx)

		var selectedOrderNos []string
		if orders, ok := requestData["selected_order_nos"].([]interface{}); ok {
			for _, o := range orders {
				if s, ok := o.(string); ok {
					selectedOrderNos = append(selectedOrderNos, strings.TrimSpace(s))
				}
			}
		}

		category := strings.ToLower(strings.TrimSpace(safeString(requestData["category"])))
		itemName := strings.TrimSpace(safeString(requestData["item_name"]))
		var itemDescriptions []string
		if descs, ok := requestData["item_descriptions"].([]interface{}); ok {
			for _, d := range descs {
				if s, ok := d.(string); ok && strings.TrimSpace(s) != "" {
					itemDescriptions = append(itemDescriptions, strings.TrimSpace(s))
				}
			}
		}

		// BACKWARD COMPAT: if old single field sent, merge it in
		if oldDesc := strings.TrimSpace(safeString(requestData["item_description"])); oldDesc != "" {
			found := false
			for _, d := range itemDescriptions {
				if d == oldDesc {
					found = true
					break
				}
			}
			if !found {
				itemDescriptions = append(itemDescriptions, oldDesc)
			}
		}
		supplierName := strings.TrimSpace(safeString(requestData["supplier_name"]))

		log.Printf("🗑️ BulkDeleteSupplier: category='%s' item='%s' desc='%s' supplier='%s' orders=%v",
			category, itemName, itemDescriptions, supplierName, selectedOrderNos)

		groupItems, err := fetchAndValidateGroupItems(category, itemName, selectedOrderNos)
		if err != nil {
			log.Printf("🚨 DeleteSupplier BLOCKED: %v", err)
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}
		if len(groupItems) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "no matching group items", "suppliers_deleted": 0})
			return
		}

		groupIDs := make([]int, 0, len(groupItems))
		for _, gi := range groupItems {
			if !passesWriteGuard(
				gi.ID,
				string(gi.Category), gi.Item, gi.Description,
				int(gi.ItemId),
				category, itemName,
				int(gi.ItemId), // expectedItemId (same source, guards against item_id changes)
				"group_item[DELETE-pre]",
			) {
				continue
			}
			groupIDs = append(groupIDs, int(gi.ID))
		}

		if len(groupIDs) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "all rows blocked by strict validation", "suppliers_deleted": 0})
			return
		}

		deletedCount := 0

		txErr := config.DB.Transaction(func(tx *gorm.DB) error {
			var pqRows []models.PriceQuotation
			if err := tx.
				Where("group_id IN ? AND TRIM(supplier) = TRIM(?) AND deleted_at IS NULL AND visibility = true",
					groupIDs, supplierName).
				Find(&pqRows).Error; err != nil {
				return fmt.Errorf("failed to fetch PQ rows: %w", err)
			}

			safeIDs := make([]uint, 0, len(pqRows))
			for _, pq := range pqRows {
				if !passesWriteGuard(
					pq.ID,
					pq.Category, pq.Item, pq.Description,
					int(pq.ItemId), // expectedItemId
					category, itemName,
					int(pq.ItemId),
					"PQ[DELETE]",
				) {
					return fmt.Errorf(
						"ABORT — PQ id=%d failed write guard (category='%s' item='%s' desc='%s')",
						pq.ID, pq.Category, pq.Item, pq.Description,
					)
				}
				safeIDs = append(safeIDs, pq.ID)
			}

			if len(safeIDs) == 0 {
				log.Printf("   ⚠️ No PQ rows passed write guard")
				return nil
			}

			result := tx.Where("id IN ?", safeIDs).Delete(&models.PriceQuotation{})
			if result.Error != nil {
				return fmt.Errorf("failed to delete PQ rows: %w", result.Error)
			}

			deletedCount = int(result.RowsAffected)
			log.Printf("🗑️ Soft deleted %d PQ rows", deletedCount)
			return nil
		})

		if txErr != nil {
			log.Printf("🚨 DeleteSupplier Transaction ROLLED BACK: %v", txErr)
			ctx.JSON(http.StatusInternalServerError, gin.H{
				"error": "Transaction aborted — no data was written: " + txErr.Error(),
			})
			return
		}

		entityType := getEntityTypeFromCategory(category)
		for _, gi := range groupItems {
			LogUpdateInternal(entityType, fmt.Sprintf("%d", gi.ItemId), metadata)
		}

		log.Printf("✅ BulkDeleteSupplier COMMITTED: deleted=%d", deletedCount)

		ctx.JSON(http.StatusOK, gin.H{
			"message":           "suppliers deleted successfully",
			"suppliers_deleted": deletedCount,
		})
	}
}

// ─────────────────────────────────────────────────────────────────
// GET BY PQ ID
// Returns all PQ rows sharing the same pq_id (same add request)
// ─────────────────────────────────────────────────────────────────
func GetPriceQuotationsByPQId() gin.HandlerFunc {
	return func(ctx *gin.Context) {
		pqId := ctx.Param("pq_id")
		if pqId == "" {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "pq_id is required"})
			return
		}

		var pqRows []models.PriceQuotation
		if err := config.DB.
			Where("pq_id = ? AND deleted_at IS NULL AND visibility = true", pqId).
			Find(&pqRows).Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		ctx.JSON(http.StatusOK, gin.H{
			"pq_id": pqId,
			"count": len(pqRows),
			"data":  pqRows,
		})
	}
}

// ─────────────────────────────────────────────────────────────────
// BULK UPDATE GROUP ITEM STATUS
// ─────────────────────────────────────────────────────────────────
func BulkUpdateGroupItemStatus() gin.HandlerFunc {
	return func(ctx *gin.Context) {
		var req struct {
			OrderNos         []string `json:"order_nos"`
			Category         string   `json:"category"`
			ItemName         string   `json:"item_name"`
			ItemDescription  string   `json:"item_description"`
			ItemDescriptions []string `json:"item_descriptions"`
			NewStatus        string   `json:"new_status"` // existing field -> item_status
			Status           string   `json:"status"`     // optional field -> group item main status
		}

		if err := ctx.ShouldBindJSON(&req); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}

		normalized := strings.ToLower(strings.TrimSpace(req.Category))
		categoriesToMatch := resolveCategoryAliases(normalized)
		trimmedItem := strings.TrimSpace(req.ItemName)

		q := config.DB.Model(&models.GroupItem{}).
			Where("order_no IN ?", req.OrderNos).
			Where("LOWER(TRIM(category)) IN ?", categoriesToMatch).
			Where("TRIM(item) = TRIM(?)", trimmedItem)

		trimmedDescs := make([]string, 0)
		for _, d := range req.ItemDescriptions {
			if t := strings.TrimSpace(d); t != "" {
				trimmedDescs = append(trimmedDescs, t)
			}
		}

		if len(trimmedDescs) > 0 {
			q = q.Where("TRIM(description) IN ?", trimmedDescs)
		} else if t := strings.TrimSpace(req.ItemDescription); t != "" {
			q = q.Where("TRIM(description) = TRIM(?)", t)
		}

		updates := map[string]interface{}{}

		if strings.TrimSpace(req.NewStatus) != "" {
			updates["item_status"] = req.NewStatus
		}

		if strings.TrimSpace(req.Status) != "" {
			updates["status"] = req.Status
		}

		if len(updates) == 0 {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "no fields to update"})
			return
		}

		result := q.Updates(updates)
		if result.Error != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": result.Error.Error()})
			return
		}

		ctx.JSON(http.StatusOK, gin.H{
			"updated": result.RowsAffected,
		})
	}
}

func BulkUpdatePQStatus() gin.HandlerFunc {
	return func(ctx *gin.Context) {
		var req struct {
			OrderNos          []string `json:"order_nos"`
			SubmittedOrderNos []string `json:"submitted_order_nos"`
			Category          string   `json:"category"`
			ItemName          string   `json:"item_name"`
			ItemDescription   string   `json:"item_description"`
			ItemDescriptions  []string `json:"item_descriptions"`
			NewStatus         string   `json:"new_status"`
			SubmitDate        string   `json:"submit_date"`
			Target            string   `json:"target"`
			CeoComment        string   `json:"ceo_comment"`
			ApprovedPrice     float64  `json:"approved_price"`
			AuditSubmitDate   string   `json:"audit_submit_date"`
			CeoApproveDate    string   `json:"ceo_approve_date"`
			CeoUserName       string   `json:"ceo_user_name"`
			SupplierStatuses  []struct {
				SupplierName  string  `json:"supplier_name"`
				Status        string  `json:"status"`
				ApprovedPrice float64 `json:"approved_price"`
			} `json:"supplier_statuses"`
		}
		if err := ctx.ShouldBindJSON(&req); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}

		normalized := strings.ToLower(strings.TrimSpace(req.Category))
		categoriesToMatch := resolveCategoryAliases(normalized)
		trimmedItem := strings.TrimSpace(req.ItemName)

		// ── build description filter list ─────────────────────────
		trimmedDescs := make([]string, 0)
		for _, d := range req.ItemDescriptions {
			if t := strings.TrimSpace(d); t != "" {
				trimmedDescs = append(trimmedDescs, t)
			}
		}
		// backward compat: merge single field into list if not already present
		if oldDesc := strings.TrimSpace(req.ItemDescription); oldDesc != "" {
			found := false
			for _, d := range trimmedDescs {
				if d == oldDesc {
					found = true
					break
				}
			}
			if !found {
				trimmedDescs = append(trimmedDescs, oldDesc)
			}
		}

		var groupItems []models.GroupItem
		q := config.DB.Session(&gorm.Session{NewDB: true}).
			Where("order_no IN ?", req.OrderNos).
			Where("LOWER(TRIM(category)) IN ?", categoriesToMatch).
			Where("TRIM(item) = TRIM(?)", trimmedItem).
			Where("deleted_at IS NULL")
		if len(trimmedDescs) > 0 {
			q = q.Where("TRIM(description) IN ?", trimmedDescs)
		}
		q.Find(&groupItems)

		if len(groupItems) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"updated": 0})
			return
		}

		groupIDs := make([]int, len(groupItems))
		for i, gi := range groupItems {
			groupIDs[i] = int(gi.ID)
		}

		// ── Per-supplier update (CEO approve/reject) ──────────────
		if len(req.SupplierStatuses) > 0 {
			for _, s := range req.SupplierStatuses {
				supplierUpdates := map[string]interface{}{
					"status": s.Status,
				}
				if s.ApprovedPrice != 0 {
					supplierUpdates["approved_price"] = s.ApprovedPrice
				}
				if req.CeoApproveDate != "" {
					supplierUpdates["ceo_approve_date"] = req.CeoApproveDate
				}
				if req.CeoComment != "" {
					supplierUpdates["ceo_comment"] = req.CeoComment
				}
				config.DB.Model(&models.PriceQuotation{}).
					Where("group_id IN ? AND TRIM(supplier) = TRIM(?) AND deleted_at IS NULL AND visibility = true",
						groupIDs, s.SupplierName).
					Updates(supplierUpdates)
			}
			ctx.JSON(http.StatusOK, gin.H{"updated": len(req.SupplierStatuses)})
			return
		}

		// ── Bulk update all suppliers (source/audit submit, CEO set target) ──
		updates := map[string]interface{}{
			"status": req.NewStatus,
		}
		if req.SubmitDate != "" {
			updates["submit_date"] = req.SubmitDate
		}
		if req.Target != "" {
			updates["target"] = req.Target
		}
		if req.CeoComment != "" {
			updates["ceo_comment"] = req.CeoComment
		}
		if req.ApprovedPrice != 0 {
			updates["approved_price"] = req.ApprovedPrice
		}
		if req.AuditSubmitDate != "" {
			updates["audit_submit_date"] = req.AuditSubmitDate
		}
		if req.CeoApproveDate != "" {
			updates["ceo_approve_date"] = req.CeoApproveDate
		}
		if req.CeoUserName != "" {
			updates["ceo_user_name"] = req.CeoUserName
		}

		if len(req.SubmittedOrderNos) > 0 {
			submittedJSON := buildEpochJSON(req.SubmittedOrderNos)
			updates["submitted_order_nos"] = gorm.Expr(
				"COALESCE(submitted_order_nos, '[]'::jsonb) || ?::jsonb",
				submittedJSON,
			)
		}

		result := config.DB.Model(&models.PriceQuotation{}).
			Where("group_id IN ? AND deleted_at IS NULL AND visibility = true", groupIDs).
			Updates(updates)

		ctx.JSON(http.StatusOK, gin.H{"updated": result.RowsAffected})
	}
}

// ─────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────

func resolveCategoryAliases(category string) []string {
	aliasMap := map[string][]string{
		"trim":           {"trim", "stitching trim"},
		"stitching trim": {"trim", "stitching trim"},
		"mis":            {"mis", "subcontracting"},
		"subcontracting": {"mis", "subcontracting"},
		"other":          {"other", "other charge"},
		"other charge":   {"other", "other charge"},
	}
	if aliases, ok := aliasMap[category]; ok {
		return aliases
	}
	return []string{category}
}

func getTableNameFromCategory(category string) string {
	switch strings.ToLower(category) {
	case "fabric":
		return "fabrics"
	case "trim", "stitching trim":
		return "trims"
	case "packing":
		return "packings"
	case "mis", "subcontracting":
		return "mis"
	case "other", "other charge":
		return "others"
	}
	return ""
}

func getEntityTypeFromCategory(category string) string {
	switch strings.ToLower(category) {
	case "fabric":
		return "fabric"
	case "trim", "stitching trim":
		return "trim"
	case "packing":
		return "packing"
	case "mis", "subcontracting":
		return "mis"
	case "other", "other charge":
		return "other"
	default:
		return "unknown"
	}
}

func buildEpochJSON(orders []string) string {
	if len(orders) == 0 {
		return "[[]]"
	}
	quoted := make([]string, len(orders))
	for i, o := range orders {
		escaped := strings.ReplaceAll(o, `\`, `\\`)
		escaped = strings.ReplaceAll(escaped, `"`, `\"`)
		quoted[i] = `"` + escaped + `"`
	}
	return "[[" + strings.Join(quoted, ",") + "]]"
}

func safeString(v interface{}) string {
	if v == nil {
		return ""
	}
	s, _ := v.(string)
	return strings.TrimSpace(s)
}

func safeStringPtr(v interface{}) *string {
	if v == nil {
		return nil
	}
	s, ok := v.(string)
	if !ok {
		return nil
	}
	s = strings.TrimSpace(s)
	if s == "" {
		return nil
	}
	return &s
}

// ─────────────────────────────────────────────────────────────────
// RESOLVE PQ ID
// Returns existing pq_id if same category+item+description+orders
// already has one, otherwise generates a new one.
// ─────────────────────────────────────────────────────────────────
func resolvePQId(
	tx *gorm.DB,
	category string,
	itemName string,
	// itemDescriptions []string,
	selectedOrderNos []string,
) (int, error) {

	// Build base query — category + item always required
	q := tx.Model(&models.PriceQuotation{}).
		Where("TRIM(LOWER(category)) = TRIM(LOWER(?))", category).
		Where("TRIM(item) = TRIM(?)", itemName).
		Where("deleted_at IS NULL")

	// Description filter — only apply if descriptions provided
	// fabric has no description so itemDescriptions will be empty
	// trimmedDescs := make([]string, 0)
	// for _, d := range itemDescriptions {
	// 	if t := strings.TrimSpace(d); t != "" {
	// 		trimmedDescs = append(trimmedDescs, t)
	// 	}
	// }
	// if len(trimmedDescs) > 0 {
	// 	q = q.Where("TRIM(description) IN ?", trimmedDescs)
	// }

	// Order_no filter — check last list contains ANY of selected orders
	// We fetch candidates and filter in Go to avoid complex jsonb query
	var candidates []models.PriceQuotation
	if err := q.Select("pq_id, order_no").Find(&candidates).Error; err != nil {
		return 0, fmt.Errorf("resolvePQId fetch failed: %w", err)
	}

	// Build selected set for comparison
	selectedSet := make(map[string]bool)
	for _, o := range selectedOrderNos {
		selectedSet[o] = true
	}

	// Find a candidate whose last order_no list matches selected orders exactly
	for _, c := range candidates {
		if c.PQId == 0 {
			continue
		}
		lastList := extractLastOrderListFromJSON(c.OrderNo)
		if orderSetsMatch(lastList, selectedSet) {
			log.Printf("   ♻️ Reusing existing pq_id=%d for category='%s' item='%s'",
				c.PQId, category, itemName)
			return c.PQId, nil
		}
	}

	// No match — generate new pq_id
	newId, err := generateNextPQId(tx)
	if err != nil {
		return 0, err
	}
	log.Printf("   🆕 Generated new pq_id=%d for category='%s' item='%s'", newId, category, itemName)
	return newId, nil
}

// extractLastOrderListFromJSON parses jsonb and returns the last list
func extractLastOrderListFromJSON(orderNoJSON datatypes.JSON) []string {
	var data [][]string
	if err := json.Unmarshal(orderNoJSON, &data); err != nil || len(data) == 0 {
		return []string{}
	}
	return data[len(data)-1]
}

// orderSetsMatch checks if two order sets contain exactly the same orders
func orderSetsMatch(lastList []string, selectedSet map[string]bool) bool {
	if len(lastList) != len(selectedSet) {
		return false
	}
	for _, o := range lastList {
		if !selectedSet[o] {
			return false
		}
	}
	return true
}
