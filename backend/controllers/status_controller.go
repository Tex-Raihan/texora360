package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"log"
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
)

type UpdateStatusRequest struct {
	Status            string `json:"status" binding:"required"`
	IeComment         string `json:"IeComment"`
	Submitdate        string `json:"submitdate"`
	IeSubmitDate      string `json:"IeSubmitDate"`
	IeUserCommentName string `json:"IeUserCommentName"`
}

// PUT /products/:id/status
func UpdateProductStatus(c *gin.Context) {
	idParam := c.Param("id")
	id, err := strconv.Atoi(idParam)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}

	var req UpdateStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Missing or invalid status"})
		return
	}

	var product models.Product
	if err := config.DB.First(&product, id).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
		return
	}
	metadata := getUserMetadata(c)

	// Partial update — status-flow fields only. Column names follow GORM's
	// default snake_case of the Go struct field names (not the json tags).
	updates := map[string]interface{}{
		"status": req.Status,
	}
	if req.IeComment != "" {
		updates["ie_comment"] = req.IeComment
	}
	if req.Submitdate != "" {
		updates["submitdate"] = req.Submitdate
	}
	if req.IeSubmitDate != "" {
		updates["ie_submit_date"] = req.IeSubmitDate
	}
	if req.IeUserCommentName != "" {
		updates["ie_user_comment_name"] = req.IeUserCommentName
	}
	updates["updated_at"] = time.Now()

	if err := config.DB.Model(&product).Updates(updates).Error; err != nil {
		log.Printf("❌ Failed to update product status ID=%d: %v", id, err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update status"})
		return
	}

	if err := config.DB.First(&product, id).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to reload product"})
		return
	}

	metadata.ProductID = fmt.Sprintf("%d", id)
	if err := LogUpdateInternal("Product", fmt.Sprintf("%d", id), metadata); err != nil {
		log.Printf("⚠️ Failed to log product status update: %v", err)
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "Status updated successfully",
		"data":    product,
	})
}