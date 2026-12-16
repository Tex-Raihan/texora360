package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// ═══════════════════════════════════════════════════════════════════════════════
// BOOKING — SEND BACK
// POST /send_back_booking
// ═══════════════════════════════════════════════════════════════════════════════

func UpdateBookingCommentAndStatus(c *gin.Context) {
	var req struct {
		BookingId       string `json:"bookingId" binding:"required"`
		BookingNumber   string `json:"bookingNumber"`
		Comment         string `json:"bookingComment"`
		Status          string `json:"status" binding:"required"`
		ApproveDate     string `json:"approveDate"`
		AuditSubmitDate string `json:"auditsubmitDate"`
		SubmitDate      string `json:"submitDate"`
		Username        string `json:"username"`
		UserRole        string `json:"userRole"`
		Items           []struct {
			ID        int    `json:"id" binding:"required"`
			ProductID int    `json:"productId" binding:"required"`
			Category  string `json:"category" binding:"required"`
			ItemName  string `json:"itemName" binding:"required"`
			USN       string `json:"usn"`
			Status    string `json:"status"`
		} `json:"items"`
		AssociatedItems []models.BookingAssociateItem `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request", "details": err.Error()})
		return
	}

	fmt.Println("\n📥 ========== UPDATE BOOKING COMMENT & STATUS ==========")
	fmt.Printf("📥 Booking ID    : %s\n", req.BookingId)
	fmt.Printf("📥 Booking Number: %s\n", req.BookingNumber)
	fmt.Printf("📥 New Status    : %s\n", req.Status)
	fmt.Printf("📥 Associated Items: %d\n", len(req.AssociatedItems))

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

	var existingRecords []models.BookingData
	if err := tx.Where("booking_id = ?", req.BookingId).Find(&existingRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch booking records"})
		return
	}
	if len(existingRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No booking records found for this Booking ID"})
		return
	}

	fmt.Printf("✅ Found %d existing booking records\n", len(existingRecords))

	currentTime := time.Now().Format("2006-01-02 15:04:05")
	metadata := getUserMetadata(c)

	for i := range existingRecords {
		b := &existingRecords[i]

		fmt.Printf("\n🔄 Updating Booking Record ID: %d (USN: %s)\n", b.ID, b.USNValue)

		b.Status = req.Status
		b.BookingComment = req.Comment
		b.BookingEditDate = currentTime

		if req.Username != "" {
			b.UserName = req.Username
		}
		if req.UserRole != "" {
			b.UserRole = req.UserRole
		}
		if req.ApproveDate != "" {
			b.ApproveDate = req.ApproveDate
		}
		if req.AuditSubmitDate != "" {
			b.AuditSubmitDate = req.AuditSubmitDate
		}
		if req.SubmitDate != "" {
			b.SubmitDate = req.SubmitDate
		}

		if len(req.AssociatedItems) > 0 {
			assocJSON, err := json.Marshal(req.AssociatedItems)
			if err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to marshal associated items"})
				return
			}
			b.AssociatedItems = datatypes.JSON(assocJSON)
		}

		if err := tx.Save(b).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update booking record", "details": err.Error()})
			return
		}

		if err := LogUpdateInternal("booking_data", fmt.Sprintf("%d", b.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log booking update: %v", err)
		}

		fmt.Printf("  ✅ Updated Booking Record ID %d\n", b.ID)
	}

	if len(req.Items) > 0 {
		fmt.Printf("\n🔧 Updating %d item statuses...\n", len(req.Items))
		for _, item := range req.Items {
			fmt.Printf("  🔧 Updating %s: %s (USN: %s) -> Status: %s\n", item.Category, item.ItemName, item.USN, item.Status)
			if err := updateItemStatus(tx, item.Category, item.ID, item.ProductID, item.ItemName, item.USN, item.Status); err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
				return
			}
			if err := LogUpdateInternal(item.Category, fmt.Sprintf("%d", item.ID), metadata); err != nil {
				log.Printf("⚠️ Failed to log item update: %v", err)
			}
		}
	}

	if err := tx.Commit().Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Println("✅ ========== BOOKING UPDATE COMMITTED ==========")

	c.JSON(http.StatusOK, gin.H{
		"message":                "Booking and selected items updated successfully",
		"booking_id":             req.BookingId,
		"booking_number":         req.BookingNumber,
		"booking_updated":        len(existingRecords),
		"items_updated":          len(req.Items),
		"associated_items_saved": len(req.AssociatedItems),
		"booking_status":         req.Status,
		"comment":                req.Comment,
		"approve_date":           req.ApproveDate,
		"auditsubmit_date":       req.AuditSubmitDate,
		"submit_date":            req.SubmitDate,
		"username":               req.Username,
		"user_role":              req.UserRole,
	})
}

// ═══════════════════════════════════════════════════════════════════════════════
// BOOKING — EDIT
// PUT /edit_booking/:bookingId
// ═══════════════════════════════════════════════════════════════════════════════

func EditBooking(c *gin.Context) {
	bookingID := c.Param("bookingId")
	if bookingID == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Booking ID is required"})
		return
	}

	var req struct {
		BookingType            string                   `json:"bookingType"`
		BookingDate            string                   `json:"bookingDate"`
		Supplier               string                   `json:"supplier"`
		SupplierContractNumber string                   `json:"supplierContractNumber"`
		Buyer                  string                   `json:"buyer"`
		BookingPlacedBy        string                   `json:"bookingPlacedBy"`
		ShippingMode           string                   `json:"shippingMode"`
		ShippingTolerance      string                   `json:"shippingTolerance"`
		Terms                  string                   `json:"terms"`
		FilePaths              []string                 `json:"filePaths"`
		TotalBookingQty        float64                  `json:"totalBookingQty"`
		TotalBookingValue      float64                  `json:"totalBookingValue"`
		AssociatedItems        []map[string]interface{} `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request payload", "details": err.Error()})
		return
	}

	fmt.Printf("========== EDIT BOOKING: %s ==========\n", bookingID)
	fmt.Printf("📋 Booking Type: %s\n", req.BookingType)
	fmt.Printf("💰 Total Qty: %.2f, Total Value: %.2f\n", req.TotalBookingQty, req.TotalBookingValue)
	fmt.Printf("📦 Associated Items Count: %d\n", len(req.AssociatedItems))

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

	var existingRecords []models.BookingData
	if err := tx.Where("booking_id = ?", bookingID).Find(&existingRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch booking records"})
		return
	}
	if len(existingRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "Booking not found"})
		return
	}

	fmt.Printf("✅ Found %d existing booking records\n", len(existingRecords))

	filePathsJSON, _ := json.Marshal(req.FilePaths)
	assocJSON, _ := json.Marshal(req.AssociatedItems)
	metadata := getUserMetadata(c)
	updatedCount := 0

	for i := range existingRecords {
		b := &existingRecords[i]

		fmt.Printf("\n🔄 Updating Booking record %d (ID: %d)\n", i+1, b.ID)

		b.BookingType = req.BookingType
		b.BookingDate = req.BookingDate
		b.Supplier = req.Supplier
		b.SupplierContractNumber = req.SupplierContractNumber
		b.Buyer = req.Buyer
		b.BookingPlacedBy = req.BookingPlacedBy
		b.ShippingMode = req.ShippingMode
		b.ShippingTolerance = req.ShippingTolerance
		b.Terms = req.Terms
		b.FilePaths = datatypes.JSON(filePathsJSON)
		b.TotalBookingQty = req.TotalBookingQty
		b.TotalBookingValue = req.TotalBookingValue
		b.AssociatedItems = datatypes.JSON(assocJSON)

		if err := tx.Save(b).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update booking record", "details": err.Error()})
			return
		}

		fmt.Printf("   ✅ Booking record updated\n")

		if err := LogUpdateInternal("booking_data", fmt.Sprintf("%d", b.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log booking update: %v", err)
		}

		if i < len(req.AssociatedItems) {
			assocItem := req.AssociatedItems[i]
			usn := fmt.Sprintf("%v", assocItem["usn"])
			if err := updateBookingItemData(tx, b, assocItem, usn); err != nil {
				fmt.Printf("   ⚠️ Warning: Failed to update item table: %v\n", err)
			} else {
				entityType := getBookingItemEntityType(b)
				entityID := getBookingItemEntityID(b)
				if entityType != "" && entityID != "" {
					if err := LogUpdateInternal(entityType, entityID, metadata); err != nil {
						log.Printf("⚠️ Failed to log item update: %v", err)
					}
				}
				fmt.Printf("   ✅ Item table updated for USN: %s\n", usn)
			}
		}

		updatedCount++
	}

	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Printf("\n========== EDIT BOOKING COMPLETE ==========\n")
	fmt.Printf("✅ Successfully updated %d booking records\n", updatedCount)

	c.JSON(http.StatusOK, gin.H{
		"message":       "Booking updated successfully",
		"updated_count": updatedCount,
		"booking_id":    bookingID,
	})
}

