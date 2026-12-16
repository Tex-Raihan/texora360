package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"sort"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// ── SubmitBooking ─────────────────────────────────────────────────────────────
// PUT /submit_booking
func SubmitBooking(c *gin.Context) {
	fmt.Println("\n========== SUBMIT BOOKING CALLED ==========")

	var req models.BookingSubmissionRequest

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid request payload",
			"details": err.Error(),
		})
		return
	}

	// ✅ Override with JWT auth user — most reliable, no Flutter field name dependency
	// ✅ Fix — parse string to uuid.UUID
	userUUIDVal, _ := c.Get("userId")
	userUUIDStr, _ := userUUIDVal.(string)

	userNameVal, _ := c.Get("name")
	userName, _ := userNameVal.(string)

	userRoleVal, _ := c.Get("role")
	userRole, _ := userRoleVal.(string)

	// Parse string → uuid.UUID
	parsedUUID, err := uuid.Parse(userUUIDStr)
	if err != nil {
		fmt.Printf("⚠️ Failed to parse userId UUID: %s\n", userUUIDStr)
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid user ID"})
		return
	}

	// ✅ Inject into request
	req.BookingData.UserId = parsedUUID
	req.BookingData.UserName = userName
	req.BookingData.UserRole = userRole

	fmt.Printf("✅ Auth User ID : %s\n", parsedUUID)
	fmt.Printf("✅ Auth UserName: %s\n", userName)
	fmt.Printf("✅ Auth UserRole: %s\n", userRole)

	metadata := getUserMetadata(c)

	fmt.Printf("📥 Received Booking submission:\n")
	fmt.Printf("   Booking Number : %s\n", req.BookingData.BookingNumber)
	fmt.Printf("   Booking Type   : %s\n", req.BookingData.BookingType)
	fmt.Printf("   Supplier       : %s\n", req.BookingData.Supplier)
	fmt.Printf("   Buyer          : %s\n", req.BookingData.Buyer)

	// ── 1. Deduplicate ItemsData (ProductID + USN + BuyerPO + Color) ──────────
	uniqueItemsMap := make(map[string]models.BookingItemData)
	for _, item := range req.ItemsData {
		key := fmt.Sprintf("%d_%s_%s_%s", item.ProductID, item.USN, item.BuyerPO, item.Color)
		if _, exists := uniqueItemsMap[key]; !exists {
			uniqueItemsMap[key] = item
		}
	}
	uniqueItems := make([]models.BookingItemData, 0, len(uniqueItemsMap))
	for _, item := range uniqueItemsMap {
		uniqueItems = append(uniqueItems, item)
	}
	req.ItemsData = uniqueItems

	fmt.Printf("\n📦 Items after deduplication: %d\n", len(uniqueItems))

	if len(req.ItemsData) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "No items provided"})
		return
	}

	// ── 2. Deduplicate AssociatedItems ────────────────────────────────────────
	var associatedItems []models.BookingAssociateItem
	if len(req.BookingData.AssociatedItems) > 0 {
		if err := json.Unmarshal(req.BookingData.AssociatedItems, &associatedItems); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{
				"error":   "Invalid associated items data",
				"details": err.Error(),
			})
			return
		}

		uniqueAssocMap := make(map[string]models.BookingAssociateItem)
		for _, assoc := range associatedItems {
			key := fmt.Sprintf("%s_%s_%s_%s", assoc.CSNumber, assoc.USN, assoc.BuyerPO, assoc.Color)
			if _, exists := uniqueAssocMap[key]; !exists {
				uniqueAssocMap[key] = assoc
			}
		}
		associatedItems = make([]models.BookingAssociateItem, 0, len(uniqueAssocMap))
		for _, assoc := range uniqueAssocMap {
			associatedItems = append(associatedItems, assoc)
		}

		fmt.Printf("📋 Associated Items after deduplication: %d\n", len(associatedItems))
	}

	// ── 3. Check Booking Number uniqueness (exact match only — no fuzzy) ──────
	var existingBooking models.BookingData
	if err := config.DB.Where("booking_number = ?", req.BookingData.BookingNumber).
		First(&existingBooking).Error; err == nil {
		c.JSON(http.StatusConflict, gin.H{
			"error":   "Duplicate Booking Number",
			"message": fmt.Sprintf("Booking Number '%s' already exists", req.BookingData.BookingNumber),
		})
		return
	}

	// ── 4. Start transaction ──────────────────────────────────────────────────
	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}

	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
		}
	}()

	generatedBookingID := uint(time.Now().Unix())

	// Marshal references
	orderNoJSON, _ := json.Marshal(req.BookingData.OrderNo)
	usnJSON, _ := json.Marshal(req.BookingData.USN)
	associatedItemsJSON, _ := json.Marshal(associatedItems)

	// File paths
	var filePathsJSON datatypes.JSON
	if len(req.BookingData.FilePaths) > 0 {
		filePathsJSON = req.BookingData.FilePaths
	} else {
		empty, _ := json.Marshal([]string{})
		filePathsJSON = datatypes.JSON(empty)
	}

	updatedCount := 0
	var errors []string

	// ── 5. Process each item ──────────────────────────────────────────────────
	for idx, itemData := range req.ItemsData {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("🔄 Processing Item [%d/%d]\n", idx+1, len(req.ItemsData))
		fmt.Printf("   Product ID : %d\n", itemData.ProductID)
		fmt.Printf("   Category   : %s\n", itemData.Category)
		fmt.Printf("   Item Name  : %s\n", itemData.ItemName)
		fmt.Printf("   USN        : %s\n", itemData.USN)
		fmt.Printf("   Buyer PO   : %s\n", itemData.BuyerPO)
		fmt.Printf("   Color      : %s\n", itemData.Color)

		pureItemName := extractItemName(itemData.ItemName)
		fmt.Printf("   Pure Item  : %s\n", pureItemName)

		// Validate product exists
		var product models.Product
		if err := tx.First(&product, itemData.ProductID).Error; err != nil {
			errMsg := fmt.Sprintf("Product ID %d not found", itemData.ProductID)
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ %s\n", errMsg)
			continue
		}
		fmt.Printf("   ✅ Product: %s (Order: %s)\n", product.Style, product.OrderNo)

		if !orderMatches(product.OrderNo, req.OrderNos) {
			errMsg := fmt.Sprintf("Product %d order mismatch", itemData.ProductID)
			errors = append(errors, errMsg)
			continue
		}

		category := normalizeCategoryName(itemData.Category)

		// Build the central BookingData record to save
		bookingDataToSave := models.BookingData{
			BaseModel: models.BaseModel{
				UserId: req.BookingData.UserId,
			},
			BookingType:            req.BookingData.BookingType,
			BookingDate:            req.BookingData.BookingDate,
			BookingNumber:          req.BookingData.BookingNumber,
			Supplier:               req.BookingData.Supplier,
			SupplierContractNumber: req.BookingData.SupplierContractNumber,
			PrintDate:              req.BookingData.PrintDate,
			Buyer:                  req.BookingData.Buyer,
			BookingPlacedBy:        req.BookingData.BookingPlacedBy,
			ShippingMode:           req.BookingData.ShippingMode,
			ShippingTolerance:      req.BookingData.ShippingTolerance,
			Terms:                  req.BookingData.Terms,
			FilePaths:              filePathsJSON,
			TotalBookingQty:        req.BookingData.TotalBookingQty,
			TotalBookingValue:      req.BookingData.TotalBookingValue,
			OrderNo:                datatypes.JSON(orderNoJSON),
			USN:                    datatypes.JSON(usnJSON),
			Status:                 req.BookingData.Status,
			UserName:               req.BookingData.UserName,
			UserRole:               req.BookingData.UserRole,
			SubmitDate:             req.BookingData.SubmitDate,
			AssociatedItems:        datatypes.JSON(associatedItemsJSON),
			BookingID:              generatedBookingID,
		}

		var updated bool
		var err error

		switch category {
		case "fabric":
			updated, err = updateFabricWithBooking(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &bookingDataToSave, associatedItems, generatedBookingID, metadata)
		case "trim":
			updated, err = updateTrimWithBooking(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &bookingDataToSave, associatedItems, generatedBookingID, metadata)
		case "packing":
			updated, err = updatePackingWithBooking(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &bookingDataToSave, associatedItems, generatedBookingID, metadata)
		case "mis":
			updated, err = updateMisWithBooking(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &bookingDataToSave, associatedItems, generatedBookingID, metadata)
		case "other":
			updated, err = updateOtherWithBooking(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &bookingDataToSave, associatedItems, generatedBookingID, metadata)
		default:
			errMsg := fmt.Sprintf("Invalid category: %s", itemData.Category)
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ %s\n", errMsg)
			continue
		}

		if err != nil {
			errMsg := fmt.Sprintf("Product %d (%s): %s", itemData.ProductID, pureItemName, err.Error())
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ ERROR: %s\n", errMsg)
			continue
		}

		if !updated {
			errMsg := fmt.Sprintf("Product %d: Item '%s' (USN: %s) not found in '%s'",
				itemData.ProductID, pureItemName, itemData.USN, category)
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ %s\n", errMsg)
			continue
		}

		updatedCount++
		fmt.Printf("   ✅ SUCCESS: Product %d → Booking ID: %d\n", itemData.ProductID, generatedBookingID)
	}

	fmt.Printf("\n📊 SUMMARY: Updated=%d  Failed=%d\n", updatedCount, len(errors))

	if updatedCount == 0 {
		tx.Rollback()
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "No products were updated",
			"details": errors,
		})
		return
	}

	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to commit transaction",
			"details": err.Error(),
		})
		return
	}

	fmt.Printf("\n✅ BOOKING COMMITTED — ID: %d  Number: %s\n",
		generatedBookingID, req.BookingData.BookingNumber)

	response := gin.H{
		"message":         "Booking submitted successfully",
		"booking_id":      generatedBookingID,
		"booking_number":  req.BookingData.BookingNumber,
		"updated_count":   updatedCount,
		"total_requested": len(req.ItemsData),
	}

	if len(errors) > 0 {
		response["warnings"] = errors
	}

	c.JSON(http.StatusOK, response)
}

