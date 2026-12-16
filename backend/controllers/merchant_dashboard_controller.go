package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"crud-api/services"
	"encoding/json"
	"log"
	"net/http"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

var dashboardService *services.DashboardService

// InitDashboardService initializes the dashboard service
func InitDashboardService() {
	dashboardService = services.NewDashboardService(config.DB)
}

// CalculateMerchantDashboard godoc
// @Summary Calculate and update merchant dashboard
// @Description Calculates all dashboard metrics from user's products (or team's products for Head of Merchant) and updates the database
// @Tags Dashboard
// @Accept json
// @Produce json
// @Security BearerAuth
// @Success 200 {object} models.MerchantDashboard
// @Failure 401 {object} map[string]interface{}
// @Failure 500 {object} map[string]interface{}
// @Router /api/merchant_dashboard/calculate [post]
func CalculateMerchantDashboard(c *gin.Context) {
	//Get user ID
	userID, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{
			"error": "User not authenticated",
		})
		return
	}

	//Parse as UUID
	uid, err := uuid.Parse(userID.(string))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Invalid user ID",
		})
		return
	}

	//Get user to check role and child IDs
	var user models.User
	if err := config.DB.Where("user_id = ?", uid).First(&user).Error; err != nil {
		log.Printf("❌ Failed to find user: %v", err)
		c.JSON(http.StatusNotFound, gin.H{
			"error": "User not found",
		})
		return
	}

	log.Printf("🔍 DEBUG: userId=%s, id=%d, role=%s, name=%s", uid, user.ID, user.Role, user.Name)

	// Parse filter parameters from request body
	var filterParams struct {
		Buyer    *string `json:"buyer"`
		Style    *string `json:"style"`
		OrderNo  *string `json:"order"`
		Date     *string `json:"date"`      // Single date
		FromDate *string `json:"from_date"` // Range start
		ToDate   *string `json:"to_date"`   // Range end
		Year     *int    `json:"year"`      // ADD THIS
		Month    *int    `json:"month"`
	}

	if err := c.ShouldBindJSON(&filterParams); err != nil {
		// Ignore binding errors - filters are optional
		log.Printf("⚠️ Filter binding error: %v", err)
	}

	//ADD PROPER DEREFERENCING LOGS
	log.Printf("🔍 ========== BACKEND FILTER DEBUG ==========")
	if filterParams.Buyer != nil {
		log.Printf("🔍 Received Buyer: '%s'", *filterParams.Buyer)
	} else {
		log.Printf("🔍 Received Buyer: <nil>")
	}

	if filterParams.Style != nil {
		log.Printf("🔍 Received Style: '%s'", *filterParams.Style)
	} else {
		log.Printf("🔍 Received Style: <nil>")
	}

	if filterParams.OrderNo != nil {
		log.Printf("🔍 Received OrderNo: '%s'", *filterParams.OrderNo)
	} else {
		log.Printf("🔍 Received OrderNo: <nil>")
	}

	if filterParams.Date != nil {
		log.Printf("🔍 Received Date: '%s'", *filterParams.Date)
	} else {
		log.Printf("🔍 Received Date: <nil>")
	}

	if filterParams.FromDate != nil {
		log.Printf("🔍 Received FromDate: '%s'", *filterParams.FromDate)
	} else {
		log.Printf("🔍 Received FromDate: <nil>")
	}

	if filterParams.ToDate != nil {
		log.Printf("🔍 Received ToDate: '%s'", *filterParams.ToDate)
	} else {
		log.Printf("🔍 Received ToDate: <nil>")
	}

	if filterParams.Year != nil {
		log.Printf("🔍 Received Year: %d", *filterParams.Year)
	} else {
		log.Printf("🔍 Received Year: <nil>")
	}

	if filterParams.Month != nil {
		log.Printf("🔍 Received Month: %d", *filterParams.Month)
	} else {
		log.Printf("🔍 Received Month: <nil>")
	}

	log.Printf("🔍 ===========================================")

	log.Printf("🔍 Filter params: buyer=%v, style=%v, date=%v, range=%v-%v",
		filterParams.Buyer, filterParams.Style, filterParams.Date,
		filterParams.FromDate, filterParams.ToDate)

	//Determine which user IDs to calculate for
	var userIDs []uuid.UUID

	if user.Role == "Head of Merchant" && user.ChildIDs != nil {
		//Parse datatypes.JSON to []string
		var childIDStrings []string

		// Marshal to JSON bytes
		childIDBytes, err := user.ChildIDs.MarshalJSON()
		if err != nil {
			log.Printf("❌ Failed to marshal child IDs: %v", err)
			c.JSON(http.StatusInternalServerError, gin.H{
				"error": "Failed to parse child IDs",
			})
			return
		}

		log.Printf("🔍 Raw ChildIDs JSON: %s", string(childIDBytes))

		// Check if empty array or null
		childIDJSON := string(childIDBytes)
		if childIDJSON == "null" || childIDJSON == "[]" || childIDJSON == "" {
			log.Printf("⚠️ Head of Merchant has no child IDs - using own ID")
			userIDs = []uuid.UUID{uid}
		} else {
			// Unmarshal to string array
			if err := json.Unmarshal(childIDBytes, &childIDStrings); err != nil {
				log.Printf("❌ Failed to unmarshal child IDs: %v", err)
				c.JSON(http.StatusInternalServerError, gin.H{
					"error": "Failed to parse child IDs",
				})
				return
			}

			log.Printf("🔍 Parsed child ID strings: %v", childIDStrings)

			if len(childIDStrings) == 0 {
				log.Printf("⚠️ Head of Merchant has empty child IDs array - using own ID")
				userIDs = []uuid.UUID{uid}
			} else {
				//Convert child ID strings to UUIDs
				for _, childIDStr := range childIDStrings {
					childID, err := uuid.Parse(childIDStr)
					if err != nil {
						log.Printf("⚠️ Skipping invalid child ID: %s (error: %v)", childIDStr, err)
						continue
					}
					userIDs = append(userIDs, childID)
				}

				//If no valid IDs were parsed, use own ID
				if len(userIDs) == 0 {
					log.Printf("⚠️ No valid child UUIDs found - using own ID")
					userIDs = []uuid.UUID{uid}
				}
			}
		}

		log.Printf("🔵 Head of Merchant: Calculating dashboard for %d child merchandisers: %v", len(userIDs), userIDs)
	} else {
		// Regular merchandiser: calculate only for self
		userIDs = []uuid.UUID{uid}
		log.Printf("🔵 Regular Merchandiser: Calculating dashboard for user %s", uid)
	}

	//Ensure we have at least one user ID
	if len(userIDs) == 0 {
		log.Printf("⚠️ No user IDs to calculate dashboard for")
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "No merchandisers selected",
		})
		return
	}

	// Calculate and update dashboard (accumulated for all userIDs)
	dashboard, hasData, err := dashboardService.CalculateAndUpdateDashboard(
		uid, userIDs, filterParams.Buyer, filterParams.Style, filterParams.OrderNo,
		filterParams.Date, filterParams.FromDate, filterParams.ToDate,
		filterParams.Year, filterParams.Month,

	)

	if err != nil {
		log.Printf("❌ Failed to calculate dashboard: %v", err)
		c.JSON(http.StatusInternalServerError, gin.H{
			"error": err.Error(),
		})
		return
	}

	// ADD THIS CHECK - If filters applied but no data found
	if !hasData && (filterParams.Buyer != nil || filterParams.Style != nil || filterParams.OrderNo != nil ||
		filterParams.Date != nil || filterParams.FromDate != nil || filterParams.ToDate != nil || filterParams.Month != nil || filterParams.Year != nil) {
		log.Printf("⚠️ No data found for applied filters")
		c.JSON(http.StatusOK, gin.H{
			"success": false,
			"hasData": false,
			"message": "No products match the selected filters. Please adjust your criteria.",
		})
		return
	}

	log.Printf("✅ Dashboard calculated - hasData: %v", hasData)

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"data":    dashboard,
		"hasData": hasData,
	})
}