// ═══════════════════════════════════════════════════════════════════════════════
// BOOKING — DELETE
// DELETE /booking_delete/:bookingId
// ═══════════════════════════════════════════════════════════════════════════════

func DeleteBooking(c *gin.Context) {
	bookingId := c.Param("bookingId")

	fmt.Printf("\n========== DELETE BOOKING CALLED ==========\n")
	fmt.Printf("Booking ID to delete: %s\n", bookingId)

	if bookingId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Booking ID is required"})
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

	var bookingRecords []models.BookingData
	if err := tx.Where("booking_id = ?", bookingId).Find(&bookingRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch booking records", "details": err.Error()})
		return
	}
	if len(bookingRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No booking records found with the given Booking ID"})
		return
	}

	fmt.Printf("Found %d booking records to delete\n", len(bookingRecords))

	deletedCount := 0
	var errors []string
	affectedProducts := make(map[uint]bool)

	for idx, bookingRecord := range bookingRecords {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("Processing Booking Record [%d/%d]\n", idx+1, len(bookingRecords))
		fmt.Printf("Booking Number: %s, USN: %s\n", bookingRecord.BookingNumber, bookingRecord.USNValue)

		var associatedItems []models.BookingAssociateItem
		if len(bookingRecord.AssociatedItems) > 0 {
			if err := json.Unmarshal(bookingRecord.AssociatedItems, &associatedItems); err != nil {
				errMsg := fmt.Sprintf("Failed to decode associated items for Booking ID %d", bookingRecord.ID)
				fmt.Printf("⚠️ %s: %v\n", errMsg, err)
				errors = append(errors, errMsg)
				continue
			}
		}

		var reverted bool
		var err error

		if bookingRecord.FabricID != nil {
			fmt.Printf("🔧 Reverting Fabric ID: %d\n", *bookingRecord.FabricID)
			reverted, err = revertFabricBooking(tx, *bookingRecord.FabricID, bookingRecord.USNValue, associatedItems, &affectedProducts)
		} else if bookingRecord.TrimID != nil {
			fmt.Printf("🔧 Reverting Trim ID: %d\n", *bookingRecord.TrimID)
			reverted, err = revertTrimBooking(tx, *bookingRecord.TrimID, bookingRecord.USNValue, associatedItems, &affectedProducts)
		} else if bookingRecord.PackingID != nil {
			fmt.Printf("🔧 Reverting Packing ID: %d\n", *bookingRecord.PackingID)
			reverted, err = revertPackingBooking(tx, *bookingRecord.PackingID, bookingRecord.USNValue, associatedItems, &affectedProducts)
		} else if bookingRecord.MisID != nil {
			fmt.Printf("🔧 Reverting Mis ID: %d\n", *bookingRecord.MisID)
			reverted, err = revertMisBooking(tx, *bookingRecord.MisID, bookingRecord.USNValue, associatedItems, &affectedProducts)
		} else if bookingRecord.OtherID != nil {
			fmt.Printf("🔧 Reverting Other ID: %d\n", *bookingRecord.OtherID)
			reverted, err = revertOtherBooking(tx, *bookingRecord.OtherID, bookingRecord.USNValue, associatedItems, &affectedProducts)
		} else {
			errMsg := fmt.Sprintf("Booking record %d has no associated item category", bookingRecord.ID)
			fmt.Printf("⚠️ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		if err != nil {
			errMsg := fmt.Sprintf("Failed to revert booking record %d: %s", bookingRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}
		if !reverted {
			errMsg := fmt.Sprintf("Booking record %d: Item not found or already deleted", bookingRecord.ID)
			fmt.Printf("⚠️ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		if err := tx.Delete(&bookingRecord).Error; err != nil {
			errMsg := fmt.Sprintf("Failed to delete booking record %d: %s", bookingRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		deletedCount++
		fmt.Printf("✅ Booking record %d soft deleted successfully\n", bookingRecord.ID)
	}

	fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
	fmt.Printf("📊 DELETION SUMMARY: Total=%d  Deleted=%d  Failed=%d\n",
		len(bookingRecords), deletedCount, len(errors))

	if deletedCount == 0 {
		tx.Rollback()
		c.JSON(http.StatusBadRequest, gin.H{"error": "No booking records were deleted", "details": errors})
		return
	}

	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Printf("✅ TRANSACTION COMMITTED - BOOKING DELETED SUCCESSFULLY\n")

	response := gin.H{
		"message":       "Booking deleted successfully",
		"booking_id":    bookingId,
		"deleted_count": deletedCount,
		"total_records": len(bookingRecords),
	}
	if len(errors) > 0 {
		response["warnings"] = errors
	}
	c.JSON(http.StatusOK, response)
}

// ═══════════════════════════════════════════════════════════════════════════════
// PO — SEND BACK
// POST /send_back_po
// ═══════════════════════════════════════════════════════════════════════════════

func UpdatePOCommentAndStatus(c *gin.Context) {
	var req struct {
		POId            string `json:"poId" binding:"required"`
		PONumber        string `json:"poNumber"`
		Comment         string `json:"poComment"`
		Status          string `json:"status" binding:"required"`
		ApproveDate     string `json:"approveDate"`
		AuditSubmitDate string `json:"auditsubmitDate"`
		SubmitDate      string `json:"submitDate"`
		Username        string `json:"username"`
		UserRole        string `json:"userRole"`
		Items           []struct {
			ID        int    `json:"id" binding:"required"`
			ProductID int    `json:"productId" binding:"required"`
			Category  string `json:"category" binding:"required"`
			ItemName  string `json:"itemName" binding:"required"`
			USN       string `json:"usn"`
			Status    string `json:"status"`
		} `json:"items"`
		AssociatedItems []models.POAssociateItem `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request", "details": err.Error()})
		return
	}

	fmt.Println("\n📥 ========== UPDATE PO COMMENT & STATUS ==========")
	fmt.Printf("📥 PO ID       : %s\n", req.POId)
	fmt.Printf("📥 PO Number   : %s\n", req.PONumber)
	fmt.Printf("📥 New Status  : %s\n", req.Status)
	fmt.Printf("📥 Associated Items: %d\n", len(req.AssociatedItems))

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

	var existingRecords []models.POData
	if err := tx.Where("po_id = ?", req.POId).Find(&existingRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch PO records"})
		return
	}
	if len(existingRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No PO records found for this PO ID"})
		return
	}

	fmt.Printf("✅ Found %d existing PO records\n", len(existingRecords))

	currentTime := time.Now().Format("2006-01-02 15:04:05")
	metadata := getUserMetadata(c)

	for i := range existingRecords {
		po := &existingRecords[i]

		fmt.Printf("\n🔄 Updating PO Record ID: %d (USN: %s)\n", po.ID, po.USNValue)

		po.Status = req.Status
		po.POComment = req.Comment
		po.POEditDate = currentTime

		if req.Username != "" {
			po.UserName = req.Username
		}
		if req.UserRole != "" {
			po.UserRole = req.UserRole
		}
		if req.ApproveDate != "" {
			po.ApproveDate = req.ApproveDate
		}
		if req.AuditSubmitDate != "" {
			po.AuditSubmitDate = req.AuditSubmitDate
		}
		if req.SubmitDate != "" {
			po.SubmitDate = req.SubmitDate
		}

		if len(req.AssociatedItems) > 0 {
			assocJSON, err := json.Marshal(req.AssociatedItems)
			if err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to marshal associated items"})
				return
			}
			po.AssociatedItems = datatypes.JSON(assocJSON)
		}

		if err := tx.Save(po).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update PO record", "details": err.Error()})
			return
		}

		if err := LogUpdateInternal("po_data", fmt.Sprintf("%d", po.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PO update: %v", err)
		}

		fmt.Printf("  ✅ Updated PO Record ID %d\n", po.ID)
	}

	if len(req.Items) > 0 {
		fmt.Printf("\n🔧 Updating %d item statuses...\n", len(req.Items))
		for _, item := range req.Items {
			fmt.Printf("  🔧 Updating %s: %s (USN: %s) -> Status: %s\n", item.Category, item.ItemName, item.USN, item.Status)
			if err := updateItemStatus(tx, item.Category, item.ID, item.ProductID, item.ItemName, item.USN, item.Status); err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
				return
			}
			if err := LogUpdateInternal(item.Category, fmt.Sprintf("%d", item.ID), metadata); err != nil {
				log.Printf("⚠️ Failed to log item update: %v", err)
			}
		}
	}

	if err := tx.Commit().Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Println("✅ ========== PO UPDATE COMMITTED ==========")

	c.JSON(http.StatusOK, gin.H{
		"message":                "PO and selected items updated successfully",
		"po_id":                  req.POId,
		"po_number":              req.PONumber,
		"po_updated":             len(existingRecords),
		"items_updated":          len(req.Items),
		"associated_items_saved": len(req.AssociatedItems),
		"po_status":              req.Status,
		"comment":                req.Comment,
		"approve_date":           req.ApproveDate,
		"auditsubmit_date":       req.AuditSubmitDate,
		"submit_date":            req.SubmitDate,
		"username":               req.Username,
		"user_role":              req.UserRole,
	})
}

// ═══════════════════════════════════════════════════════════════════════════════
// PO — EDIT
// PUT /edit_po/:poId
// ═══════════════════════════════════════════════════════════════════════════════

func EditPO(c *gin.Context) {
	poID := c.Param("poId")
	if poID == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PO ID is required"})
		return
	}

	var req struct {
		PINumber        string                   `json:"piNumber"`
		InvoiceTo       string                   `json:"invoiceTo"`
		ShippingAddress string                   `json:"shippingAddress"`
		VendorNo        string                   `json:"vendorNo"`
		SupplierName    string                   `json:"supplierName"`
		Address         string                   `json:"address"`
		SAPPONumber     string                   `json:"sapPoNumber"`
		PODate          string                   `json:"poDate"`
		POEntryDate     string                   `json:"poEntryDate"`
		Currency        string                   `json:"currency"`
		TermsOfPayment  string                   `json:"termsOfPayment"`
		ModeOfPayment   string                   `json:"modeOfPayment"`
		DeliveryTerm    string                   `json:"deliveryTerm"`
		FreightCharge   float64                  `json:"freightCharge"`
		InsuranceCharge float64                  `json:"insuranceCharge"`
		UnplannedCost   float64                  `json:"unplannedCost"`
		OthersCharge    float64                  `json:"othersCharge"`
		Discount        float64                  `json:"discount"`
		FinalNetValue   float64                  `json:"finalNetValue"`
		AmountInWords   string                   `json:"amountInWords"`
		TermsConditions string                   `json:"termsConditions"`
		TotalOrderQty   float64                  `json:"totalOrderQty"`
		TotalGrossValue float64                  `json:"totalGrossValue"`
		TotalVAT        float64                  `json:"totalVat"`
		TotalNetValue   float64                  `json:"totalNetValue"`
		AssociatedItems []map[string]interface{} `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request payload", "details": err.Error()})
		return
	}

	fmt.Printf("========== EDIT PO: %s ==========\n", poID)
	fmt.Printf("💰 Total Order Qty: %.2f, Total Net Value: %.2f\n", req.TotalOrderQty, req.TotalNetValue)
	fmt.Printf("📦 Associated Items Count: %d\n", len(req.AssociatedItems))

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

	var existingRecords []models.POData
	if err := tx.Where("po_id = ?", poID).Find(&existingRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch PO records"})
		return
	}
	if len(existingRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "PO not found"})
		return
	}

	fmt.Printf("✅ Found %d existing PO records\n", len(existingRecords))

	assocJSON, _ := json.Marshal(req.AssociatedItems)
	metadata := getUserMetadata(c)
	updatedCount := 0

	for i := range existingRecords {
		po := &existingRecords[i]

		fmt.Printf("\n🔄 Updating PO record %d (ID: %d)\n", i+1, po.ID)

		po.PINumber = req.PINumber
		po.InvoiceTo = req.InvoiceTo
		po.ShippingAddress = req.ShippingAddress
		po.VendorNo = req.VendorNo
		po.SupplierName = req.SupplierName
		po.Address = req.Address
		po.SAPPONumber = req.SAPPONumber
		po.PODate = req.PODate
		po.POEntryDate = req.POEntryDate
		po.Currency = req.Currency
		po.TermsOfPayment = req.TermsOfPayment
		po.ModeOfPayment = req.ModeOfPayment
		po.DeliveryTerm = req.DeliveryTerm
		po.FreightCharge = req.FreightCharge
		po.InsuranceCharge = req.InsuranceCharge
		po.UnplannedCost = req.UnplannedCost
		po.OthersCharge = req.OthersCharge
		po.Discount = req.Discount
		po.FinalNetValue = req.FinalNetValue
		po.AmountInWords = req.AmountInWords
		po.TermsConditions = req.TermsConditions
		po.TotalOrderQty = req.TotalOrderQty
		po.TotalGrossValue = req.TotalGrossValue
		po.TotalVAT = req.TotalVAT
		po.TotalNetValue = req.TotalNetValue
		po.AssociatedItems = datatypes.JSON(assocJSON)

		if err := tx.Save(po).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update PO record", "details": err.Error()})
			return
		}

		fmt.Printf("   ✅ PO record updated\n")

		if err := LogUpdateInternal("po_data", fmt.Sprintf("%d", po.ID), metadata); err != nil {
			log.Printf("⚠️ Failed to log PO update: %v", err)
		}

		if i < len(req.AssociatedItems) {
			assocItem := req.AssociatedItems[i]
			usn := fmt.Sprintf("%v", assocItem["usn"])
			if err := updatePOItemData(tx, po, assocItem, usn); err != nil {
				fmt.Printf("   ⚠️ Warning: Failed to update item table: %v\n", err)
			} else {
				entityType := getPOItemEntityType(po)
				entityID := getPOItemEntityID(po)
				if entityType != "" && entityID != "" {
					if err := LogUpdateInternal(entityType, entityID, metadata); err != nil {
						log.Printf("⚠️ Failed to log item update: %v", err)
					}
				}
				fmt.Printf("   ✅ Item table updated for USN: %s\n", usn)
			}
		}

		updatedCount++
	}

	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Printf("\n========== EDIT PO COMPLETE ==========\n")
	fmt.Printf("✅ Successfully updated %d PO records\n", updatedCount)

	c.JSON(http.StatusOK, gin.H{
		"message":       "PO updated successfully",
		"updated_count": updatedCount,
		"po_id":         poID,
	})
}

// ═══════════════════════════════════════════════════════════════════════════════
// PO — DELETE
// DELETE /po_delete/:poId
// ═══════════════════════════════════════════════════════════════════════════════

func DeletePO(c *gin.Context) {
	poId := c.Param("poId")

	fmt.Printf("\n========== DELETE PO CALLED ==========\n")
	fmt.Printf("PO ID to delete: %s\n", poId)

	if poId == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "PO ID is required"})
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

	var poRecords []models.POData
	if err := tx.Where("po_id = ?", poId).Find(&poRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch PO records", "details": err.Error()})
		return
	}
	if len(poRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No PO records found with the given PO ID"})
		return
	}

	fmt.Printf("Found %d PO records to delete\n", len(poRecords))

	deletedCount := 0
	var errors []string
	affectedProducts := make(map[uint]bool)

	for idx, poRecord := range poRecords {
		fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
		fmt.Printf("Processing PO Record [%d/%d]\n", idx+1, len(poRecords))
		fmt.Printf("PO Number: %s, USN: %s\n", poRecord.PONumber, poRecord.USNValue)

		var associatedItems []models.POAssociateItem
		if len(poRecord.AssociatedItems) > 0 {
			if err := json.Unmarshal(poRecord.AssociatedItems, &associatedItems); err != nil {
				errMsg := fmt.Sprintf("Failed to decode associated items for PO ID %d", poRecord.ID)
				fmt.Printf("⚠️ %s: %v\n", errMsg, err)
				errors = append(errors, errMsg)
				continue
			}
		}

		var reverted bool
		var err error

		if poRecord.FabricID != nil {
			fmt.Printf("🔧 Reverting Fabric ID: %d\n", *poRecord.FabricID)
			reverted, err = revertFabricPO(tx, *poRecord.FabricID, poRecord.USNValue, associatedItems, &affectedProducts)
		} else if poRecord.TrimID != nil {
			fmt.Printf("🔧 Reverting Trim ID: %d\n", *poRecord.TrimID)
			reverted, err = revertTrimPO(tx, *poRecord.TrimID, poRecord.USNValue, associatedItems, &affectedProducts)
		} else if poRecord.PackingID != nil {
			fmt.Printf("🔧 Reverting Packing ID: %d\n", *poRecord.PackingID)
			reverted, err = revertPackingPO(tx, *poRecord.PackingID, poRecord.USNValue, associatedItems, &affectedProducts)
		} else if poRecord.MisID != nil {
			fmt.Printf("🔧 Reverting Mis ID: %d\n", *poRecord.MisID)
			reverted, err = revertMisPO(tx, *poRecord.MisID, poRecord.USNValue, associatedItems, &affectedProducts)
		} else if poRecord.OtherID != nil {
			fmt.Printf("🔧 Reverting Other ID: %d\n", *poRecord.OtherID)
			reverted, err = revertOtherPO(tx, *poRecord.OtherID, poRecord.USNValue, associatedItems, &affectedProducts)
		} else {
			errMsg := fmt.Sprintf("PO record %d has no associated item category", poRecord.ID)
			fmt.Printf("⚠️ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		if err != nil {
			errMsg := fmt.Sprintf("Failed to revert PO record %d: %s", poRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}
		if !reverted {
			errMsg := fmt.Sprintf("PO record %d: Item not found or already deleted", poRecord.ID)
			fmt.Printf("⚠️ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		if err := tx.Delete(&poRecord).Error; err != nil {
			errMsg := fmt.Sprintf("Failed to delete PO record %d: %s", poRecord.ID, err.Error())
			fmt.Printf("❌ %s\n", errMsg)
			errors = append(errors, errMsg)
			continue
		}

		deletedCount++
		fmt.Printf("✅ PO record %d soft deleted successfully\n", poRecord.ID)
	}

	fmt.Printf("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")
	fmt.Printf("📊 DELETION SUMMARY: Total=%d  Deleted=%d  Failed=%d\n",
		len(poRecords), deletedCount, len(errors))

	if deletedCount == 0 {
		tx.Rollback()
		c.JSON(http.StatusBadRequest, gin.H{"error": "No PO records were deleted", "details": errors})
		return
	}

	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	fmt.Printf("✅ TRANSACTION COMMITTED - PO DELETED SUCCESSFULLY\n")

	response := gin.H{
		"message":       "PO deleted successfully",
		"po_id":         poId,
		"deleted_count": deletedCount,
		"total_records": len(poRecords),
	}
	if len(errors) > 0 {
		response["warnings"] = errors
	}
	c.JSON(http.StatusOK, response)
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED ITEM STATUS HELPER  (avoids duplicating the switch in every controller)
// ═══════════════════════════════════════════════════════════════════════════════

func updateItemStatus(tx *gorm.DB, category string, itemID, productID int, itemName, usn, status string) error {
	switch strings.ToLower(category) {
	case "fabrics", "fabric":
		q := tx.Model(&models.Fabric{}).Where("product_id = ? AND fabric_name = ?", itemID, itemName)
		if usn != "" {
			q = q.Where("usn = ?", usn)
		}
		return q.Update("status", status).Error
	case "trims", "trim":
		q := tx.Model(&models.Trim{}).Where("product_id = ? AND item = ?", productID, itemName)
		if usn != "" {
			q = q.Where("usn = ?", usn)
		}
		return q.Update("status", status).Error
	case "packing":
		q := tx.Model(&models.Packing{}).Where("product_id = ? AND item = ?", productID, itemName)
		if usn != "" {
			q = q.Where("usn = ?", usn)
		}
		return q.Update("status", status).Error
	case "mis":
		q := tx.Model(&models.Mis{}).Where("product_id = ? AND item_type = ?", productID, itemName)
		if usn != "" {
			q = q.Where("usn = ?", usn)
		}
		return q.Update("status", status).Error
	case "other":
		q := tx.Model(&models.Other{}).Where("product_id = ? AND item_type = ?", productID, itemName)
		if usn != "" {
			q = q.Where("usn = ?", usn)
		}
		return q.Update("status", status).Error
	default:
		return fmt.Errorf("unknown category: %s", category)
	}
}

// ═══════════════════════════════════════════════════════════════════════════════
// BOOKING REVERT HELPERS  (mirror revertFabricPI signature exactly)
// ═══════════════════════════════════════════════════════════════════════════════

func revertFabricBooking(tx *gorm.DB, fabricID uint, usn string, assocItems []models.BookingAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var fabric models.Fabric
	if err := tx.Where("id = ? AND usn = ?", fabricID, usn).First(&fabric).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find fabric: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			fabric.TotalEarlierBookedQty -= assoc.TotalMatQty
			if fabric.TotalEarlierBookedQty < 0 {
				fabric.TotalEarlierBookedQty = 0
			}
			fabric.EarlierSizeBreakdown = subtractSizeBreakdown(fabric.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
			fmt.Printf("   ✅ Reverted Fabric booking — Subtracted TotalMatQty: %.2f\n", assoc.TotalMatQty)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.BookingData{}).Where("fabric_id = ?", fabricID).Count(&remainingCount)
	if err := tx.Save(&fabric).Error; err != nil {
		return false, fmt.Errorf("failed to update fabric: %w", err)
	}
	(*affectedProducts)[fabric.ProductID] = true
	return true, nil
}

func revertTrimBooking(tx *gorm.DB, trimID uint, usn string, assocItems []models.BookingAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var trim models.Trim
	if err := tx.Where("id = ? AND usn = ?", trimID, usn).First(&trim).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find trim: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			trim.TotalEarlierBookedQty -= assoc.TotalMatQty
			if trim.TotalEarlierBookedQty < 0 {
				trim.TotalEarlierBookedQty = 0
			}
			trim.EarlierSizeBreakdown = subtractSizeBreakdown(trim.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.BookingData{}).Where("trim_id = ?", trimID).Count(&remainingCount)
	if err := tx.Save(&trim).Error; err != nil {
		return false, fmt.Errorf("failed to update trim: %w", err)
	}
	(*affectedProducts)[trim.ProductID] = true
	return true, nil
}

func revertPackingBooking(tx *gorm.DB, packingID uint, usn string, assocItems []models.BookingAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var packing models.Packing
	if err := tx.Where("id = ? AND usn = ?", packingID, usn).First(&packing).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find packing: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			packing.TotalEarlierBookedQty -= assoc.TotalMatQty
			if packing.TotalEarlierBookedQty < 0 {
				packing.TotalEarlierBookedQty = 0
			}
			packing.EarlierSizeBreakdown = subtractSizeBreakdown(packing.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.BookingData{}).Where("packing_id = ?", packingID).Count(&remainingCount)
	if err := tx.Save(&packing).Error; err != nil {
		return false, fmt.Errorf("failed to update packing: %w", err)
	}
	(*affectedProducts)[packing.ProductID] = true
	return true, nil
}

func revertMisBooking(tx *gorm.DB, misID uint, usn string, assocItems []models.BookingAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var mis models.Mis
	if err := tx.Where("id = ? AND usn = ?", misID, usn).First(&mis).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find mis: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			mis.TotalEarlierBookedQty -= assoc.TotalMatQty
			if mis.TotalEarlierBookedQty < 0 {
				mis.TotalEarlierBookedQty = 0
			}
			mis.EarlierSizeBreakdown = subtractSizeBreakdown(mis.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.BookingData{}).Where("mis_id = ?", misID).Count(&remainingCount)
	if err := tx.Save(&mis).Error; err != nil {
		return false, fmt.Errorf("failed to update mis: %w", err)
	}
	(*affectedProducts)[mis.ProductID] = true
	return true, nil
}

func revertOtherBooking(tx *gorm.DB, otherID uint, usn string, assocItems []models.BookingAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var other models.Other
	if err := tx.Where("id = ? AND usn = ?", otherID, usn).First(&other).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find other: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			other.TotalEarlierBookedQty -= assoc.TotalMatQty
			if other.TotalEarlierBookedQty < 0 {
				other.TotalEarlierBookedQty = 0
			}
			other.EarlierSizeBreakdown = subtractSizeBreakdown(other.EarlierSizeBreakdown, assoc.SizeWiseNewMatBookingQty)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.BookingData{}).Where("other_id = ?", otherID).Count(&remainingCount)
	if err := tx.Save(&other).Error; err != nil {
		return false, fmt.Errorf("failed to update other: %w", err)
	}
	(*affectedProducts)[other.ProductID] = true
	return true, nil
}

// ═══════════════════════════════════════════════════════════════════════════════
// PO REVERT HELPERS  (mirror revertFabricPI signature exactly)
// ═══════════════════════════════════════════════════════════════════════════════

func revertFabricPO(tx *gorm.DB, fabricID uint, usn string, assocItems []models.POAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var fabric models.Fabric
	if err := tx.Where("id = ? AND usn = ?", fabricID, usn).First(&fabric).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find fabric: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			fabric.TotalPiQty -= assoc.OrderQty
			fabric.TotalPiValue -= assoc.GrossValue
			if fabric.TotalPiQty < 0 {
				fabric.TotalPiQty = 0
			}
			if fabric.TotalPiValue < 0 {
				fabric.TotalPiValue = 0
			}
			fmt.Printf("   ✅ Reverted Fabric PO — OrderQty: %.2f  GrossValue: %.2f\n", assoc.OrderQty, assoc.GrossValue)
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.POData{}).Where("fabric_id = ?", fabricID).Count(&remainingCount)
	if err := tx.Save(&fabric).Error; err != nil {
		return false, fmt.Errorf("failed to update fabric: %w", err)
	}
	(*affectedProducts)[fabric.ProductID] = true
	return true, nil
}

func revertTrimPO(tx *gorm.DB, trimID uint, usn string, assocItems []models.POAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var trim models.Trim
	if err := tx.Where("id = ? AND usn = ?", trimID, usn).First(&trim).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find trim: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			trim.TotalPiQty -= assoc.OrderQty
			trim.TotalPiValue -= assoc.GrossValue
			if trim.TotalPiQty < 0 {
				trim.TotalPiQty = 0
			}
			if trim.TotalPiValue < 0 {
				trim.TotalPiValue = 0
			}
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.POData{}).Where("trim_id = ?", trimID).Count(&remainingCount)
	if err := tx.Save(&trim).Error; err != nil {
		return false, fmt.Errorf("failed to update trim: %w", err)
	}
	(*affectedProducts)[trim.ProductID] = true
	return true, nil
}

func revertPackingPO(tx *gorm.DB, packingID uint, usn string, assocItems []models.POAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var packing models.Packing
	if err := tx.Where("id = ? AND usn = ?", packingID, usn).First(&packing).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find packing: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			packing.TotalPiQty -= assoc.OrderQty
			packing.TotalPiValue -= assoc.GrossValue
			if packing.TotalPiQty < 0 {
				packing.TotalPiQty = 0
			}
			if packing.TotalPiValue < 0 {
				packing.TotalPiValue = 0
			}
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.POData{}).Where("packing_id = ?", packingID).Count(&remainingCount)
	if err := tx.Save(&packing).Error; err != nil {
		return false, fmt.Errorf("failed to update packing: %w", err)
	}
	(*affectedProducts)[packing.ProductID] = true
	return true, nil
}

