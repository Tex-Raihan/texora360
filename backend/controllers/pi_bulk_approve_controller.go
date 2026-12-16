package controllers

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"crud-api/config"
	models "crud-api/model"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

type BulkApprovePIRequest struct {
	PIIDs       []string `json:"piIds" binding:"required"`
	CeoComment  string   `json:"piCeoComment"`
	ApproveDate string   `json:"approveDate"`
}

type bulkPIItemUpdate struct {
	ID        int
	ProductID int
	Category  string
	ItemName  string
	USN       string
	Status    string
}

func BulkApprovePI(c *gin.Context) {
	var req BulkApprovePIRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request", "details": err.Error()})
		return
	}
	if len(req.PIIDs) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "piIds is required"})
		return
	}

	approveDate := req.ApproveDate
	if approveDate == "" {
		approveDate = time.Now().UTC().Format(time.RFC3339)
	}

	username := ""
	if name, exists := c.Get("userName"); exists {
		username, _ = name.(string)
	}
	userRole := "ceo"
	if role, exists := c.Get("role"); exists {
		if value, ok := role.(string); ok && value != "" {
			userRole = value
		}
	}

	tx := config.DB.Begin()
	if tx.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to start transaction"})
		return
	}

	successIDs := []string{}
	failed := []gin.H{}
	totalPIUpdated := 0
	totalItemsUpdated := int64(0)
	metadata := getUserMetadata(c)

	for i, piID := range uniqueStrings(req.PIIDs) {
		piID = strings.TrimSpace(piID)
		if piID == "" {
			continue
		}

		savePoint := fmt.Sprintf("pi_bulk_approve_%d", i)
		tx.SavePoint(savePoint)

		piUpdated, itemRows, err := approveOnePI(tx, piID, req.CeoComment, approveDate, username, userRole, metadata)
		if err != nil {
			tx.RollbackTo(savePoint)
			failed = append(failed, gin.H{"id": piID, "error": err.Error()})
			continue
		}

		successIDs = append(successIDs, piID)
		totalPIUpdated += piUpdated
		totalItemsUpdated += itemRows
	}

	if err := tx.Commit().Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit transaction", "details": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message":       "Selected PIs approved successfully",
		"successIds":    successIDs,
		"failed":        failed,
		"approved":      len(successIDs),
		"failedCount":   len(failed),
		"pi_updated":    totalPIUpdated,
		"items_updated": totalItemsUpdated,
		"pi_status":     "8200_pi_approved",
		"item_status":   "505_pi_approved",
		"approve_date":  approveDate,
	})
}

func approveOnePI(tx *gorm.DB, piID, ceoComment, approveDate, username, userRole string, metadata models.UpdateMetadata) (int, int64, error) {
	var records []models.PIData
	if err := tx.Where("pi_id = ?", piID).Find(&records).Error; err != nil {
		return 0, 0, fmt.Errorf("failed to fetch PI records: %w", err)
	}
	if len(records) == 0 {
		return 0, 0, fmt.Errorf("no PI records found")
	}

	associatedItems, itemUpdates, err := buildBulkPIApprovalItems(records)
	if err != nil {
		return 0, 0, err
	}
	if len(itemUpdates) == 0 {
		return 0, 0, fmt.Errorf("no associated items found")
	}

	associatedJSON, err := json.Marshal(associatedItems)
	if err != nil {
		return 0, 0, fmt.Errorf("failed to marshal associated items: %w", err)
	}

	currentTime := time.Now().Format("2006-01-02 15:04:05")
	for i := range records {
		pi := &records[i]
		pi.Status = "8200_pi_approved"
		pi.PIEditDate = currentTime
		pi.PICEOComment = ceoComment
		pi.ApproveDate = approveDate
		pi.AssociatedItems = datatypes.JSON(associatedJSON)
		if username != "" {
			pi.CEOUserName = username
			pi.UserName = username
		}
		if userRole != "" {
			pi.CEOUserRole = userRole
			pi.UserRole = userRole
		}

		if err := tx.Save(pi).Error; err != nil {
			return 0, 0, fmt.Errorf("failed to update PI record %d: %w", pi.ID, err)
		}
		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", pi.ID), metadata); err != nil {
			fmt.Printf("Failed to log PI update: %v\n", err)
		}
	}

	var totalRows int64
	for _, item := range itemUpdates {
		rows, err := updateBulkPIItemStatus(tx, item, metadata)
		if err != nil {
			return 0, totalRows, err
		}
		totalRows += rows
	}

	return len(records), totalRows, nil
}