// GetMerchantDashboard godoc
// @Summary Get merchant dashboard
// @Description Retrieves the calculated dashboard data for the authenticated user (or accumulated team data for Head of Merchant)
// @Tags Dashboard
// @Accept json
// @Produce json
// @Security BearerAuth
// @Success 200 {object} models.MerchantDashboard
// @Failure 401 {object} map[string]interface{}
// @Failure 404 {object} map[string]interface{}
// @Router /api/merchant_dashboard [get]
func GetMerchantDashboard(c *gin.Context) {
	userID, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{
			"error": "User not authenticated",
		})
		return
	}

	uid, err := uuid.Parse(userID.(string))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Invalid user ID",
		})
		return
	}

	//Dashboard is stored against the requesting user's ID
	//(Head of Merchant gets accumulated data, regular user gets their own)
	dashboard, err := dashboardService.GetDashboard(uid)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"error": "Dashboard not found",
		})
		return
	}
	hasData := dashboard.TotalQty > 0 || dashboard.TotalOrders > 0

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"hasData": hasData,
		"data":    dashboard,
	})
}



// AuditDashboardCalculation godoc
// @Summary Audit dashboard calculations
// @Description Provides detailed breakdown of all dashboard calculations for verification
// @Tags Dashboard
// @Accept json
// @Produce json
// @Security BearerAuth
// @Success 200 {object} services.DashboardAudit
// @Router /api/merchant_dashboard/audit [post]
func AuditDashboardCalculation(c *gin.Context) {
	userID, exists := c.Get("userId")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{
			"error": "User not authenticated",
		})
		return
	}

	uid, err := uuid.Parse(userID.(string))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Invalid user ID",
		})
		return
	}

	var user models.User
	if err := config.DB.Where("user_id = ?", uid).First(&user).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"error": "User not found",
		})
		return
	}

	// Parse filters (same as CalculateMerchantDashboard)
	var filterParams struct {
		Buyer    *string `json:"buyer"`
		Style    *string `json:"style"`
		OrderNo  *string `json:"order"`
		Date     *string `json:"date"`
		FromDate *string `json:"from_date"`
		ToDate   *string `json:"to_date"`
		Year     *int    `json:"year"`
		Month    *int    `json:"month"`
	}

	if err := c.ShouldBindJSON(&filterParams); err != nil {
		log.Printf("⚠️ Filter binding error: %v", err)
	}

	// Determine user IDs (same logic as CalculateMerchantDashboard)
	var userIDs []uuid.UUID
	// ... (copy the user ID determination logic)
	userIDs = []uuid.UUID{uid} // Simplified for now

	// Run audit
	audit, err := dashboardService.AuditDashboardCalculation(
		userIDs,
		filterParams.Buyer,
		filterParams.Style,
		filterParams.OrderNo,
		filterParams.Date,
		filterParams.FromDate,
		filterParams.ToDate,
		filterParams.Year,
		filterParams.Month,
	)

	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error": err.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"audit":   audit,
	})
}