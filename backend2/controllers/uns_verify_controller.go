package controllers

import (
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
	"gorm.io/datatypes"
)

// uns_verify_controller.go is the UNS Pool's "Verify Request": Sourcing
// asks the merchandiser to verify a nominated USN. The item's
// verify_status becomes models.ItemVerifyVerified, which puts the line in
// the merchandiser's Open Tasks on the dashboard, read back from
// GET /uns-verifications. The line also stays in the USN Pool with its
// whole flow (internal/sourcing/pool.go), tagged "Non-Verified" in Source
// Type until the merchandiser answers.
//
// Any staff token reads the list; sending or cancelling a request needs
// rbac.PermSourcingGroupWrite, the same permission the pool's other write
// actions use (routes.go).

// itemResource is declared in cost_sheet_order_controller.go.

// writeUnsVerifyError answers this endpoint's own errors, else the usual.
func writeUnsVerifyError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, sourcing.ErrNotNominated):
		httpx.Fail(c, http.StatusBadRequest, "not_nominated", err.Error())
	case errors.Is(err, sourcing.ErrVerifiedNomination):
		httpx.Fail(c, http.StatusConflict, "nomination_verified", err.Error())
	case errors.Is(err, sourcing.ErrAlreadyRequested):
		httpx.Fail(c, http.StatusConflict, "already_requested", err.Error())
	case errors.Is(err, sourcing.ErrNotWaiting):
		httpx.Fail(c, http.StatusConflict, "not_waiting", err.Error())
	default:
		writeServiceError(c, err)
	}
}

// RequestUnsVerify handles POST /api/v0.1/uns-pool/:id/verify-request —
// the pool line (item id) is sent to the merchandiser to verify. The line
// stays in the pool, now tagged "Non-Verified"; the answer is the line as
// the pool shows it.
func RequestUnsVerify(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	line, err := sourcing.RequestVerify(config.DB, itemID, claims.Name)
	if err != nil {
		writeUnsVerifyError(c, err)
		return
	}
	if line == nil {
		writeItemGroupError(c, errNotInPool)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: itemResource, EntityID: itemID, Action: activity.ActionUpdate,
		After: map[string]any{"verifyStatus": models.ItemVerifyVerified, "verifyRequestedBy": claims.Name},
	})
	// Still in the pool, with its tag; a merchandiser task as well now.
	publishResourceChange("uns_pool", itemID, 0, "update", line)
	publishResourceChange("uns_verification", itemID, 0, "create", line)
	c.JSON(http.StatusOK, gin.H{"item": line, "verifyStatus": models.ItemVerifyVerified})
}

// RequestUnsQuery marks a pool line as queried and places it in the
// merchandiser's open tasks. The line deliberately remains in the pool.
func RequestUnsQuery(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	line, err := sourcing.RequestQuery(config.DB, itemID, claims.Name)
	if err != nil {
		writeUnsVerifyError(c, err)
		return
	}
	if line == nil {
		writeItemGroupError(c, errNotInPool)
		return
	}
	publishResourceChange("uns_pool", itemID, 0, "update", line)
	publishResourceChange("uns_verification", itemID, 0, "create", line)
	c.JSON(http.StatusOK, gin.H{"item": line, "status": models.ItemStatusUnsQuery})
}

type unsQueryFieldsRequest struct {
	Fields map[string]string `json:"fields"`
}

