package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/xrash/smetrics"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// SimilarPIResult holds information about similar PI numbers
type SimilarPIResult struct {
	PINumber   string  `json:"piNumber"`
	Similarity float64 `json:"similarity"`
}

// checkPISimilarity checks if the new PI number is too similar to existing ones
func checkPISimilarity(tx *gorm.DB, newPINumber string) (float64, []SimilarPIResult, error) {
	normalizedNewPI := strings.ToLower(strings.TrimSpace(newPINumber))

	var existingPIs []string
	if err := tx.Model(&models.PIData{}).
		Where("deleted_at IS NULL").
		Distinct("pi_number").
		Pluck("pi_number", &existingPIs).Error; err != nil {
		return 0, nil, fmt.Errorf("failed to fetch existing PI numbers: %w", err)
	}

	var similarPIs []SimilarPIResult
	var highestSimilarity float64 = 0

	for _, existingPI := range existingPIs {
		normalizedExistingPI := strings.ToLower(strings.TrimSpace(existingPI))

		similarity := smetrics.JaroWinkler(
			normalizedNewPI,
			normalizedExistingPI,
			0.7,
			4,
		)

		similarityPercent := similarity * 100

		if similarityPercent > highestSimilarity {
			highestSimilarity = similarityPercent
		}

		if similarityPercent >= 70.0 {
			similarPIs = append(similarPIs, SimilarPIResult{
				PINumber:   existingPI,
				Similarity: similarityPercent,
			})
		}
	}

	sort.Slice(similarPIs, func(i, j int) bool {
		return similarPIs[i].Similarity > similarPIs[j].Similarity
	})

	return highestSimilarity, similarPIs, nil
}

// buildAssocItemMap builds a USN-keyed lookup map from associatedItems.
// Key format: "CSNumber_USN"
// This replaces linear scans in all 5 update functions — deterministic O(1) lookup.
func buildAssocItemMap(associatedItems []models.AssociateItem) map[string]*models.AssociateItem {
	m := make(map[string]*models.AssociateItem, len(associatedItems))
	for i := range associatedItems {
		key := fmt.Sprintf("%s_%s", strings.TrimSpace(associatedItems[i].CSNumber), strings.TrimSpace(associatedItems[i].USN))
		m[key] = &associatedItems[i]
	}
	return m
}

// recalculatePhaseTwo recomputes the Phase-2 aggregate fields for a product
// after its item PI values have been updated, mirroring the Dart
// PhaseTwoCalculator / TotalPiValueCalculator logic so the cost sheet shows
// correct Phase-2 numbers immediately, without the user pressing "Recalculate".
//
// It must run inside the same transaction as the item updates so the freshly
// written item.TotalPiValue values are visible.
func recalculatePhaseTwo(tx *gorm.DB, productID int) error {
	var product models.Product
	if err := tx.
		Preload("Fabrics").
		Preload("Trims").
		Preload("Packing").
		Preload("Mis").
		Preload("Other").
		First(&product, productID).Error; err != nil {
		return fmt.Errorf("recalculatePhaseTwo: failed to load product %d: %w", productID, err)
	}

	// totalPiValueAll = Σ item.TotalPiValue across all categories
	var totalPiValueAll float64
	for _, f := range product.Fabrics {
		totalPiValueAll += f.TotalPiValue
	}
	for _, t := range product.Trims {
		totalPiValueAll += t.TotalPiValue
	}
	for _, p := range product.Packing {
		totalPiValueAll += p.TotalPiValue
	}
	for _, m := range product.Mis {
		totalPiValueAll += m.TotalPiValue
	}
	for _, o := range product.Other {
		totalPiValueAll += o.TotalPiValue
	}

	// Phase-2 derivations (see Dart PhaseTwoCalculator)
	totalCmValuePtwo := product.MasterLc - totalPiValueAll - product.TotalCommercial - product.BuyingComission

	var perPcsCmPtwo float64
	if product.Qty != 0 {
		perPcsCmPtwo = totalCmValuePtwo / float64(product.Qty)
	}
	perDznCmPtwo := perPcsCmPtwo * 12

	totalCmEarnPtwo := perPcsCmPtwo * product.AvgProduction

	var cmPercentPtwo float64
	if product.Fob != 0 {
		cmPercentPtwo = (perPcsCmPtwo / product.Fob) * 100
	}

	var mcCostPtwo float64
	if product.TotalMC != 0 && product.Pack != 0 {
		mcCostPtwo = (totalCmEarnPtwo / product.TotalMC) / float64(product.Pack)
	}

	if err := tx.Model(&models.Product{}).Where("id = ?", productID).Updates(map[string]interface{}{
		"total_pi_value_all":  totalPiValueAll,
		"total_cm_value_ptwo": totalCmValuePtwo,
		"per_pcs_cm_ptwo":     perPcsCmPtwo,
		"per_dzn_cm_ptwo":     perDznCmPtwo,
		"total_cm_earn":       totalCmEarnPtwo,
		"cm_percent_ptwo":     cmPercentPtwo,
		"mc_cost_ptwo":        mcCostPtwo,
	}).Error; err != nil {
		return fmt.Errorf("recalculatePhaseTwo: failed to save product %d: %w", productID, err)
	}

	fmt.Printf("   🔁 Phase-2 recalculated for product %d → totalPiValueAll=%.2f, totalCmValuePtwo=%.2f\n",
		productID, totalPiValueAll, totalCmValuePtwo)
	return nil
}

