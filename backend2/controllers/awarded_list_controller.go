package controllers

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
)

// GetAwardedBids handles
// GET /api/v0.1/awarded-bids?search=&page=&pageSize=
// — the Awarded List: only bids whose quotation the CEO approved (status
// 6340_bq_approved, reached by the CEO's approve step alone), latest approved
// first. Any staff token reads.
func GetAwardedBids(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if c.Query("pageSize") == "" {
		pageSize = 25
	}
	out, err := sourcing.ListAwarded(config.DB, sourcing.QuotationFilter{
		Search: c.Query("search"),
	}, page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// GetAwardedBid handles GET /api/v0.1/awarded-bids/:id — the Awarded Details
// page of the bid with event id :id: its totals, the suppliers that bid (and
// which were awarded) and the approval timeline. A bid whose quotation the CEO
// has not approved answers 404, as the Awarded List never lists it.
func GetAwardedBid(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	out, err := sourcing.LoadAwardedDetail(config.DB, id)
	if errors.Is(err, sourcing.ErrNotAwarded) {
		httpx.Fail(c, http.StatusNotFound, "not_found", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}