// UpdateUnsQueryFields lets the merchandiser fill only values which were
// blank when the query was raised. Existing costing data is never overwritten.
func UpdateUnsQueryFields(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	if _, ok := requireClaims(c); !ok {
		return
	}
	var req unsQueryFieldsRequest
	if err := c.ShouldBindJSON(&req); err != nil || len(req.Fields) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "fields is required")
		return
	}
	line, err := sourcing.PoolLine(config.DB, itemID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if line == nil || line.VerifyStatus != models.ItemVerifyVerified {
		httpx.Fail(c, http.StatusConflict, "not_waiting", "this USN has no open query")
		return
	}
	blank := map[string]bool{}
	for _, f := range line.Status().Fields {
		if !f.Filled {
			blank[f.Key] = true
		}
	}
	var item models.Item
	if err := config.DB.Select("id", "extra").First(&item, itemID).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	extra := map[string]any{}
	if len(item.Extra) > 0 {
		_ = json.Unmarshal(item.Extra, &extra)
	}
	columns := map[string]any{}
	extraKeys := map[string]string{"compositions": "fiberComposition", "countWarp": "countWarp", "countWeft": "countWeft", "construction": "construction", "cuttableWidth": "cuttableWidth", "dyeType": "dyeType", "testRequirement": "testRequirement", "certificateRequirement": "certificateRequirement", "paymentTerms": "paymentTerms", "deliveryDate": "deliveryDate", "deliveryAddress": "deliveryAddress", "note": "note"}
	for key, raw := range req.Fields {
		value := strings.TrimSpace(raw)
		if value == "" || !blank[key] {
			continue
		}
		switch key {
		case "quantity":
			if v, e := strconv.ParseFloat(value, 64); e == nil && v > 0 {
				columns["total"] = v
			}
		case "gsm":
			columns["gsm"] = value
		case "finishType":
			columns["finish_type"] = value
		case "source":
			columns["source"] = value
		case "yarnCount":
			if v, e := strconv.ParseFloat(value, 64); e == nil && v > 0 {
				columns["yarn_count"] = v
			}
		case "um":
			columns["um"] = value
		default:
			if ek := extraKeys[key]; ek != "" {
				extra[ek] = value
			}
		}
	}
	if len(extra) > 0 {
		b, _ := json.Marshal(extra)
		columns["extra"] = datatypes.JSON(b)
	}
	if len(columns) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "no_blank_fields", "only blank fields may be updated")
		return
	}
	if err := config.DB.Model(&models.Item{}).Where("id = ?", itemID).UpdateColumns(columns).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("uns_pool", itemID, 0, "update", gin.H{"itemId": itemID})
	c.JSON(http.StatusOK, gin.H{"itemId": itemID})
}

// ConfirmUnsVerify handles POST /api/v0.1/uns-verifications/:id/verify —
// the merchandiser's answer from their dashboard: the USN is verified and
// its status goes back to what it was ("pending"). It was in the USN Pool
// all along; it now drops the "Non-Verified" tag.
func ConfirmUnsVerify(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	if err := sourcing.ConfirmVerify(config.DB, itemID, claims.Name); err != nil {
		writeUnsVerifyError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: itemResource, EntityID: itemID, Action: activity.ActionUpdate,
		After: map[string]any{
			"verifyStatus": models.ItemVerifyMerchantVerified, "verifiedBy": claims.Name,
		},
	})
	// Off the merchandiser's list; still in the pool, now without its tag.
	publishResourceChange("uns_verification", itemID, 0, "delete", gin.H{"itemId": itemID})
	publishResourceChange("uns_pool", itemID, 0, "update", gin.H{"itemId": itemID})
	c.JSON(http.StatusOK, gin.H{
		"itemId":       itemID,
		"verifyStatus": models.ItemVerifyMerchantVerified,
		"verified":     true,
	})
}

// CancelUnsVerify handles DELETE /api/v0.1/uns-pool/:id/verify-request —
// the request is withdrawn: the USN leaves the merchandiser's list and is
// offered "Verify Request" in the pool again.
func CancelUnsVerify(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	cleared, err := sourcing.CancelVerify(config.DB, itemID)
	if err != nil {
		writeUnsVerifyError(c, err)
		return
	}
	if !cleared {
		httpx.Fail(c, http.StatusNotFound, "not_requested",
			"this USN has no verification request waiting")
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: itemResource, EntityID: itemID, Action: activity.ActionUpdate,
		After: map[string]any{"verifyStatus": models.ItemVerifyNone, "cancelledBy": claims.Name},
	})
	publishResourceChange("uns_verification", itemID, 0, "delete", gin.H{"itemId": itemID})
	publishResourceChange("uns_pool", itemID, 0, "update", gin.H{"itemId": itemID})
	c.JSON(http.StatusOK, gin.H{"itemId": itemID, "verifyStatus": models.ItemVerifyNone})
}

// GetUnsVerifications handles
// GET /api/v0.1/uns-verifications?page=&pageSize=&search=&factory=&category=&ids=&queriedOnly=
// — the USNs waiting on the merchandiser, the longest-waiting first. This
// is what the dashboard's "UNS Verification" open-tasks tab lists. With
// queriedOnly=true it is the USNs with an unanswered query: the Pending Mat.
// Info page.
func GetUnsVerifications(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	ids, ok := idsQuery(c)
	if !ok {
		return
	}
	tasks, total, err := sourcing.VerifyTasks(config.DB, sourcing.Filter{
		Search:   c.Query("search"),
		Factory:  strings.TrimSpace(c.Query("factory")),
		Category: strings.TrimSpace(c.Query("category")),
		ItemIDs:  ids,

		OpenQueryOnly: c.Query("queriedOnly") == "true",
	}, page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[sourcing.VerifyTask]{
		Items: tasks, Page: page, PageSize: pageSize, TotalCount: total,
	})
}
