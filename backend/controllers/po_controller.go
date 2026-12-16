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
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// ── SubmitPO ──────────────────────────────────────────────────────────────────
// PUT /submit_po
func SubmitPO(c *gin.Context) {
	fmt.Println("\n========== SUBMIT PO CALLED ==========")

	var req models.POSubmissionRequest

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid request payload",
			"details": err.Error(),
		})
		return
	}

	metadata := getUserMetadata(c)

	fmt.Printf("📥 PO submission received:\n")
	fmt.Printf("   PO Number    : %s\n", req.POData.PONumber)
	fmt.Printf("   SAP PO Number: %s\n", req.POData.SAPPONumber)
	fmt.Printf("   Supplier     : %s\n", req.POData.SupplierName)
	fmt.Printf("   PI Number    : %s\n", req.POData.PINumber)
	fmt.Printf("   Items        : %d\n", len(req.ItemsData))

	// ── 1. Validate required fields ───────────────────────────────────────────
	if strings.TrimSpace(req.POData.PONumber) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PO Number is required"})
		return
	}

	if len(req.ItemsData) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "No items provided"})
		return
	}

	// ── 2. Deduplicate ItemsData (ProductID + USN) ────────────────────────────
	uniqueItemsMap := make(map[string]models.POItemData)
	for _, item := range req.ItemsData {
		key := fmt.Sprintf("%d_%s", item.ProductID, item.USN)
		if _, exists := uniqueItemsMap[key]; !exists {
			uniqueItemsMap[key] = item
		}
	}
	uniqueItems := make([]models.POItemData, 0, len(uniqueItemsMap))
	for _, item := range uniqueItemsMap {
		uniqueItems = append(uniqueItems, item)
	}
	req.ItemsData = uniqueItems

	fmt.Printf("📦 Items after deduplication: %d\n", len(uniqueItems))

	// ── 3. Deduplicate AssociatedItems ────────────────────────────────────────
	var associatedItems []models.POAssociateItem
	if len(req.POData.AssociatedItems) > 0 {
		if err := json.Unmarshal(req.POData.AssociatedItems, &associatedItems); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{
				"error":   "Invalid associated items data",
				"details": err.Error(),
			})
			return
		}

		uniqueAssocMap := make(map[string]models.POAssociateItem)
		for _, assoc := range associatedItems {
			key := fmt.Sprintf("%s_%s", assoc.CostingNumber, assoc.USN)
			if _, exists := uniqueAssocMap[key]; !exists {
				uniqueAssocMap[key] = assoc
			}
		}
		associatedItems = make([]models.POAssociateItem, 0, len(uniqueAssocMap))
		for _, assoc := range uniqueAssocMap {
			associatedItems = append(associatedItems, assoc)
		}
		fmt.Printf("📋 Associated items after deduplication: %d\n", len(associatedItems))
	}

	// ── 4. Check PO Number uniqueness (exact match) ───────────────────────────
	var existingPO models.POData
	if err := config.DB.Where("po_number = ?", req.POData.PONumber).
		First(&existingPO).Error; err == nil {
		c.JSON(http.StatusConflict, gin.H{
			"error":   "Duplicate PO Number",
			"message": fmt.Sprintf("PO Number '%s' already exists", req.POData.PONumber),
		})
		return
	}

	// ── 5. Start transaction ──────────────────────────────────────────────────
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

	generatedPOID := uint(time.Now().Unix())

	// Marshal references
	orderNoJSON, _ := json.Marshal(req.POData.OrderNo)
	usnJSON, _ := json.Marshal(req.POData.USN)
	associatedItemsJSON, _ := json.Marshal(associatedItems)

	updatedCount := 0
	var errors []string

	// ── 6. Process each item ──────────────────────────────────────────────────
	for idx, itemData := range req.ItemsData {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("🔄 Processing Item [%d/%d]\n", idx+1, len(req.ItemsData))
		fmt.Printf("   Product ID : %d\n", itemData.ProductID)
		fmt.Printf("   Category   : %s\n", itemData.Category)
		fmt.Printf("   Item Name  : %s\n", itemData.ItemName)
		fmt.Printf("   USN        : %s\n", itemData.USN)
		fmt.Printf("   Order Qty  : %.2f\n", itemData.OrderQty)
		fmt.Printf("   Price      : %.4f\n", itemData.Price)
		fmt.Printf("   Net Value  : %.2f\n", itemData.NetValue)

		pureItemName := extractItemName(itemData.ItemName)
		fmt.Printf("   Pure Item  : %s\n", pureItemName)

		// Validate product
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
			 fmt.Printf("   ❌ %s\n", errMsg)  
			continue
		}

		category := normalizeCategoryName(itemData.Category)

		// Build central POData record for this item row
		poDataToSave := models.POData{
			BaseModel: models.BaseModel{
				UserId: req.POData.UserId,
			},
			POID:            generatedPOID,
			PINumber:        req.POData.PINumber,
			InvoiceTo:       req.POData.InvoiceTo,
			ShippingAddress: req.POData.ShippingAddress,
			VendorNo:        req.POData.VendorNo,
			SupplierName:    req.POData.SupplierName,
			Address:         req.POData.Address,
			SAPPONumber:     req.POData.SAPPONumber,
			PONumber:        req.POData.PONumber,
			PODate:          req.POData.PODate,
			POEntryDate:     req.POData.POEntryDate,
			Currency:        req.POData.Currency,
			TermsOfPayment:  req.POData.TermsOfPayment,
			ModeOfPayment:   req.POData.ModeOfPayment,
			DeliveryTerm:    req.POData.DeliveryTerm,
			FreightCharge:   req.POData.FreightCharge,
			InsuranceCharge: req.POData.InsuranceCharge,
			UnplannedCost:   req.POData.UnplannedCost,
			OthersCharge:    req.POData.OthersCharge,
			Discount:        req.POData.Discount,
			FinalNetValue:   req.POData.FinalNetValue,
			AmountInWords:   req.POData.AmountInWords,
			TermsConditions: req.POData.TermsConditions,
			TotalOrderQty:   req.POData.TotalOrderQty,
			TotalGrossValue: req.POData.TotalGrossValue,
			TotalVAT:        req.POData.TotalVAT,
			TotalNetValue:   req.POData.TotalNetValue,
			OrderNo:         datatypes.JSON(orderNoJSON),
			USN:             datatypes.JSON(usnJSON),
			Status:          req.POData.Status,
			UserName:        req.POData.UserName,
			UserRole:        req.POData.UserRole,
			SubmitDate:      req.POData.SubmitDate,
			AssociatedItems: datatypes.JSON(associatedItemsJSON),
		}

		var updated bool
		var err error

		switch category {
		case "fabric":
			updated, err = updateFabricWithPO(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &poDataToSave, associatedItems, generatedPOID, metadata)
		case "trim":
			updated, err = updateTrimWithPO(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &poDataToSave, associatedItems, generatedPOID, metadata)
		case "packing":
			updated, err = updatePackingWithPO(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &poDataToSave, associatedItems, generatedPOID, metadata)
		case "mis":
			updated, err = updateMisWithPO(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &poDataToSave, associatedItems, generatedPOID, metadata)
		case "other":
			updated, err = updateOtherWithPO(tx, itemData, pureItemName,
				req.NewStatus, req.ProductStatus, &poDataToSave, associatedItems, generatedPOID, metadata)
		default:
			errMsg := fmt.Sprintf("Invalid category: %s", itemData.Category)
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ %s\n", errMsg)
			continue
		}

		if err != nil {
			errMsg := fmt.Sprintf("Product %d (%s): %s", itemData.ProductID, pureItemName, err.Error())
			errors = append(errors, errMsg)
			fmt.Printf("   ❌ %s\n", errMsg)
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
		fmt.Printf("   ✅ SUCCESS: Product %d → PO ID: %d\n", itemData.ProductID, generatedPOID)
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

	fmt.Printf("\n✅ PO COMMITTED — ID: %d  Number: %s\n", generatedPOID, req.POData.PONumber)

	response := gin.H{
		"message":         "PO submitted successfully",
		"po_id":           generatedPOID,
		"po_number":       req.POData.PONumber,
		"updated_count":   updatedCount,
		"total_requested": len(req.ItemsData),
	}

	if len(errors) > 0 {
		response["warnings"] = errors
	}

	c.JSON(http.StatusOK, response)
}