func revertMisPO(tx *gorm.DB, misID uint, usn string, assocItems []models.POAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var mis models.Mis
	if err := tx.Where("id = ? AND usn = ?", misID, usn).First(&mis).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find mis: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			mis.TotalPiQty -= assoc.OrderQty
			mis.TotalPiValue -= assoc.GrossValue
			if mis.TotalPiQty < 0 {
				mis.TotalPiQty = 0
			}
			if mis.TotalPiValue < 0 {
				mis.TotalPiValue = 0
			}
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.POData{}).Where("mis_id = ?", misID).Count(&remainingCount)
	if err := tx.Save(&mis).Error; err != nil {
		return false, fmt.Errorf("failed to update mis: %w", err)
	}
	(*affectedProducts)[mis.ProductID] = true
	return true, nil
}

func revertOtherPO(tx *gorm.DB, otherID uint, usn string, assocItems []models.POAssociateItem, affectedProducts *map[uint]bool) (bool, error) {
	var other models.Other
	if err := tx.Where("id = ? AND usn = ?", otherID, usn).First(&other).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return false, nil
		}
		return false, fmt.Errorf("failed to find other: %w", err)
	}
	for _, assoc := range assocItems {
		if assoc.USN == usn {
			other.TotalPiQty -= assoc.OrderQty
			other.TotalPiValue -= assoc.GrossValue
			if other.TotalPiQty < 0 {
				other.TotalPiQty = 0
			}
			if other.TotalPiValue < 0 {
				other.TotalPiValue = 0
			}
			break
		}
	}
	var remainingCount int64
	tx.Model(&models.POData{}).Where("other_id = ?", otherID).Count(&remainingCount)
	if err := tx.Save(&other).Error; err != nil {
		return false, fmt.Errorf("failed to update other: %w", err)
	}
	(*affectedProducts)[other.ProductID] = true
	return true, nil
}

