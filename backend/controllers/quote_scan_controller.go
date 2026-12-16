package controllers

import (
	"net/http"
	"strconv"

	models "crud-api/model"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// GetAllQuoteScans lists recorded public QR "Email Me" sends for the
// merchant-facing scan_qr_mer app, newest first.
func GetAllQuoteScans(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		limit, err := strconv.Atoi(c.DefaultQuery("limit", "50"))
		if err != nil || limit <= 0 || limit > 200 {
			limit = 50
		}
		offset, err := strconv.Atoi(c.DefaultQuery("offset", "0"))
		if err != nil || offset < 0 {
			offset = 0
		}

		var totalCount int64
		if err := db.Model(&models.QuoteScan{}).Count(&totalCount).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "could not load quote scans"})
			return
		}

		var scans []models.QuoteScan
		if err := db.Order("scanned_at DESC").Limit(limit).Offset(offset).Find(&scans).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "could not load quote scans"})
			return
		}

		c.Header("totalCount", strconv.FormatInt(totalCount, 10))
		c.JSON(http.StatusOK, gin.H{"data": scans, "totalCount": totalCount})
	}
}
