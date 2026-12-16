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
)

func UpdatePICommentAndStatus(c *gin.Context) {
	var req struct {
		PIId            string `json:"piId" binding:"required"`
		PINumber        string `json:"piNumber"`
		Comment         string `json:"piComment"`
		CeoComment      string `json:"piCeoComment"`
		Status          string `json:"status" binding:"required"`
		ApproveDate     string `json:"approveDate"`
		AuditSubmitDate string `json:"auditsubmitDate"`
		SubmitDate      string `json:"submitDate"`
		Username        string `json:"username"`
		UserRole        string `json:"userRole"`
		IsCEO           bool   `json:"isCeo"`
		Items           []struct {
			ID        int    `json:"id" binding:"required"`
			ProductID int    `json:"productId" binding:"required"`
			Category  string `json:"category" binding:"required"`
			ItemName  string `json:"itemName" binding:"required"`
			USN       string `json:"usn"`
			Status    string `json:"status"`
		} `json:"items"`
		AssociatedItems []models.AssociateItem `json:"associatedItems"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request", "details": err.Error()})
		return
	}

	// fmt.Println("\n========== UPDATE PI COMMENT & STATUS ==========")
	// fmt.Printf("PI ID: %s\n", req.PIId)
	// fmt.Printf("PI Number: %s\n", req.PINumber)
	// fmt.Printf("New Status: %s\n", req.Status)
	// fmt.Printf("IsCEO: %v\n", req.IsCEO)
	// fmt.Printf("Audit Comment: %s\n", req.Comment)
	// fmt.Printf("CEO Comment: %s\n", req.CeoComment)
	// fmt.Printf("Username: %s\n", req.Username)
	// fmt.Printf("UserRole: %s\n", req.UserRole)
	// fmt.Printf("Items Count: %d\n", len(req.Items))
	// fmt.Printf("Associated Items Count: %d\n", len(req.AssociatedItems))

	for i, item := range req.Items {
		fmt.Printf("RAW ITEM[%d] id=%d productId=%d category=%s itemName=%s usn=%s status=%s\n",
			i, item.ID, item.ProductID, item.Category, item.ItemName, item.USN, item.Status)
	}

	itemsWithComments := 0
	for i, item := range req.AssociatedItems {
		fmt.Printf("RAW ASSOC[%d] cs=%s item=%s usn=%s piComment=%s\n",
			i, item.CSNumber, item.ItemName, item.USN, item.PiItemComment)
		if item.PiItemComment != "" {
			itemsWithComments++
			fmt.Printf("Item[%d] with comment: %s (USN: %s) -> %s\n",
				i, item.ItemName, item.USN, item.PiItemComment)
		}
	}
	fmt.Printf("Items with comments: %d\n", itemsWithComments)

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

	var existingPIRecords []models.PIData
	if err := tx.Where("pi_id = ?", req.PIId).Find(&existingPIRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch PI records"})
		return
	}

	if len(existingPIRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No PI records found for this PI ID"})
		return
	}

	fmt.Printf("Found %d existing PI records\n", len(existingPIRecords))

	currentTime := time.Now().Format("2006-01-02 15:04:05")
	metadata := getUserMetadata(c)

	for i := range existingPIRecords {
		pi := &existingPIRecords[i]

		fmt.Printf("Updating PI Record ID: %d (USN: %s)\n", pi.ID, pi.USNValue)

		pi.Status = req.Status
		pi.PIEditDate = currentTime

		if req.Comment != "" {
			pi.PIComment = req.Comment
		}

		if req.CeoComment != "" {
			pi.PICEOComment = req.CeoComment
		}

		if req.IsCEO {
			if req.Username != "" {
				pi.CEOUserName = req.Username
				pi.UserName = req.Username
			}
			if req.UserRole != "" {
				pi.CEOUserRole = req.UserRole
				pi.UserRole = req.UserRole
			}
		} else {
			if req.Username != "" {
				pi.UserName = req.Username
				pi.AuditUserName = req.Username
			}
			if req.UserRole != "" {
				pi.UserRole = req.UserRole
			}
		}

		if req.ApproveDate != "" {
			pi.ApproveDate = req.ApproveDate
		}
		if req.AuditSubmitDate != "" {
			pi.AuditSubmitDate = req.AuditSubmitDate
		}
		if req.SubmitDate != "" {
			pi.SubmitDate = req.SubmitDate
		}

		if len(req.AssociatedItems) > 0 {
			associatedItemsJSON, err := json.Marshal(req.AssociatedItems)
			if err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to marshal associated items"})
				return
			}
			pi.AssociatedItems = datatypes.JSON(associatedItemsJSON)
		}

		if err := tx.Save(pi).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{
				"error":   "Failed to update PI record",
				"details": err.Error(),
			})
			return
		}

		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", pi.ID), metadata); err != nil {
			log.Printf("Failed to log PI update: %v", err)
		}
	}

	if len(req.Items) > 0 {
		fmt.Printf("Updating %d item statuses\n", len(req.Items))

		for _, item := range req.Items {
			fmt.Printf("Updating category=%s item=%s usn=%s status=%s productId=%d\n",
				item.Category, item.ItemName, item.USN, item.Status, item.ProductID)

			switch strings.ToLower(item.Category) {
			case "fabrics", "fabric":
				query := tx.Model(&models.Fabric{}).
					Where("product_id = ? AND fabric_name = ?", item.ProductID, item.ItemName)
				if item.USN != "" {
					query = query.Where("usn = ?", item.USN)
				}
				result := query.Update("status", item.Status)
				if result.Error != nil {
					tx.Rollback()
					c.JSON(http.StatusInternalServerError, gin.H{
						"error":   "Failed to update fabric status",
						"details": result.Error.Error(),
					})
					return
				}
				fmt.Printf("Fabric rows affected: %d\n", result.RowsAffected)
				if err := LogUpdateInternal("fabric", fmt.Sprintf("%d", item.ID), metadata); err != nil {
					log.Printf("Failed to log fabric update: %v", err)
				}

			case "trims", "trim":
				query := tx.Model(&models.Trim{}).
					Where("product_id = ? AND item = ?", item.ProductID, item.ItemName)
				if item.USN != "" {
					query = query.Where("usn = ?", item.USN)
				}
				result := query.Update("status", item.Status)
				if result.Error != nil {
					tx.Rollback()
					c.JSON(http.StatusInternalServerError, gin.H{
						"error":   "Failed to update trim status",
						"details": result.Error.Error(),
					})
					return
				}
				fmt.Printf("Trim rows affected: %d\n", result.RowsAffected)
				if err := LogUpdateInternal("trim", fmt.Sprintf("%d", item.ProductID), metadata); err != nil {
					log.Printf("Failed to log trim update: %v", err)
				}

			case "packing":
				query := tx.Model(&models.Packing{}).
					Where("product_id = ? AND item = ?", item.ProductID, item.ItemName)
				if item.USN != "" {
					query = query.Where("usn = ?", item.USN)
				}
				result := query.Update("status", item.Status)
				if result.Error != nil {
					tx.Rollback()
					c.JSON(http.StatusInternalServerError, gin.H{
						"error":   "Failed to update packing status",
						"details": result.Error.Error(),
					})
					return
				}
				fmt.Printf("Packing rows affected: %d\n", result.RowsAffected)
				if err := LogUpdateInternal("packing", fmt.Sprintf("%d", item.ID), metadata); err != nil {
					log.Printf("Failed to log packing update: %v", err)
				}

			case "mis":
				query := tx.Model(&models.Mis{}).
					Where("product_id = ? AND item_type = ?", item.ProductID, item.ItemName)
				if item.USN != "" {
					query = query.Where("usn = ?", item.USN)
				}
				result := query.Update("status", item.Status)
				if result.Error != nil {
					tx.Rollback()
					c.JSON(http.StatusInternalServerError, gin.H{
						"error":   "Failed to update mis status",
						"details": result.Error.Error(),
					})
					return
				}
				fmt.Printf("Mis rows affected: %d\n", result.RowsAffected)
				if err := LogUpdateInternal("mis", fmt.Sprintf("%d", item.ID), metadata); err != nil {
					log.Printf("Failed to log mis update: %v", err)
				}

			case "other":
				query := tx.Model(&models.Other{}).
					Where("product_id = ? AND item_type = ?", item.ProductID, item.ItemName)
				if item.USN != "" {
					query = query.Where("usn = ?", item.USN)
				}
				result := query.Update("status", item.Status)
				if result.Error != nil {
					tx.Rollback()
					c.JSON(http.StatusInternalServerError, gin.H{
						"error":   "Failed to update other status",
						"details": result.Error.Error(),
					})
					return
				}
				fmt.Printf("Other rows affected: %d\n", result.RowsAffected)
				if err := LogUpdateInternal("other", fmt.Sprintf("%d", item.ID), metadata); err != nil {
					log.Printf("Failed to log other update: %v", err)
				}

			default:
				tx.Rollback()
				c.JSON(http.StatusBadRequest, gin.H{"error": "Unknown category: " + item.Category})
				return
			}
		}
	}

	if err := tx.Commit().Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to commit transaction",
			"details": err.Error(),
		})
		return
	}

	fmt.Println("========== TRANSACTION COMMITTED SUCCESSFULLY ==========")

	c.JSON(http.StatusOK, gin.H{
		"message":                "PI and selected items updated successfully",
		"pi_id":                  req.PIId,
		"pi_number":              req.PINumber,
		"pi_updated":             len(existingPIRecords),
		"items_updated":          len(req.Items),
		"associated_items_saved": len(req.AssociatedItems),
		"items_with_comments":    itemsWithComments,
		"pi_status":              req.Status,
		"comment":                req.Comment,
		"ceo_comment":            req.CeoComment,
		"approve_date":           req.ApproveDate,
		"auditsubmit_date":       req.AuditSubmitDate,
		"submit_date":            req.SubmitDate,
		"username":               req.Username,
		"userRole":               req.UserRole,
		"is_ceo":                 req.IsCEO,
		"ceo_username":           req.Username,
	})
}

// UpdatePIItemComment updates the piItemComment for a single associated item,
// matched by csNumber + itemName + usn (the same key the frontend uses to
// dedupe rows), inside a PI's AssociatedItems JSON. Multiple items can share
// the same csNumber/itemName across categories, so USN is required to
// pinpoint the exact row.
// category is accepted for client-side context but AssociateItem has no
// dedicated category field to match against, so it is not used for lookup.
func UpdatePIItemComment(c *gin.Context) {
	var req struct {
		PIId          string `json:"piId" binding:"required"`
		CSNumber      string `json:"csNumber" binding:"required"`
		ItemName      string `json:"itemName" binding:"required"`
		USN           string `json:"usn" binding:"required"`
		Category      string `json:"category"`
		PiItemComment string `json:"piItemComment"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request", "details": err.Error()})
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
		}
	}()

	var existingPIRecords []models.PIData
	if err := tx.Where("pi_id = ?", req.PIId).Find(&existingPIRecords).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch PI records"})
		return
	}

	if len(existingPIRecords) == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{"error": "No PI records found for this PI ID"})
		return
	}

	metadata := getUserMetadata(c)
	currentTime := time.Now().Format("2006-01-02 15:04:05")
	rowsUpdated := 0

	for i := range existingPIRecords {
		pi := &existingPIRecords[i]

		var items []models.AssociateItem
		if len(pi.AssociatedItems) > 0 {
			if err := json.Unmarshal(pi.AssociatedItems, &items); err != nil {
				tx.Rollback()
				c.JSON(http.StatusInternalServerError, gin.H{
					"error":   "Failed to parse associated items",
					"details": err.Error(),
				})
				return
			}
		}

		matched := false
		for j := range items {
			if items[j].CSNumber == req.CSNumber &&
				items[j].ItemName == req.ItemName &&
				items[j].USN == req.USN {
				items[j].PiItemComment = req.PiItemComment
				matched = true
			}
		}

		if !matched {
			continue
		}

		updatedJSON, err := json.Marshal(items)
		if err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{
				"error":   "Failed to marshal associated items",
				"details": err.Error(),
			})
			return
		}

		pi.AssociatedItems = datatypes.JSON(updatedJSON)
		pi.PIEditDate = currentTime

		if err := tx.Save(pi).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{
				"error":   "Failed to update PI record",
				"details": err.Error(),
			})
			return
		}

		if err := LogUpdateInternal("pidata", fmt.Sprintf("%d", pi.ID), metadata); err != nil {
			log.Printf("Failed to log PI item comment update: %v", err)
		}

		rowsUpdated++
	}

	if rowsUpdated == 0 {
		tx.Rollback()
		c.JSON(http.StatusNotFound, gin.H{
			"error": "No matching associated item found for the given csNumber/itemName/category",
		})
		return
	}

	if err := tx.Commit().Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to commit transaction",
			"details": err.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message":       "Item comment updated successfully",
		"pi_id":         req.PIId,
		"csNumber":      req.CSNumber,
		"itemName":      req.ItemName,
		"category":      req.Category,
		"piItemComment": req.PiItemComment,
		"pi_updated":    rowsUpdated,
	})
}