// ═══════════════════════════════════════════════════════════════════════════════
// EDIT ITEM DATA HELPERS  (mirror updateItemWithPIData)
// ═══════════════════════════════════════════════════════════════════════════════

func updateBookingItemData(tx *gorm.DB, b *models.BookingData, item map[string]interface{}, usn string) error {
	totalMatQty := parseFloat(item["totalMatQty"])
	sizeWiseBreakdown := fmt.Sprintf("%v", item["sizeWiseNewMatBookingQty"])

	fmt.Printf("📊 Updating Booking Item Table:\n")
	fmt.Printf("   Total Mat Qty: %.4f\n", totalMatQty)

	updateData := map[string]interface{}{
		"total_earlier_booked_qty": totalMatQty,
		"earlier_size_breakdown":   sizeWiseBreakdown,
	}

	if b.FabricID != nil {
		return tx.Model(&models.Fabric{}).Where("id = ?", *b.FabricID).Updates(updateData).Error
	} else if b.TrimID != nil {
		return tx.Model(&models.Trim{}).Where("id = ?", *b.TrimID).Updates(updateData).Error
	} else if b.PackingID != nil {
		return tx.Model(&models.Packing{}).Where("id = ?", *b.PackingID).Updates(updateData).Error
	} else if b.MisID != nil {
		return tx.Model(&models.Mis{}).Where("id = ?", *b.MisID).Updates(updateData).Error
	} else if b.OtherID != nil {
		return tx.Model(&models.Other{}).Where("id = ?", *b.OtherID).Updates(updateData).Error
	}
	return fmt.Errorf("no item ID found in booking record")
}

