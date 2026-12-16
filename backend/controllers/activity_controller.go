package controllers

import (
	// "encoding/json"
	"encoding/json"
	"fmt"
	"net/http"
	"reflect"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	// "gorm.io/datatypes"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"crud-api/config"
	models "crud-api/model"
)

// ActivityController handles activity logging for all entity changes
type ActivityController struct {
	DB *gorm.DB
}

// NewActivityController creates a new activity controller instance
func NewActivityController(db *gorm.DB) *ActivityController {
	return &ActivityController{DB: db}
}

// ActivityType constants for different types of activities
const (
	ActivityTypeCreate = "create"
	ActivityTypeUpdate = "update"
	ActivityTypeDelete = "delete"
	ActivityTypeAdd    = "add"
	ActivityTypeRemove = "remove"
)

// ActivityStatus constants for activity status
const (
	ActivityStatusSuccess = "success"
	ActivityStatusFailed  = "failed"
	ActivityStatusPending = "pending"
)

// ChangeDetail represents a single field change
type ChangeDetail struct {
	Field    string      `json:"field"`
	OldValue interface{} `json:"old_value"`
	NewValue interface{} `json:"new_value"`
	Action   string      `json:"action"` // "updated", "added", "removed"
}

// ActivityComment represents structured comments for activities
type ActivityComment struct {
	Message   string                 `json:"message"`
	Changes   []ChangeDetail         `json:"changes,omitempty"`
	Metadata  map[string]interface{} `json:"metadata,omitempty"`
	Timestamp time.Time              `json:"timestamp"`
	UserID    uuid.UUID              `json:"user_id"`
	UserName  string                 `json:"user_name,omitempty"`
}

// LogActivity creates a new activity record
func (ac *ActivityController) LogActivity(
	entityType string,
	entityID int,
	activityType string,
	status string,
	activity string, // you can drop this param if you want, since we generate message below
	userID uuid.UUID,
	role string,
	changes []ChangeDetail,
	metadata map[string]interface{},
) error {
	// Get user name if available
	var user models.User
	userName := "Unknown"
	if err := ac.DB.Where("user_id = ?", userID).First(&user).Error; err == nil {
		userName = user.Name
	}

	fmt.Printf("DEBUG: LogActivity called - EntityType: %s, EntityID: %d, ActivityType: %s, UserName: %s\n",
		entityType, entityID, activityType, userName)
	fmt.Printf("DEBUG: Changes passed to LogActivity: %d\n", len(changes))
	fmt.Printf("DEBUG: Fallback activity string: '%s'\n", activity)

	// 🔑 build human-readable message from changes
	message := ac.FormatChanges(userName, changes)
	fmt.Printf("DEBUG: Message from FormatChanges: '%s'\n", message)

	if message == "" {
		// fallback to provided activity string if no changes detected
		message = activity
		fmt.Printf("DEBUG: Using fallback message: '%s'\n", message)
	}

	// Create activity comment
	comment := ActivityComment{
		Message:   message,
		Changes:   changes,
		Metadata:  metadata,
		Timestamp: time.Now(),
		UserID:    userID,
		UserName:  userName,
	}

	commentJSON, _ := json.Marshal(comment)

	activityRecord := models.Activity{
		Type:       activityType,
		Status:     status,
		Activity:   message, //store human-readable message
		EntityID:   entityID,
		Role:       role,
		EntityType: entityType,
		Comments:   datatypes.JSON(commentJSON),
		BaseModel: models.BaseModel{
			UserId: userID,
		},
	}

	fmt.Printf("DEBUG: Final activity record message: '%s'\n", activityRecord.Activity)
	return ac.DB.Create(&activityRecord).Error
}