// ── GetAllPOData ──────────────────────────────────────────────────────────────
// GET /po_data/:poId
func GetAllPOData(c *gin.Context) {
	poId := c.Param("poId")
	if poId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PO ID is required"})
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

	var poData []models.POData
	query := config.DB.Where("po_id = ?", poId)

	userIdsParam := c.Query("user_ids")

	switch {
	case role == "Head of Merchant" && userIdsParam != "":
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
	case role == "Merchandiser":
		query = query.Where("user_id = ?", userUUID)
	case role == "Head of Merchant" && userIdsParam == "":
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []models.POData{},
		})
		return
	}

	if err := query.Find(&poData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PO data",
			"details": err.Error(),
		})
		return
	}

	if len(poData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "No PO data found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "PO data fetched successfully",
		"count":   len(poData),
		"data":    poData,
	})
}

// ///MARK:GETALLPINUMBER
func GetAllPIDataByPINumber(c *gin.Context) {
	piNumber := strings.TrimPrefix(c.Param("piNumber"), "/")

	if piNumber == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "PI Number is required",
		})
		return
	}

	userUUIDVal, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
		return
	}
	userUUID, ok := userUUIDVal.(string)
	if !ok {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user UUID format"})
		return
	}

	userRoleVal, exists := c.Get("role")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User role not found"})
		return
	}
	role, ok := userRoleVal.(string)
	if !ok {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid role format"})
		return
	}

	var piData []models.PIData

	query := config.DB.Where("pi_number = ?", piNumber)

	userIdsParam := c.Query("user_ids")

	if role == "Head of Merchant" && userIdsParam != "" {
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
		log.Printf("🔵 Filtering by pi_number for Head of Merchant with user_ids: %v", userIDs)
	} else if role == "Merchandiser" {
		query = query.Where("user_id = ?", userUUID)
		log.Printf("🔵 Filtering by pi_number for Merchandiser: %s", userUUID)
	} else if role == "Head of Merchant" && userIdsParam == "" {
		log.Printf("⚠️ Head of Merchant with no user_ids — returning empty")
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []models.PIData{},
		})
		return
	}

	// ✅ FIX: Order by latest first and limit to 1 record
	// This prevents duplicate rows when multiple PIData entries
	// share the same pi_number in the database.
	if err := query.Order("created_at DESC").Limit(1).Find(&piData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PI data",
			"details": err.Error(),
		})
		return
	}

	if len(piData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{
			"error":   "No PI data found",
			"message": "No records found for the given PI Number",
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "PI data fetched successfully",
		"count":   len(piData),
		"data":    piData,
	})
}