func updatePOItemData(tx *gorm.DB, po *models.POData, item map[string]interface{}, usn string) error {
	orderQty := parseFloat(item["orderQty"])
	price := parseFloat(item["price"])
	grossValue := orderQty * price // recalculate server-side like PI does

	fmt.Printf("📊 Updating PO Item Table:\n")
	fmt.Printf("   Order Qty: %.4f  Price: %.4f  Gross Value (calc): %.4f\n", orderQty, price, grossValue)

	updateData := map[string]interface{}{
		"total_pi_qty":   orderQty,
		"total_pi_price": price,
		"total_pi_value": grossValue,
	}

	if po.FabricID != nil {
		return tx.Model(&models.Fabric{}).Where("id = ?", *po.FabricID).Updates(updateData).Error
	} else if po.TrimID != nil {
		return tx.Model(&models.Trim{}).Where("id = ?", *po.TrimID).Updates(updateData).Error
	} else if po.PackingID != nil {
		return tx.Model(&models.Packing{}).Where("id = ?", *po.PackingID).Updates(updateData).Error
	} else if po.MisID != nil {
		return tx.Model(&models.Mis{}).Where("id = ?", *po.MisID).Updates(updateData).Error
	} else if po.OtherID != nil {
		return tx.Model(&models.Other{}).Where("id = ?", *po.OtherID).Updates(updateData).Error
	}
	return fmt.Errorf("no item ID found in PO record")
}