// ── GetAllBookingData ─────────────────────────────────────────────────────────
// GET /booking_data/:bookingId
func GetAllBookingData(c *gin.Context) {
	bookingId := c.Param("bookingId")
	if bookingId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Booking ID is required"})
		return
	}

	userUUIDVal, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
		return
	}
	userUUID, _ := userUUIDVal.(string)

	userRoleVal, exists := c.Get("role")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
		return
	}
	role, _ := userRoleVal.(string)

	var bookingData []models.BookingData
	query := config.DB.Where("booking_id = ?", bookingId)

	userIdsParam := c.Query("user_ids")

	if role == "Head of Merchant" && userIdsParam != "" {
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
	} else if role == "Merchandiser" {
		query = query.Where("user_id = ?", userUUID)
	} else if role == "Head of Merchant" && userIdsParam == "" {
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []models.BookingData{},
		})
		return
	}

	if err := query.Find(&bookingData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch booking data",
			"details": err.Error(),
		})
		return
	}

	if len(bookingData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "No booking data found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "Booking data fetched successfully",
		"count":   len(bookingData),
		"data":    bookingData,
	})
}

// ── GetBookingList ────────────────────────────────────────────────────────────
// GET /booking_list
func GetBookingList(c *gin.Context) {
	type BookingListItem struct {
		BookingNumber string  `json:"bookingNumber"`
		BookingID     uint    `json:"bookingId"`
		BookingType   string  `json:"bookingType"`
		Supplier      string  `json:"supplier"`
		Buyer         string  `json:"buyer"`
		BookingDate   string  `json:"bookingDate"`
		TotalQty      float64 `json:"totalQty"`
		TotalValue    float64 `json:"totalValue"`
		SubmitDate    string  `json:"submitDate"`
		Status        string  `json:"status"`
		ItemCount     int     `json:"itemCount"`
	}

	userUUIDVal, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
		return
	}
	userUUID, _ := userUUIDVal.(string)

	userRoleVal, exists := c.Get("role")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
		return
	}
	role, _ := userRoleVal.(string)

	var bookingData []models.BookingData
	query := config.DB

	userIdsParam := c.Query("user_ids")

	if role == "Head of Merchant" && userIdsParam != "" {
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
	} else if role == "Merchandiser" {
		query = query.Where("user_id = ?", userUUID)
	} else if role == "Head of Merchant" && userIdsParam == "" {
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []BookingListItem{},
		})
		return
	}

	if err := query.Find(&bookingData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch booking list",
			"details": err.Error(),
		})
		return
	}

	// Group by BookingID
	bookingMap := make(map[uint]*BookingListItem)
	for _, b := range bookingData {
		if _, exists := bookingMap[b.BookingID]; !exists {
			bookingMap[b.BookingID] = &BookingListItem{
				BookingNumber: b.BookingNumber,
				BookingID:     b.BookingID,
				BookingType:   b.BookingType,
				Supplier:      b.Supplier,
				Buyer:         b.Buyer,
				BookingDate:   b.BookingDate,
				TotalQty:      b.TotalBookingQty,
				TotalValue:    b.TotalBookingValue,
				SubmitDate:    b.SubmitDate,
				Status:        b.Status,
				ItemCount:     1,
			}
		} else {
			bookingMap[b.BookingID].ItemCount++
		}
	}

	// Count rows per BookingID
	for bid, item := range bookingMap {
		var count int64
		config.DB.Model(&models.BookingData{}).Where("booking_id = ?", bid).Count(&count)
		item.ItemCount = int(count)
	}

	bookingList := make([]BookingListItem, 0, len(bookingMap))
	for _, item := range bookingMap {
		bookingList = append(bookingList, *item)
	}

	sort.Slice(bookingList, func(i, j int) bool {
		return bookingList[i].SubmitDate > bookingList[j].SubmitDate
	})

	c.JSON(http.StatusOK, gin.H{
		"message": "Booking list fetched successfully",
		"count":   len(bookingList),
		"data":    bookingList,
	})
}

