package controllers

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/merchantdashboard"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

const (
	defaultMessageLimit = 30
	maxMessageLimit     = 100
	maxMessageRunes     = 4000
)

type costSheetMessageDTO struct {
	ID          uint      `json:"id"`
	CostSheetID uint      `json:"costSheetId"`
	SenderID    uint      `json:"senderId"`
	SenderName  string    `json:"senderName,omitempty"`
	Message     string    `json:"message"`
	CreatedAt   time.Time `json:"createdAt"`
}

type costSheetMessagePage struct {
	Items      []costSheetMessageDTO `json:"items"`
	NextCursor string                `json:"nextCursor,omitempty"`
}

func messageDTO(row *models.CostSheetMessage) costSheetMessageDTO {
	return costSheetMessageDTO{
		ID: row.ID, CostSheetID: row.CostSheetID, SenderID: row.SenderID,
		SenderName: row.Sender.Name, Message: row.Body, CreatedAt: row.CreatedAt,
	}
}

func publishCostSheetMessage(row *models.CostSheetMessage) {
	out := messageDTO(row)
	if eventHub != nil {
		eventHub.Publish(sse.Event{Topic: sse.TopicCostSheet(row.CostSheetID), Name: "cost_sheet.message_created", Data: gin.H{
			"costSheetId": row.CostSheetID, "message": out,
		}})
	}
}

func newCostSheetResubmitMessage(sheetID, senderID uint, note string) (*models.CostSheetMessage, error) {
	body := strings.TrimSpace(note)
	if body == "" {
		return nil, dbmodel.Invalid("resubmitNote is required when resubmitting a sent-back cost sheet")
	}
	if !utf8.ValidString(body) || utf8.RuneCountInString(body) > maxMessageRunes {
		return nil, dbmodel.Invalid("resubmitNote must be at most %d characters", maxMessageRunes)
	}
	return &models.CostSheetMessage{CostSheetID: sheetID, SenderID: senderID, Body: body}, nil
}

func loadMessageCostSheet(c *gin.Context, claims *authn.Claims, write bool) (models.CostSheet, bool) {
	id, ok := parseIDParam(c)
	if !ok {
		return models.CostSheet{}, false
	}
	var sheet models.CostSheet
	if err := config.DB.WithContext(c.Request.Context()).Select("id", "order_no", "ou_id", "ou_gid").First(&sheet, id).Error; err != nil {
		writeServiceError(c, err)
		return models.CostSheet{}, false
	}
	policy := costSheetAccessPolicy()
	allowed := dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, costSheetRef(&sheet), claims.UserID, claims.Role)
	if write {
		allowed = dbmodel.AllowRow(c.Request.Context(), policy, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, costSheetRef(&sheet), claims.UserID, claims.Role)
	}
	if !allowed {
		forbidCostSheetAction(c)
		return models.CostSheet{}, false
	}
	return sheet, true
}

func encodeMessageCursor(id uint) string {
	return base64.RawURLEncoding.EncodeToString([]byte(strconv.FormatUint(uint64(id), 10)))
}

func decodeMessageCursor(raw string) (uint, error) {
	b, err := base64.RawURLEncoding.DecodeString(raw)
	if err != nil {
		return 0, err
	}
	id, err := strconv.ParseUint(string(b), 10, 64)
	if err != nil || id == 0 {
		return 0, fmt.Errorf("invalid cursor")
	}
	return uint(id), nil
}

