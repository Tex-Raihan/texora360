package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

// FetchShortProducts is the Gin handler function
func FetchShortProducts(c *gin.Context) {
	// Get user ID from context (set by auth middleware)
	userIDInterface, exists := c.Get("userId")

	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{
			"error": "User not authenticated",
		})
		return
	}

	// Try to get userID as uuid.UUID first
	var userID uuid.UUID
	userRoleVal, _ := c.Get("role")
	userRole, _ := userRoleVal.(string)

	// Check if it's already a uuid.UUID
	if uid, ok := userIDInterface.(uuid.UUID); ok {
		userID = uid
	} else if uidStr, ok := userIDInterface.(string); ok {
		// If it's a string, parse it
		parsedID, err := uuid.Parse(uidStr)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{
				"error": "Invalid user ID format",
			})
			return
		}
		userID = parsedID
	} else {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error": "Invalid user ID type",
		})
		return
	}

	var childIDs []uuid.UUID
	if userRole == "Head of Merchant" {
		selectedUserIDs := c.Query("user_ids")
		if selectedUserIDs != "" {
			for _, idStr := range strings.Split(selectedUserIDs, ",") {
				parsed, err := uuid.Parse(strings.TrimSpace(idStr))
				if err == nil {
					childIDs = append(childIDs, parsed)
				}
			}
		}
	}

	// Call the helper function
	fmt.Printf("🔍 role=%s, childIDs count=%d\n", userRole, len(childIDs))

	products, err := fetchShortProducts(userID, userRole, childIDs)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch products",
			"message": err.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"data":    products,
		"count":   len(products),
	})
}

// fetchShortProducts is a helper function (lowercase = private)
func fetchShortProducts(userID uuid.UUID, role string, childIDs []uuid.UUID) ([]models.AllProduct, error) {
	var products []models.Product

	fmt.Printf("🔍 fetchShortProducts called: role=%s, userID=%s, childIDs=%d\n", role, userID, len(childIDs))

	if role == "Head of Merchant" {
		fmt.Printf("🔍 childIDs: %v\n", childIDs)

		if len(childIDs) == 0 {
			fmt.Println("⚠️ No child IDs found — returning empty")
			return []models.AllProduct{}, nil
		}

		err := config.DB.
			Preload("OrderBreak").
			Where("user_id IN ?", childIDs).
			Where("status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"}).
			Order("created_at DESC").
			Find(&products).Error

		fmt.Printf("🔍 Head of Merchant query result: %d products, err=%v\n", len(products), err)

		if err != nil {
			return nil, err
		}
	} else {
		err := config.DB.
			Preload("OrderBreak").
			Where("user_id = ?", userID).
			Where("status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"}).
			Order("created_at DESC").
			Find(&products).Error

		fmt.Printf("🔍 Regular user query result: %d products, err=%v\n", len(products), err)

		if err != nil {
			return nil, err
		}
	}

	var allProducts []models.AllProduct
	for _, p := range products {
		// Count unique POs and Colors from OrderBreak
		uniquePOs := make(map[string]bool)
		uniqueColors := make(map[string]bool)

		for _, ob := range p.OrderBreak {
			if ob.Po != "" {
				uniquePOs[ob.Po] = true
			}
			if ob.Color != "" {
				uniqueColors[ob.Color] = true
			}
		}

		allProducts = append(allProducts, models.AllProduct{
			ID:             p.ID,
			OrderNo:        p.OrderNo,
			Pcddate:        p.Pcddate,
			Qty:            p.Qty,
			Style:          p.Style,
			Buyer:          p.Buyer,
			Item:           p.Item,
			Fob:            p.Fob,
			Cm:             p.Cm,
			SMV:            p.SMV,
			Shipment:       p.Shipment,
			NumberOfPO:     fmt.Sprintf("%d", len(uniquePOs)),
			NumberOforders: fmt.Sprintf("%d", len(uniqueColors)),
		})
	}

	return allProducts, nil
}