// ── Per-category update helpers ───────────────────────────────────────────────
// Each helper mirrors the PI pattern:
//   1. Find item by productID + itemName + USN
//   2. Check duplicate booking (bookingNumber + USN)
//   3. Find matching associated row (PO + Color + USN)
//   4. Update item's EarlierSizeBreakdown / TotalEarlierBookedQty
//   5. Create BookingData record linked to item
//   6. Save item + update product status

func updateFabricWithBooking(
	tx *gorm.DB,
	itemData models.BookingItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.BookingData,
	associatedItems []models.BookingAssociateItem,
	bookingID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	fmt.Printf("\n🔍 updateFabricWithBooking: ProductID=%d Item=%s USN=%s\n",
		itemData.ProductID, itemName, itemData.USN)

	var fabrics []models.Fabric
	if err := tx.Where("product_id = ? AND TRIM(REGEXP_REPLACE(fabric_name, '\\s+', ' ', 'g')) = ? AND TRIM(usn) = ?",
		itemData.ProductID, normalizeWhitespace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&fabrics).Error; err != nil {
		return false, fmt.Errorf("failed to find fabrics: %w", err)
	}

	if len(fabrics) == 0 {
		fmt.Printf("   ❌ No fabrics found\n")
		return false, nil
	}

	updated := false

	for i := range fabrics {
		fabric := &fabrics[i]

		// Duplicate check: same booking number + USN
		var existingBooking models.BookingData
		err := tx.Where("booking_number = ? AND usn_value = ? AND fabric_id = ?",
			central.BookingNumber, itemData.USN, fabric.ID).
			First(&existingBooking).Error

		if err == nil {
			return false, fmt.Errorf("booking '%s' already submitted for Fabric '%s' (USN: %s)",
				central.BookingNumber, fabric.FabricName, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing booking: %w", err)
		}

		// Find matching associated row (same USN + PO + Color)
		var product models.Product
		if err := tx.First(&product, fabric.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == fabric.Usn &&
				assoc.CSNumber == product.OrderNo &&
				assoc.BuyerPO == itemData.BuyerPO &&
				assoc.Color == itemData.Color {

				// Update size-wise earlier booked qty
				fabric.EarlierSizeBreakdown = mergeEarlierSizeBreakdown(
					fabric.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
				fabric.TotalEarlierBookedQty += assoc.TotalMatQty

				fmt.Printf("   ✅ Fabric updated — TotalEarlierBookedQty: %.4f\n",
					fabric.TotalEarlierBookedQty)
				break
			}
		}

		// Create BookingData record linked to this fabric
		newBooking := buildBookingRecord(central, bookingID, itemData.USN)
		newBooking.FabricID = &fabric.ID

		if itemData.ExtraFields != "" {
			newBooking.ExtraFields = datatypes.JSON([]byte(itemData.ExtraFields))
		}

		if err := tx.Create(&newBooking).Error; err != nil {
			if isDuplicateKeyError(err) {
				return false, fmt.Errorf("booking '%s' already exists for this fabric (USN: %s)",
					central.BookingNumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create booking record: %w", err)
		}

		fabric.Status = newStatus
		if err := tx.Save(fabric).Error; err != nil {
			return false, fmt.Errorf("failed to save fabric: %w", err)
		}

		logBookingUpdate(tx, "fabric", fabric.ID, newBooking.ID, metadata)
		updated = true
		fmt.Printf("   ✅ Fabric ID %d linked to BookingID %d\n", fabric.ID, bookingID)
	}

	if updated {
		updateProductStatus(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateTrimWithBooking(
	tx *gorm.DB,
	itemData models.BookingItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.BookingData,
	associatedItems []models.BookingAssociateItem,
	bookingID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var trims []models.Trim
	if err := tx.Where("product_id = ? AND TRIM(REGEXP_REPLACE(item, '\\s+', ' ', 'g')) = ? AND TRIM(usn) = ?",
		itemData.ProductID, normalizeWhitespace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&trims).Error; err != nil {
		return false, fmt.Errorf("failed to find trims: %w", err)
	}

	if len(trims) == 0 {
		return false, nil
	}

	updated := false

	for i := range trims {
		trim := &trims[i]

		var existingBooking models.BookingData
		err := tx.Where("booking_number = ? AND usn_value = ? AND trim_id = ?",
			central.BookingNumber, itemData.USN, trim.ID).First(&existingBooking).Error
		if err == nil {
			return false, fmt.Errorf("booking '%s' already submitted for Trim '%s' (USN: %s)",
				central.BookingNumber, trim.Item, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing booking: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, trim.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == trim.Usn &&
				assoc.CSNumber == product.OrderNo &&
				assoc.BuyerPO == itemData.BuyerPO &&
				assoc.Color == itemData.Color {

				trim.EarlierSizeBreakdown = mergeEarlierSizeBreakdown(
					trim.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
				trim.TotalEarlierBookedQty += assoc.TotalMatQty
				break
			}
		}

		newBooking := buildBookingRecord(central, bookingID, itemData.USN)
		newBooking.TrimID = &trim.ID

		if itemData.ExtraFields != "" {
			newBooking.ExtraFields = datatypes.JSON([]byte(itemData.ExtraFields))
		}

		if err := tx.Create(&newBooking).Error; err != nil {
			if isDuplicateKeyError(err) {
				return false, fmt.Errorf("booking '%s' already exists for this trim (USN: %s)",
					central.BookingNumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create booking record: %w", err)
		}

		trim.Status = newStatus
		if err := tx.Save(trim).Error; err != nil {
			return false, fmt.Errorf("failed to save trim: %w", err)
		}

		logBookingUpdate(tx, "trim", trim.ID, newBooking.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatus(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updatePackingWithBooking(
	tx *gorm.DB,
	itemData models.BookingItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.BookingData,
	associatedItems []models.BookingAssociateItem,
	bookingID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var packings []models.Packing
	if err := tx.Where("product_id = ? AND TRIM(REGEXP_REPLACE(item, '\\s+', ' ', 'g')) = ? AND TRIM(usn) = ?",
		itemData.ProductID, normalizeWhitespace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&packings).Error; err != nil {
		return false, fmt.Errorf("failed to find packings: %w", err)
	}

	if len(packings) == 0 {
		return false, nil
	}

	updated := false

	for i := range packings {
		packing := &packings[i]

		var existingBooking models.BookingData
		err := tx.Where("booking_number = ? AND usn_value = ? AND packing_id = ?",
			central.BookingNumber, itemData.USN, packing.ID).First(&existingBooking).Error
		if err == nil {
			return false, fmt.Errorf("booking '%s' already submitted for Packing '%s' (USN: %s)",
				central.BookingNumber, packing.Item, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing booking: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, packing.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == packing.Usn &&
				assoc.CSNumber == product.OrderNo &&
				assoc.BuyerPO == itemData.BuyerPO &&
				assoc.Color == itemData.Color {

				packing.EarlierSizeBreakdown = mergeEarlierSizeBreakdown(
					packing.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
				packing.TotalEarlierBookedQty += assoc.TotalMatQty
				break
			}
		}

		newBooking := buildBookingRecord(central, bookingID, itemData.USN)
		newBooking.PackingID = &packing.ID

		if itemData.ExtraFields != "" {
			newBooking.ExtraFields = datatypes.JSON([]byte(itemData.ExtraFields))
		}

		if err := tx.Create(&newBooking).Error; err != nil {
			if isDuplicateKeyError(err) {
				return false, fmt.Errorf("booking '%s' already exists for this packing (USN: %s)",
					central.BookingNumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create booking record: %w", err)
		}

		packing.Status = newStatus
		if err := tx.Save(packing).Error; err != nil {
			return false, fmt.Errorf("failed to save packing: %w", err)
		}

		logBookingUpdate(tx, "packing", packing.ID, newBooking.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatus(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateMisWithBooking(
	tx *gorm.DB,
	itemData models.BookingItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.BookingData,
	associatedItems []models.BookingAssociateItem,
	bookingID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var misList []models.Mis
	if err := tx.Where("product_id = ? AND TRIM(REGEXP_REPLACE(item_type, '\\s+', ' ', 'g')) = ? AND TRIM(usn) = ?",
		itemData.ProductID, normalizeWhitespace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&misList).Error; err != nil {
		return false, fmt.Errorf("failed to find mis: %w", err)
	}

	if len(misList) == 0 {
		return false, nil
	}

	updated := false

	for i := range misList {
		mis := &misList[i]

		var existingBooking models.BookingData
		err := tx.Where("booking_number = ? AND usn_value = ? AND mis_id = ?",
			central.BookingNumber, itemData.USN, mis.ID).First(&existingBooking).Error
		if err == nil {
			return false, fmt.Errorf("booking '%s' already submitted for Mis '%s' (USN: %s)",
				central.BookingNumber, mis.ItemType, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing booking: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, mis.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == mis.Usn &&
				assoc.CSNumber == product.OrderNo &&
				assoc.BuyerPO == itemData.BuyerPO &&
				assoc.Color == itemData.Color {

				mis.EarlierSizeBreakdown = mergeEarlierSizeBreakdown(
					mis.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
				mis.TotalEarlierBookedQty += assoc.TotalMatQty
				break
			}
		}

		newBooking := buildBookingRecord(central, bookingID, itemData.USN)
		newBooking.MisID = &mis.ID

		if itemData.ExtraFields != "" {
			newBooking.ExtraFields = datatypes.JSON([]byte(itemData.ExtraFields))
		}

		if err := tx.Create(&newBooking).Error; err != nil {
			if isDuplicateKeyError(err) {
				return false, fmt.Errorf("booking '%s' already exists for this mis (USN: %s)",
					central.BookingNumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create booking record: %w", err)
		}

		mis.Status = newStatus
		if err := tx.Save(mis).Error; err != nil {
			return false, fmt.Errorf("failed to save mis: %w", err)
		}

		logBookingUpdate(tx, "mis", mis.ID, newBooking.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatus(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateOtherWithBooking(
	tx *gorm.DB,
	itemData models.BookingItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.BookingData,
	associatedItems []models.BookingAssociateItem,
	bookingID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var others []models.Other
	if err := tx.Where("product_id = ? AND TRIM(REGEXP_REPLACE(item_type, '\\s+', ' ', 'g')) = ? AND TRIM(usn) = ?",
		itemData.ProductID, normalizeWhitespace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&others).Error; err != nil {
		return false, fmt.Errorf("failed to find others: %w", err)
	}

	if len(others) == 0 {
		return false, nil
	}

	updated := false

	for i := range others {
		other := &others[i]

		var existingBooking models.BookingData
		err := tx.Where("booking_number = ? AND usn_value = ? AND other_id = ?",
			central.BookingNumber, itemData.USN, other.ID).First(&existingBooking).Error
		if err == nil {
			return false, fmt.Errorf("booking '%s' already submitted for Other '%s' (USN: %s)",
				central.BookingNumber, other.ItemType, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing booking: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, other.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == other.Usn &&
				assoc.CSNumber == product.OrderNo &&
				assoc.BuyerPO == itemData.BuyerPO &&
				assoc.Color == itemData.Color {

				other.EarlierSizeBreakdown = mergeEarlierSizeBreakdown(
					other.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
				other.TotalEarlierBookedQty += assoc.TotalMatQty
				break
			}
		}

		newBooking := buildBookingRecord(central, bookingID, itemData.USN)
		newBooking.OtherID = &other.ID

		if itemData.ExtraFields != "" {
			newBooking.ExtraFields = datatypes.JSON([]byte(itemData.ExtraFields))
		}

		if err := tx.Create(&newBooking).Error; err != nil {
			if isDuplicateKeyError(err) {
				return false, fmt.Errorf("booking '%s' already exists for this other (USN: %s)",
					central.BookingNumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create booking record: %w", err)
		}

		other.Status = newStatus
		if err := tx.Save(other).Error; err != nil {
			return false, fmt.Errorf("failed to save other: %w", err)
		}

		logBookingUpdate(tx, "other", other.ID, newBooking.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatus(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

// ── Shared helpers ────────────────────────────────────────────────────────────

// buildBookingRecord constructs the BookingData DB row linked to one item.
// The caller sets the FabricID / TrimID / etc. after calling this.
func buildBookingRecord(central *models.BookingData, bookingID uint, usnValue string) models.BookingData {
	return models.BookingData{
		BookingID: bookingID,
		USNValue:  usnValue,
		BaseModel: models.BaseModel{
			UserId: central.UserId,
		},
		BookingType:            central.BookingType,
		BookingDate:            central.BookingDate,
		BookingNumber:          central.BookingNumber,
		Supplier:               central.Supplier,
		SupplierContractNumber: central.SupplierContractNumber,
		PrintDate:              central.PrintDate,
		Buyer:                  central.Buyer,
		BookingPlacedBy:        central.BookingPlacedBy,
		ShippingMode:           central.ShippingMode,
		ShippingTolerance:      central.ShippingTolerance,
		Terms:                  central.Terms,
		FilePaths:              central.FilePaths,
		TotalBookingQty:        central.TotalBookingQty,
		TotalBookingValue:      central.TotalBookingValue,
		OrderNo:                central.OrderNo,
		USN:                    central.USN,
		Status:                 central.Status,
		UserName:               central.UserName,
		UserRole:               central.UserRole,
		SubmitDate:             central.SubmitDate,
		ExtraFields:            central.ExtraFields,
		AssociatedItems:        central.AssociatedItems,
	}
}

// mergeEarlierSizeBreakdown merges new size booking qtys into the existing
// EarlierSizeBreakdown JSON on the item model.
// Format: [{"size":"S","qty":1000}, ...]
func mergeEarlierSizeBreakdown(existing string, newBreakdown string) string {
	type SizeQty struct {
		Size string  `json:"size"`
		Qty  float64 `json:"qty"`
	}

	// Parse existing
	existingMap := make(map[string]float64)
	if existing != "" {
		var existingList []SizeQty
		if err := json.Unmarshal([]byte(existing), &existingList); err == nil {
			for _, sq := range existingList {
				existingMap[sq.Size] = sq.Qty
			}
		}
	}

	// Parse new
	if newBreakdown != "" {
		var newList []SizeQty
		if err := json.Unmarshal([]byte(newBreakdown), &newList); err == nil {
			for _, sq := range newList {
				existingMap[sq.Size] += sq.Qty
			}
		}
	}

	// Rebuild sorted list
	result := make([]SizeQty, 0, len(existingMap))
	for size, qty := range existingMap {
		result = append(result, SizeQty{Size: size, Qty: qty})
	}
	sort.Slice(result, func(i, j int) bool {
		return result[i].Size < result[j].Size
	})

	merged, _ := json.Marshal(result)
	return string(merged)
}

// updateProductStatus updates product status — shared across all category helpers.
func updateProductStatus(tx *gorm.DB, productID int, productStatus string, metadata models.UpdateMetadata) {
	var product models.Product
	if err := tx.First(&product, productID).Error; err != nil {
		fmt.Printf("⚠️ Could not load product %d for status update\n", productID)
		return
	}
	product.Status = productStatus
	if err := tx.Save(&product).Error; err != nil {
		fmt.Printf("⚠️ Failed to update product %d status: %v\n", productID, err)
		return
	}

	if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
		log.Printf("⚠️ Failed to log product update: %v", err)
	}
	fmt.Printf("   ✅ Product %d status → %s\n", productID, productStatus)
}

// logBookingUpdate logs both the item update and the booking record creation.
func logBookingUpdate(tx *gorm.DB, entityType string, itemID uint, bookingRecordID uint, metadata models.UpdateMetadata) {
	_ = tx // kept for future use (e.g. audit table writes inside tx)

	if err := LogUpdateInternal(entityType, fmt.Sprintf("%d", itemID), metadata); err != nil {
		log.Printf("⚠️ Failed to log %s update: %v", entityType, err)
	}
	if err := LogUpdateInternal("booking_data", fmt.Sprintf("%d", bookingRecordID), metadata); err != nil {
		log.Printf("⚠️ Failed to log booking_data creation: %v", err)
	}
}

// isDuplicateKeyError returns true for any DB unique-constraint violation.
func isDuplicateKeyError(err error) bool {
	msg := err.Error()
	return strings.Contains(msg, "duplicate key") ||
		strings.Contains(msg, "UNIQUE constraint") ||
		strings.Contains(msg, "idx_booking")
}


// normalizeWhitespace replaces any sequence of whitespace (space, tab, etc.)
// with a single space and trims the result.
func normalizeWhitespace(s string) string {
    fields := strings.Fields(s) // splits on any whitespace including \t
    return strings.Join(fields, " ")
}