// ═══════════════════════════════════════════════════════════════════════════════
// ENTITY TYPE / ID HELPERS  (mirror getItemEntityType / getItemEntityID)
// ═══════════════════════════════════════════════════════════════════════════════

func getBookingItemEntityType(b *models.BookingData) string {
	if b.FabricID != nil {
		return "fabric"
	} else if b.TrimID != nil {
		return "trim"
	} else if b.PackingID != nil {
		return "packing"
	} else if b.MisID != nil {
		return "mis"
	} else if b.OtherID != nil {
		return "other"
	}
	return ""
}

func getBookingItemEntityID(b *models.BookingData) string {
	if b.FabricID != nil {
		return fmt.Sprintf("%d", *b.FabricID)
	} else if b.TrimID != nil {
		return fmt.Sprintf("%d", *b.TrimID)
	} else if b.PackingID != nil {
		return fmt.Sprintf("%d", *b.PackingID)
	} else if b.MisID != nil {
		return fmt.Sprintf("%d", *b.MisID)
	} else if b.OtherID != nil {
		return fmt.Sprintf("%d", *b.OtherID)
	}
	return ""
}

func getPOItemEntityType(po *models.POData) string {
	if po.FabricID != nil {
		return "fabric"
	} else if po.TrimID != nil {
		return "trim"
	} else if po.PackingID != nil {
		return "packing"
	} else if po.MisID != nil {
		return "mis"
	} else if po.OtherID != nil {
		return "other"
	}
	return ""
}

