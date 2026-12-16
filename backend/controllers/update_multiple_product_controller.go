package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

func applyItemDescriptionFilter(query *gorm.DB, itemDescriptions []string) *gorm.DB {
	if len(itemDescriptions) == 0 {
		return query
	}

	trimmed := make([]string, 0, len(itemDescriptions))
	for _, desc := range itemDescriptions {
		trimmed = append(trimmed, strings.TrimSpace(desc))
	}

	return query.Where("(TRIM(description) IN ? OR COALESCE(TRIM(description), '') = '')", trimmed)
}

// UpdateMultipleProduct updates multiple products in a single transaction
func UpdateMultipleProduct(c *gin.Context) {
	var req struct {
		ProductIDs        []int    `json:"product_ids" binding:"required"`
		Category          string   `json:"category" binding:"required"`
		ItemName          string   `json:"item_name" binding:"required"`
		ItemDescriptions  []string `json:"item_descriptions"`
		OrderNos          []string `json:"order_nos" binding:"required"`
		SubmittedOrderNos []string `json:"submitted_order_nos"`
		NewStatus         string   `json:"new_status" binding:"required"`
		SubmitDate        string   `json:"submit_date"`
		Target            string   `json:"target"`
		CeoComment        string   `json:"ceoComment"`
		ApprovedPrice     float64  `json:"approvedPrice"`
		AuditSubmitDate   string   `json:"auditsubmitDate"`
		CeoApproveDate    string   `json:"ceoapproveDate"`
		CeoUserName       string   `json:"ceoUserName"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid request payload",
			"details": err.Error(),
		})
		return
	}

	fmt.Printf("\n========== UpdateMultipleProduct DEBUG ==========\n")
	fmt.Printf("ProductIDs: %v\n", req.ProductIDs)
	fmt.Printf("Category: '%s'\n", req.Category)
	fmt.Printf("ItemName: '%s'\n", req.ItemName)
	fmt.Printf("ItemDescriptions: %v\n", req.ItemDescriptions)
	fmt.Printf("OrderNos: %v\n", req.OrderNos)
	fmt.Printf("SubmittedOrderNos: %v\n", req.SubmittedOrderNos)
	fmt.Printf("NewStatus: '%s'\n", req.NewStatus)
	fmt.Printf("=================================================\n\n")

	if len(req.ProductIDs) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "No product IDs provided"})
		return
	}

	var csProducts []struct {
		ID      int    `gorm:"column:id"`
		OrderNo string `gorm:"column:order_no"`
	}
	config.DB.Table("products").
		Select("id, order_no").
		Where("id IN ?", req.ProductIDs).
		Scan(&csProducts)

	fmt.Printf("DEBUG: Products fetched from DB: %+v\n", csProducts)

	productOrderMap := make(map[int]string)
	for _, p := range csProducts {
		productOrderMap[p.ID] = p.OrderNo
	}
	fmt.Printf("DEBUG: productOrderMap: %+v\n", productOrderMap)

	submittedSet := make(map[string]bool)
	for _, o := range req.SubmittedOrderNos {
		submittedSet[o] = true
	}
	fmt.Printf("DEBUG: submittedSet: %+v\n", submittedSet)

	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}

	defer func() {
		if r := recover(); r != nil {
			fmt.Printf("DEBUG: PANIC recovered: %v\n", r)
			tx.Rollback()
		}
	}()

	updatedCount := 0
	var errors []string

	var matchField string
	switch req.Category {
	case "fabric":
		matchField = "fabric_name"
	case "trim", "stitching trim", "packing":
		matchField = "item"
	case "mis", "subcontracting", "other", "other charge":
		matchField = "item_type"
	default:
		tx.Rollback()
		c.JSON(http.StatusBadRequest, gin.H{"error": fmt.Sprintf("Invalid category: %s", req.Category)})
		return
	}
	fmt.Printf("DEBUG: matchField resolved to: '%s'\n", matchField)

	for _, productID := range req.ProductIDs {
		itemsUpdated := 0

		csOrderNo := productOrderMap[productID]
		fmt.Printf("\nDEBUG: Processing productID=%d | DB order_no='%s' | in submittedSet=%v\n",
			productID, csOrderNo, submittedSet[csOrderNo])

		if !submittedSet[csOrderNo] {
			fmt.Printf("DEBUG: SKIPPING productID=%d — csOrderNo '%s' not found in submittedSet %v\n",
				productID, csOrderNo, submittedSet)
			continue
		}

		switch req.Category {
		case "fabric":
			count, err := updateFabricItems(c, tx, uint(productID), matchField, req.ItemName, req.ItemDescriptions, req.OrderNos, req.SubmittedOrderNos, req.NewStatus, req.SubmitDate, req.Target, req.CeoComment, req.ApprovedPrice, req.AuditSubmitDate, req.CeoApproveDate, req.CeoUserName)
			if err != nil {
				fmt.Printf("DEBUG: updateFabricItems error for productID=%d: %v\n", productID, err)
				errors = append(errors, fmt.Sprintf("Product ID %d: %s", productID, err.Error()))
				continue
			}
			itemsUpdated = count

		case "trim", "stitching trim":
			count, err := updateTrimItems(c, tx, uint(productID), matchField, req.ItemName, req.ItemDescriptions, req.OrderNos, req.SubmittedOrderNos, req.NewStatus, req.SubmitDate, req.Target, req.CeoComment, req.ApprovedPrice, req.AuditSubmitDate, req.CeoApproveDate, req.CeoUserName)
			if err != nil {
				fmt.Printf("DEBUG: updateTrimItems error for productID=%d: %v\n", productID, err)
				errors = append(errors, fmt.Sprintf("Product ID %d: %s", productID, err.Error()))
				continue
			}
			itemsUpdated = count

		case "packing":
			count, err := updatePackingItems(c, tx, uint(productID), matchField, req.ItemName, req.ItemDescriptions, req.OrderNos, req.SubmittedOrderNos, req.NewStatus, req.SubmitDate, req.Target, req.CeoComment, req.ApprovedPrice, req.AuditSubmitDate, req.CeoApproveDate, req.CeoUserName)
			if err != nil {
				fmt.Printf("DEBUG: updatePackingItems error for productID=%d: %v\n", productID, err)
				errors = append(errors, fmt.Sprintf("Product ID %d: %s", productID, err.Error()))
				continue
			}
			itemsUpdated = count

		case "mis", "subcontracting", "miscellaneous":
			count, err := updateMisItems(c, tx, uint(productID), matchField, req.ItemName, req.ItemDescriptions, req.OrderNos, req.SubmittedOrderNos, req.NewStatus, req.SubmitDate, req.Target, req.CeoComment, req.ApprovedPrice, req.AuditSubmitDate, req.CeoApproveDate, req.CeoUserName)
			if err != nil {
				fmt.Printf("DEBUG: updateMisItems error for productID=%d: %v\n", productID, err)
				errors = append(errors, fmt.Sprintf("Product ID %d: %s", productID, err.Error()))
				continue
			}
			itemsUpdated = count

		case "other", "other charge", "othercharge":
			count, err := updateOtherItems(c, tx, uint(productID), matchField, req.ItemName, req.ItemDescriptions, req.OrderNos, req.SubmittedOrderNos, req.NewStatus, req.SubmitDate, req.Target, req.CeoComment, req.ApprovedPrice, req.AuditSubmitDate, req.CeoApproveDate, req.CeoUserName)
			if err != nil {
				fmt.Printf("DEBUG: updateOtherItems error for productID=%d: %v\n", productID, err)
				errors = append(errors, fmt.Sprintf("Product ID %d: %s", productID, err.Error()))
				continue
			}
			itemsUpdated = count
		}

		fmt.Printf("DEBUG: productID=%d itemsUpdated=%d\n", productID, itemsUpdated)
		if itemsUpdated > 0 {
			updatedCount++
		}
	}

	fmt.Printf("\nDEBUG: Final updatedCount=%d, errors=%v\n", updatedCount, errors)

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

	response := gin.H{
		"message":         "Products updated successfully",
		"updated_count":   updatedCount,
		"total_requested": len(req.ProductIDs),
	}
	if len(errors) > 0 {
		response["warnings"] = errors
	}
	c.JSON(http.StatusOK, response)
}

// updateFabricItems updates fabric items for a product
func updateFabricItems(c *gin.Context, tx *gorm.DB, productID uint, matchField, itemName string, itemDescriptions []string, orderNos []string, submittedOrderNos []string, newStatus,
	submitDate, target, ceoComment string, approvedPrice float64, auditSubmitDate, ceoApproveDate string, ceoUserName string) (int, error) {
	var fabrics []models.Fabric

	query := tx.Preload("SupplierDataModel").Where("product_id = ?", productID)
	if matchField == "fabric_name" {
		query = query.Where("fabric_name = ?", itemName)
	}
	query = applyItemDescriptionFilter(query, itemDescriptions)

	if err := query.Find(&fabrics).Error; err != nil {
		return 0, fmt.Errorf("failed to fetch fabrics: %w", err)
	}

	fmt.Printf("DEBUG [fabric] productID=%d: found %d fabrics\n", productID, len(fabrics))

	updatedCount := 0
	for _, fabric := range fabrics {
		supplierCount := len(fabric.SupplierDataModel)
		orderNoRaw, _ := json.Marshal(fabric.OrderNo)
		overlap := hasOrderNoOverlap(fabric.OrderNo, submittedOrderNos)
		fmt.Printf("DEBUG [fabric] ID=%d | suppliers=%d | orderNo=%s | overlap=%v\n",
			fabric.ID, supplierCount, string(orderNoRaw), overlap)

		if supplierCount > 0 && overlap {
			updates := buildUpdates(newStatus, submitDate, target, ceoComment, approvedPrice, auditSubmitDate, ceoApproveDate, ceoUserName, submittedOrderNos, "approved_prices")
			if err := tx.Model(&fabric).Updates(updates).Error; err != nil {
				return updatedCount, fmt.Errorf("failed to update fabric: %w", err)
			}
			metadata := getUserMetadata(c)
			LogUpdateInternal("fabric", fmt.Sprintf("%d", fabric.ID), metadata)
			updatedCount++
		} else {
			fmt.Printf("DEBUG [fabric] ID=%d SKIPPED — suppliers=%d overlap=%v\n", fabric.ID, supplierCount, overlap)
		}
	}
	return updatedCount, nil
}

// updateTrimItems updates trim items for a product
func updateTrimItems(c *gin.Context, tx *gorm.DB, productID uint, matchField, itemName string, itemDescriptions []string, orderNos []string, submittedOrderNos []string, newStatus, submitDate, target, ceoComment string, approvedPrice float64, auditSubmitDate, ceoApproveDate string, ceoUserName string) (int, error) {
	var trims []models.Trim

	query := tx.Preload("SupplierDataModel").Where("product_id = ?", productID)
	if matchField == "item" {
		query = query.Where("item = ?", itemName)
	}
	query = applyItemDescriptionFilter(query, itemDescriptions)

	if err := query.Find(&trims).Error; err != nil {
		return 0, fmt.Errorf("failed to fetch trims: %w", err)
	}

	fmt.Printf("DEBUG [trim] productID=%d: found %d trims\n", productID, len(trims))

	updatedCount := 0
	for _, trim := range trims {
		supplierCount := len(trim.SupplierDataModel)
		orderNoRaw, _ := json.Marshal(trim.OrderNo)
		overlap := hasOrderNoOverlap(trim.OrderNo, submittedOrderNos)
		fmt.Printf("DEBUG [trim] ID=%d | suppliers=%d | orderNo=%s | overlap=%v\n",
			trim.ID, supplierCount, string(orderNoRaw), overlap)

		if supplierCount > 0 && overlap {
			updates := buildUpdates(newStatus, submitDate, target, ceoComment, approvedPrice, auditSubmitDate, ceoApproveDate, ceoUserName, submittedOrderNos, "approved_price")
			if err := tx.Model(&trim).Updates(updates).Error; err != nil {
				return updatedCount, fmt.Errorf("failed to update trim: %w", err)
			}
			metadata := getUserMetadata(c)
			LogUpdateInternal("trim", fmt.Sprintf("%d", trim.ID), metadata)
			updatedCount++
		} else {
			fmt.Printf("DEBUG [trim] ID=%d SKIPPED — suppliers=%d overlap=%v\n", trim.ID, supplierCount, overlap)
		}
	}
	return updatedCount, nil
}

// updatePackingItems updates packing items for a product
func updatePackingItems(c *gin.Context, tx *gorm.DB, productID uint, matchField, itemName string, itemDescriptions []string, orderNos []string, submittedOrderNos []string, newStatus, submitDate, target, ceoComment string, approvedPrice float64, auditSubmitDate, ceoApproveDate string, ceoUserName string) (int, error) {
	var packings []models.Packing

	query := tx.Preload("SupplierDataModel").Where("product_id = ?", productID)
	if matchField == "item" {
		query = query.Where("item = ?", itemName)
	}
	query = applyItemDescriptionFilter(query, itemDescriptions)

	if err := query.Find(&packings).Error; err != nil {
		return 0, fmt.Errorf("failed to fetch packing items: %w", err)
	}

	fmt.Printf("DEBUG [packing] productID=%d: found %d packing items\n", productID, len(packings))

	updatedCount := 0
	for _, packing := range packings {
		supplierCount := len(packing.SupplierDataModel)
		orderNoRaw, _ := json.Marshal(packing.OrderNo)
		overlap := hasOrderNoOverlap(packing.OrderNo, submittedOrderNos)
		fmt.Printf("DEBUG [packing] ID=%d | suppliers=%d | orderNo=%s | overlap=%v\n",
			packing.ID, supplierCount, string(orderNoRaw), overlap)

		if supplierCount > 0 && overlap {
			updates := buildUpdates(newStatus, submitDate, target, ceoComment, approvedPrice, auditSubmitDate, ceoApproveDate, ceoUserName, submittedOrderNos, "approved_price")
			if err := tx.Model(&packing).Updates(updates).Error; err != nil {
				return updatedCount, fmt.Errorf("failed to update packing: %w", err)
			}
			metadata := getUserMetadata(c)
			LogUpdateInternal("packing", fmt.Sprintf("%d", packing.ID), metadata)
			updatedCount++
		} else {
			fmt.Printf("DEBUG [packing] ID=%d SKIPPED — suppliers=%d overlap=%v\n", packing.ID, supplierCount, overlap)
		}
	}
	return updatedCount, nil
}

// updateMisItems updates mis items for a product
func updateMisItems(c *gin.Context, tx *gorm.DB, productID uint, matchField, itemName string, itemDescriptions []string, orderNos []string, submittedOrderNos []string, newStatus, submitDate, target, ceoComment string, approvedPrice float64, auditSubmitDate, ceoApproveDate string, ceoUserName string) (int, error) {
	var misItems []models.Mis

	query := tx.Preload("SupplierDataModel").Where("product_id = ?", productID)
	if matchField == "item_type" {
		query = query.Where("item_type = ?", itemName)
	}
	query = applyItemDescriptionFilter(query, itemDescriptions)

	if err := query.Find(&misItems).Error; err != nil {
		return 0, fmt.Errorf("failed to fetch mis items: %w", err)
	}

	fmt.Printf("DEBUG [mis] productID=%d: found %d mis items\n", productID, len(misItems))

	updatedCount := 0
	for _, mis := range misItems {
		supplierCount := len(mis.SupplierDataModel)
		orderNoRaw, _ := json.Marshal(mis.OrderNo)
		overlap := hasOrderNoOverlap(mis.OrderNo, submittedOrderNos)
		fmt.Printf("DEBUG [mis] ID=%d | suppliers=%d | orderNo=%s | overlap=%v\n",
			mis.ID, supplierCount, string(orderNoRaw), overlap)

		if supplierCount > 0 && overlap {
			updates := buildUpdates(newStatus, submitDate, target, ceoComment, approvedPrice, auditSubmitDate, ceoApproveDate, ceoUserName, submittedOrderNos, "approved_price")
			if err := tx.Model(&mis).Updates(updates).Error; err != nil {
				return updatedCount, fmt.Errorf("failed to update mis: %w", err)
			}
			metadata := getUserMetadata(c)
			LogUpdateInternal("mis", fmt.Sprintf("%d", mis.ID), metadata)
			updatedCount++
		} else {
			fmt.Printf("DEBUG [mis] ID=%d SKIPPED — suppliers=%d overlap=%v\n", mis.ID, supplierCount, overlap)
		}
	}
	return updatedCount, nil
}

// updateOtherItems updates other items for a product
func updateOtherItems(c *gin.Context, tx *gorm.DB, productID uint, matchField, itemName string, itemDescriptions []string, orderNos []string, submittedOrderNos []string, newStatus, submitDate, target, ceoComment string, approvedPrice float64, auditSubmitDate, ceoApproveDate string, ceoUserName string) (int, error) {
	var others []models.Other

	query := tx.Preload("SupplierDataModel").Where("product_id = ?", productID)
	if matchField == "item_type" {
		query = query.Where("item_type = ?", itemName)
	}
	query = applyItemDescriptionFilter(query, itemDescriptions)

	if err := query.Find(&others).Error; err != nil {
		return 0, fmt.Errorf("failed to fetch other items: %w", err)
	}

	fmt.Printf("DEBUG [other] productID=%d: found %d other items\n", productID, len(others))

	updatedCount := 0
	for _, other := range others {
		supplierCount := len(other.SupplierDataModel)
		orderNoRaw, _ := json.Marshal(other.OrderNo)
		overlap := hasOrderNoOverlap(other.OrderNo, submittedOrderNos)
		fmt.Printf("DEBUG [other] ID=%d | suppliers=%d | orderNo=%s | overlap=%v\n",
			other.ID, supplierCount, string(orderNoRaw), overlap)

		if supplierCount > 0 && overlap {
			updates := buildUpdates(newStatus, submitDate, target, ceoComment, approvedPrice, auditSubmitDate, ceoApproveDate, ceoUserName, submittedOrderNos, "approved_price")
			if err := tx.Model(&other).Updates(updates).Error; err != nil {
				return updatedCount, fmt.Errorf("failed to update other: %w", err)
			}
			metadata := getUserMetadata(c)
			LogUpdateInternal("other", fmt.Sprintf("%d", other.ID), metadata)
			updatedCount++
		} else {
			fmt.Printf("DEBUG [other] ID=%d SKIPPED — suppliers=%d overlap=%v\n", other.ID, supplierCount, overlap)
		}
	}
	return updatedCount, nil
}

// buildUpdates is a helper to reduce duplicate update map construction across all item types.
// approvedPriceField differs between fabric ("approved_prices") and others ("approved_price").
func buildUpdates(newStatus, submitDate, target, ceoComment string, approvedPrice float64,
	auditSubmitDate, ceoApproveDate, ceoUserName string, submittedOrderNos []string, approvedPriceField string) map[string]interface{} {

	updates := map[string]interface{}{
		"status": newStatus,
	}
	if submitDate != "" {
		updates["itemsubmitdate"] = submitDate
	}
	if target != "" {
		updates["target"] = target
	}
	if ceoComment != "" {
		updates["ceo_comment"] = ceoComment
	}
	if approvedPrice != 0 {
		updates[approvedPriceField] = approvedPrice
	}
	if auditSubmitDate != "" {
		updates["audit_submit_date"] = auditSubmitDate
	}
	if ceoApproveDate != "" {
		updates["ceo_approve_date"] = ceoApproveDate
	}
	if ceoUserName != "" {
		updates["ceo_user_name"] = ceoUserName
	}
	if len(submittedOrderNos) > 0 {
		submittedJSON := buildEpochJSON(submittedOrderNos)
		updates["submitted_order_nos"] = gorm.Expr(
			"COALESCE(submitted_order_nos, '[]'::jsonb) || ?::jsonb",
			submittedJSON,
		)
	}
	return updates
}

// hasOrderNoOverlap checks if there's any overlap between order numbers.
// Only checks the LAST list in the nested array — mirrors Flutter's item.orderNo.last logic.
func hasOrderNoOverlap(orderNoJSON datatypes.JSON, selectedOrders []string) bool {
	// Try nested [][]string first
	var orderNoData [][]string
	if err := json.Unmarshal(orderNoJSON, &orderNoData); err == nil {
		if len(orderNoData) == 0 {
			fmt.Printf("DEBUG [hasOrderNoOverlap] parsed as [][]string but empty\n")
			return false
		}
		lastList := orderNoData[len(orderNoData)-1]
		fmt.Printf("DEBUG [hasOrderNoOverlap] nested format, lastList=%v, selectedOrders=%v\n", lastList, selectedOrders)
		for _, order := range lastList {
			for _, selected := range selectedOrders {
				if order == selected {
					return true
				}
			}
		}
		return false
	}

	// Fallback: try flat []string
	var flatOrders []string
	if err := json.Unmarshal(orderNoJSON, &flatOrders); err == nil {
		fmt.Printf("DEBUG [hasOrderNoOverlap] flat format detected! flatOrders=%v, selectedOrders=%v\n", flatOrders, selectedOrders)
		for _, order := range flatOrders {
			for _, selected := range selectedOrders {
				if order == selected {
					return true
				}
			}
		}
		return false
	}

	fmt.Printf("DEBUG [hasOrderNoOverlap] failed to parse orderNoJSON as either [][]string or []string: %s\n", string(orderNoJSON))
	return false
}