// LogAssignActivity creates an activity record for an assignment action.
// It produces a message like:
//   "Esrat Jahan is assigning Md.Riyad Hasan as IE"
// where:
//   assignedByName = the user performing the assignment (actor)
//   assignedToName = the user being assigned
//   assignedToRole = the role the user is assigned as
func (ac *ActivityController) LogAssignActivity(
	entityType string,
	entityID int,
	assignedByID uuid.UUID,
	assignedByName string,
	assignedToName string,
	assignedToRole string,
) error {
	message := fmt.Sprintf("%s is assigning %s as %s",
		assignedByName, assignedToName, assignedToRole)

	comment := ActivityComment{
		Message:   message,
		Timestamp: time.Now(),
		UserID:    assignedByID,
		UserName:  assignedByName,
		Metadata: map[string]interface{}{
			"assigned_to_name": assignedToName,
			"assigned_to_role": assignedToRole,
		},
	}

	commentJSON, _ := json.Marshal(comment)

	activityRecord := models.Activity{
		Type:       "assign",
		Status:     ActivityStatusSuccess,
		Activity:   message,
		EntityID:   entityID,
		Role:       assignedToRole,
		EntityType: entityType,
		Comments:   datatypes.JSON(commentJSON),
		BaseModel: models.BaseModel{
			UserId: assignedByID,
		},
	}

	return ac.DB.Create(&activityRecord).Error
}

// Friendly field names
var fieldDisplayNames = map[string]string{
	"OrderBreak":     "Order Break Down",
	"Mis":            "Subcontracting",
	"Fabrics":        "Fabrics",
	"Trims":          "Trims",
	"Packing":        "Packing",
	"Other":          "Other",
	"Activities":     "Activities",
	"ItemSets":       "Item Sets",
	"Feasibility":    "Feasibility",
	"FeasibilitySub": "Feasibility",
	"Status":         "Status",
}

// CompareEntities compares two entities and returns only the actual changes
func (ac *ActivityController) CompareEntities(oldEntity, newEntity interface{}) []ChangeDetail {
	var changes []ChangeDetail

	oldVal := reflect.ValueOf(oldEntity)
	newVal := reflect.ValueOf(newEntity)

	// Handle pointers
	if oldVal.Kind() == reflect.Ptr {
		oldVal = oldVal.Elem()
	}
	if newVal.Kind() == reflect.Ptr {
		newVal = newVal.Elem()
	}

	entityType := oldVal.Type()
	fmt.Printf("DEBUG: Comparing entities of type: %s\n", entityType.Name())

	// JSON/array fields
	// jsonFields := map[string]bool{
	// 	"Fabrics":       true,
	// 	"Trims":         true,
	// 	"Packing":       true,
	// 	"Mis":           true,
	// 	"Other":         true,
	// 	"Activities":    true,
	// 	"ItemSets":      true,
	// 	"OrderBreak":    true,
	// 	"Feasibility":   true,
	// 	"FeasibilitySub": true,
	// }

	for i := 0; i < entityType.NumField(); i++ {
		field := entityType.Field(i)
		if !field.IsExported() || field.Name == "BaseModel" {
			continue
		}

		oldFieldVal := oldVal.Field(i).Interface()
		newFieldVal := newVal.Field(i).Interface()

		if reflect.DeepEqual(oldFieldVal, newFieldVal) {
			continue
		}

		fmt.Printf("DEBUG: Field '%s' changed - Old: %v, New: %v\n", field.Name, oldFieldVal, newFieldVal)

		// Handle JSON/array fields with proper JSON comparison
		// 		if _, ok := jsonFields[field.Name]; ok {

		// 							// Resolve display name from map
		// displayName, ok := fieldDisplayNames[field.Name]
		// if !ok {
		// 	displayName = field.Name
		// }

		// 			if ac.hasActualJSONChanges(oldFieldVal, newFieldVal) {
		// 				oldStr := fmt.Sprintf("%v", oldFieldVal)
		// 				newStr := fmt.Sprintf("%v", newFieldVal)

		// 				action := "updated"
		// 				if oldStr == "[]" && newStr != "[]" {
		// 					action = "added"
		// 				} else if oldStr != "[]" && newStr == "[]" {
		// 					action = "removed"
		// 				}

		// 				changes = append(changes, ChangeDetail{
		// 					Field:    displayName,
		// 					OldValue: oldFieldVal,
		// 					NewValue: newFieldVal,
		// 					Action:   action,
		// 				})
		// 				fmt.Printf("DEBUG: Added JSON field change - Field: %s, Action: %s\n", displayName, action)
		// 			} else {
		// 				fmt.Printf("DEBUG: Skipped JSON field '%s' - no actual content changes\n", displayName)
		// 			}
		// 			continue
		// 		}

		// Handle Order field to extract Status
		if field.Name == "Order" {
			// Check if Status changed within the Order struct
			oldStatus, newStatus := ac.extractStatusFromOrder(oldFieldVal, newFieldVal)
			if oldStatus != newStatus && oldStatus != "" && newStatus != "" {
				changes = append(changes, ChangeDetail{
					Field:    "Status",
					OldValue: oldStatus,
					NewValue: newStatus,
					Action:   "updated",
				})
				fmt.Printf("DEBUG: Added status change - Old: %s, New: %s\n", oldStatus, newStatus)
			} else {
				fmt.Printf("DEBUG: No status change detected in Order field\n")
			}
			continue
		}

		// Handle direct Status field (if it exists at top level)
		if field.Name == "Status" {
			changes = append(changes, ChangeDetail{
				Field:    field.Name,
				OldValue: oldFieldVal,
				NewValue: newFieldVal,
				Action:   "updated",
			})
			fmt.Printf("DEBUG: Added direct status change - Old: %v, New: %v\n", oldFieldVal, newFieldVal)
			continue
		}

		// Skip all other fields (this prevents numeric field changes from being logged)
		fmt.Printf("DEBUG: Skipped field '%s' (not in tracked fields)\n", field.Name)
	}

	fmt.Printf("DEBUG: CompareEntities returning %d changes\n", len(changes))
	return changes
}