// GetCostSheetMessages returns one sheet's chat newest-first. The cursor is
// the last increasing message ID from the previous page.
func GetCostSheetMessages(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	sheet, ok := loadMessageCostSheet(c, claims, false)
	if !ok {
		return
	}
	limit, err := strconv.Atoi(c.DefaultQuery("limit", strconv.Itoa(defaultMessageLimit)))
	if err != nil || limit < 1 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_limit", "limit must be a positive integer")
		return
	}
	if limit > maxMessageLimit {
		limit = maxMessageLimit
	}

	query := config.DB.WithContext(c.Request.Context()).Where("cost_sheet_id = ?", sheet.ID)
	if raw := strings.TrimSpace(c.Query("cursor")); raw != "" {
		cursor, err := decodeMessageCursor(raw)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_cursor", "cursor is invalid")
			return
		}
		query = query.Where("id < ?", cursor)
	}
	var rows []models.CostSheetMessage
	if err := query.Preload("Sender").Order("id DESC").Limit(limit + 1).Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	page := costSheetMessagePage{Items: make([]costSheetMessageDTO, 0, min(limit, len(rows)))}
	more := len(rows) > limit
	if more {
		rows = rows[:limit]
	}
	for i := range rows {
		page.Items = append(page.Items, messageDTO(&rows[i]))
	}
	if more {
		page.NextCursor = encodeMessageCursor(rows[len(rows)-1].ID)
	}
	httpx.OK(c, page)
}

// PostCostSheetMessage stores the message and its feed row atomically, then
// publishes only after the transaction has committed.
func PostCostSheetMessage(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	sheet, ok := loadMessageCostSheet(c, claims, true)
	if !ok {
		return
	}
	var req struct {
		Message string `json:"message" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_request", "message is required")
		return
	}
	body := strings.TrimSpace(req.Message)
	if body == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_message", "message cannot be empty")
		return
	}
	if !utf8.ValidString(body) || utf8.RuneCountInString(body) > maxMessageRunes {
		httpx.Fail(c, http.StatusBadRequest, "invalid_message", "message must be at most 4000 characters")
		return
	}

	row := models.CostSheetMessage{CostSheetID: sheet.ID, SenderID: claims.UserID, Body: body}
	err := config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&row).Error; err != nil {
			return err
		}
		return createMessageActivity(c, tx, claims, &sheet)
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	row.Sender = models.User{BaseModel: models.BaseModel{ID: claims.UserID}, Name: claims.Name}
	out := messageDTO(&row)
	publishCostSheetMessage(&row)
	httpx.Created(c, out)
}

// MarkCostSheetMessagesRead handles POST /cost-sheets/:id/messages/read:
// the caller has read the sheet's chat up to now, so its messages stop
// counting as unread on the Merchant Dashboard's Conversation section.
// Anyone who may read the chat may mark it read. The mark is a
// comment_reads row (entity type merchantdashboard.ChatReadEntity), kept
// apart from the sheet's activity comments' own mark.
func MarkCostSheetMessagesRead(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	sheet, ok := loadMessageCostSheet(c, claims, false)
	if !ok {
		return
	}
	now := time.Now()
	row := models.CommentRead{
		UserID: claims.UserID, EntityType: merchantdashboard.ChatReadEntity, EntityID: sheet.ID, LastReadAt: now,
	}
	if err := config.DB.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "entity_type"}, {Name: "entity_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"last_read_at", "updated_at"}),
	}).Create(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, gin.H{"costSheetId": sheet.ID, "lastReadAt": now})
}

func createMessageActivity(c *gin.Context, tx *gorm.DB, claims *authn.Claims, sheet *models.CostSheet) error {
	metadata, err := json.Marshal(map[string]any{
		"route": c.Request.Method + " " + c.FullPath(), "costSheetId": sheet.ID,
	})
	if err != nil {
		return err
	}
	row := models.Activity{
		EntityType: costSheetResource, EntityID: sheet.ID, EntityLabel: sheet.OrderNo,
		Action: activity.ActionMessage, Status: activityStatusSuccess,
		Message:     fmt.Sprintf("%s sent a message on cost sheet %s.", claims.Name, sheet.OrderNo),
		ActorUserID: claims.UserID, ActorName: claims.Name, ActorRole: claims.Role,
		Metadata: datatypes.JSON(metadata),
	}
	if membership, ok := rbac.PrimaryMembership(tx, claims.UserID); ok {
		row.ActorGroupID, row.ActorGroupName, row.ActorGroupRole = membership.GroupID, membership.GroupName, membership.RoleName
	}
	row.OUId, row.OUGid, row.OUName = sheet.OUId, sheet.OUGid, costSheetResource
	row.StampAuthor()
	return tx.WithContext(c.Request.Context()).Create(&row).Error
}
