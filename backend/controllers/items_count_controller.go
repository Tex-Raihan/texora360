// file: controllers/report_controller.go
package controllers

import (
	"crud-api/migration"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

func ReportItemChildrenCountHandler(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		totals, err := migration.ReportItemChildrenCount(db)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		c.JSON(http.StatusOK, gin.H{
			"message": "Report completed",
			"totals":  totals,
		})
	}
}