func getPOItemEntityID(po *models.POData) string {
	if po.FabricID != nil {
		return fmt.Sprintf("%d", *po.FabricID)
	} else if po.TrimID != nil {
		return fmt.Sprintf("%d", *po.TrimID)
	} else if po.PackingID != nil {
		return fmt.Sprintf("%d", *po.PackingID)
	} else if po.MisID != nil {
		return fmt.Sprintf("%d", *po.MisID)
	} else if po.OtherID != nil {
		return fmt.Sprintf("%d", *po.OtherID)
	}
	return ""
}

// subtractSizeBreakdown subtracts a JSON size breakdown string from an existing one.
// Format: `[{"size":"S","qty":1000}]`
func subtractSizeBreakdown(existing string, toSubtract string) string {
	type SizeQty struct {
		Size string  `json:"size"`
		Qty  float64 `json:"qty"`
	}

	existingMap := make(map[string]float64)
	if existing != "" {
		var list []SizeQty
		if err := json.Unmarshal([]byte(existing), &list); err == nil {
			for _, sq := range list {
				existingMap[sq.Size] = sq.Qty
			}
		}
	}
	if toSubtract != "" {
		var list []SizeQty
		if err := json.Unmarshal([]byte(toSubtract), &list); err == nil {
			for _, sq := range list {
				existingMap[sq.Size] -= sq.Qty
				if existingMap[sq.Size] < 0 {
					existingMap[sq.Size] = 0
				}
			}
		}
	}

	result := make([]SizeQty, 0, len(existingMap))
	for size, qty := range existingMap {
		result = append(result, SizeQty{Size: size, Qty: qty})
	}
	merged, _ := json.Marshal(result)
	return string(merged)
}