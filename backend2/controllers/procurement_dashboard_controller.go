package controllers

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/procurementdashboard"
)

// GetProcurementDashboard handles
// GET /api/v0.1/procurement/dashboard?factory=&dates=&search=
// The dashboard is company-wide, matching the existing sourcing endpoints,
// narrowed by the page's header filters: factory and dates narrow every
// card, the timeline, the upcoming releases and the consolidation
// opportunities; search narrows the releases and opportunities. dates is
// the Excel-style date filter (internal/sourcing/datefilter.go); the answer's
// dateOptions are the days it can choose from.
func GetProcurementDashboard(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	// Access groups: a partial user's USN and group figures cover only their
	// buyers.
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return
	}
	dates, ok := datesQuery(c)
	if !ok {
		return
	}
	result, err := procurementdashboard.Build(config.DB, time.Now(), procurementdashboard.Options{
		Factory: c.Query("factory"),
		Search:  c.Query("search"),
		Dates:   dates,
		Buyers:  buyers,
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, result)
}