// Helper function to check if JSON arrays actually have content changes
func (ac *ActivityController) hasActualJSONChanges(oldVal, newVal interface{}) bool {
	// Convert both to JSON strings and normalize them
	oldJSON, err1 := json.Marshal(oldVal)
	newJSON, err2 := json.Marshal(newVal)

	if err1 != nil || err2 != nil {
		// Fall back to string comparison if JSON marshal fails
		return fmt.Sprintf("%v", oldVal) != fmt.Sprintf("%v", newVal)
	}

	// Unmarshal and re-marshal to normalize formatting
	var oldNormalized, newNormalized interface{}
	json.Unmarshal(oldJSON, &oldNormalized)
	json.Unmarshal(newJSON, &newNormalized)

	oldNormalizedJSON, _ := json.Marshal(oldNormalized)
	newNormalizedJSON, _ := json.Marshal(newNormalized)

	return string(oldNormalizedJSON) != string(newNormalizedJSON)
}

// Helper function to extract Status from Order struct
func (ac *ActivityController) extractStatusFromOrder(oldOrder, newOrder interface{}) (string, string) {
	oldStatus := ac.getStatusFromOrder(oldOrder)
	newStatus := ac.getStatusFromOrder(newOrder)
	return oldStatus, newStatus
}

func (ac *ActivityController) getStatusFromOrder(order interface{}) string {
	if order == nil {
		return ""
	}

	orderVal := reflect.ValueOf(order)
	if orderVal.Kind() == reflect.Ptr {
		orderVal = orderVal.Elem()
	}

	if orderVal.Kind() != reflect.Struct {
		return ""
	}

	// Look for Status field in the Order struct
	for i := 0; i < orderVal.NumField(); i++ {
		field := orderVal.Type().Field(i)
		if field.Name == "Status" {
			return fmt.Sprintf("%v", orderVal.Field(i).Interface())
		}
	}
	return ""
}

