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
	"github.com/google/uuid"
	"gorm.io/gorm"
)

// DTO for the request matching your frontend structure
type UpdateProductAssignmentRequest struct {
	AssignedTo []AssignedUser `json:"assignedTo" binding:"required"`
}

type AssignedUser struct {
	ID   uint   `json:"id" binding:"required"`
	Name string `json:"name" binding:"required"`
	Role string `json:"role" binding:"required"`
}

func UpdateProductAssignments(c *gin.Context) {
	productIDStr := c.Param("id")

	// Parse product ID as uint
	productID, err := strconv.ParseUint(productIDStr, 10, 32)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}

	productIDUint := uint(productID)

	var request UpdateProductAssignmentRequest
	if err := c.ShouldBindJSON(&request); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request format"})
		return
	}

	// Get user metadata for logging
	metadata := getUserMetadata(c)

	// Check if product exists
	var product models.Product
	if err := config.DB.Where("id = ?", productIDUint).First(&product).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to find product"})
		return
	}

	// Extract user IDs for validation
	var userIDs []uint
	for _, assignedUser := range request.AssignedTo {
		userIDs = append(userIDs, assignedUser.ID)
	}

	// Validate that all users exist
	var users []models.User
	if err := config.DB.Where("id IN ?", userIDs).Find(&users).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to find users"})
		return
	}

	if len(users) != len(userIDs) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Some users not found"})
		return
	}

	// Start transaction
	tx := config.DB.Begin()
	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
		}
	}()

	// Snapshot existing assignments BEFORE clearing, so we only log
	// activities for users who are newly added (not already assigned).
	var existingAssignments []models.UserProduct
	config.DB.Where("product_id = ?", productIDUint).Find(&existingAssignments)
	existingByUser := make(map[uint]string) // userID -> role
	for _, ep := range existingAssignments {
		existingByUser[ep.UserID] = ep.Role
	}

	// Clear existing assignments
	if err := tx.Where("product_id = ?", productIDUint).Delete(&models.UserProduct{}).Error; err != nil {
		tx.Rollback()
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to clear existing assignments"})
		return
	}

	// Create new assignments with roles
	for _, assignedUser := range request.AssignedTo {
		userProduct := models.UserProduct{
			UserID:    assignedUser.ID,
			ProductID: productIDUint,
			Role:      assignedUser.Role,
			CreatedAt: time.Now(),
			UpdatedAt: time.Now(),
		}

		if err := tx.Create(&userProduct).Error; err != nil {
			tx.Rollback()
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to create assignment"})
			return
		}
	}

	// Commit transaction
	if err := tx.Commit().Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to commit assignments"})
		return
	}

	// LOG PRODUCT ASSIGNMENT UPDATE
	if err := LogUpdateInternal("product", fmt.Sprintf("%d", productIDUint), metadata); err != nil {
		log.Printf("⚠️ Failed to log product assignment update: %v", err)
	}

	// LOG each assignment to the activity table:
	// "<who is assigning> is assigning <assigned user> as <role>"
	ac := NewActivityController(config.DB)
	var assignedByID uuid.UUID
	if metadata.UserID != nil {
		assignedByID = *metadata.UserID
	}
	for _, assignedUser := range request.AssignedTo {
		// Skip users who were already assigned with the same role — only
		// log genuinely new assignments (or role changes).
		if prevRole, existed := existingByUser[assignedUser.ID]; existed && prevRole == assignedUser.Role {
			continue
		}
		if err := ac.LogAssignActivity(
			"product",
			int(productIDUint),
			assignedByID,
			metadata.UserName,
			assignedUser.Name,
			assignedUser.Role,
		); err != nil {
			log.Printf("⚠️ Failed to log assign activity for %s: %v", assignedUser.Name, err)
		}
	}


	// Load updated product with assigned users
	if err := config.DB.Preload("AssignedUsers").Where("id = ?", productIDUint).First(&product).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to load updated product"})
		return
	}

	// Return response with assignment details including roles
	var assignmentDetails []map[string]interface{}
	for _, assignedUser := range request.AssignedTo {
		assignmentDetails = append(assignmentDetails, map[string]interface{}{
			"id":   assignedUser.ID,
			"name": assignedUser.Name,
			"role": assignedUser.Role,
		})
	}

	c.JSON(http.StatusOK, gin.H{
		"message":     "Product assignments updated successfully",
		"product":     product,
		"assignments": assignmentDetails,
	})
}

func GetProductAssignments(c *gin.Context) {
	productIDStr := c.Param("id")

	// Parse product ID
	productID, err := strconv.ParseUint(productIDStr, 10, 32)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}
	productIDUint := uint(productID)

	// Check if product exists
	var product models.Product
	if err := config.DB.Where("id = ?", productIDUint).First(&product).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to find product"})
		return
	}

	// Load assigned users (with role) using UserProduct join
	var userProducts []models.UserProduct
	if err := config.DB.Where("product_id = ?", productIDUint).Find(&userProducts).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to load assignments"})
		return
	}

	// Prepare response
	var assignments []map[string]interface{}
	for _, up := range userProducts {
		var user models.User
		if err := config.DB.Where("id = ?", up.UserID).First(&user).Error; err != nil {
			continue // skip if user not found
		}

		assignments = append(assignments, map[string]interface{}{
			"id":   user.ID,
			"name": user.Name,
			"role": up.Role,
		})
	}

	c.JSON(http.StatusOK, gin.H{
		"product_id":  product.ID,
		"assignments": assignments,
	})
}

func GetUserNameByUserId(c *gin.Context) {
	// Get userid from URL parameter
	userIdParam := c.Param("userid")

	// Parse the userid string to UUID
	userId, err := uuid.Parse(userIdParam)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Invalid user ID format",
		})
		return
	}

	// Query the database for the user
	var user models.User
	if err := config.DB.Where("user_id = ?", userId).First(&user).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			c.JSON(http.StatusNotFound, gin.H{
				"error": "User not found",
			})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{
			"error": "Failed to fetch user",
		})
		return
	}

	// Return the username
	c.JSON(http.StatusOK, gin.H{
		"name": user.Name,
	})
}
