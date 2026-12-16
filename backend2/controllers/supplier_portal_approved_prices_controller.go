package controllers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/sourcing"
)

// GetMyApprovedPrices handles
// GET /api/v0.1/supplier-portal/approved-prices?search=&page=&pageSize=
// — the supplier portal's Approved Price List: every CEO-approved bid (the
// same bids as the staff Awarded List), latest approved first.
func GetMyApprovedPrices(c *gin.Context) {
	// Only an approved, signed-in supplier gets in.
	_, _, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if c.Query("pageSize") == "" {
		pageSize = 20
	}
	out, err := sourcing.ListSupplierApproved(config.DB, c.Query("search"), page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}
