package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

// Request body for creating an assign-activity entry.
// The "assigned by" (actor) is taken from the auth context, not the body.
type CreateAssignActivityRequest struct {
	CsNumber       string `json:"cs_number" binding:"required"`
	AssignedToID   uint   `json:"assigned_to_id" binding:"required"`
	AssignedToName string `json:"assigned_to_name" binding:"required"`
	AssignedToRole string `json:"assigned_to_role" binding:"required"`
}

// CreateAssignActivity inserts a single assignment record into the
// standalone assign_activities table. The actor (who is assigning),
// their name and role are pulled from the JWT context set by middleware,
// same way GetAllRoleBased reads them.
func CreateAssignActivity(ctx *gin.Context) {
	var req CreateAssignActivityRequest
	if err := ctx.ShouldBindJSON(&req); err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "Invalid request format"})
		return
	}

	// --- Actor (who is assigning) from context ---
	userIDVal, exists := ctx.Get("id") // numeric users.id
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User ID not found"})
		return
	}
	assignedByID, ok := userIDVal.(uint)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user ID format"})
		return
	}

	var assignedByName string
	if name, ok := ctx.Get("userName"); ok {
		if s, ok := name.(string); ok {
			assignedByName = s
		}
	}

	var assignedByRole string
	if r, ok := ctx.Get("role"); ok {
		if s, ok := r.(string); ok {
			assignedByRole = s
		}
	}

	record := models.AssignActivity{
		EntityType: "assign",
		CsNumber:   req.CsNumber,

		AssignedToID:   req.AssignedToID,
		AssignedToName: req.AssignedToName,
		AssignedToRole: req.AssignedToRole,

		AssignedByID:   assignedByID,
		AssignedByName: assignedByName,
		AssignedByRole: assignedByRole,

		AssignedAt: time.Now(),
		CreatedAt:  time.Now(),
	}

	if err := config.DB.Create(&record).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to create assign activity"})
		return
	}

	ctx.JSON(http.StatusCreated, record)
}

// GetAssignActivities returns assign-activity rows from the standalone
// assign_activities table. Optional filters via query params:
//   - cs_number:        only rows for a given cost sheet
//   - assigned_to_id:   only rows assigned to a given user
func GetAssignActivities(ctx *gin.Context) {
	var records []models.AssignActivity

	query := config.DB.Model(&models.AssignActivity{})

	if cs := ctx.Query("cs_number"); cs != "" {
		query = query.Where("cs_number = ?", cs)
	}
	if to := ctx.Query("assigned_to_id"); to != "" {
		query = query.Where("assigned_to_id = ?", to)
	}

	if err := query.Order("assigned_at DESC").Find(&records).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to fetch assign activities"})
		return
	}

	ctx.JSON(http.StatusOK, records)
}