// ── GetPOList ─────────────────────────────────────────────────────────────────
// GET /po_list
func GetPOList(c *gin.Context) {
	type POListItem struct {
		PONumber        string  `json:"poNumber"`
		POID            uint    `json:"poId"`
		SAPPONumber     string  `json:"sapPoNumber"`
		PINumber        string  `json:"piNumber"`
		SupplierName    string  `json:"supplierName"`
		PODate          string  `json:"poDate"`
		Currency        string  `json:"currency"`
		TotalOrderQty   float64 `json:"totalOrderQty"`
		TotalGrossValue float64 `json:"totalGrossValue"`
		TotalVAT        float64 `json:"totalVat"`
		TotalNetValue   float64 `json:"totalNetValue"`
		FinalNetValue   float64 `json:"finalNetValue"`
		SubmitDate      string  `json:"submitDate"`
		Status          string  `json:"status"`
		ItemCount       int     `json:"itemCount"`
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

	var poData []models.POData
	query := config.DB

	userIdsParam := c.Query("user_ids")

	switch {
	case role == "Head of Merchant" && userIdsParam != "":
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
	case role == "Merchandiser":
		query = query.Where("user_id = ?", userUUID)
	case role == "Head of Merchant" && userIdsParam == "":
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []POListItem{},
		})
		return
	}

	if err := query.Find(&poData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PO list",
			"details": err.Error(),
		})
		return
	}

	// Group by POID
	poMap := make(map[uint]*POListItem)
	for _, po := range poData {
		if _, exists := poMap[po.POID]; !exists {
			poMap[po.POID] = &POListItem{
				PONumber:        po.PONumber,
				POID:            po.POID,
				SAPPONumber:     po.SAPPONumber,
				PINumber:        po.PINumber,
				SupplierName:    po.SupplierName,
				PODate:          po.PODate,
				Currency:        po.Currency,
				TotalOrderQty:   po.TotalOrderQty,
				TotalGrossValue: po.TotalGrossValue,
				TotalVAT:        po.TotalVAT,
				TotalNetValue:   po.TotalNetValue,
				FinalNetValue:   po.FinalNetValue,
				SubmitDate:      po.SubmitDate,
				Status:          po.Status,
				ItemCount:       1,
			}
		} else {
			// Aggregate per-row values into the group summary
			poMap[po.POID].TotalOrderQty += po.TotalOrderQty
			poMap[po.POID].TotalGrossValue += po.TotalGrossValue
			poMap[po.POID].TotalVAT += po.TotalVAT
			poMap[po.POID].TotalNetValue += po.TotalNetValue
		}
	}

	// Count rows per POID from DB
	for poid, item := range poMap {
		var count int64
		config.DB.Model(&models.POData{}).Where("po_id = ?", poid).Count(&count)
		item.ItemCount = int(count)
	}

	poList := make([]POListItem, 0, len(poMap))
	for _, item := range poMap {
		poList = append(poList, *item)
	}

	// Sort newest first
	sort.Slice(poList, func(i, j int) bool {
		return poList[i].SubmitDate > poList[j].SubmitDate
	})

	c.JSON(http.StatusOK, gin.H{
		"message": "PO list fetched successfully",
		"count":   len(poList),
		"data":    poList,
	})
}

