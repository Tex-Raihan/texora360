package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// DeletePIItem soft-deletes one associated item from a PI.
// Route: DELETE /pi/:piId/item
// Body:  { "usn": "T615-0U5I0D", "pi_number": "PI-2024-001" }
func DeletePIItem(c *gin.Context) {
	piId := c.Param("piId")

	var req struct {
		USN      string `json:"usn"`
		PINumber string `json:"pi_number"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.USN == "" || req.PINumber == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "usn and pi_number are required"})
		return
	}

	fmt.Printf("\n========== DELETE PI ITEM ==========\n")
	fmt.Printf("PI ID: %s  |  PI Number: %s  |  USN: %s\n", piId, req.PINumber, req.USN)

	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}
	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
			fmt.Printf("❌ PANIC: %v\n", r)
		}
	}()

	// ── 1. Find PIData by the triple: pi_id + pi_number + usn_value ──────────
	var piRecord models.PIData
	if err := tx.Where("pi_id = ? AND pi_number = ? AND usn_value = ?",
		piId, req.PINumber, req.USN).First(&piRecord).Error; err != nil {
		tx.Rollback()
		if err == gorm.ErrRecordNotFound {
			c.JSON(http.StatusNotFound, gin.H{
				"error":     "No PI record found matching pi_id + pi_number + usn",
				"pi_id":     piId,
				"pi_number": req.PINumber,
				"usn":       req.USN,
			})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	fmt.Printf("✅ Found PIData record ID: %d  PI Number: %s\n", piRecord.ID, piRecord.PINumber)

	// ── 2. Revert item values — category detected from whichever FK is set ───
	affectedProducts := make(map[uint]bool)
	var revertErr error
	var reverted bool

	switch {
	case piRecord.FabricID != nil:
		fmt.Printf("🔧 Reverting Fabric ID: %d\n", *piRecord.FabricID)
		reverted, revertErr = revertFabricPI(tx, *piRecord.FabricID, req.PINumber, req.USN, &affectedProducts)
	case piRecord.TrimID != nil:
		fmt.Printf("🔧 Reverting Trim ID: %d\n", *piRecord.TrimID)
		reverted, revertErr = revertTrimPI(tx, *piRecord.TrimID, req.PINumber, req.USN, &affectedProducts)
	case piRecord.PackingID != nil:
		fmt.Printf("🔧 Reverting Packing ID: %d\n", *piRecord.PackingID)
		reverted, revertErr = revertPackingPI(tx, *piRecord.PackingID, req.PINumber, req.USN, &affectedProducts)
	case piRecord.MisID != nil:
		fmt.Printf("🔧 Reverting Mis ID: %d\n", *piRecord.MisID)
		reverted, revertErr = revertMisPI(tx, *piRecord.MisID, req.PINumber, req.USN, &affectedProducts)
	case piRecord.OtherID != nil:
		fmt.Printf("🔧 Reverting Other ID: %d\n", *piRecord.OtherID)
		reverted, revertErr = revertOtherPI(tx, *piRecord.OtherID, req.PINumber, req.USN, &affectedProducts)
	default:
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "PI record has no associated item category"})
		return
	}

	if revertErr != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Revert failed: " + revertErr.Error()})
		return
	}
	if !reverted {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "Item record not found or already deleted"})
		return
	}

	// ── 3. Remove usn from associatedItems JSON on all sibling PI records ────
	if err := removeItemFromMultiPI(tx, piId, req.USN); err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to update PI associated items",
			"details": err.Error(),
		})
		return
	}

	// ── 4. Soft-delete the PIData record ──────────────────────────────────────
	if err := tx.Delete(&piRecord).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to delete PI record: " + err.Error()})
		return
	}

	// ── 5. Commit ─────────────────────────────────────────────────────────────
	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Commit failed: " + err.Error()})
		return
	}

	// ── 6. Update item status post-commit (non-fatal) ─────────────────────────
	if err := updateConnectedItemStatus(config.DB, &piRecord, "600_pq_fixing"); err != nil {
		fmt.Printf("⚠️ Status update failed for PI record %d: %v\n", piRecord.ID, err)
	}

	fmt.Printf("✅ Item (usn=%s) removed from PI %s (pi_id=%s)\n", req.USN, req.PINumber, piId)

	c.JSON(http.StatusOK, gin.H{
		"message":   "Item removed from PI successfully",
		"pi_id":     piId,
		"pi_number": req.PINumber,
		"usn":       req.USN,
	})
}

// removeItemFromMultiPI removes the matching usn from the associatedItems JSON on
// every PIData record that shares the same pi_id group. Each row stores the full
// list, so all siblings must be updated when one item is removed.
func removeItemFromMultiPI(tx *gorm.DB, piId string, usn string) error {
	var piRecords []models.PIData
	if err := tx.Where("pi_id = ?", piId).Find(&piRecords).Error; err != nil {
		return fmt.Errorf("failed to find PI records for pi_id %s: %w", piId, err)
	}

	for i := range piRecords {
		pi := &piRecords[i]

		var items []map[string]interface{}
		if pi.AssociatedItems != nil {
			if err := json.Unmarshal(pi.AssociatedItems, &items); err != nil {
				fmt.Printf("⚠️ Could not parse associatedItems for PIData ID %d: %v\n", pi.ID, err)
				continue
			}
		}

		filtered := make([]map[string]interface{}, 0, len(items))
		removed := false
		for _, item := range items {
			itemUSN, _ := item["usn"].(string)
			if itemUSN == usn {
				removed = true
				continue
			}
			filtered = append(filtered, item)
		}

		if !removed {
			fmt.Printf("⚠️ USN %s not found in associatedItems for PIData ID %d\n", usn, pi.ID)
		}

		updated, err := json.Marshal(filtered)
		if err != nil {
			return fmt.Errorf("failed to encode associatedItems for PIData ID %d: %w", pi.ID, err)
		}
		pi.AssociatedItems = datatypes.JSON(updated)
		recalcPITotals(pi, filtered)

		if err := tx.Save(pi).Error; err != nil {
			return fmt.Errorf("failed to save PIData ID %d: %w", pi.ID, err)
		}
	}

	return nil
}

// recalcPITotals sums piQty and piValue from the remaining items and writes them
// back to the PI header fields so AllPiQty / AllPiValue stay consistent.
func recalcPITotals(pi *models.PIData, items []map[string]interface{}) {
	var totalQty, totalValue float64
	for _, item := range items {
		totalQty += toFloat(item["piQty"])
		totalValue += toFloat(item["piValue"])
	}
	pi.AllPIQty = totalQty
	pi.AllPiValue = totalValue
}

func toFloat(v interface{}) float64 {
	switch val := v.(type) {
	case float64:
		return val
	case string:
		f, _ := strconv.ParseFloat(val, 64)
		return f
	}
	return 0
}

// DeletePI soft deletes a PI and reverts all associated item values
func DeletePI(c *gin.Context) {
	piId := c.Param("piId")

	fmt.Printf("\n========== DELETE PI CALLED ==========\n")
	fmt.Printf("PI ID to delete: %s\n", piId)

	if piId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PI ID is required"})
		return
	}

	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}

	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
			fmt.Printf("❌ PANIC: Transaction rolled back: %v\n", r)
		}
	}()

	var piRecords []models.PIData
	if err := tx.Where("pi_id = ?", piId).Find(&piRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PI records",
			"details": err.Error(),
		})
		return
	}

	if len(piRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No PI records found with the given PI ID"})
		return
	}

	fmt.Printf("Found %d PI records to delete\n", len(piRecords))

	deletedCount := 0
	var errors []string
	affectedProducts := make(map[uint]bool)

	for idx, piRecord := range piRecords {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("Processing PI Record [%d/%d]\n", idx+1, len(piRecords))
		fmt.Printf("PI Number: %s, USN: %s\n", piRecord.PINumber, piRecord.USNValue)

		var reverted bool
		var err error

		if piRecord.FabricID != nil {
			fmt.Printf("🔧 Reverting Fabric ID: %d\n", *piRecord.FabricID)
			reverted, err = revertFabricPI(tx, *piRecord.FabricID, piRecord.PINumber, piRecord.USNValue, &affectedProducts)
		} else if piRecord.TrimID != nil {
			fmt.Printf("🔧 Reverting Trim ID: %d\n", *piRecord.TrimID)
			reverted, err = revertTrimPI(tx, *piRecord.TrimID, piRecord.PINumber, piRecord.USNValue, &affectedProducts)
		} else if piRecord.PackingID != nil {
			fmt.Printf("🔧 Reverting Packing ID: %d\n", *piRecord.PackingID)
			reverted, err = revertPackingPI(tx, *piRecord.PackingID, piRecord.PINumber, piRecord.USNValue, &affectedProducts)
		} else if piRecord.MisID != nil {
			fmt.Printf("🔧 Reverting Mis ID: %d\n", *piRecord.MisID)
			reverted, err = revertMisPI(tx, *piRecord.MisID, piRecord.PINumber, piRecord.USNValue, &affectedProducts)
		} else if piRecord.OtherID != nil {
			fmt.Printf("🔧 Reverting Other ID: %d\n", *piRecord.OtherID)
			reverted, err = revertOtherPI(tx, *piRecord.OtherID, piRecord.PINumber, piRecord.USNValue, &affectedProducts)
		} else {
			errorMsg := fmt.Sprintf("PI record %d has no associated item category", piRecord.ID)
			fmt.Printf("⚠️ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		if err != nil {
			errorMsg := fmt.Sprintf("Failed to revert PI record %d: %s", piRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		if !reverted {
			errorMsg := fmt.Sprintf("PI record %d: Item not found or already deleted", piRecord.ID)
			fmt.Printf("⚠️ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		if err := tx.Delete(&piRecord).Error; err != nil {
			errorMsg := fmt.Sprintf("Failed to delete PI record %d: %s", piRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errorMsg)
			errors = append(errors, errorMsg)
			continue
		}

		deletedCount++
		fmt.Printf("✅ PI record %d soft deleted successfully\n", piRecord.ID)
	}

	fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
	fmt.Printf("📊 DELETION SUMMARY:\n")
	fmt.Printf("   Total Records: %d\n", len(piRecords))
	fmt.Printf("   Deleted: %d\n", deletedCount)
	fmt.Printf("   Failed: %d\n", len(errors))

	if deletedCount == 0 {
		tx.Rollback()
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "No PI records were deleted",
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

	fmt.Printf("✅ TRANSACTION COMMITTED - PI DELETED SUCCESSFULLY\n")

	for _, piRecord := range piRecords {
		if err := updateConnectedItemStatus(config.DB, &piRecord, "600_pq_fixing"); err != nil {
			fmt.Printf("⚠️ Failed to update item status for PI record %d: %v\n", piRecord.ID, err)
		}
	}

	response := gin.H{
		"message":       "PI deleted successfully",
		"pi_id":         piId,
		"deleted_count": deletedCount,
		"total_records": len(piRecords),
	}
	if len(errors) > 0 {
		response["warnings"] = errors
	}

	c.JSON(http.StatusOK, response)
}

// removePIValueEntry removes the entry matching piNumber from the JSON array.
// Returns the updated JSON and the value that was removed (for EarlierPi subtraction).
func removePIValueEntry(existing datatypes.JSON, piNumber string) (datatypes.JSON, float64) {
	var entries []models.PIValueEntry
	if existing != nil {
		_ = json.Unmarshal(existing, &entries)
	}

	var removedValue float64
	filtered := make([]models.PIValueEntry, 0, len(entries))
	for _, e := range entries {
		if e.PINumber == piNumber {
			removedValue = e.Value
		} else {
			filtered = append(filtered, e)
		}
	}

	result, _ := json.Marshal(filtered)
	return datatypes.JSON(result), removedValue
}

// ============================================================================
// REVERT FUNCTIONS — array-based, re-sum after removal
// ============================================================================

func revertFabricPI(
	tx *gorm.DB,
	fabricID uint,
	piNumber string,
	usn string,
	affectedProducts *map[uint]bool,
) (bool, error) {
	var fabric models.Fabric
	if err := tx.Where("id = ? AND usn = ?", fabricID, usn).First(&fabric).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find fabric: %w", err)
	}

	// Remove this PI's entry from each array and capture removed values
	var removedQty, removedPrice, removedValue float64
	fabric.TotalPiQtyArr, removedQty = removePIValueEntry(fabric.TotalPiQtyArr, piNumber)
	fabric.TotalPiPriceArr, removedPrice = removePIValueEntry(fabric.TotalPiPriceArr, piNumber)
	fabric.TotalPiValueArr, removedValue = removePIValueEntry(fabric.TotalPiValueArr, piNumber)

	// Re-sum from remaining array entries
	fabric.TotalPiQty = sumPIValueEntries(fabric.TotalPiQtyArr)
	fabric.TotalPiPrice = sumPIValueEntries(fabric.TotalPiPriceArr)
	fabric.TotalPiValue = sumPIValueEntries(fabric.TotalPiValueArr)
	fabric.TotalMultiPiValue = fabric.TotalPiValue

	// Subtract from cumulative earlier fields
	fabric.EarlierPiQty -= removedQty
	fabric.EarlierPiValue -= removedValue

	if fabric.EarlierPiQty < 0 {
		fabric.EarlierPiQty = 0
	}
	if fabric.EarlierPiValue < 0 {
		fabric.EarlierPiValue = 0
	}

	fmt.Printf("   ✅ Fabric revert — removed PI: %s\n", piNumber)
	fmt.Printf("      Removed Qty: %.4f, Price: %.4f, Value: %.4f\n", removedQty, removedPrice, removedValue)
	fmt.Printf("      New totals — Qty: %.4f, Price: %.4f, Value: %.4f\n",
		fabric.TotalPiQty, fabric.TotalPiPrice, fabric.TotalPiValue)

	if err := tx.Save(&fabric).Error; err != nil {
		return false, fmt.Errorf("failed to update fabric: %w", err)
	}

	(*affectedProducts)[fabric.ProductID] = true
	return true, nil
}

func revertTrimPI(
	tx *gorm.DB,
	trimID uint,
	piNumber string,
	usn string,
	affectedProducts *map[uint]bool,
) (bool, error) {
	var trim models.Trim
	if err := tx.Where("id = ? AND usn = ?", trimID, usn).First(&trim).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find trim: %w", err)
	}

	var removedQty, removedPrice, removedValue float64
	trim.TotalPiQtyArr, removedQty = removePIValueEntry(trim.TotalPiQtyArr, piNumber)
	trim.TotalPiPriceArr, removedPrice = removePIValueEntry(trim.TotalPiPriceArr, piNumber)
	trim.TotalPiValueArr, removedValue = removePIValueEntry(trim.TotalPiValueArr, piNumber)

	trim.TotalPiQty = sumPIValueEntries(trim.TotalPiQtyArr)
	trim.TotalPiPrice = sumPIValueEntries(trim.TotalPiPriceArr)
	trim.TotalPiValue = sumPIValueEntries(trim.TotalPiValueArr)
	trim.TotalMultiPiValue = trim.TotalPiValue

	trim.EarlierPiQty -= removedQty
	trim.EarlierPiValue -= removedValue

	if trim.EarlierPiQty < 0 {
		trim.EarlierPiQty = 0
	}
	if trim.EarlierPiValue < 0 {
		trim.EarlierPiValue = 0
	}

	fmt.Printf("   ✅ Trim revert — removed PI: %s\n", piNumber)
	fmt.Printf("      Removed Qty: %.4f, Price: %.4f, Value: %.4f\n", removedQty, removedPrice, removedValue)
	fmt.Printf("      New totals — Qty: %.4f, Price: %.4f, Value: %.4f\n",
		trim.TotalPiQty, trim.TotalPiPrice, trim.TotalPiValue)

	if err := tx.Save(&trim).Error; err != nil {
		return false, fmt.Errorf("failed to update trim: %w", err)
	}

	(*affectedProducts)[trim.ProductID] = true
	return true, nil
}

func revertPackingPI(
	tx *gorm.DB,
	packingID uint,
	piNumber string,
	usn string,
	affectedProducts *map[uint]bool,
) (bool, error) {
	var packing models.Packing
	if err := tx.Where("id = ? AND usn = ?", packingID, usn).First(&packing).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find packing: %w", err)
	}

	var removedQty, removedPrice, removedValue float64
	packing.TotalPiQtyArr, removedQty = removePIValueEntry(packing.TotalPiQtyArr, piNumber)
	packing.TotalPiPriceArr, removedPrice = removePIValueEntry(packing.TotalPiPriceArr, piNumber)
	packing.TotalPiValueArr, removedValue = removePIValueEntry(packing.TotalPiValueArr, piNumber)

	packing.TotalPiQty = sumPIValueEntries(packing.TotalPiQtyArr)
	packing.TotalPiPrice = sumPIValueEntries(packing.TotalPiPriceArr)
	packing.TotalPiValue = sumPIValueEntries(packing.TotalPiValueArr)
	packing.TotalMultiPiValue = packing.TotalPiValue

	packing.EarlierPiQty -= removedQty
	packing.EarlierPiValue -= removedValue

	if packing.EarlierPiQty < 0 {
		packing.EarlierPiQty = 0
	}
	if packing.EarlierPiValue < 0 {
		packing.EarlierPiValue = 0
	}

	fmt.Printf("   ✅ Packing revert — removed PI: %s\n", piNumber)
	fmt.Printf("      Removed Qty: %.4f, Price: %.4f, Value: %.4f\n", removedQty, removedPrice, removedValue)
	fmt.Printf("      New totals — Qty: %.4f, Price: %.4f, Value: %.4f\n",
		packing.TotalPiQty, packing.TotalPiPrice, packing.TotalPiValue)

	if err := tx.Save(&packing).Error; err != nil {
		return false, fmt.Errorf("failed to update packing: %w", err)
	}

	(*affectedProducts)[packing.ProductID] = true
	return true, nil
}

func revertMisPI(
	tx *gorm.DB,
	misID uint,
	piNumber string,
	usn string,
	affectedProducts *map[uint]bool,
) (bool, error) {
	var mis models.Mis
	if err := tx.Where("id = ? AND usn = ?", misID, usn).First(&mis).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find mis: %w", err)
	}

	var removedQty, removedPrice, removedValue float64
	mis.TotalPiQtyArr, removedQty = removePIValueEntry(mis.TotalPiQtyArr, piNumber)
	mis.TotalPiPriceArr, removedPrice = removePIValueEntry(mis.TotalPiPriceArr, piNumber)
	mis.TotalPiValueArr, removedValue = removePIValueEntry(mis.TotalPiValueArr, piNumber)

	mis.TotalPiQty = sumPIValueEntries(mis.TotalPiQtyArr)
	mis.TotalPiPrice = sumPIValueEntries(mis.TotalPiPriceArr)
	mis.TotalPiValue = sumPIValueEntries(mis.TotalPiValueArr)
	mis.TotalMultiPiValue = mis.TotalPiValue

	mis.EarlierPiQty -= removedQty
	mis.EarlierPiValue -= removedValue

	if mis.EarlierPiQty < 0 {
		mis.EarlierPiQty = 0
	}
	if mis.EarlierPiValue < 0 {
		mis.EarlierPiValue = 0
	}

	fmt.Printf("   ✅ Mis revert — removed PI: %s\n", piNumber)
	fmt.Printf("      Removed Qty: %.4f, Price: %.4f, Value: %.4f\n", removedQty, removedPrice, removedValue)
	fmt.Printf("      New totals — Qty: %.4f, Price: %.4f, Value: %.4f\n",
		mis.TotalPiQty, mis.TotalPiPrice, mis.TotalPiValue)

	if err := tx.Save(&mis).Error; err != nil {
		return false, fmt.Errorf("failed to update mis: %w", err)
	}

	(*affectedProducts)[mis.ProductID] = true
	return true, nil
}

func revertOtherPI(
	tx *gorm.DB,
	otherID uint,
	piNumber string,
	usn string,
	affectedProducts *map[uint]bool,
) (bool, error) {
	var other models.Other
	if err := tx.Where("id = ? AND usn = ?", otherID, usn).First(&other).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find other: %w", err)
	}

	var removedQty, removedPrice, removedValue float64
	other.TotalPiQtyArr, removedQty = removePIValueEntry(other.TotalPiQtyArr, piNumber)
	other.TotalPiPriceArr, removedPrice = removePIValueEntry(other.TotalPiPriceArr, piNumber)
	other.TotalPiValueArr, removedValue = removePIValueEntry(other.TotalPiValueArr, piNumber)

	other.TotalPiQty = sumPIValueEntries(other.TotalPiQtyArr)
	other.TotalPiPrice = sumPIValueEntries(other.TotalPiPriceArr)
	other.TotalPiValue = sumPIValueEntries(other.TotalPiValueArr)
	other.TotalMultiPiValue = other.TotalPiValue

	other.EarlierPiQty -= removedQty
	other.EarlierPiValue -= removedValue

	if other.EarlierPiQty < 0 {
		other.EarlierPiQty = 0
	}
	if other.EarlierPiValue < 0 {
		other.EarlierPiValue = 0
	}

	fmt.Printf("   ✅ Other revert — removed PI: %s\n", piNumber)
	fmt.Printf("      Removed Qty: %.4f, Price: %.4f, Value: %.4f\n", removedQty, removedPrice, removedValue)
	fmt.Printf("      New totals — Qty: %.4f, Price: %.4f, Value: %.4f\n",
		other.TotalPiQty, other.TotalPiPrice, other.TotalPiValue)

	if err := tx.Save(&other).Error; err != nil {
		return false, fmt.Errorf("failed to update other: %w", err)
	}

	(*affectedProducts)[other.ProductID] = true
	return true, nil
}

func updateConnectedItemStatus(db *gorm.DB, pi *models.PIData, status string) error {
	if pi.FabricID != nil {
		return db.Model(&models.Fabric{}).Where("id = ?", *pi.FabricID).Update("status", status).Error
	} else if pi.TrimID != nil {
		return db.Model(&models.Trim{}).Where("id = ?", *pi.TrimID).Update("status", status).Error
	} else if pi.PackingID != nil {
		return db.Model(&models.Packing{}).Where("id = ?", *pi.PackingID).Update("status", status).Error
	} else if pi.MisID != nil {
		return db.Model(&models.Mis{}).Where("id = ?", *pi.MisID).Update("status", status).Error
	} else if pi.OtherID != nil {
		return db.Model(&models.Other{}).Where("id = ?", *pi.OtherID).Update("status", status).Error
	}
	return nil
}