func SubmitPI(c *gin.Context) {
	fmt.Println("\n========== SUBMIT PI CALLED ==========")

	var req models.PISubmissionRequest

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid request payload",
			"details": err.Error(),
		})
		return
	}

	metadata := getUserMetadata(c)

	fmt.Printf("📥 Received PI submission:\n")
	fmt.Printf("   PI Number: %s\n", req.PIData.PINumber)
	fmt.Printf("   PI Type: %s\n", req.PIData.PIType)

	// FIX 1: Order-preserving dedup for ItemsData (map iteration is non-deterministic in Go)
	seenItems := make(map[string]bool)
	dedupedItems := make([]models.ItemData, 0, len(req.ItemsData))
	for _, item := range req.ItemsData {
		key := fmt.Sprintf("%d_%s", item.ProductID, item.USN)
		if !seenItems[key] {
			seenItems[key] = true
			dedupedItems = append(dedupedItems, item)
		}
	}
	req.ItemsData = dedupedItems

	fmt.Printf("\n📦 Items to process (after deduplication):\n")
	fmt.Printf("   Unique count: %d\n", len(req.ItemsData))

	for i, item := range req.ItemsData {
		fmt.Printf("   [%d] Product ID: %d\n", i, item.ProductID)
		fmt.Printf("       Category: %s\n", item.Category)
		fmt.Printf("       Item Name: %s\n", item.ItemName)
		fmt.Printf("       USN: %s\n", item.USN)
		fmt.Printf("       Style No: %s\n", item.StyleNo)
	}

	// FIX 1: Order-preserving dedup for AssociatedItems
	associatedItems := req.AssociatedItems

	seen := make(map[string]bool)
	dedupedAssoc := make([]models.AssociateItem, 0, len(associatedItems))
	for _, assoc := range associatedItems {
		key := fmt.Sprintf("%s_%s", strings.TrimSpace(assoc.CSNumber), strings.TrimSpace(assoc.USN))
		if !seen[key] {
			seen[key] = true
			dedupedAssoc = append(dedupedAssoc, assoc)
		}
	}
	associatedItems = dedupedAssoc

	fmt.Printf("\n📋 Associated Items (after deduplication):\n")
	fmt.Printf("   Unique count: %d\n", len(associatedItems))

	for i, ai := range associatedItems {
		fmt.Printf("   [%d] CSNumber: '%s', USN: '%s', PIQty: %.4f, PIValue: %.4f\n",
			i, ai.CSNumber, ai.USN, ai.PIQty, ai.PIValue)
	}

	// Validate supplementary fields
	if req.PIData.PIType == "Supplementary" ||
		req.PIData.PIType == "Regular with supplementary" {

		if strings.TrimSpace(req.PIData.PiSubComment) == "" {
			c.JSON(http.StatusBadRequest, gin.H{
				"error": "Supplementary comment is required for PI type: " + req.PIData.PIType,
			})
			return
		}

		var subImages []string
		if err := json.Unmarshal(req.PIData.SubImagePaths, &subImages); err != nil || len(subImages) == 0 {
			c.JSON(http.StatusBadRequest, gin.H{
				"error": "Supplementary image(s) are required for PI type: " + req.PIData.PIType,
			})
			return
		}
	}

	if len(req.ItemsData) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "No items provided"})
		return
	}

	// Check PI Number similarity
	highestSimilarity, similarPIs, err := checkPISimilarity(config.DB, req.PIData.PINumber)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to check PI similarity",
			"details": err.Error(),
		})
		return
	}

	// Reject if duplicate (100% match)
	if highestSimilarity >= 99.99 {
		fmt.Printf("❌ DUPLICATE PI NUMBER DETECTED: %.2f%% match\n", highestSimilarity)

		duplicatePIs := []string{}
		for _, similar := range similarPIs {
			if similar.Similarity >= 99.99 {
				duplicatePIs = append(duplicatePIs, similar.PINumber)
			}
		}

		c.JSON(http.StatusConflict, gin.H{
			"error":       "Duplicate PI Number",
			"message":     fmt.Sprintf("PI Number '%s' already exists", req.PIData.PINumber),
			"similarity":  highestSimilarity,
			"existingPIs": duplicatePIs,
		})
		return
	}

	req.PIData.PISimilarity = fmt.Sprintf("%.2f", highestSimilarity)

	// Start transaction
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

	generatedPIID := uint(time.Now().Unix())

	updatedCount := 0
	var errors []string
	affectedProductIDs := make(map[int]bool)
	orderNoJSON, _ := json.Marshal(req.PIData.OrderNo)
	usnJSON, _ := json.Marshal(req.PIData.USN)

	// Use deduplicated associatedItems for JSON snapshot stored in pi_data
	associatedItemsJSON, _ := json.Marshal(associatedItems)

	var subImagePathsJSON datatypes.JSON
	if len(req.PIData.SubImagePaths) > 0 {
		subImagePathsJSON = req.PIData.SubImagePaths
	} else {
		emptyArray, _ := json.Marshal([]string{})
		subImagePathsJSON = datatypes.JSON(emptyArray)
	}

	// FIX 3: Build assocMap ONCE before the loop — O(1) lookup for all categories
	assocMap := buildAssocItemMap(associatedItems)

	// PROCESS EACH UNIQUE ITEM
	for idx, itemData := range req.ItemsData {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("🔄 Processing Item [%d/%d]\n", idx+1, len(req.ItemsData))
		fmt.Printf("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("📌 Product ID: %d\n", itemData.ProductID)
		fmt.Printf("📌 Category: %s\n", itemData.Category)
		fmt.Printf("📌 Item Name: %s\n", itemData.ItemName)
		fmt.Printf("📌 USN: %s\n", itemData.USN)
		fmt.Printf("📌 Style No: %s\n", itemData.StyleNo)

		pureItemName := extractItemName(itemData.ItemName)
		fmt.Printf("📌 Pure Item Name (after extraction): %s\n", pureItemName)

		var product models.Product
		if err := tx.First(&product, itemData.ProductID).Error; err != nil {
			errorMsg := fmt.Sprintf("Product ID %d not found", itemData.ProductID)
			fmt.Printf("   ❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		fmt.Printf("✅ Product found: %s (Order: %s)\n", product.Style, product.OrderNo)

		if !orderMatches(product.OrderNo, req.OrderNos) {
			errorMsg := fmt.Sprintf("Product %d order mismatch (Expected: %v, Got: %s)",
				itemData.ProductID, req.OrderNos, product.OrderNo)
			fmt.Printf("   ❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		category := normalizeCategoryName(itemData.Category)
		fmt.Printf("📌 Normalized Category: %s\n", category)

		piDataToSave := models.PIData{
			BaseModel: models.BaseModel{
				UserId: req.PIData.UserId,
			},
			PINumber:         req.PIData.PINumber,
			PIType:           req.PIData.PIType,
			SupplierName:     req.PIData.SupplierName,
			PISimilarity:     req.PIData.PISimilarity,
			AllPIQty:         req.PIData.AllPIQty,
			AllPiValue:       req.PIData.AllPiValue,
			Currency:         req.PIData.Currency,
			ReceiveDate:      req.PIData.ReceiveDate,
			SubmitDate:       req.PIData.SubmitDate,
			ImagePaths:       req.PIData.ImagePaths,
			Term:             req.PIData.Term,
			Status:           req.PIData.Status,
			UserName:         req.PIData.UserName,
			UserRole:         req.PIData.UserRole,
			MerchantUserName: req.PIData.UserName,
			OrderNo:          datatypes.JSON(orderNoJSON),
			USN:              datatypes.JSON(usnJSON),
			UM:               req.PIData.UM,
			ApprovedPrice:    req.PIData.ApprovedPrice,
			AssociatedItems:  datatypes.JSON(associatedItemsJSON),
			PiSubComment:     req.PIData.PiSubComment,
			SubImagePaths:    subImagePathsJSON,
		}

		var updated bool
		var err error

		fmt.Printf("🔧 Calling update function for category: %s\n", category)

		switch category {
		case "fabric":
			updated, err = updateFabricWithPI(tx, itemData.ProductID, pureItemName,
				itemData.USN, req.NewStatus, req.ProductStatus, &piDataToSave, assocMap, generatedPIID, metadata)
		case "trim":
			updated, err = updateTrimWithPI(tx, itemData.ProductID, pureItemName,
				itemData.USN, req.NewStatus, req.ProductStatus, &piDataToSave, assocMap, generatedPIID, metadata)
		case "packing":
			updated, err = updatePackingWithPI(tx, itemData.ProductID, pureItemName,
				itemData.USN, req.NewStatus, req.ProductStatus, &piDataToSave, assocMap, generatedPIID, metadata)
		case "mis":
			updated, err = updateMisWithPI(tx, itemData.ProductID, pureItemName,
				itemData.USN, req.NewStatus, req.ProductStatus, &piDataToSave, assocMap, generatedPIID, metadata)
		case "other":
			updated, err = updateOtherWithPI(tx, itemData.ProductID, pureItemName,
				itemData.USN, req.NewStatus, req.ProductStatus, &piDataToSave, assocMap, generatedPIID, metadata)
		default:
			errorMsg := fmt.Sprintf("Invalid category: %s (normalized from: %s)", category, itemData.Category)
			fmt.Printf("   ❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		if err != nil {
			errorMsg := fmt.Sprintf("Product %d (%s): %s", itemData.ProductID, pureItemName, err.Error())
			fmt.Printf("   ❌ ERROR: %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		if !updated {
			errorMsg := fmt.Sprintf("Product %d: Item '%s' (USN: %s) not found in category '%s'",
				itemData.ProductID, pureItemName, itemData.USN, category)
			fmt.Printf("   ❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		updatedCount++
		affectedProductIDs[itemData.ProductID] = true
		fmt.Printf("✅ SUCCESS: Product %d updated with PIID: %d\n", itemData.ProductID, generatedPIID)
	}

	// Recompute Phase-2 aggregates for every product touched by this PI, so the
	// cost sheet reflects the new PI values without a manual "Recalculate".
	for productID := range affectedProductIDs {
		if err := recalculatePhaseTwo(tx, productID); err != nil {
			// Non-fatal: log and continue. The PI itself is still saved; worst
			// case the user can press Recalculate as before.
			fmt.Printf("⚠️ %v\n", err)
		}
	}

	fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
	fmt.Printf("📊 SUMMARY:\n")
	fmt.Printf("   Total Items: %d\n", len(req.ItemsData))
	fmt.Printf("   Updated: %d\n", updatedCount)
	fmt.Printf("   Failed: %d\n", len(errors))
	fmt.Printf("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")

	if updatedCount == 0 {
		tx.Rollback()
		fmt.Printf("\n❌ ROLLBACK: No products were updated\n")
		for i, err := range errors {
			fmt.Printf("   %d. %s\n", i+1, err)
		}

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

	fmt.Printf("\n✅ TRANSACTION COMMITTED SUCCESSFULLY\n")
	fmt.Printf("   PIID: %d\n", generatedPIID)
	fmt.Printf("   PI Number: %s\n", req.PIData.PINumber)

	response := gin.H{
		"message":         "PI submitted successfully",
		"pi_id":           generatedPIID,
		"pi_number":       req.PIData.PINumber,
		"updated_count":   updatedCount,
		"total_requested": len(req.ItemsData),
		"pi_similarity":   highestSimilarity,
	}

	if highestSimilarity >= 70.0 && highestSimilarity < 99.99 {
		response["similarity_warning"] = fmt.Sprintf("%.2f%% similar to existing PIs", highestSimilarity)
		if len(similarPIs) > 0 {
			response["similar_pis"] = similarPIs
		}
	}

	if len(errors) > 0 {
		response["warnings"] = errors
	}

	c.JSON(http.StatusOK, response)
}

// updateFabricWithPI — FIX 2: EarlierPiQty/Value now read from matchingItem snapshot,
// not accumulated from current PIQty. FIX 3: uses pre-built assocMap for O(1) lookup.
func updateFabricWithPI(
	tx *gorm.DB,
	productID int,
	itemName string,
	usn string,
	newStatus string,
	productStatus string,
	centralPI *models.PIData,
	assocMap map[string]*models.AssociateItem,
	piid uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	fmt.Printf("\n🔍 updateFabricWithPI called:\n")
	fmt.Printf("   Product ID: %d\n", productID)
	fmt.Printf("   Item Name: %s\n", itemName)
	fmt.Printf("   USN: %s\n", usn)
	fmt.Printf("   PI Number: %s\n", centralPI.PINumber)

	var fabrics []models.Fabric

	normalizedItemName := strings.Join(strings.Fields(itemName), " ")
	normalizedUSN := strings.Join(strings.Fields(usn), " ")
	if err := tx.Where(
		"product_id = ? AND regexp_replace(TRIM(fabric_name), '\\s+', ' ', 'g') = ? AND TRIM(usn) = ?",
		productID, normalizedItemName, normalizedUSN).
		Find(&fabrics).Error; err != nil {
		return false, fmt.Errorf("failed to find fabrics: %w", err)
	}

	if len(fabrics) == 0 {
		fmt.Printf("   ❌ No fabrics found\n")
		return false, nil
	}

	fmt.Printf("   ✅ Found %d fabric(s)\n", len(fabrics))

	updated := false

	for i := range fabrics {
		fabric := &fabrics[i]

		fmt.Printf("\n   Processing Fabric ID: %d\n", fabric.ID)

		// Check if THIS EXACT PI already exists for THIS fabric
		var existingPI models.PIData
		err := tx.Where("fabric_id = ? AND pi_number = ? AND usn_value = ? AND deleted_at IS NULL",
			fabric.ID, centralPI.PINumber, usn).
			First(&existingPI).Error

		if err == nil {
			fmt.Printf("   ⚠️ PI '%s' already exists for Fabric ID %d (USN: %s)\n",
				centralPI.PINumber, fabric.ID, usn)
			return false, fmt.Errorf("PI '%s' already submitted for this item (Fabric: %s, USN: %s)",
				centralPI.PINumber, fabric.FabricName, usn)
		}

		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PI: %w", err)
		}

		fmt.Printf("   ✅ No duplicate found - proceeding with update\n")

		// FIX 3: O(1) map lookup by OrderNo_USN key
		var matchingItem *models.AssociateItem
		var product models.Product
		if err := tx.First(&product, fabric.ProductID).Error; err == nil {
			key := fmt.Sprintf("%s_%s", strings.TrimSpace(product.OrderNo), strings.TrimSpace(fabric.Usn))
			matchingItem = assocMap[key]
			if matchingItem != nil {
				fmt.Printf("   ✅ Found matching associated item via map key: %s\n", key)
			} else {
				fmt.Printf("   ⚠️ No matching associated item found for key: %s\n", key)
			}
		}

		if matchingItem != nil {
			fabric.PiItem = matchingItem.ItemNameAsPerPI
			fabric.TotalPiPriceArr = appendPIValueEntry(fabric.TotalPiPriceArr, centralPI.PINumber, matchingItem.PIPrice)
			fabric.TotalPiQtyArr = appendPIValueEntry(fabric.TotalPiQtyArr, centralPI.PINumber, matchingItem.PIQty)
			fabric.TotalPiValueArr = appendPIValueEntry(fabric.TotalPiValueArr, centralPI.PINumber, matchingItem.PIValue)

			fabric.TotalPiPrice = sumPIValueEntries(fabric.TotalPiPriceArr)
			fabric.TotalPiQty = sumPIValueEntries(fabric.TotalPiQtyArr)
			fabric.TotalPiValue = sumPIValueEntries(fabric.TotalPiValueArr)

			// FIX 2: Use snapshot values from associatedItems, not +=PIQty
			fabric.EarlierPiQty = matchingItem.EarlierPIQty
			fabric.EarlierPiValue = matchingItem.EarlierPIValue

			fabric.TotalMultiPiValue += matchingItem.PIValue
			fabric.TotalAllowedQty = matchingItem.TotalAllowedQtyWithUM
			fabric.ExcessShort = matchingItem.ExcessShort
			fabric.ExcessShortValue = matchingItem.ExcessShortvalue

			fmt.Printf("   ✅ Updated fabric values:\n")
			fmt.Printf("      PI Qty: %.4f\n", matchingItem.PIQty)
			fmt.Printf("      PI Price: %.4f\n", matchingItem.PIPrice)
			fmt.Printf("      PI Value: %.4f\n", matchingItem.PIValue)
			fmt.Printf("      Earlier PI Qty: %.4f\n", matchingItem.EarlierPIQty)
			fmt.Printf("      Earlier PI Value: %.4f\n", matchingItem.EarlierPIValue)
		}

		newPI := models.PIData{
			FabricID: &fabric.ID,
			USNValue: fabric.Usn,
			PIID:     piid,
			BaseModel: models.BaseModel{
				UserId: centralPI.UserId,
			},
			PINumber:         centralPI.PINumber,
			PIType:           centralPI.PIType,
			SupplierName:     centralPI.SupplierName,
			PISimilarity:     centralPI.PISimilarity,
			AllPIQty:         centralPI.AllPIQty,
			AllPiValue:       centralPI.AllPiValue,
			Currency:         centralPI.Currency,
			ReceiveDate:      centralPI.ReceiveDate,
			SubmitDate:       centralPI.SubmitDate,
			ImagePaths:       centralPI.ImagePaths,
			Term:             centralPI.Term,
			Status:           centralPI.Status,
			UserName:         centralPI.UserName,
			UserRole:         centralPI.UserRole,
			MerchantUserName: centralPI.MerchantUserName,
			AuditUserName:    centralPI.AuditUserName,
			OrderNo:          centralPI.OrderNo,
			USN:              centralPI.USN,
			UM:               centralPI.UM,
			ApprovedPrice:    centralPI.ApprovedPrice,
			AssociatedItems:  centralPI.AssociatedItems,
			PiSubComment:     centralPI.PiSubComment,
			SubImagePaths:    centralPI.SubImagePaths,
		}

		fmt.Printf("   💾 Creating PI record...\n")
		if err := tx.Create(&newPI).Error; err != nil {
			if strings.Contains(err.Error(), "duplicate key") ||
				strings.Contains(err.Error(), "UNIQUE constraint") ||
				strings.Contains(err.Error(), "idx_pi_fabric") {
				fmt.Printf("   ❌ Duplicate key error: %v\n", err)
				return false, fmt.Errorf("PI '%s' already exists for this fabric (USN: %s). Cannot add the same PI twice.",
					centralPI.PINumber, usn)
			}
			fmt.Printf("   ❌ Failed to create PI: %v\n", err)
			return false, fmt.Errorf("failed to create PI link: %w", err)
		}

		fabric.Status = newStatus

		if err := tx.Session(&gorm.Session{FullSaveAssociations: false}).
			Select("*").Save(fabric).Error; err != nil {
			fmt.Printf("   ❌ Failed to save fabric: %v\n", err)
			return false, fmt.Errorf("failed to update fabric: %w", err)
		}

		metadata.ProductID = fmt.Sprintf("%d", productID)
		if err := LogUpdateInternal("fabric", fmt.Sprintf("%d", fabric.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log fabric update: %v", err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", newPI.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI data creation: %v", err)
		}

		updated = true
		fmt.Printf("   ✅ Fabric '%s' (ID: %d, USN: %s) linked to PIID: %d\n",
			fabric.FabricName, fabric.ID, fabric.Usn, piid)
	}

	if updated {
		var product models.Product
		if err := tx.First(&product, productID).Error; err == nil {
			product.Status = productStatus
			if err := tx.Save(&product).Error; err != nil {
				fmt.Printf("⚠️ Warning: Failed to update product status: %v\n", err)
			} else {
				metadata.ProductID = fmt.Sprintf("%d", product.ID)
				if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
					log.Printf("⚠️ Failed to log product update: %v", err)
				}
				fmt.Printf("   ✅ Updated Product ID %d status to: %s\n", productID, productStatus)
			}
		}
	}

	return updated, nil
}

// updateTrimWithPI — FIX 2 + FIX 3 applied.
func updateTrimWithPI(
	tx *gorm.DB,
	productID int,
	itemName string,
	usn string,
	newStatus string,
	productStatus string,
	centralPI *models.PIData,
	assocMap map[string]*models.AssociateItem,
	piid uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	fmt.Printf("\n🔍 updateTrimWithPI called:\n")
	fmt.Printf("   Product ID: %d\n", productID)
	fmt.Printf("   Item Name: %s\n", itemName)
	fmt.Printf("   USN: %s\n", usn)

	normalizedItemName := strings.Join(strings.Fields(itemName), " ")
	normalizedUSN := strings.Join(strings.Fields(usn), " ")

	var trims []models.Trim
	if err := tx.Where(
		"product_id = ? AND regexp_replace(TRIM(item), '\\s+', ' ', 'g') = ? AND TRIM(usn) = ?",
		productID, normalizedItemName, normalizedUSN).
		Find(&trims).Error; err != nil {
		return false, fmt.Errorf("failed to find trims: %w", err)
	}

	fmt.Printf("🔍 Query result: Found %d trim(s)\n", len(trims))

	if len(trims) == 0 {
		fmt.Printf("   ❌ No trims found\n")
		return false, nil
	}

	updated := false

	for i := range trims {
		trim := &trims[i]

		fmt.Printf("\n   Processing Trim ID: %d\n", trim.ID)

		// Check if PI already exists
		var existingPI models.PIData
		err := tx.Where("trim_id = ? AND pi_number = ? AND usn_value = ? AND deleted_at IS NULL",
			trim.ID, centralPI.PINumber, usn).
			First(&existingPI).Error

		if err == nil {
			fmt.Printf("   ⚠️ PI '%s' already exists for Trim ID %d\n", centralPI.PINumber, trim.ID)
			return false, fmt.Errorf("PI '%s' already submitted for this item (Trim: %s, USN: %s)",
				centralPI.PINumber, trim.Item, usn)
		}

		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PI: %w", err)
		}

		// FIX 3: O(1) map lookup
		var matchingItem *models.AssociateItem
		var product models.Product
		if err := tx.First(&product, trim.ProductID).Error; err == nil {
			key := fmt.Sprintf("%s_%s", strings.TrimSpace(product.OrderNo), strings.TrimSpace(trim.Usn))
			matchingItem = assocMap[key]
			if matchingItem != nil {
				fmt.Printf("   ✅ MATCH FOUND via map key: %s\n", key)
			} else {
				fmt.Printf("   ⚠️ No match for key: %s\n", key)
			}
		}

		if matchingItem != nil {
			trim.PiItem = matchingItem.ItemNameAsPerPI
			trim.TotalPiPriceArr = appendPIValueEntry(trim.TotalPiPriceArr, centralPI.PINumber, matchingItem.PIPrice)
			trim.TotalPiQtyArr = appendPIValueEntry(trim.TotalPiQtyArr, centralPI.PINumber, matchingItem.PIQty)
			trim.TotalPiValueArr = appendPIValueEntry(trim.TotalPiValueArr, centralPI.PINumber, matchingItem.PIValue)

			trim.TotalPiPrice = sumPIValueEntries(trim.TotalPiPriceArr)
			trim.TotalPiQty = sumPIValueEntries(trim.TotalPiQtyArr)
			trim.TotalPiValue = sumPIValueEntries(trim.TotalPiValueArr)

			// FIX 2: Use snapshot values from associatedItems, not +=PIQty
			trim.EarlierPiQty = matchingItem.EarlierPIQty
			trim.EarlierPiValue = matchingItem.EarlierPIValue

			trim.TotalMultiPiValue += matchingItem.PIValue
			trim.TotalAllowedQty = matchingItem.TotalAllowedQtyWithUM
			trim.ExcessShort = matchingItem.ExcessShort
			trim.ExcessShortValue = matchingItem.ExcessShortvalue
		}

		newPI := models.PIData{
			TrimID:   &trim.ID,
			USNValue: trim.Usn,
			PIID:     piid,
			BaseModel: models.BaseModel{
				UserId: centralPI.UserId,
			},
			PINumber:         centralPI.PINumber,
			PIType:           centralPI.PIType,
			SupplierName:     centralPI.SupplierName,
			PISimilarity:     centralPI.PISimilarity,
			AllPIQty:         centralPI.AllPIQty,
			AllPiValue:       centralPI.AllPiValue,
			Currency:         centralPI.Currency,
			ReceiveDate:      centralPI.ReceiveDate,
			SubmitDate:       centralPI.SubmitDate,
			ImagePaths:       centralPI.ImagePaths,
			Term:             centralPI.Term,
			Status:           centralPI.Status,
			UserName:         centralPI.UserName,
			UserRole:         centralPI.UserRole,
			MerchantUserName: centralPI.MerchantUserName,
			AuditUserName:    centralPI.AuditUserName,
			OrderNo:          centralPI.OrderNo,
			USN:              centralPI.USN,
			UM:               centralPI.UM,
			ApprovedPrice:    centralPI.ApprovedPrice,
			AssociatedItems:  centralPI.AssociatedItems,
			PiSubComment:     centralPI.PiSubComment,
			SubImagePaths:    centralPI.SubImagePaths,
		}

		if err := tx.Create(&newPI).Error; err != nil {
			if strings.Contains(err.Error(), "duplicate key") ||
				strings.Contains(err.Error(), "UNIQUE constraint") ||
				strings.Contains(err.Error(), "idx_pi_trim") {
				return false, fmt.Errorf("PI '%s' already exists for this trim (USN: %s)",
					centralPI.PINumber, usn)
			}
			return false, fmt.Errorf("failed to create PI link: %w", err)
		}

		trim.Status = newStatus

		fmt.Printf("   📊 VALUES BEFORE SAVE:\n")
		fmt.Printf("      trim.ID: %d\n", trim.ID)
		fmt.Printf("      trim.EarlierPiQty: %.4f\n", trim.EarlierPiQty)
		fmt.Printf("      trim.EarlierPiValue: %.4f\n", trim.EarlierPiValue)

		if err := tx.Model(trim).Updates(map[string]interface{}{
			"status":               newStatus,
			"pi_item":              trim.PiItem,
			"total_pi_price_arr":   trim.TotalPiPriceArr,
			"total_pi_qty_arr":     trim.TotalPiQtyArr,
			"total_pi_value_arr":   trim.TotalPiValueArr,
			"total_pi_price":       trim.TotalPiPrice,
			"total_pi_qty":         trim.TotalPiQty,
			"total_pi_value":       trim.TotalPiValue,
			"earlier_pi_qty":       trim.EarlierPiQty,
			"earlier_pi_value":     trim.EarlierPiValue,
			"total_multi_pi_value": trim.TotalMultiPiValue,
			"total_allowed_qty":    trim.TotalAllowedQty,
			"excess_short":         trim.ExcessShort,
			"excess_short_value":   trim.ExcessShortValue,
		}).Error; err != nil {
			return false, fmt.Errorf("failed to update trim: %w", err)
		}

		var verifyTrim models.Trim
		tx.First(&verifyTrim, trim.ID)
		fmt.Printf("   📊 DB VALUES AFTER SAVE:\n")
		fmt.Printf("      earlier_pi_qty in DB: %.4f\n", verifyTrim.EarlierPiQty)
		fmt.Printf("      earlier_pi_value in DB: %.4f\n", verifyTrim.EarlierPiValue)

		metadata.ProductID = fmt.Sprintf("%d", productID)
		if err := LogUpdateInternal("trim", fmt.Sprintf("%d", trim.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log trim update: %v", err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", newPI.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI data creation: %v", err)
		}

		updated = true
		fmt.Printf("   ✅ Trim '%s' (ID: %d, USN: %s) linked to PIID: %d\n",
			trim.Item, trim.ID, trim.Usn, piid)
	}

	if updated {
		var product models.Product
		if err := tx.First(&product, productID).Error; err == nil {
			product.Status = productStatus
			if err := tx.Save(&product).Error; err != nil {
				fmt.Printf("⚠️ Warning: Failed to update product status: %v\n", err)
			} else {
				metadata.ProductID = fmt.Sprintf("%d", product.ID)
				if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
					log.Printf("⚠️ Failed to log product update: %v", err)
				}
				fmt.Printf("   ✅ Updated Product ID %d status to: %s\n", productID, productStatus)
			}
		}
	}

	return updated, nil
}

// updatePackingWithPI — FIX 2 + FIX 3 applied.
func updatePackingWithPI(
	tx *gorm.DB,
	productID int,
	itemName string,
	usn string,
	newStatus string,
	productStatus string,
	centralPI *models.PIData,
	assocMap map[string]*models.AssociateItem,
	piid uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	normalizedItemName := strings.Join(strings.Fields(itemName), " ")
	normalizedUSN := strings.Join(strings.Fields(usn), " ")

	var packings []models.Packing
	if err := tx.Where(
		"product_id = ? AND regexp_replace(TRIM(item), '\\s+', ' ', 'g') = ? AND TRIM(usn) = ?",
		productID, normalizedItemName, normalizedUSN).
		Find(&packings).Error; err != nil {
		return false, fmt.Errorf("failed to find packing: %w", err)
	}

	if len(packings) == 0 {
		return false, nil
	}

	updated := false

	for i := range packings {
		packing := &packings[i]

		// Check duplicate
		var existingPI models.PIData
		err := tx.Where("packing_id = ? AND pi_number = ? AND usn_value = ? AND deleted_at IS NULL",
			packing.ID, centralPI.PINumber, usn).
			First(&existingPI).Error

		if err == nil {
			return false, fmt.Errorf("PI '%s' already submitted for this item (Packing: %s, USN: %s)",
				centralPI.PINumber, packing.Item, usn)
		}

		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PI: %w", err)
		}

		// FIX 3: O(1) map lookup
		var matchingItem *models.AssociateItem
		var product models.Product
		if err := tx.First(&product, packing.ProductID).Error; err == nil {
			key := fmt.Sprintf("%s_%s", strings.TrimSpace(product.OrderNo), strings.TrimSpace(packing.Usn))
			matchingItem = assocMap[key]
			if matchingItem != nil {
				fmt.Printf("   ✅ Packing match found via map key: %s\n", key)
			} else {
				fmt.Printf("   ⚠️ No packing match for key: %s\n", key)
			}
		}

		if matchingItem != nil {
			packing.PiItem = matchingItem.ItemNameAsPerPI
			packing.TotalPiPriceArr = appendPIValueEntry(packing.TotalPiPriceArr, centralPI.PINumber, matchingItem.PIPrice)
			packing.TotalPiQtyArr = appendPIValueEntry(packing.TotalPiQtyArr, centralPI.PINumber, matchingItem.PIQty)
			packing.TotalPiValueArr = appendPIValueEntry(packing.TotalPiValueArr, centralPI.PINumber, matchingItem.PIValue)

			packing.TotalPiPrice = sumPIValueEntries(packing.TotalPiPriceArr)
			packing.TotalPiQty = sumPIValueEntries(packing.TotalPiQtyArr)
			packing.TotalPiValue = sumPIValueEntries(packing.TotalPiValueArr)

			// FIX 2: Use snapshot values from associatedItems, not +=PIQty
			packing.EarlierPiQty = matchingItem.EarlierPIQty
			packing.EarlierPiValue = matchingItem.EarlierPIValue

			packing.TotalMultiPiValue += matchingItem.PIValue
			packing.TotalAllowedQty = matchingItem.TotalAllowedQtyWithUM
			packing.ExcessShort = matchingItem.ExcessShort
			packing.ExcessShortValue = matchingItem.ExcessShortvalue
		}

		newPI := models.PIData{
			PackingID: &packing.ID,
			USNValue:  packing.Usn,
			PIID:      piid,
			BaseModel: models.BaseModel{
				UserId: centralPI.UserId,
			},
			PINumber:         centralPI.PINumber,
			PIType:           centralPI.PIType,
			SupplierName:     centralPI.SupplierName,
			PISimilarity:     centralPI.PISimilarity,
			AllPIQty:         centralPI.AllPIQty,
			AllPiValue:       centralPI.AllPiValue,
			Currency:         centralPI.Currency,
			ReceiveDate:      centralPI.ReceiveDate,
			SubmitDate:       centralPI.SubmitDate,
			ImagePaths:       centralPI.ImagePaths,
			Term:             centralPI.Term,
			Status:           centralPI.Status,
			UserName:         centralPI.UserName,
			UserRole:         centralPI.UserRole,
			MerchantUserName: centralPI.MerchantUserName,
			AuditUserName:    centralPI.AuditUserName,
			OrderNo:          centralPI.OrderNo,
			USN:              centralPI.USN,
			UM:               centralPI.UM,
			ApprovedPrice:    centralPI.ApprovedPrice,
			AssociatedItems:  centralPI.AssociatedItems,
			PiSubComment:     centralPI.PiSubComment,
			SubImagePaths:    centralPI.SubImagePaths,
		}

		if err := tx.Create(&newPI).Error; err != nil {
			if strings.Contains(err.Error(), "duplicate key") ||
				strings.Contains(err.Error(), "idx_pi_packing") {
				return false, fmt.Errorf("PI '%s' already exists for this packing (USN: %s)",
					centralPI.PINumber, usn)
			}
			return false, fmt.Errorf("failed to create PI link: %w", err)
		}

		packing.Status = newStatus

		if err := tx.Session(&gorm.Session{FullSaveAssociations: false}).
			Select("*").Save(packing).Error; err != nil {
			return false, fmt.Errorf("failed to update packing: %w", err)
		}

		metadata.ProductID = fmt.Sprintf("%d", productID)
		if err := LogUpdateInternal("packing", fmt.Sprintf("%d", packing.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log packing update: %v", err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", newPI.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI data creation: %v", err)
		}

		updated = true
		fmt.Printf("   ✅ Packing '%s' (ID: %d, USN: %s) linked to PIID: %d\n",
			packing.Item, packing.ID, packing.Usn, piid)
	}

	if updated {
		var product models.Product
		if err := tx.First(&product, productID).Error; err == nil {
			product.Status = productStatus
			if err := tx.Save(&product).Error; err != nil {
				fmt.Printf("⚠️ Warning: Failed to update product status: %v\n", err)
			} else {
				metadata.ProductID = fmt.Sprintf("%d", product.ID)
				if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
					log.Printf("⚠️ Failed to log product update: %v", err)
				}
				fmt.Printf("   ✅ Updated Product ID %d status to: %s\n", productID, productStatus)
			}
		}
	}

	return updated, nil
}

// updateMisWithPI — FIX 2 + FIX 3 applied.
func updateMisWithPI(
	tx *gorm.DB,
	productID int,
	itemName string,
	usn string,
	newStatus string,
	productStatus string,
	centralPI *models.PIData,
	assocMap map[string]*models.AssociateItem,
	piid uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	normalizedItemName := strings.Join(strings.Fields(itemName), " ")
	normalizedUSN := strings.Join(strings.Fields(usn), " ")

	var misList []models.Mis
	if err := tx.Where(
		"product_id = ? AND regexp_replace(TRIM(item_type), '\\s+', ' ', 'g') = ? AND TRIM(usn) = ?",
		productID, normalizedItemName, normalizedUSN).
		Find(&misList).Error; err != nil {
		return false, fmt.Errorf("failed to find mis: %w", err)
	}

	if len(misList) == 0 {
		return false, nil
	}

	updated := false

	for i := range misList {
		mis := &misList[i]

		// Check duplicate
		var existingPI models.PIData
		err := tx.Where("mis_id = ? AND pi_number = ? AND usn_value = ? AND deleted_at IS NULL",
			mis.ID, centralPI.PINumber, usn).
			First(&existingPI).Error

		if err == nil {
			return false, fmt.Errorf("PI '%s' already submitted for this item (Mis: %s, USN: %s)",
				centralPI.PINumber, mis.ItemType, usn)
		}

		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PI: %w", err)
		}

		// FIX 3: O(1) map lookup
		var matchingItem *models.AssociateItem
		var product models.Product
		if err := tx.First(&product, mis.ProductID).Error; err == nil {
			key := fmt.Sprintf("%s_%s", strings.TrimSpace(product.OrderNo), strings.TrimSpace(mis.Usn))
			matchingItem = assocMap[key]
			if matchingItem != nil {
				fmt.Printf("   ✅ MIS match found via map key: %s\n", key)
			} else {
				fmt.Printf("   ⚠️ No MIS match for key: %s\n", key)
			}
		}

		if matchingItem != nil {
			mis.PiItem = matchingItem.ItemNameAsPerPI
			mis.TotalPiPriceArr = appendPIValueEntry(mis.TotalPiPriceArr, centralPI.PINumber, matchingItem.PIPrice)
			mis.TotalPiQtyArr = appendPIValueEntry(mis.TotalPiQtyArr, centralPI.PINumber, matchingItem.PIQty)
			mis.TotalPiValueArr = appendPIValueEntry(mis.TotalPiValueArr, centralPI.PINumber, matchingItem.PIValue)

			mis.TotalPiPrice = sumPIValueEntries(mis.TotalPiPriceArr)
			mis.TotalPiQty = sumPIValueEntries(mis.TotalPiQtyArr)
			mis.TotalPiValue = sumPIValueEntries(mis.TotalPiValueArr)

			// FIX 2: Use snapshot values from associatedItems, not +=PIQty
			mis.EarlierPiQty = matchingItem.EarlierPIQty
			mis.EarlierPiValue = matchingItem.EarlierPIValue

			mis.TotalMultiPiValue += matchingItem.PIValue
			mis.TotalAllowedQty = matchingItem.TotalAllowedQtyWithUM
			mis.ExcessShort = matchingItem.ExcessShort
			mis.ExcessShortValue = matchingItem.ExcessShortvalue
		}

		newPI := models.PIData{
			MisID:    &mis.ID,
			USNValue: mis.Usn,
			PIID:     piid,
			BaseModel: models.BaseModel{
				UserId: centralPI.UserId,
			},
			PINumber:         centralPI.PINumber,
			PIType:           centralPI.PIType,
			SupplierName:     centralPI.SupplierName,
			PISimilarity:     centralPI.PISimilarity,
			AllPIQty:         centralPI.AllPIQty,
			AllPiValue:       centralPI.AllPiValue,
			Currency:         centralPI.Currency,
			ReceiveDate:      centralPI.ReceiveDate,
			SubmitDate:       centralPI.SubmitDate,
			ImagePaths:       centralPI.ImagePaths,
			Term:             centralPI.Term,
			Status:           centralPI.Status,
			UserName:         centralPI.UserName,
			UserRole:         centralPI.UserRole,
			MerchantUserName: centralPI.MerchantUserName,
			AuditUserName:    centralPI.AuditUserName,
			OrderNo:          centralPI.OrderNo,
			USN:              centralPI.USN,
			UM:               centralPI.UM,
			ApprovedPrice:    centralPI.ApprovedPrice,
			AssociatedItems:  centralPI.AssociatedItems,
			PiSubComment:     centralPI.PiSubComment,
			SubImagePaths:    centralPI.SubImagePaths,
		}

		if err := tx.Create(&newPI).Error; err != nil {
			if strings.Contains(err.Error(), "duplicate key") ||
				strings.Contains(err.Error(), "idx_pi_mis") {
				return false, fmt.Errorf("PI '%s' already exists for this mis (USN: %s)",
					centralPI.PINumber, usn)
			}
			return false, fmt.Errorf("failed to create PI link: %w", err)
		}

		mis.Status = newStatus

		if err := tx.Session(&gorm.Session{FullSaveAssociations: false}).
			Select("*").Save(mis).Error; err != nil {
			return false, fmt.Errorf("failed to update MIS: %w", err)
		}

		metadata.ProductID = fmt.Sprintf("%d", productID)
		if err := LogUpdateInternal("mis", fmt.Sprintf("%d", mis.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log mis update: %v", err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", newPI.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI data creation: %v", err)
		}

		updated = true
		fmt.Printf("   ✅ MIS '%s' (ID: %d, USN: %s) linked to PIID: %d\n",
			mis.ItemType, mis.ID, mis.Usn, piid)
	}

	if updated {
		var product models.Product
		if err := tx.First(&product, productID).Error; err == nil {
			product.Status = productStatus
			if err := tx.Save(&product).Error; err != nil {
				fmt.Printf("⚠️ Warning: Failed to update product status: %v\n", err)
			} else {
				metadata.ProductID = fmt.Sprintf("%d", product.ID)
				if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
					log.Printf("⚠️ Failed to log product update: %v", err)
				}
				fmt.Printf("   ✅ Updated Product ID %d status to: %s\n", productID, productStatus)
			}
		}
	}

	return updated, nil
}

// updateOtherWithPI — FIX 2 + FIX 3 applied.
func updateOtherWithPI(
	tx *gorm.DB,
	productID int,
	itemName string,
	usn string,
	newStatus string,
	productStatus string,
	centralPI *models.PIData,
	assocMap map[string]*models.AssociateItem,
	piid uint,
	metadata models.UpdateMetadata,
) (bool, error) {
	normalizedItemName := strings.Join(strings.Fields(itemName), " ")
	normalizedUSN := strings.Join(strings.Fields(usn), " ")

	var others []models.Other
	if err := tx.Where(
		"product_id = ? AND regexp_replace(TRIM(item), '\\s+', ' ', 'g') = ? AND TRIM(usn) = ?",
		productID, normalizedItemName, normalizedUSN).
		Find(&others).Error; err != nil {
		return false, fmt.Errorf("failed to find other: %w", err)
	}

	if len(others) == 0 {
		return false, nil
	}

	updated := false

	for i := range others {
		other := &others[i]

		// Check duplicate
		var existingPI models.PIData
		err := tx.Where("other_id = ? AND pi_number = ? AND usn_value = ? AND deleted_at IS NULL",
			other.ID, centralPI.PINumber, usn).
			First(&existingPI).Error

		if err == nil {
			return false, fmt.Errorf("PI '%s' already submitted for this item (Other: %s, USN: %s)",
				centralPI.PINumber, other.ItemType, usn)
		}

		if err != gorm.ErrRecordNotFound {
			return false, fmt.Errorf("failed to check existing PI: %w", err)
		}

		// FIX 3: O(1) map lookup
		var matchingItem *models.AssociateItem
		var product models.Product
		if err := tx.First(&product, other.ProductID).Error; err == nil {
			key := fmt.Sprintf("%s_%s", strings.TrimSpace(product.OrderNo), strings.TrimSpace(other.Usn))
			matchingItem = assocMap[key]
			if matchingItem != nil {
				fmt.Printf("   ✅ Other match found via map key: %s\n", key)
			} else {
				fmt.Printf("   ⚠️ No Other match for key: %s\n", key)
			}
		}

		if matchingItem != nil {
			other.PiItem = matchingItem.ItemNameAsPerPI
			other.TotalPiPriceArr = appendPIValueEntry(other.TotalPiPriceArr, centralPI.PINumber, matchingItem.PIPrice)
			other.TotalPiQtyArr = appendPIValueEntry(other.TotalPiQtyArr, centralPI.PINumber, matchingItem.PIQty)
			other.TotalPiValueArr = appendPIValueEntry(other.TotalPiValueArr, centralPI.PINumber, matchingItem.PIValue)

			other.TotalPiPrice = sumPIValueEntries(other.TotalPiPriceArr)
			other.TotalPiQty = sumPIValueEntries(other.TotalPiQtyArr)
			other.TotalPiValue = sumPIValueEntries(other.TotalPiValueArr)

			// FIX 2: Use snapshot values from associatedItems, not +=PIQty
			other.EarlierPiQty = matchingItem.EarlierPIQty
			other.EarlierPiValue = matchingItem.EarlierPIValue

			other.TotalMultiPiValue += matchingItem.PIValue
			other.TotalAllowedQty = matchingItem.TotalAllowedQtyWithUM
			other.ExcessShort = matchingItem.ExcessShort
			other.ExcessShortValue = matchingItem.ExcessShortvalue
		}

		newPI := models.PIData{
			OtherID:  &other.ID,
			USNValue: other.Usn,
			PIID:     piid,
			BaseModel: models.BaseModel{
				UserId: centralPI.UserId,
			},
			PINumber:         centralPI.PINumber,
			PIType:           centralPI.PIType,
			SupplierName:     centralPI.SupplierName,
			PISimilarity:     centralPI.PISimilarity,
			AllPIQty:         centralPI.AllPIQty,
			AllPiValue:       centralPI.AllPiValue,
			Currency:         centralPI.Currency,
			ReceiveDate:      centralPI.ReceiveDate,
			SubmitDate:       centralPI.SubmitDate,
			ImagePaths:       centralPI.ImagePaths,
			Term:             centralPI.Term,
			Status:           centralPI.Status,
			UserName:         centralPI.UserName,
			UserRole:         centralPI.UserRole,
			MerchantUserName: centralPI.MerchantUserName,
			AuditUserName:    centralPI.AuditUserName,
			OrderNo:          centralPI.OrderNo,
			USN:              centralPI.USN,
			UM:               centralPI.UM,
			ApprovedPrice:    centralPI.ApprovedPrice,
			AssociatedItems:  centralPI.AssociatedItems,
			PiSubComment:     centralPI.PiSubComment,
			SubImagePaths:    centralPI.SubImagePaths,
		}

		if err := tx.Create(&newPI).Error; err != nil {
			if strings.Contains(err.Error(), "duplicate key") ||
				strings.Contains(err.Error(), "idx_pi_other") {
				return false, fmt.Errorf("PI '%s' already exists for this other (USN: %s)",
					centralPI.PINumber, usn)
			}
			return false, fmt.Errorf("failed to create PI link: %w", err)
		}

		other.Status = newStatus

		if err := tx.Session(&gorm.Session{FullSaveAssociations: false}).
			Select("*").Save(other).Error; err != nil {
			return false, fmt.Errorf("failed to update Other: %w", err)
		}

		metadata.ProductID = fmt.Sprintf("%d", productID)
		if err := LogUpdateInternal("other", fmt.Sprintf("%d", other.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log other update: %v", err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", newPI.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI data creation: %v", err)
		}

		updated = true
		fmt.Printf("   ✅ Other '%s' (ID: %d, USN: %s) linked to PIID: %d\n",
			other.ItemType, other.ID, other.Usn, piid)
	}

	if updated {
		var product models.Product
		if err := tx.First(&product, productID).Error; err == nil {
			product.Status = productStatus
			if err := tx.Save(&product).Error; err != nil {
				fmt.Printf("⚠️ Warning: Failed to update product status: %v\n", err)
			} else {
				metadata.ProductID = fmt.Sprintf("%d", product.ID)
				if err := LogUpdateInternal("product", fmt.Sprintf("%d", product.ID), metadata); err != nil {
					log.Printf("⚠️ Failed to log product update: %v", err)
				}
				fmt.Printf("   ✅ Updated Product ID %d status to: %s\n", productID, productStatus)
			}
		}
	}

	return updated, nil
}

// Helper functions

func extractItemName(fullItemName string) string {
	original := fullItemName
	fullItemName = strings.TrimSpace(fullItemName)
	fullItemName = strings.Join(strings.Fields(fullItemName), " ")

	if strings.Contains(fullItemName, " - ") {
		parts := strings.Split(fullItemName, " - ")
		result := strings.TrimSpace(parts[0])
		result = strings.Join(strings.Fields(result), " ")

		fmt.Printf("      🔧 extractItemName:\n")
		fmt.Printf("         Original Input: '%s' (len=%d)\n", original, len(original))
		fmt.Printf("         Final Output: '%s' (len=%d)\n", result, len(result))

		return result
	}

	result := strings.TrimSpace(fullItemName)
	result = strings.Join(strings.Fields(result), " ")

	fmt.Printf("      🔧 extractItemName (no extraction needed):\n")
	fmt.Printf("         Input: '%s' (len=%d)\n", original, len(original))
	fmt.Printf("         Output: '%s' (len=%d)\n", result, len(result))

	return normalizeWhitespace(result)
}

func normalizeCategoryName(category string) string {
	original := category
	category = strings.ToLower(strings.TrimSpace(category))

	var normalized string
	switch category {
	case "fabrics":
		normalized = "fabric"
	case "trims", "stitching trim":
		normalized = "trim"
	case "packings":
		normalized = "packing"
	case "subcontracting":
		normalized = "mis"
	case "other charge", "others":
		normalized = "other"
	default:
		normalized = category
	}

	if original != normalized {
		fmt.Printf("      🔧 normalizeCategoryName: '%s' → '%s'\n", original, normalized)
	}

	return normalized
}

func orderMatches(productOrderNo string, selectedOrders []string) bool {
	for _, selected := range selectedOrders {
		if strings.EqualFold(strings.TrimSpace(productOrderNo), strings.TrimSpace(selected)) {
			return true
		}
	}
	return false
}

// GetAllPIData fetches all PI records for a specific PI id
func GetAllPIData(c *gin.Context) {
	piId := c.Param("piId")

	if piId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PI ID is required"})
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
	query := config.DB.Where("pi_id = ?", piId)
	userIdsParam := c.Query("user_ids")

	if role == "Head of Merchant" && userIdsParam != "" {
		userIDs := strings.Split(userIdsParam, ",")
		query = query.Where("user_id IN ?", userIDs)
		log.Printf("🔵 Filtering PI data for Head of Merchant with user_ids: %v", userIDs)
	} else if role == "Merchandiser" {
		query = query.Where("user_id = ?", userUUID)
		log.Printf("🔵 Filtering PI data for Merchandiser: %s", userUUID)
	} else if role == "Head of Merchant" && userIdsParam == "" {
		log.Printf("⚠️ Head of Merchant with no user_ids — returning empty")
		c.JSON(http.StatusOK, gin.H{
			"message": "No merchandisers selected",
			"count":   0,
			"data":    []models.PIData{},
		})
		return
	}

	if err := query.Find(&piData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PI data",
			"details": err.Error(),
		})
		return
	}

	if len(piData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{
			"error":   "No PI data found",
			"message": "No records found for the given PI ID",
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "PI data fetched successfully",
		"count":   len(piData),
		"data":    piData,
	})
}

func GetPIList(c *gin.Context) {
	type PIListItem struct {
		PINumber        string         `json:"piNumber"`
		PIID            uint           `json:"piId"`
		SupplierName    string         `json:"supplierName"`
		PIType          string         `json:"piType"`
		PISimilarity    string         `json:"piSimilarity"`
		UM              string         `json:"um"`
		ReceiveDate     string         `json:"receiveDate"`
		PIQty           float64        `json:"allPiQty"`
		Currency        string         `json:"currency"`
		Value           float64        `json:"allPiValue"`
		SubmitDate      string         `json:"submitDate"`
		ApproveDate     string         `json:"approveDate"`
		Status          string         `json:"status"`
		PIComment       string         `json:"piComment"`
		OrderNo         datatypes.JSON `json:"orderNo"`
		USN             datatypes.JSON `json:"usn"`
		AssociatedItems datatypes.JSON `json:"associatedItems"`
		ItemCount       int            `json:"itemCount"`
		Buyer           string         `json:"buyer"`
		Style           string         `json:"style"`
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
			"data":    []PIListItem{},
		})
		return
	}

	if err := query.Find(&piData).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PI data",
			"details": err.Error(),
		})
		return
	}

	piMap := make(map[uint]*PIListItem)
	orderNoSetMap := make(map[uint]map[string]bool)
	usnSetMap := make(map[uint]map[string]bool)
	assocItemsMap := make(map[uint][]map[string]interface{})
	assocSeenMap := make(map[uint]map[string]bool)

	for _, pi := range piData {
		if _, exists := piMap[pi.PIID]; !exists {
			piMap[pi.PIID] = &PIListItem{
				PINumber:     pi.PINumber,
				PIID:         pi.PIID,
				SupplierName: pi.SupplierName,
				PIType:       pi.PIType,
				PISimilarity: pi.PISimilarity,
				UM:           pi.UM,
				ReceiveDate:  pi.ReceiveDate,
				PIQty:        0,
				Currency:     pi.Currency,
				Value:        0,
				SubmitDate:   pi.SubmitDate,
				ApproveDate:  pi.ApproveDate,
				Status:       pi.Status,
				PIComment:    pi.PIComment,
				ItemCount:    0,
			}
			orderNoSetMap[pi.PIID] = map[string]bool{}
			usnSetMap[pi.PIID] = map[string]bool{}
			assocItemsMap[pi.PIID] = []map[string]interface{}{}
			assocSeenMap[pi.PIID] = map[string]bool{}
		}

		piMap[pi.PIID].Value += pi.AllPiValue
		piMap[pi.PIID].PIQty += pi.AllPIQty
		piMap[pi.PIID].ItemCount++

		var orderNos []string
		if len(pi.OrderNo) > 0 {
			_ = json.Unmarshal(pi.OrderNo, &orderNos)
			for _, o := range orderNos {
				o = strings.TrimSpace(o)
				if o != "" {
					orderNoSetMap[pi.PIID][o] = true
				}
			}
		}

		var usns []string
		if len(pi.USN) > 0 {
			_ = json.Unmarshal(pi.USN, &usns)
			for _, u := range usns {
				u = strings.TrimSpace(u)
				if u != "" {
					usnSetMap[pi.PIID][u] = true
				}
			}
		}

		var assocItems []map[string]interface{}
		if len(pi.AssociatedItems) > 0 {
			_ = json.Unmarshal(pi.AssociatedItems, &assocItems)
			for _, item := range assocItems {
				keyBytes, _ := json.Marshal(item)
				key := string(keyBytes)
				if !assocSeenMap[pi.PIID][key] {
					assocSeenMap[pi.PIID][key] = true
					assocItemsMap[pi.PIID] = append(assocItemsMap[pi.PIID], item)
				}
			}
		}
	}

	csNumRe := regexp.MustCompile(`G(\d+)`)
	productIDSet := map[uint]bool{}
	for _, items := range assocItemsMap {
		for _, item := range items {
			csNum, _ := item["csNumber"].(string)
			if m := csNumRe.FindStringSubmatch(csNum); len(m) >= 2 {
				if id, err := strconv.ParseUint(m[1], 10, 64); err == nil {
					productIDSet[uint(id)] = true
				}
			}
		}
	}

	type productBuyerStyle struct {
		ID    uint
		Buyer string
		Style string
	}
	productInfoMap := map[uint]productBuyerStyle{}
	if len(productIDSet) > 0 {
		productIDs := make([]uint, 0, len(productIDSet))
		for id := range productIDSet {
			productIDs = append(productIDs, id)
		}
		var rows []productBuyerStyle
		config.DB.Table("products").Select("id, buyer, style").Where("id IN ?", productIDs).Scan(&rows)
		for _, r := range rows {
			productInfoMap[r.ID] = r
		}
	}

	piList := make([]PIListItem, 0, len(piMap))

	for piid, item := range piMap {
		orderNos := make([]string, 0, len(orderNoSetMap[piid]))
		for o := range orderNoSetMap[piid] {
			orderNos = append(orderNos, o)
		}
		sort.Strings(orderNos)
		orderNoJSON, _ := json.Marshal(orderNos)
		item.OrderNo = datatypes.JSON(orderNoJSON)

		usns := make([]string, 0, len(usnSetMap[piid]))
		for u := range usnSetMap[piid] {
			usns = append(usns, u)
		}
		sort.Strings(usns)
		usnJSON, _ := json.Marshal(usns)
		item.USN = datatypes.JSON(usnJSON)

		assocJSON, _ := json.Marshal(assocItemsMap[piid])
		item.AssociatedItems = datatypes.JSON(assocJSON)

		buyerSet := map[string]bool{}
		styleSet := map[string]bool{}
		for _, assocItem := range assocItemsMap[piid] {
			csNum, _ := assocItem["csNumber"].(string)
			if m := csNumRe.FindStringSubmatch(csNum); len(m) >= 2 {
				if id, err := strconv.ParseUint(m[1], 10, 64); err == nil {
					if pInfo, ok := productInfoMap[uint(id)]; ok {
						if pInfo.Buyer != "" {
							buyerSet[pInfo.Buyer] = true
						}
						if pInfo.Style != "" {
							styleSet[pInfo.Style] = true
						}
					}
				}
			}
		}

		buyers := make([]string, 0, len(buyerSet))
		for b := range buyerSet {
			buyers = append(buyers, b)
		}
		sort.Strings(buyers)
		item.Buyer = strings.Join(buyers, ", ")

		styles := make([]string, 0, len(styleSet))
		for s := range styleSet {
			styles = append(styles, s)
		}
		sort.Strings(styles)
		item.Style = strings.Join(styles, ", ")

		piList = append(piList, *item)
	}

	sort.Slice(piList, func(i, j int) bool {
		return piList[i].SubmitDate > piList[j].SubmitDate
	})

	c.JSON(http.StatusOK, gin.H{
		"message": "PI list fetched successfully",
		"count":   len(piList),
		"data":    piList,
	})
}