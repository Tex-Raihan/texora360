package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// EditPI updates an existing PI record
func EditPI(c *gin.Context) {
	piID := c.Param("piId")
	if piID == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PI ID is required"})
		return
	}

	var req struct {
		PIType          string                   `json:"piType"`
		ReceiveDate     string                   `json:"receiveDate"`
		Currency        string                   `json:"currency"`
		AllPIQty        float64                  `json:"allPiQty"`
		AllPIValue      float64                  `json:"allPiValue"`
		Term            string                   `json:"term"`
		ImagePaths      []string                 `json:"imagePaths"`
		PiSubComment    string                   `json:"pisubComment"`
		SubImagePaths   []string                 `json:"subimagePaths"`
		AssociatedItems []map[string]interface{} `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid request payload",
			"details": err.Error(),
		})
		return
	}

	fmt.Printf("========== EDIT PI: %s ==========\n", piID)
	fmt.Printf("📋 PI Type: %s\n", req.PIType)
	fmt.Printf("💰 Total PI Qty: %.10f, Total PI Value: %.10f\n", req.AllPIQty, req.AllPIValue)
	fmt.Printf("📦 Associated Items Count: %d\n", len(req.AssociatedItems))

	// Start transaction
	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}

	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
			fmt.Printf("❌ Transaction rolled back due to panic\n")
		}
	}()

	// Fetch existing PI records
	var existingPIs []models.PIData
	if err := tx.Where("pi_id = ?", piID).Find(&existingPIs).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch PI records",
			"details": err.Error(),
		})
		return
	}

	if len(existingPIs) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "PI not found"})
		return
	}

	fmt.Printf("✅ Found %d existing PI records\n", len(existingPIs))

	// //CRITICAL FIX: Recalculate all values in associated items
	// for i := range req.AssociatedItems {
	// 	item := req.AssociatedItems[i]

	// 	// Parse values with high precision
	// 	piQty := parseFloat(item["piQty"])
	// 	piPrice := parseFloat(item["piPrice"])
	// 	earlierPIQty := parseFloat(item["earlierPIQty"])
	// 	earlierPIValue := parseFloat(item["earlierPIValue"])
	// 	totalAllowedQty := parseFloat(item["totalAllowedQty"])

	// 	//RECALCULATE (don't trust frontend)
	// 	piValue := piQty * piPrice
	// 	totalPIValue := earlierPIValue + piValue
	// 	totalPIQtyAsOfNow := earlierPIQty + piQty
	// 	excessShort := totalPIQtyAsOfNow - totalAllowedQty

	// 	//Update the map with calculated values
	// 	item["piValue"] = piValue
	// 	item["totalPIValue"] = totalPIValue
	// 	item["totalPIQtyAsOfNow"] = totalPIQtyAsOfNow
	// 	item["excessShort"] = excessShort

	// 	// fmt.Printf("\n📊 Recalculated Item %d:\n", i+1)
	// 	// fmt.Printf("   PI Qty: %.10f\n", piQty)
	// 	// fmt.Printf("   PI Price: %.10f\n", piPrice)
	// 	// fmt.Printf("   ✅ PI Value: %.10f (calculated)\n", piValue)
	// 	// fmt.Printf("   ✅ Total PI Value: %.10f (calculated)\n", totalPIValue)
	// 	// fmt.Printf("   ✅ Total PI Qty As of Now: %.10f (calculated)\n", totalPIQtyAsOfNow)
	// 	// fmt.Printf("   ✅ Excess/Short: %.10f (calculated)\n", excessShort)

	// 	req.AssociatedItems[i] = item
	// }

	// Rebuild OrderNo and USN arrays from the current associatedItems
	orderNoSet := make(map[string]struct{})
	usnSet := make(map[string]struct{})
	for _, item := range req.AssociatedItems {
		if cs, ok := item["csNumber"].(string); ok && cs != "" {
			orderNoSet[cs] = struct{}{}
		}
		if usn, ok := item["usn"].(string); ok && usn != "" {
			usnSet[usn] = struct{}{}
		}
	}
	orderNos := make([]string, 0, len(orderNoSet))
	for k := range orderNoSet {
		orderNos = append(orderNos, k)
	}
	usns := make([]string, 0, len(usnSet))
	for k := range usnSet {
		usns = append(usns, k)
	}
	orderNoJSON, _ := json.Marshal(orderNos)
	usnJSON, _ := json.Marshal(usns)

	metadata := getUserMetadata(c)

	updatedCount := 0

	// Build a USN -> PIData row map so we can update the correct item table per row
	usnToPIRow := make(map[string]*models.PIData)
	for i := range existingPIs {
		if existingPIs[i].USNValue != "" {
			usnToPIRow[existingPIs[i].USNValue] = &existingPIs[i]
		}
	}

	// Enrich associated items: fill costingPrice/wastage/costingValue from DB for items missing those values.
	// Works for both existing items (via usnToPIRow) and brand-new items added during edit (looked up by USN).
	for i := range req.AssociatedItems {
		item := req.AssociatedItems[i]
		usn := fmt.Sprintf("%v", item["usn"])
		if parseFloat(item["costingPrice"]) == 0 || parseFloat(item["wastage"]) == 0 || parseFloat(item["costingValue"]) == 0 {
			if piRow, ok := usnToPIRow[usn]; ok {
				// Existing item — use its linked PIData row
				enrichItemCostingData(tx, piRow, item)
			} else {
				// New item added during edit — look it up directly by USN
				enrichItemCostingDataByUSN(tx, usn, item)
			}
			req.AssociatedItems[i] = item
		}
	}

	// Convert data to JSON
	imagePathsJSON, _ := json.Marshal(req.ImagePaths)
	subImagePathsJSON, _ := json.Marshal(req.SubImagePaths)
	associatedItemsJSON, _ := json.Marshal(req.AssociatedItems)

	// Step 1: Update header fields on every PIData row that shares this pi_id
	for i := range existingPIs {
		pi := &existingPIs[i]

		fmt.Printf("\n🔄 Updating PI record %d (ID: %d, USN: %s)\n", i+1, pi.ID, pi.USNValue)

		pi.PIType = req.PIType
		pi.ReceiveDate = req.ReceiveDate
		pi.Currency = req.Currency
		pi.AllPIQty = req.AllPIQty
		pi.AllPiValue = req.AllPIValue
		pi.Term = req.Term
		pi.ImagePaths = datatypes.JSON(imagePathsJSON)
		pi.PiSubComment = req.PiSubComment
		pi.SubImagePaths = datatypes.JSON(subImagePathsJSON)
		pi.AssociatedItems = datatypes.JSON(associatedItemsJSON)
		pi.OrderNo = datatypes.JSON(orderNoJSON)
		pi.USN = datatypes.JSON(usnJSON)

		if err := tx.Save(pi).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{
				"error":   "Failed to update PI record",
				"details": err.Error(),
			})
			return
		}

		fmt.Printf("   ✅ PI record header updated\n")

		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", pi.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PI update: %v", err)
		}

		updatedCount++
	}

	// Step 2: Update the underlying item tables for ALL associated items in the request.
	// Each item is matched to its PIData row by USN. If no row exists for that USN
	// (new item added during edit), create a new PIData row for it.
	fallbackPI := &existingPIs[0]

	for _, associatedItem := range req.AssociatedItems {
		usn := fmt.Sprintf("%v", associatedItem["usn"])

		piRow, ok := usnToPIRow[usn]
		if !ok {
			// New item added during edit — find the item by USN and create a PIData row for it
			fmt.Printf("   ℹ️ No PI row found for USN %s — creating new PIData record\n", usn)
			newPIRow, err := createPIDataForNewUSN(tx, fallbackPI, usn, associatedItem)
			if err != nil {
				fmt.Printf("   ⚠️ Warning: Failed to create PIData for new USN %s: %v\n", usn, err)
				continue
			}
			piRow = newPIRow
		}

		if err := updateItemWithPIData(tx, piRow, associatedItem, usn); err != nil {
			fmt.Printf("   ⚠️ Warning: Failed to update item table for USN %s: %v\n", usn, err)
		} else {
			entityType := getItemEntityType(piRow)
			entityID := getItemEntityID(piRow)
			if entityType != "" && entityID != "" {
				if err := LogUpdateInternal(entityType, entityID, metadata); err != nil {
					log.Printf("⚠️ Failed to log item update: %v", err)
				}
			}
			fmt.Printf("   ✅ Item table updated for USN: %s\n", usn)
		}
	}

	// Commit transaction
	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to commit transaction",
			"details": err.Error(),
		})
		return
	}

	fmt.Printf("\n========== EDIT PI COMPLETE ==========\n")
	fmt.Printf("✅ Successfully updated %d PI records\n", updatedCount)

	c.JSON(http.StatusOK, gin.H{
		"message":       "PI updated successfully",
		"updated_count": updatedCount,
		"pi_id":         piID,
	})
}

// FIXED: updateItemWithPIData - Now recalculates values
func updateItemWithPIData(tx *gorm.DB, pi *models.PIData, item map[string]interface{}, usn string) error {
	piQty := parseFloat(item["piQty"])
	piPrice := parseFloat(item["piPrice"])
	piValue := piQty * piPrice
	itemNameAsPerPI := fmt.Sprintf("%v", item["itemNameAsPerPI"])
	excessShort := parseFloat(item["excessShort"])
	excessShortValue := parseFloat(item["excessShortvalue"])

	fmt.Printf("📊 Updating Item Table for PI: %s\n", pi.PINumber)
	fmt.Printf("   PI Qty: %.10f, PI Price: %.10f, PI Value: %.10f\n", piQty, piPrice, piValue)

	var err error

	if pi.FabricID != nil {
		var fabric models.Fabric
		if err = tx.First(&fabric, *pi.FabricID).Error; err != nil {
			return fmt.Errorf("fabric not found: %w", err)
		}

		fabric.TotalPiQtyArr   = updatePIValueEntry(fabric.TotalPiQtyArr,   pi.PINumber, piQty)
		fabric.TotalPiPriceArr = updatePIValueEntry(fabric.TotalPiPriceArr, pi.PINumber, piPrice)
		fabric.TotalPiValueArr = updatePIValueEntry(fabric.TotalPiValueArr, pi.PINumber, piValue)

		fabric.TotalPiQty   = sumPIValueEntries(fabric.TotalPiQtyArr)
		fabric.TotalPiPrice = sumPIValueEntries(fabric.TotalPiPriceArr)
		fabric.TotalPiValue = sumPIValueEntries(fabric.TotalPiValueArr)

		fabric.TotalMultiPiValue = fabric.TotalPiValue
		fabric.PiItem            = itemNameAsPerPI
		fabric.ExcessShort       = excessShort
		fabric.ExcessShortValue  = excessShortValue

		err = tx.Save(&fabric).Error
		if err != nil {
			return fmt.Errorf("failed to update fabric: %w", err)
		}

	} else if pi.TrimID != nil {
		var trim models.Trim
		if err = tx.First(&trim, *pi.TrimID).Error; err != nil {
			return fmt.Errorf("trim not found: %w", err)
		}

		trim.TotalPiQtyArr   = updatePIValueEntry(trim.TotalPiQtyArr,   pi.PINumber, piQty)
		trim.TotalPiPriceArr = updatePIValueEntry(trim.TotalPiPriceArr, pi.PINumber, piPrice)
		trim.TotalPiValueArr = updatePIValueEntry(trim.TotalPiValueArr, pi.PINumber, piValue)

		trim.TotalPiQty   = sumPIValueEntries(trim.TotalPiQtyArr)
		trim.TotalPiPrice = sumPIValueEntries(trim.TotalPiPriceArr)
		trim.TotalPiValue = sumPIValueEntries(trim.TotalPiValueArr)

		trim.TotalMultiPiValue = trim.TotalPiValue
		trim.PiItem            = itemNameAsPerPI
		trim.ExcessShort       = excessShort
		trim.ExcessShortValue  = excessShortValue

		err = tx.Save(&trim).Error
		if err != nil {
			return fmt.Errorf("failed to update trim: %w", err)
		}

	} else if pi.PackingID != nil {
		var packing models.Packing
		if err = tx.First(&packing, *pi.PackingID).Error; err != nil {
			return fmt.Errorf("packing not found: %w", err)
		}

		packing.TotalPiQtyArr   = updatePIValueEntry(packing.TotalPiQtyArr,   pi.PINumber, piQty)
		packing.TotalPiPriceArr = updatePIValueEntry(packing.TotalPiPriceArr, pi.PINumber, piPrice)
		packing.TotalPiValueArr = updatePIValueEntry(packing.TotalPiValueArr, pi.PINumber, piValue)

		packing.TotalPiQty   = sumPIValueEntries(packing.TotalPiQtyArr)
		packing.TotalPiPrice = sumPIValueEntries(packing.TotalPiPriceArr)
		packing.TotalPiValue = sumPIValueEntries(packing.TotalPiValueArr)

		packing.TotalMultiPiValue = packing.TotalPiValue
		packing.PiItem            = itemNameAsPerPI
		packing.ExcessShort       = excessShort
		packing.ExcessShortValue  = excessShortValue

		err = tx.Save(&packing).Error
		if err != nil {
			return fmt.Errorf("failed to update packing: %w", err)
		}

	} else if pi.MisID != nil {
		var mis models.Mis
		if err = tx.First(&mis, *pi.MisID).Error; err != nil {
			return fmt.Errorf("mis not found: %w", err)
		}

		mis.TotalPiQtyArr   = updatePIValueEntry(mis.TotalPiQtyArr,   pi.PINumber, piQty)
		mis.TotalPiPriceArr = updatePIValueEntry(mis.TotalPiPriceArr, pi.PINumber, piPrice)
		mis.TotalPiValueArr = updatePIValueEntry(mis.TotalPiValueArr, pi.PINumber, piValue)

		mis.TotalPiQty   = sumPIValueEntries(mis.TotalPiQtyArr)
		mis.TotalPiPrice = sumPIValueEntries(mis.TotalPiPriceArr)
		mis.TotalPiValue = sumPIValueEntries(mis.TotalPiValueArr)

		mis.TotalMultiPiValue = mis.TotalPiValue
		mis.PiItem            = itemNameAsPerPI
		mis.ExcessShort       = excessShort
		mis.ExcessShortValue  = excessShortValue

		err = tx.Save(&mis).Error
		if err != nil {
			return fmt.Errorf("failed to update MIS: %w", err)
		}

	} else if pi.OtherID != nil {
		var other models.Other
		if err = tx.First(&other, *pi.OtherID).Error; err != nil {
			return fmt.Errorf("other not found: %w", err)
		}

		other.TotalPiQtyArr   = updatePIValueEntry(other.TotalPiQtyArr,   pi.PINumber, piQty)
		other.TotalPiPriceArr = updatePIValueEntry(other.TotalPiPriceArr, pi.PINumber, piPrice)
		other.TotalPiValueArr = updatePIValueEntry(other.TotalPiValueArr, pi.PINumber, piValue)

		other.TotalPiQty   = sumPIValueEntries(other.TotalPiQtyArr)
		other.TotalPiPrice = sumPIValueEntries(other.TotalPiPriceArr)
		other.TotalPiValue = sumPIValueEntries(other.TotalPiValueArr)

		other.TotalMultiPiValue = other.TotalPiValue
		other.PiItem            = itemNameAsPerPI
		other.ExcessShort       = excessShort
		other.ExcessShortValue  = excessShortValue

		err = tx.Save(&other).Error
		if err != nil {
			return fmt.Errorf("failed to update other: %w", err)
		}

	} else {
		return fmt.Errorf("no item ID found in PI record")
	}

	return nil
}

// createPIDataForNewUSN finds the item (fabric/trim/packing/mis/other) by USN,
// creates a new PIData row linked to it (copying header fields from the template PI),
// and returns the new row so updateItemWithPIData can update the item table.
func createPIDataForNewUSN(tx *gorm.DB, templatePI *models.PIData, usn string, item map[string]interface{}) (*models.PIData, error) {
	newPI := models.PIData{
		USNValue:        usn,
		PIID:            templatePI.PIID,
		BaseModel:       models.BaseModel{UserId: templatePI.UserId},
		PINumber:        templatePI.PINumber,
		PIType:          templatePI.PIType,
		SupplierName:    templatePI.SupplierName,
		PISimilarity:    templatePI.PISimilarity,
		AllPIQty:        templatePI.AllPIQty,
		AllPiValue:      templatePI.AllPiValue,
		Currency:        templatePI.Currency,
		ReceiveDate:     templatePI.ReceiveDate,
		SubmitDate:      templatePI.SubmitDate,
		ImagePaths:      templatePI.ImagePaths,
		Term:            templatePI.Term,
		Status:          templatePI.Status,
		UserName:        templatePI.UserName,
		UserRole:        templatePI.UserRole,
		OrderNo:         templatePI.OrderNo,
		USN:             templatePI.USN,
		UM:              templatePI.UM,
		ApprovedPrice:   templatePI.ApprovedPrice,
		AssociatedItems: templatePI.AssociatedItems,
		PiSubComment:    templatePI.PiSubComment,
		SubImagePaths:   templatePI.SubImagePaths,
	}

	// Find which item table owns this USN and link the new PIData row to it
	var fabric models.Fabric
	if err := tx.Where("usn = ?", usn).First(&fabric).Error; err == nil {
		newPI.FabricID = &fabric.ID
		if dbErr := tx.Create(&newPI).Error; dbErr != nil {
			return nil, fmt.Errorf("failed to create PI for fabric USN %s: %w", usn, dbErr)
		}
		return &newPI, nil
	}

	var trim models.Trim
	if err := tx.Where("usn = ?", usn).First(&trim).Error; err == nil {
		newPI.TrimID = &trim.ID
		if dbErr := tx.Create(&newPI).Error; dbErr != nil {
			return nil, fmt.Errorf("failed to create PI for trim USN %s: %w", usn, dbErr)
		}
		return &newPI, nil
	}

	var packing models.Packing
	if err := tx.Where("usn = ?", usn).First(&packing).Error; err == nil {
		newPI.PackingID = &packing.ID
		if dbErr := tx.Create(&newPI).Error; dbErr != nil {
			return nil, fmt.Errorf("failed to create PI for packing USN %s: %w", usn, dbErr)
		}
		return &newPI, nil
	}

	var mis models.Mis
	if err := tx.Where("usn = ?", usn).First(&mis).Error; err == nil {
		newPI.MisID = &mis.ID
		if dbErr := tx.Create(&newPI).Error; dbErr != nil {
			return nil, fmt.Errorf("failed to create PI for mis USN %s: %w", usn, dbErr)
		}
		return &newPI, nil
	}

	var other models.Other
	if err := tx.Where("usn = ?", usn).First(&other).Error; err == nil {
		newPI.OtherID = &other.ID
		if dbErr := tx.Create(&newPI).Error; dbErr != nil {
			return nil, fmt.Errorf("failed to create PI for other USN %s: %w", usn, dbErr)
		}
		return &newPI, nil
	}

	return nil, fmt.Errorf("no item found with USN %s in any category", usn)
}

// ENHANCED: parseFloat with high precision support
func parseFloat(value interface{}) float64 {
	switch v := value.(type) {
	case float64:
		return v
	case float32:
		return float64(v)
	case int:
		return float64(v)
	case int64:
		return float64(v)
	case string:
		var result float64
		//Use %f for high precision parsing
		if _, err := fmt.Sscanf(v, "%f", &result); err == nil {
			return result
		}
		return 0.0
	default:
		return 0.0
	}
}

// enrichItemCostingDataByUSN fills costing fields for a brand-new item (no PIData row yet)
// by searching for the USN across all item tables.
func enrichItemCostingDataByUSN(tx *gorm.DB, usn string, item map[string]interface{}) {
	var price, wastage, costingValue float64
	found := false

	var fabric models.Fabric
	if tx.Where("usn = ?", usn).First(&fabric).Error == nil {
		price, wastage, costingValue = fabric.Price, fabric.Wastage, fabric.TotalProjectedAmount
		found = true
	}
	if !found {
		var trim models.Trim
		if tx.Where("usn = ?", usn).First(&trim).Error == nil {
			price, wastage, costingValue = trim.Price, trim.Wastage, trim.TotalProjectedAmount
			found = true
		}
	}
	if !found {
		var packing models.Packing
		if tx.Where("usn = ?", usn).First(&packing).Error == nil {
			price, wastage, costingValue = packing.Price, packing.Wastage, packing.TotalProjectedAmount
			found = true
		}
	}
	if !found {
		var mis models.Mis
		if tx.Where("usn = ?", usn).First(&mis).Error == nil {
			price, wastage, costingValue = mis.Price, mis.Wastage, mis.TotalProjectedAmount
			found = true
		}
	}
	if !found {
		var other models.Other
		if tx.Where("usn = ?", usn).First(&other).Error == nil {
			price, wastage, costingValue = other.Price, other.Wastage, other.TotalProjectedAmount
		}
	}

	if parseFloat(item["costingPrice"]) == 0 {
		item["costingPrice"] = price
	}
	if parseFloat(item["wastage"]) == 0 {
		item["wastage"] = wastage
	}
	if parseFloat(item["costingValue"]) == 0 {
		item["costingValue"] = costingValue
	}
}

// enrichItemCostingData fills costingPrice, wastage, and costingValue in an associated item map
// by reading the actual item record from the DB using the PI row's foreign key.
func enrichItemCostingData(tx *gorm.DB, pi *models.PIData, item map[string]interface{}) {
	var price, wastage, costingValue float64

	if pi.FabricID != nil {
		var fabric models.Fabric
		if tx.First(&fabric, *pi.FabricID).Error == nil {
			price, wastage, costingValue = fabric.Price, fabric.Wastage, fabric.TotalProjectedAmount
		}
	} else if pi.TrimID != nil {
		var trim models.Trim
		if tx.First(&trim, *pi.TrimID).Error == nil {
			price, wastage, costingValue = trim.Price, trim.Wastage, trim.TotalProjectedAmount
		}
	} else if pi.PackingID != nil {
		var packing models.Packing
		if tx.First(&packing, *pi.PackingID).Error == nil {
			price, wastage, costingValue = packing.Price, packing.Wastage, packing.TotalProjectedAmount
		}
	} else if pi.MisID != nil {
		var mis models.Mis
		if tx.First(&mis, *pi.MisID).Error == nil {
			price, wastage, costingValue = mis.Price, mis.Wastage, mis.TotalProjectedAmount
		}
	} else if pi.OtherID != nil {
		var other models.Other
		if tx.First(&other, *pi.OtherID).Error == nil {
			price, wastage, costingValue = other.Price, other.Wastage, other.TotalProjectedAmount
		}
	} else {
		return
	}

	if parseFloat(item["costingPrice"]) == 0 {
		item["costingPrice"] = price
	}
	if parseFloat(item["wastage"]) == 0 {
		item["wastage"] = wastage
	}
	if parseFloat(item["costingValue"]) == 0 {
		item["costingValue"] = costingValue
	}
}

// Helper to get entity type from PI
func getItemEntityType(pi *models.PIData) string {
	if pi.FabricID != nil {
		return "fabric"
	} else if pi.TrimID != nil {
		return "trim"
	} else if pi.PackingID != nil {
		return "packing"
	} else if pi.MisID != nil {
		return "mis"
	} else if pi.OtherID != nil {
		return "other"
	}
	return ""
}

// Helper to get entity ID from PI
func getItemEntityID(pi *models.PIData) string {
	if pi.FabricID != nil {
		return fmt.Sprintf("%d", *pi.FabricID)
	} else if pi.TrimID != nil {
		return fmt.Sprintf("%d", *pi.TrimID)
	} else if pi.PackingID != nil {
		return fmt.Sprintf("%d", *pi.PackingID)
	} else if pi.MisID != nil {
		return fmt.Sprintf("%d", *pi.MisID)
	} else if pi.OtherID != nil {
		return fmt.Sprintf("%d", *pi.OtherID)
	}
	return ""
}
