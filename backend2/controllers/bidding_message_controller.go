package controllers

import (
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	ssehub "backend2/internal/platform/sse"
	"backend2/models"
)

type biddingMessageDTO struct {
	ID              uint      `json:"id"`
	BiddingInviteID uint      `json:"biddingInviteId"`
	SenderID        uint      `json:"senderId"`
	SenderName      string    `json:"senderName"`
	SenderRole      string    `json:"senderRole"`
	Message         string    `json:"message"`
	CreatedAt       time.Time `json:"createdAt"`
}

type biddingMessagePage struct {
	Items      []biddingMessageDTO `json:"items"`
	NextCursor string              `json:"nextCursor,omitempty"`
}

func biddingMessageDTOFrom(row *models.BiddingInviteMessage) biddingMessageDTO {
	return biddingMessageDTO{
		ID: row.ID, BiddingInviteID: row.BiddingInviteID, SenderID: row.SenderID,
		SenderName: row.SenderName, SenderRole: row.SenderRole,
		Message: row.Body, CreatedAt: row.CreatedAt,
	}
}

func publishBiddingInviteMessage(row *models.BiddingInviteMessage) {
	if eventHub == nil || row == nil {
		return
	}
	eventHub.Publish(ssehub.Event{
		Topic: ssehub.TopicBiddingInvite(row.BiddingInviteID),
		Name:  "bidding_invite.message_created",
		Data: gin.H{
			"biddingInviteId": row.BiddingInviteID,
			"message":         biddingMessageDTOFrom(row),
		},
	})
}

// myBidInvite resolves the event in :id through the signed-in supplier and
// returns only that supplier's invitation. Event ids belonging to anyone else
// remain indistinguishable from missing ids.
func myBidInvite(c *gin.Context) (*authn.Claims, models.BiddingEvent, models.BiddingInvite, bool) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return nil, models.BiddingEvent{}, models.BiddingInvite{}, false
	}
	id, ok := parseIDParam(c)
	if !ok {
		return nil, models.BiddingEvent{}, models.BiddingInvite{}, false
	}
	event, invite, err := portalEvent(config.DB, id, me.ID)
	if err != nil {
		writeServiceError(c, err)
		return nil, models.BiddingEvent{}, models.BiddingInvite{}, false
	}
	if invite == nil {
		httpx.Fail(c, http.StatusNotFound, "invite_not_found", "this bid has no supplier conversation")
		return nil, models.BiddingEvent{}, models.BiddingInvite{}, false
	}
	return claims, event, *invite, true
}

// GetMyBidMessages returns the signed-in supplier's chat with Source/Admin,
// newest first, using the same cursor contract as cost-sheet chat.
func GetMyBidMessages(c *gin.Context) {
	_, _, invite, ok := myBidInvite(c)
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
	query := config.DB.WithContext(c.Request.Context()).Where("bidding_invite_id = ?", invite.ID)
	if raw := strings.TrimSpace(c.Query("cursor")); raw != "" {
		cursor, err := decodeMessageCursor(raw)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_cursor", "cursor is invalid")
			return
		}
		query = query.Where("id < ?", cursor)
	}
	var rows []models.BiddingInviteMessage
	if err := query.Order("id DESC").Limit(limit + 1).Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	page := biddingMessagePage{Items: make([]biddingMessageDTO, 0, min(limit, len(rows)))}
	more := len(rows) > limit
	if more {
		rows = rows[:limit]
	}
	for i := range rows {
		page.Items = append(page.Items, biddingMessageDTOFrom(&rows[i]))
	}
	if more {
		page.NextCursor = encodeMessageCursor(rows[len(rows)-1].ID)
	}
	httpx.OK(c, page)
}

// MyBidMessagesSSE streams only this signed-in supplier's invitation topic.
// The topic is derived from the event after the normal portal ownership check,
// so a supplier cannot subscribe to another supplier's conversation by id.
func MyBidMessagesSSE(c *gin.Context) {
	_, _, invite, ok := myBidInvite(c)
	if !ok {
		return
	}
	serveSSE(c, []string{ssehub.TopicBiddingInvite(invite.ID)})
}

// PostMyBidMessage stores the supplier message in the dedicated chat table
// and the activity table in one transaction. The staff comment popup reads
// the latter, so Source/Admin see the message without a second sync step.
func PostMyBidMessage(c *gin.Context) {
	claims, event, invite, ok := myBidInvite(c)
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
	if !utf8.ValidString(body) || utf8.RuneCountInString(body) > maxCommentLength {
		httpx.Fail(c, http.StatusBadRequest, "invalid_message", "message must be at most 2000 characters")
		return
	}

	target := commentTarget{
		EntityType: biddingInviteResource, EntityID: invite.ID,
		Label:   event.Code + " · " + invite.SupplierName,
		OwnerID: event.OUId, OwnerGroupID: event.OUGid, BiddingEventID: event.ID,
	}
	row := buildActivityComment(c, config.DB, claims, target, body, "", nil)
	var message models.BiddingInviteMessage
	err := config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&row).Error; err != nil {
			return err
		}
		message = models.BiddingInviteMessage{
			BiddingInviteID: invite.ID, SenderID: claims.UserID,
			SenderName: claims.Name, SenderRole: claims.Role,
			ActivityID: row.ID, Body: body,
		}
		return tx.Create(&message).Error
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("activity", row.ID, row.OUId, activity.ActionCreate, dto.ToActivitySummaryDTO(&row))
	publishBiddingInviteMessage(&message)
	httpx.Created(c, biddingMessageDTOFrom(&message))
}