// ── Per-category update helpers ───────────────────────────────────────────────

func updateFabricWithPO(
	tx *gorm.DB,
	itemData models.POItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.POData,
	associatedItems []models.POAssociateItem,
	poID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	fmt.Printf("\n🔍 updateFabricWithPO: ProductID=%d Item=%s USN=%s\n",
		itemData.ProductID, itemName, itemData.USN)
     
	var fabrics []models.Fabric
	if err := tx.Where("product_id = ? AND TRIM(fabric_name) = ? AND TRIM(usn) = ?",
		itemData.ProductID, strings.TrimSpace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&fabrics).Error; err != nil {
		return false, fmt.Errorf("failed to find fabrics: %w", err)
	}

	if len(fabrics) == 0 {
		return false, nil
	}  

	updated := false

	for i := range fabrics {
		fabric := &fabrics[i]

		// Duplicate check
		var existingPO models.POData
		err := tx.Where("po_number = ? AND usn_value = ? AND fabric_id = ?",
			central.PONumber, itemData.USN, fabric.ID).
			First(&existingPO).Error

		if err == nil {
			return false, fmt.Errorf("PO '%s' already submitted for Fabric '%s' (USN: %s)",
				central.PONumber, fabric.FabricName, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PO: %w", err)
		}

		// Find matching associated row
		var product models.Product
		if err := tx.First(&product, fabric.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == fabric.Usn && assoc.CostingNumber == product.OrderNo {
				// Update item fields from PO row data
				fabric.TotalPiQty += assoc.OrderQty
				fabric.TotalPiValue += assoc.GrossValue
				fmt.Printf("   ✅ Fabric — OrderQty: %.2f  GrossValue: %.2f\n",
					assoc.OrderQty, assoc.GrossValue)
				break
			}
		}

		// Create POData record linked to this fabric
		newPO := buildPORecord(central, poID, itemData.USN)
		newPO.FabricID = &fabric.ID

		if err := tx.Create(&newPO).Error; err != nil {
			if isPODuplicateKeyError(err) {
				return false, fmt.Errorf("PO '%s' already exists for this fabric (USN: %s)",
					central.PONumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create PO record: %w", err)
		}

		fabric.Status = newStatus
		if err := tx.Save(fabric).Error; err != nil {
			return false, fmt.Errorf("failed to save fabric: %w", err)
		}

		logPOUpdate(tx, "fabric", fabric.ID, newPO.ID, metadata)
		updated = true
		fmt.Printf("   ✅ Fabric ID %d linked to PO ID %d\n", fabric.ID, poID)
	}

	if updated {
		updateProductStatusForPO(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateTrimWithPO(
	tx *gorm.DB,
	itemData models.POItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.POData,
	associatedItems []models.POAssociateItem,
	poID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var trims []models.Trim
	if err := tx.Where("product_id = ? AND TRIM(item) = ? AND TRIM(usn) = ?",
		itemData.ProductID, strings.TrimSpace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&trims).Error; err != nil {
		return false, fmt.Errorf("failed to find trims: %w", err)
	}

	if len(trims) == 0 {
		return false, nil
	}

	updated := false

	for i := range trims {
		trim := &trims[i]

		var existingPO models.POData
		err := tx.Where("po_number = ? AND usn_value = ? AND trim_id = ?",
			central.PONumber, itemData.USN, trim.ID).First(&existingPO).Error
		if err == nil {
			return false, fmt.Errorf("PO '%s' already submitted for Trim '%s' (USN: %s)",
				central.PONumber, trim.Item, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PO: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, trim.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == trim.Usn && assoc.CostingNumber == product.OrderNo {
				trim.TotalPiQty += assoc.OrderQty
				trim.TotalPiValue += assoc.GrossValue
				break
			}
		}

		newPO := buildPORecord(central, poID, itemData.USN)
		newPO.TrimID = &trim.ID

		if err := tx.Create(&newPO).Error; err != nil {
			if isPODuplicateKeyError(err) {
				return false, fmt.Errorf("PO '%s' already exists for this trim (USN: %s)",
					central.PONumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create PO record: %w", err)
		}

		trim.Status = newStatus
		if err := tx.Save(trim).Error; err != nil {
			return false, fmt.Errorf("failed to save trim: %w", err)
		}

		logPOUpdate(tx, "trim", trim.ID, newPO.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatusForPO(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updatePackingWithPO(
	tx *gorm.DB,
	itemData models.POItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.POData,
	associatedItems []models.POAssociateItem,
	poID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var packings []models.Packing
	if err := tx.Where("product_id = ? AND TRIM(item) = ? AND TRIM(usn) = ?",
		itemData.ProductID, strings.TrimSpace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&packings).Error; err != nil {
		return false, fmt.Errorf("failed to find packings: %w", err)
	}

	if len(packings) == 0 {
		return false, nil
	}

	updated := false

	for i := range packings {
		packing := &packings[i]

		var existingPO models.POData
		err := tx.Where("po_number = ? AND usn_value = ? AND packing_id = ?",
			central.PONumber, itemData.USN, packing.ID).First(&existingPO).Error
		if err == nil {
			return false, fmt.Errorf("PO '%s' already submitted for Packing '%s' (USN: %s)",
				central.PONumber, packing.Item, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PO: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, packing.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == packing.Usn && assoc.CostingNumber == product.OrderNo {
				packing.TotalPiQty += assoc.OrderQty
				packing.TotalPiValue += assoc.GrossValue
				break
			}
		}

		newPO := buildPORecord(central, poID, itemData.USN)
		newPO.PackingID = &packing.ID

		if err := tx.Create(&newPO).Error; err != nil {
			if isPODuplicateKeyError(err) {
				return false, fmt.Errorf("PO '%s' already exists for this packing (USN: %s)",
					central.PONumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create PO record: %w", err)
		}

		packing.Status = newStatus
		if err := tx.Save(packing).Error; err != nil {
			return false, fmt.Errorf("failed to save packing: %w", err)
		}

		logPOUpdate(tx, "packing", packing.ID, newPO.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatusForPO(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateMisWithPO(
	tx *gorm.DB,
	itemData models.POItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.POData,
	associatedItems []models.POAssociateItem,
	poID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var misList []models.Mis
	if err := tx.Where("product_id = ? AND TRIM(item_type) = ? AND TRIM(usn) = ?",
		itemData.ProductID, strings.TrimSpace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&misList).Error; err != nil {
		return false, fmt.Errorf("failed to find mis: %w", err)
	}

	if len(misList) == 0 {
		return false, nil
	}

	updated := false

	for i := range misList {
		mis := &misList[i]

		var existingPO models.POData
		err := tx.Where("po_number = ? AND usn_value = ? AND mis_id = ?",
			central.PONumber, itemData.USN, mis.ID).First(&existingPO).Error
		if err == nil {
			return false, fmt.Errorf("PO '%s' already submitted for Mis '%s' (USN: %s)",
				central.PONumber, mis.ItemType, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PO: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, mis.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == mis.Usn && assoc.CostingNumber == product.OrderNo {
				mis.TotalPiQty += assoc.OrderQty
				mis.TotalPiValue += assoc.GrossValue
				break
			}
		}

		newPO := buildPORecord(central, poID, itemData.USN)
		newPO.MisID = &mis.ID

		if err := tx.Create(&newPO).Error; err != nil {
			if isPODuplicateKeyError(err) {
				return false, fmt.Errorf("PO '%s' already exists for this mis (USN: %s)",
					central.PONumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create PO record: %w", err)
		}

		mis.Status = newStatus
		if err := tx.Save(mis).Error; err != nil {
			return false, fmt.Errorf("failed to save mis: %w", err)
		}

		logPOUpdate(tx, "mis", mis.ID, newPO.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatusForPO(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

func updateOtherWithPO(
	tx *gorm.DB,
	itemData models.POItemData,
	itemName string,
	newStatus string,
	productStatus string,
	central *models.POData,
	associatedItems []models.POAssociateItem,
	poID uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	var others []models.Other
	if err := tx.Where("product_id = ? AND TRIM(item_type) = ? AND TRIM(usn) = ?",
		itemData.ProductID, strings.TrimSpace(itemName), strings.TrimSpace(itemData.USN)).
		Find(&others).Error; err != nil {
		return false, fmt.Errorf("failed to find others: %w", err)
	}

	if len(others) == 0 {
		return false, nil
	}

	updated := false

	for i := range others {
		other := &others[i]

		var existingPO models.POData
		err := tx.Where("po_number = ? AND usn_value = ? AND other_id = ?",
			central.PONumber, itemData.USN, other.ID).First(&existingPO).Error
		if err == nil {
			return false, fmt.Errorf("PO '%s' already submitted for Other '%s' (USN: %s)",
				central.PONumber, other.ItemType, itemData.USN)
		}
		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PO: %w", err)
		}

		var product models.Product
		if err := tx.First(&product, other.ProductID).Error; err != nil {
			return false, fmt.Errorf("product not found: %w", err)
		}

		for _, assoc := range associatedItems {
			if assoc.USN == other.Usn && assoc.CostingNumber == product.OrderNo {
				other.TotalPiQty += assoc.OrderQty
				other.TotalPiValue += assoc.GrossValue
				break
			}
		}

		newPO := buildPORecord(central, poID, itemData.USN)
		newPO.OtherID = &other.ID

		if err := tx.Create(&newPO).Error; err != nil {
			if isPODuplicateKeyError(err) {
				return false, fmt.Errorf("PO '%s' already exists for this other (USN: %s)",
					central.PONumber, itemData.USN)
			}
			return false, fmt.Errorf("failed to create PO record: %w", err)
		}

		other.Status = newStatus
		if err := tx.Save(other).Error; err != nil {
			return false, fmt.Errorf("failed to save other: %w", err)
		}

		logPOUpdate(tx, "other", other.ID, newPO.ID, metadata)
		updated = true
	}

	if updated {
		updateProductStatusForPO(tx, itemData.ProductID, productStatus, metadata)
	}

	return updated, nil
}

// ── Shared helpers ────────────────────────────────────────────────────────────

// buildPORecord constructs the POData DB row for one item.
// Caller sets FabricID / TrimID / etc. after.
func buildPORecord(central *models.POData, poID uint, usnValue string) models.POData {
	return models.POData{
		POID:     poID,
		USNValue: usnValue,
		BaseModel: models.BaseModel{
			UserId: central.UserId,
		},
		PINumber:        central.PINumber,
		InvoiceTo:       central.InvoiceTo,
		ShippingAddress: central.ShippingAddress,
		VendorNo:        central.VendorNo,
		SupplierName:    central.SupplierName,
		Address:         central.Address,
		SAPPONumber:     central.SAPPONumber,
		PONumber:        central.PONumber,
		PODate:          central.PODate,
		POEntryDate:     central.POEntryDate,
		Currency:        central.Currency,
		TermsOfPayment:  central.TermsOfPayment,
		ModeOfPayment:   central.ModeOfPayment,
		DeliveryTerm:    central.DeliveryTerm,
		FreightCharge:   central.FreightCharge,
		InsuranceCharge: central.InsuranceCharge,
		UnplannedCost:   central.UnplannedCost,
		OthersCharge:    central.OthersCharge,
		Discount:        central.Discount,
		FinalNetValue:   central.FinalNetValue,
		AmountInWords:   central.AmountInWords,
		TermsConditions: central.TermsConditions,
		TotalOrderQty:   central.TotalOrderQty,
		TotalGrossValue: central.TotalGrossValue,
		TotalVAT:        central.TotalVAT,
		TotalNetValue:   central.TotalNetValue,
		OrderNo:         central.OrderNo,
		USN:             central.USN,
		Status:          central.Status,
		UserName:        central.UserName,
		UserRole:        central.UserRole,
		SubmitDate:      central.SubmitDate,
		AssociatedItems: central.AssociatedItems,
	}
}

// updateProductStatusForPO updates product status — PO-specific to avoid
// name collision with the booking/PI helpers in other files.
func updateProductStatusForPO(tx *gorm.DB, productID int, productStatus string, metadata models.UpdateMetadata) {
	var product models.Product
	if err := tx.First(&product, productID).Error; err != nil {
		fmt.Printf("⚠️ Could not load product %d\n", productID)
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

// logPOUpdate logs both item update and PO record creation.
func logPOUpdate(tx *gorm.DB, entityType string, itemID uint, poRecordID uint, metadata models.UpdateMetadata) {
	_ = tx

	if err := LogUpdateInternal(entityType, fmt.Sprintf("%d", itemID), metadata); err != nil {
		log.Printf("⚠️ Failed to log %s update: %v", entityType, err)
	}
	if err := LogUpdateInternal("po_data", fmt.Sprintf("%d", poRecordID), metadata); err != nil {
		log.Printf("⚠️ Failed to log po_data creation: %v", err)
	}
}

// isPODuplicateKeyError returns true for unique-constraint violations on po_data.
func isPODuplicateKeyError(err error) bool {
	msg := err.Error()
	return strings.Contains(msg, "duplicate key") ||
		strings.Contains(msg, "UNIQUE constraint") ||
		strings.Contains(msg, "idx_po")
}
