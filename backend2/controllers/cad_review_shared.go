package controllers

import (
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// Shared by the two Consumption Control reviews — Fabric Review
// (fabric_reviews) and Trims And Others (trims_reviews): a line is
// "cad_approved" once a CAD user submits it, and each list has a View
// Submit page listing the lines the caller submitted.

// cadReviewStatus is a review's status: its stored Status, or
// ReviewStatusCadApproved for a row submitted before Status was stored;
// "" while not submitted.
func cadReviewStatus(status string, submittedAt *time.Time) string {
	if s := strings.TrimSpace(status); s != "" {
		return s
	}
	if submittedAt != nil {
		return models.ReviewStatusCadApproved
	}
	return ""
}

// cadReviewRowStatus is the Status a list row shows: the review's once
// the line is submitted, else the cost sheet's.
func cadReviewRowStatus(sheetStatus, reviewStatus string) string {
	if reviewStatus != "" {
		return reviewStatus
	}
	return sheetStatus
}

// applyCadReviewFilters narrows a review list joined to reviewTable
// (fabric_reviews / trims_reviews) by the query string:
//
//   - ?submitted=true is the View Submit page: only lines submitted by the
//     caller. A caller holding "Can view every cost sheet?" (Head of CAD,
//     ADMIN) may add ?submittedBy=all to see every CAD user's.
//     ?submitted=false is only lines not submitted yet.
//   - ?status= (comma-separated) matches the row's status: "cad_approved"
//     the submitted lines, any cost sheet status code the unsubmitted lines
//     of sheets in it.
func applyCadReviewFilters(c *gin.Context, claims *authn.Claims, query *gorm.DB, reviewTable string) *gorm.DB {
	submitted := reviewTable + ".submitted_at IS NOT NULL"
	switch strings.ToLower(strings.TrimSpace(c.Query("submitted"))) {
	case "true", "1":
		query = query.Where(submitted)
		allowAll := strings.EqualFold(strings.TrimSpace(c.Query("submittedBy")), "all") &&
			dbmodel.CanAction(c.Request.Context(), costSheetAccessPolicy(), claims.UserID, claims.Role, dbmodel.ActionViewAll)
		if !allowAll {
			query = query.Where(reviewTable+".submitted_by_id = ?", claims.UserID)
		}
	case "false", "0":
		query = query.Where(reviewTable + ".submitted_at IS NULL")
	}

	statuses := splitCSV(c.Query("status"))
	if len(statuses) == 0 {
		return query
	}
	var sheetStatuses []string
	cadApproved := false
	for _, s := range statuses {
		if s == models.ReviewStatusCadApproved {
			cadApproved = true
		} else {
			sheetStatuses = append(sheetStatuses, s)
		}
	}
	switch {
	case cadApproved && len(sheetStatuses) > 0:
		return query.Where("("+submitted+" OR ("+reviewTable+".submitted_at IS NULL AND cost_sheets.status IN ?))", sheetStatuses)
	case cadApproved:
		return query.Where(submitted)
	}
	return query.Where(reviewTable+".submitted_at IS NULL AND cost_sheets.status IN ?", sheetStatuses)
}

// callerName is the signed-in user's name: the token's, else their users
// row's (a token may carry none).
func callerName(c *gin.Context, claims *authn.Claims) (string, error) {
	if name := strings.TrimSpace(claims.Name); name != "" {
		return name, nil
	}
	var names []string
	if err := config.DB.WithContext(c.Request.Context()).Table("users").
		Where("id = ?", claims.UserID).Limit(1).Pluck("name", &names).Error; err != nil {
		return "", err
	}
	if len(names) > 0 {
		return strings.TrimSpace(names[0]), nil
	}
	return "", nil
}
