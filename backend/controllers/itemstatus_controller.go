package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"log"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
)

type UpdateItemStatusRequest struct {
	ItemUSN  string `json:"usn" binding:"required"`
	Category string `json:"category" binding:"required"` // fabric, trim, packing, mis, other
	Status   string `json:"status" binding:"required"`
}

// PUT /products/:id/items/status
func UpdateProductItemStatus(c *gin.Context) {
	idParam := c.Param("id")
	id, err := strconv.Atoi(idParam)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}

	var req UpdateItemStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Missing or invalid fields"})
		return
	}

	// Normalize category name
	category := normalizeCategoryForStatus(req.Category)

	// Get user metadata for logging
	metadata := getUserMetadata(c)

	// Update the appropriate table based on category
	var itemID uint
	var updateErr error

	switch category {
	case "fabric":
		itemID, updateErr = updateFabricStatus(id, req.ItemUSN, req.Status, metadata)
	case "trim":
		itemID, updateErr = updateTrimStatus(id, req.ItemUSN, req.Status, metadata)
	case "packing":
		itemID, updateErr = updatePackingStatus(id, req.ItemUSN, req.Status, metadata)
	case "mis":
		itemID, updateErr = updateMisStatus(id, req.ItemUSN, req.Status, metadata)
	case "other":
		itemID, updateErr = updateOtherStatus(id, req.ItemUSN, req.Status, metadata)
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid category: " + req.Category})
		return
	}

	if updateErr != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": updateErr.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "Item status updated successfully",
		"item_id": itemID,
		"usn":     req.ItemUSN,
		"status":  req.Status,
	})
}

// Helper functions to update each item type with logging
func updateFabricStatus(productID int, usn, status string, metadata models.UpdateMetadata) (uint, error) {
	var fabric models.Fabric
	result := config.DB.Where("product_id = ? AND usn = ?", productID, usn).First(&fabric)

	if result.Error != nil {
		return 0, fmt.Errorf("fabric item not found with USN: %s", usn)
	}

	fabric.Status = status
	if err := config.DB.Save(&fabric).Error; err != nil {
		return 0, fmt.Errorf("failed to update fabric status: %w", err)
	}

	// LOG FABRIC UPDATE
	metadata.ProductID = fmt.Sprintf("%d", productID)
	if err := LogUpdateInternal("fabric", fmt.Sprintf("%d", fabric.ID), metadata); err != nil {
		log.Printf("Failed to log fabric status update: %v", err)
	}

	return fabric.ID, nil
}

func updateTrimStatus(productID int, usn, status string, metadata models.UpdateMetadata) (uint, error) {
	var trim models.Trim
	result := config.DB.Where("product_id = ? AND usn = ?", productID, usn).First(&trim)

	if result.Error != nil {
		return 0, fmt.Errorf("trim item not found with USN: %s", usn)
	}

	trim.Status = status
	if err := config.DB.Save(&trim).Error; err != nil {
		return 0, fmt.Errorf("failed to update trim status: %w", err)
	}

	// LOG TRIM UPDATE
	metadata.ProductID = fmt.Sprintf("%d", productID)
	if err := LogUpdateInternal("trim", fmt.Sprintf("%d", trim.ID), metadata); err != nil {
		log.Printf("Failed to log trim status update: %v", err)
	}

	return trim.ID, nil
}

func updatePackingStatus(productID int, usn, status string, metadata models.UpdateMetadata) (uint, error) {
	var packing models.Packing
	result := config.DB.Where("product_id = ? AND usn = ?", productID, usn).First(&packing)

	if result.Error != nil {
		return 0, fmt.Errorf("packing item not found with USN: %s", usn)
	}

	packing.Status = status
	if err := config.DB.Save(&packing).Error; err != nil {
		return 0, fmt.Errorf("failed to update packing status: %w", err)
	}

	// LOG PACKING UPDATE
	metadata.ProductID = fmt.Sprintf("%d", productID)
	if err := LogUpdateInternal("packing", fmt.Sprintf("%d", packing.ID), metadata); err != nil {
		log.Printf("Failed to log packing status update: %v", err)
	}

	return packing.ID, nil
}

func updateMisStatus(productID int, usn, status string, metadata models.UpdateMetadata) (uint, error) {
	var mis models.Mis
	result := config.DB.Where("product_id = ? AND usn = ?", productID, usn).First(&mis)

	if result.Error != nil {
		return 0, fmt.Errorf("mis item not found with USN: %s", usn)
	}

	mis.Status = status
	if err := config.DB.Save(&mis).Error; err != nil {
		return 0, fmt.Errorf("failed to update mis status: %w", err)
	}

	// LOG MIS UPDATE
	metadata.ProductID = fmt.Sprintf("%d", productID)
	if err := LogUpdateInternal("mis", fmt.Sprintf("%d", mis.ID), metadata); err != nil {
		log.Printf("Failed to log mis status update: %v", err)
	}

	return mis.ID, nil
}

func updateOtherStatus(productID int, usn, status string, metadata models.UpdateMetadata) (uint, error) {
	var other models.Other
	result := config.DB.Where("product_id = ? AND usn = ?", productID, usn).First(&other)

	if result.Error != nil {
		return 0, fmt.Errorf("other item not found with USN: %s", usn)
	}

	other.Status = status
	if err := config.DB.Save(&other).Error; err != nil {
		return 0, fmt.Errorf("failed to update other status: %w", err)
	}

	// LOG OTHER UPDATE
	metadata.ProductID = fmt.Sprintf("%d", productID)
	if err := LogUpdateInternal("other", fmt.Sprintf("%d", other.ID), metadata); err != nil {
		log.Printf("Failed to log other status update: %v", err)
	}

	return other.ID, nil
}

// Helper to normalize category names
func normalizeCategoryForStatus(category string) string {
	switch category {
	case "fabrics", "Fabrics":
		return "fabric"
	case "trims", "Trims", "stitching trim":
		return "trim"
	case "packings", "Packings":
		return "packing"
	case "subcontracting", "Subcontracting":
		return "mis"
	case "other charge", "Other Charge", "others", "Others":
		return "other"
	default:
		return category
	}
}