func buildBulkPIApprovalItems(records []models.PIData) ([]models.AssociateItem, []bulkPIItemUpdate, error) {
	uniqueAssociated := map[string]models.AssociateItem{}
	uniqueItems := map[string]bulkPIItemUpdate{}

	for _, record := range records {
		var associated []models.AssociateItem
		if len(record.AssociatedItems) > 0 {
			if err := json.Unmarshal(record.AssociatedItems, &associated); err != nil {
				return nil, nil, fmt.Errorf("failed to parse associated items for PI %d: %w", record.PIID, err)
			}
		}

		for _, item := range associated {
			csNumber := strings.TrimSpace(item.CSNumber)
			usn := strings.TrimSpace(item.USN)
			key := csNumber + ":" + usn
			if key == ":" {
				continue
			}

			if _, ok := uniqueAssociated[key]; !ok {
				uniqueAssociated[key] = item
			}
			if _, ok := uniqueItems[key]; ok {
				continue
			}

			itemName, category := splitPIAssociatedItemName(item.ItemName)
			if category == "" {
				category = categoryFromPIRecord(record)
			}
			productID := productIDFromCSNumber(csNumber)

			uniqueItems[key] = bulkPIItemUpdate{
				ProductID: productID,
				Category:  category,
				ItemName:  itemName,
				USN:       usn,
				Status:    "505_pi_approved",
			}
		}
	}

	associatedItems := make([]models.AssociateItem, 0, len(uniqueAssociated))
	for _, item := range uniqueAssociated {
		associatedItems = append(associatedItems, item)
	}

	itemUpdates := make([]bulkPIItemUpdate, 0, len(uniqueItems))
	for _, item := range uniqueItems {
		if item.ProductID == 0 || item.Category == "" || item.ItemName == "" {
			continue
		}
		itemUpdates = append(itemUpdates, item)
	}

	return associatedItems, itemUpdates, nil
}

func updateBulkPIItemStatus(tx *gorm.DB, item bulkPIItemUpdate, metadata models.UpdateMetadata) (int64, error) {
	var query *gorm.DB
	logType := strings.ToLower(item.Category)

	switch strings.ToLower(item.Category) {
	case "fabrics", "fabric":
		query = tx.Model(&models.Fabric{}).Where("product_id = ? AND fabric_name = ?", item.ProductID, item.ItemName)
		logType = "fabric"
	case "trims", "trim", "stitching trim":
		query = tx.Model(&models.Trim{}).Where("product_id = ? AND item = ?", item.ProductID, item.ItemName)
		logType = "trim"
	case "packing":
		query = tx.Model(&models.Packing{}).Where("product_id = ? AND item = ?", item.ProductID, item.ItemName)
	case "mis", "subcontracting":
		query = tx.Model(&models.Mis{}).Where("product_id = ? AND item_type = ?", item.ProductID, item.ItemName)
		logType = "mis"
	case "other", "other charge":
		query = tx.Model(&models.Other{}).Where("product_id = ? AND item_type = ?", item.ProductID, item.ItemName)
		logType = "other"
	default:
		return 0, fmt.Errorf("unknown category: %s", item.Category)
	}

	if item.USN != "" {
		query = query.Where("usn = ?", item.USN)
	}

	result := query.Update("status", item.Status)
	if result.Error != nil {
		return 0, fmt.Errorf("failed to update %s status: %w", item.Category, result.Error)
	}

	if err := LogUpdateInternal(logType, fmt.Sprintf("%d", item.ID), metadata); err != nil {
		fmt.Printf("Failed to log %s update: %v\n", logType, err)
	}

	return result.RowsAffected, nil
}

func splitPIAssociatedItemName(value string) (string, string) {
	parts := strings.Split(value, " - ")
	if len(parts) > 1 {
		return strings.TrimSpace(parts[0]), strings.TrimSpace(parts[1])
	}
	return strings.TrimSpace(value), ""
}

func categoryFromPIRecord(record models.PIData) string {
	switch {
	case record.FabricID != nil:
		return "fabric"
	case record.TrimID != nil:
		return "trim"
	case record.PackingID != nil:
		return "packing"
	case record.MisID != nil:
		return "mis"
	case record.OtherID != nil:
		return "other"
	default:
		return ""
	}
}

func productIDFromCSNumber(csNumber string) int {
	parts := strings.Split(csNumber, "-")
	if len(parts) == 0 {
		return 0
	}
	id, _ := strconv.Atoi(strings.TrimSpace(parts[len(parts)-1]))
	return id
}

func uniqueStrings(values []string) []string {
	seen := map[string]struct{}{}
	result := make([]string, 0, len(values))
	for _, value := range values {
		value = strings.TrimSpace(value)
		if value == "" {
			continue
		}
		if _, ok := seen[value]; ok {
			continue
		}
		seen[value] = struct{}{}
		result = append(result, value)
	}
	return result
}
