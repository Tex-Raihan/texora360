package controllers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
)

// CAD Buyer Assignment page (Head of CAD): which buyers' cost sheets each
// CAD user sees and works on. Both routes need cad:assign_buyer ("Can
// assign buyers to CAD users?"); the access rules live in
// internal/rbac/cad_buyer.go.

// GetCadBuyerAssignments handles GET /api/v0.1/cad-buyer-assignments: every
// CAD user with the buyer ids assigned to them, and every buyer to pick
// from, so the page needs no other permission to load.
func GetCadBuyerAssignments(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	out, err := rbac.ListCadBuyerAssignments(c.Request.Context(), config.DB)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

type cadBuyerAssignmentRequest struct {
	BuyerIDs []uint `json:"buyerIds"`
}

// PutCadBuyerAssignments handles PUT /api/v0.1/cad-buyer-assignments/:id
// with {"buyerIds": [...]}: replaces the CAD user's assigned buyers (an
// empty list clears them) and returns the user with their new buyer ids.
// 404 for an unknown user, 422 for a user who is not CAD or a buyer id that
// does not exist.
func PutCadBuyerAssignments(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	userID, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req cadBuyerAssignmentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if req.BuyerIDs == nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "buyerIds is required (send [] to clear)")
		return
	}
	user, err := rbac.SetCadUserBuyers(c.Request.Context(), config.DB, claims.UserID, userID, req.BuyerIDs)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, user)
}