func (ac *ActivityController) FormatChanges(username string, changes []ChangeDetail) string {
	fmt.Printf("DEBUG: FormatChanges called with username '%s' and %d changes\n", username, len(changes))

	if len(changes) == 0 {
		fmt.Printf("DEBUG: No changes, returning empty string\n")
		return ""
	}

	var parts []string

	// JSON array-like fields from Product model
	jsonFields := map[string]bool{
		"fabrics":        true,
		"trims":          true,
		"packing":        true,
		"mis":            true,
		"other":          true,
		"activities":     true,
		"itemsets":       true,
		"orderbreak":     true,
		"feasibility":    true,
		"feasibilitysub": true,
	}

	// Fields that should show detailed from/to information
	detailedFields := map[string]bool{
		"status": true,
	}

	for _, change := range changes {
		field := strings.ToLower(change.Field)
		oldStr := fmt.Sprintf("%v", change.OldValue)
		newStr := fmt.Sprintf("%v", change.NewValue)

		fmt.Printf("DEBUG: Processing change - Field: '%s', Old: '%s', New: '%s'\n", field, oldStr, newStr)

		// Handle JSON fields
		if jsonFields[field] {
			if oldStr == "[]" && newStr != "[]" {
				parts = append(parts, fmt.Sprintf("added %s", field))
				fmt.Printf("DEBUG: Added JSON part: 'added %s'\n", field)
			} else if oldStr != "[]" && newStr == "[]" {
				parts = append(parts, fmt.Sprintf("removed %s", field))
				fmt.Printf("DEBUG: Added JSON part: 'removed %s'\n", field)
			} else if oldStr != newStr {
				parts = append(parts, fmt.Sprintf("updated %s", field))
				fmt.Printf("DEBUG: Added JSON part: 'updated %s'\n", field)
			}
			continue
		}

		// Handle detailed fields (like Status) - show from/to values with "updated" prefix
		if detailedFields[field] {
			if oldStr != newStr {
				parts = append(parts, fmt.Sprintf("updated %s from '%v' to '%v'", field, change.OldValue, change.NewValue))
				fmt.Printf("DEBUG: Added detailed part: 'updated %s from '%v' to '%v'\n", field, change.OldValue, change.NewValue)
			}
			continue
		}

		fmt.Printf("DEBUG: Skipped field '%s' (not in tracked fields)\n", field)
	}

	if len(parts) == 0 {
		fmt.Printf("DEBUG: No parts generated, returning empty string\n")
		return ""
	}

	// Build human-readable sentence
	var message string
	if len(parts) == 1 {
		message = fmt.Sprintf("%s %s", username, parts[0])
	} else if len(parts) == 2 {
		message = fmt.Sprintf("%s %s and %s", username, parts[0], parts[1])
	} else {
		message = fmt.Sprintf("%s %s", username, strings.Join(parts[:len(parts)-1], ", "))
		message += fmt.Sprintf(" and %s", parts[len(parts)-1])
	}

	fmt.Printf("DEBUG: Final formatted message: '%s'\n", message)
	return message
}

// GetActivitiesForProduct retrieves activities for a specific product
func (ac *ActivityController) GetActivitiesForProduct(ctx *gin.Context) {
	productID := ctx.Param("id") // Using same parameter as product routes

	var activities []models.Activity

	if err := ac.DB.Where("entity_type = ? AND entity_id = ? AND status = ?", "product", productID, "success").
		Order("created_at DESC").
		Find(&activities).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	ctx.JSON(http.StatusOK, gin.H{
		"activities": activities,
		"count":      len(activities),
	})
}

// GetActivitiesForUser retrieves all activities by a specific user
func (ac *ActivityController) GetActivitiesForUser(ctx *gin.Context) {
	userID := ctx.Param("id") // Using same parameter as user routes

	var activities []models.Activity

	if err := ac.DB.Where("user_id = ? AND status = ?", userID, "success").
		Order("created_at DESC").
		Find(&activities).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	ctx.JSON(http.StatusOK, gin.H{
		"activities": activities,
		"count":      len(activities),
	})
}

