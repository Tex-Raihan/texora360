package services

import (
	models "crud-api/model"
	"fmt"
	"time"

	"github.com/google/uuid"
)

func getMonthName(dateStr string) string {
	if dateStr == "" {
		return ""
	}

	// Try parsing common date formats
	formats := []string{
		"2006-01-02 15:04:05.999", // With milliseconds
		"2006-01-02 15:04:05",     // Without milliseconds
		"02/01/2006",
		"2006-01-02",
		"02-01-2006",
	}

	for _, format := range formats {
		if t, err := time.Parse(format, dateStr); err == nil {
			return t.Format("Jan") // Returns "Jan", "Feb", etc.
		}
	}

	fmt.Printf("[DEBUG] getMonthName failed to parse: %s\n", dateStr)
	return ""
}

// GetDashboard retrieves the dashboard for a user
func (s *DashboardService) GetDashboard(userID uuid.UUID) (*models.MerchantDashboard, error) {
	var dashboard models.MerchantDashboard
	err := s.db.Where("user_id = ?", userID.String()).Where("visibility = ?", true).First(&dashboard).Error
	if err != nil {
		return nil, err
	}
	return &dashboard, nil
}

// formatShipDate formats the shipment date
func formatShipDate(shipment string) string {
	if shipment == "" {
		return ""
	}

	formats := []string{"02/01/2006", "2006-01-02", "02-01-2006"}

	for _, format := range formats {
		if t, err := time.Parse(format, shipment); err == nil {
			return t.Format("Jan 02") // Returns "Sep 20"
		}
	}

	return shipment
}

// determineProductStatus determines if product is completed, pending, or delayed
func determineProductStatus(product models.Product) string {
	now := time.Now()

	// Parse shipment date
	if product.Shipment != "" {
		formats := []string{"02/01/2006", "2006-01-02", "02-01-2006"}

		for _, format := range formats {
			if shipDate, err := time.Parse(format, product.Shipment); err == nil {
				// If shipment date has passed
				if shipDate.Before(now) {
					// Check if it was actually completed
					if product.Status == "505_pi_approved" || product.Status == "completed" {
						return "completed"
					}
					return "delayed"
				}

				// Shipment date is in the future
				if product.Status == "100_cs_draft" {
					return "pending"
				}
				return "pending"
			}
		}
	}

	// Default to pending if no shipment date
	return "pending"
}
