package controllers

import (
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// buyer_nomination_review_controller.go: a buyer's nominated items change
// history, and the open bids and issued PIs a change flagged for review
// (#1918, models/buyer_nomination_change.go). Both show on the buyer
// profile's Nominated items section.

// nominationChangeLimit caps the history a buyer profile shows.
const nominationChangeLimit = 500

// GetBuyerNominationChanges handles GET /buyers/:id/nomination-changes: the
// buyer's nominated items changes, newest first.
func GetBuyerNominationChanges(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	out := []models.BuyerNominationChange{}
	if err := config.DB.Where("buyer_id = ?", id).Order("id DESC").
		Limit(nominationChangeLimit).Find(&out).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// nominationReviewDTO is a review flag with the change that raised it.
type nominationReviewDTO struct {
	models.NominationReviewFlag
	Change *models.BuyerNominationChange `json:"change"`
}

// GetBuyerNominationReviews handles GET /buyers/:id/nomination-reviews: the
// bids and PIs the buyer's nomination changes flagged, the open ones first,
// then newest first. ?open=true lists only the open ones.
func GetBuyerNominationReviews(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	q := config.DB.Where("buyer_id = ?", id)
	if open, _ := strconv.ParseBool(c.Query("open")); open {
		q = q.Where("reviewed_at IS NULL")
	}
	var flags []models.NominationReviewFlag
	if err := q.Order("CASE WHEN reviewed_at IS NULL THEN 0 ELSE 1 END, id DESC").
		Limit(nominationChangeLimit).Find(&flags).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := nominationReviewDTOs(config.DB, flags)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

func nominationReviewDTOs(db *gorm.DB, flags []models.NominationReviewFlag) ([]nominationReviewDTO, error) {
	out := make([]nominationReviewDTO, 0, len(flags))
	if len(flags) == 0 {
		return out, nil
	}
	ids := make([]uint, 0, len(flags))
	for _, f := range flags {
		ids = append(ids, f.ChangeID)
	}
	var changes []models.BuyerNominationChange
	if err := db.Where("id IN ?", ids).Find(&changes).Error; err != nil {
		return nil, err
	}
	byID := make(map[uint]*models.BuyerNominationChange, len(changes))
	for i := range changes {
		byID[changes[i].ID] = &changes[i]
	}
	for _, f := range flags {
		out = append(out, nominationReviewDTO{NominationReviewFlag: f, Change: byID[f.ChangeID]})
	}
	return out, nil
}

// reviewNominationFlagRequest is the body of a review: an optional note.
type reviewNominationFlagRequest struct {
	Note string `json:"note"`
}

// ReviewBuyerNominationFlag handles POST
// /buyers/:id/nomination-reviews/:flagId/review: marks a flag reviewed (who,
// when, an optional note), which clears it. A flag reviewed already is a
// 409.
func ReviewBuyerNominationFlag(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	flagID, err := strconv.ParseUint(c.Param("flagId"), 10, 64)
	if err != nil || flagID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "flagId must be a positive integer")
		return
	}
	var req reviewNominationFlagRequest
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	note := strings.TrimSpace(req.Note)
	if len(note) > 2000 {
		writeServiceError(c, &models.ValidationErrors{Errors: []models.FieldValidationError{
			{Field: "note", Tag: "max", Message: "note must be at most 2000 characters"},
		}})
		return
	}

	var flag models.NominationReviewFlag
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("id = ? AND buyer_id = ?", flagID, id).Take(&flag).Error; err != nil {
			return err
		}
		if flag.ReviewedAt != nil {
			return errNominationReviewed
		}
		now := time.Now()
		res := tx.Model(&models.NominationReviewFlag{}).
			Where("id = ? AND reviewed_at IS NULL", flag.ID).
			Updates(map[string]any{
				"reviewed_at": now, "reviewed_by_name": claims.Name, "reviewed_by_role": claims.Role,
				"review_note": note, "updated_at": now,
			})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return errNominationReviewed
		}
		return tx.First(&flag, flag.ID).Error
	})
	switch {
	case errors.Is(err, gorm.ErrRecordNotFound):
		httpx.Fail(c, http.StatusNotFound, "not_found", "no such review flag on this buyer")
		return
	case errors.Is(err, errNominationReviewed):
		httpx.Fail(c, http.StatusConflict, "already_reviewed", "this flag has been reviewed already")
		return
	case err != nil:
		writeServiceError(c, err)
		return
	}
	out, err := nominationReviewDTOs(config.DB, []models.NominationReviewFlag{flag})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out[0])
}

var errNominationReviewed = errors.New("nomination review flag already reviewed")