// GetAllActivities retrieves all activities with optional filtering
func (ac *ActivityController) GetAllActivities(ctx *gin.Context) {
	// Query parameters
	entityType := ctx.Query("entity_type")
	entityID := ctx.Query("entity_id")
	activityType := ctx.Query("type")
	userID := ctx.Query("user_id")

	limitStr := ctx.DefaultQuery("limit", "10")
	offsetStr := ctx.DefaultQuery("offset", "0")
	limit, _ := strconv.Atoi(limitStr)
	offset, _ := strconv.Atoi(offsetStr)

	query := ac.DB.Model(&models.Activity{})

	// Apply filters
	if entityType != "" {
		query = query.Where("entity_type = ?", entityType)
	}
	if entityID != "" {
		query = query.Where("entity_id = ?", entityID)
	}
	if activityType != "" {
		query = query.Where("type = ?", activityType)
	}
	if userID != "" {
		query = query.Where("user_id = ?", userID)
	}

	// Total count before limit
	var total int64
	query.Count(&total)

	// Apply pagination
	var activities []models.Activity
	if err := query.
		Order("created_at DESC").
		Limit(limit).
		Offset(offset).
		Find(&activities).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	ctx.Header("totalCount", fmt.Sprintf("%d", total))
	ctx.Header("Access-Control-Expose-Headers", "totalCount")
	ctx.JSON(http.StatusOK, gin.H{
		"data":       activities,
		"totalCount": total,
	})
}

// GetActivityStats provides statistics about activities
func (ac *ActivityController) GetActivityStats(ctx *gin.Context) {
	entityType := ctx.Query("entity_type")

	var stats struct {
		TotalActivities int64             `json:"total_activities"`
		ByType          map[string]int64  `json:"by_type"`
		ByStatus        map[string]int64  `json:"by_status"`
		Recent          []models.Activity `json:"recent"`
	}

	query := ac.DB.Model(&models.Activity{})
	if entityType != "" {
		query = query.Where("entity_type = ?", entityType)
	}

	// Total count
	query.Count(&stats.TotalActivities)

	// Count by type
	stats.ByType = make(map[string]int64)
	var typeStats []struct {
		Type  string
		Count int64
	}
	ac.DB.Model(&models.Activity{}).
		Select("type, count(*) as count").
		Group("type").
		Scan(&typeStats)

	for _, stat := range typeStats {
		stats.ByType[stat.Type] = stat.Count
	}

	// Count by status
	stats.ByStatus = make(map[string]int64)
	var statusStats []struct {
		Status string
		Count  int64
	}
	ac.DB.Model(&models.Activity{}).
		Select("status, count(*) as count").
		Group("status").
		Scan(&statusStats)

	for _, stat := range statusStats {
		stats.ByStatus[stat.Status] = stat.Count
	}

	// Recent activities
	ac.DB.Order("created_at DESC").Limit(10).Find(&stats.Recent)

	ctx.JSON(http.StatusOK, stats)
}

func GetActivityByEntityId(c *gin.Context) {
	// Get parameters from URL
	entityIDStr := c.Param("id")
	entityType := c.Param("type")

	// Validate entity ID
	entityID, err := strconv.Atoi(entityIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"error":   "Invalid entity ID",
			"details": "Entity ID must be a valid integer",
		})
		return
	}

	// Validate entity type
	if entityType == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Entity type is required",
		})
		return
	}

	var activities []models.Activity

	// Query activities by entity_id and entity_type, ordered by created_at DESC
	result := config.DB.
		Where("entity_id = ? AND entity_type = ? AND status = ?", entityID, entityType, "success").
		Order("created_at DESC").
		Find(&activities)

	if result.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch activities",
			"details": result.Error.Error(),
		})
		return
	}

	// Return empty array if no activities found (not an error)
	if len(activities) == 0 {
		c.JSON(http.StatusOK, gin.H{
			"message":    "No activities found",
			"count":      0,
			"activities": []models.Activity{},
		})
		return
	}

	// Success response
	c.JSON(http.StatusOK, gin.H{
		"message":     "Activities retrieved successfully",
		"count":       len(activities),
		"entity_id":   entityID,
		"entity_type": entityType,
		"activities":  activities,
	})
}

// GetAllActivitiesByType retrieves all activities for a specific entity type (optional)
func GetAllActivitiesByType(c *gin.Context) {
	entityType := c.Param("type")

	if entityType == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"error": "Entity type is required",
		})
		return
	}

	var activities []models.Activity

	result := config.DB.
		Where("entity_type = ?", entityType).
		Order("created_at DESC").
		Find(&activities)

	if result.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"error":   "Failed to fetch activities",
			"details": result.Error.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message":     "Activities retrieved successfully",
		"count":       len(activities),
		"entity_type": entityType,
		"activities":  activities,
	})
}
