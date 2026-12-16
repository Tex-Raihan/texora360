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
	"backend2/internal/directchat"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

// One-to-one chat between staff users: the Merchant Dashboard's
// Conversation panel (internal/directchat).
//
//	GET  /conversations                    the caller's people, latest first
//	GET  /conversations/:userId/messages   one conversation, newest first
//	POST /conversations/:userId/messages   send
//	POST /conversations/:userId/read       read everything they sent
//
// New messages and read marks are pushed over each user's personal feed
// (GET /events/notifications, sse.TopicUser) as "direct_message.created"
// and "direct_message.read".

const (
	defaultInboxLimit = 20
	maxInboxLimit     = 100
)

type directMessagePage struct {
	User       directchat.UserCard  `json:"user"`
	Items      []directchat.Message `json:"items"`
	NextCursor string               `json:"nextCursor,omitempty"`
}

type directInboxPage struct {
	directchat.InboxSection
	NextCursor string `json:"nextCursor,omitempty"`
}

// GetConversationPeople returns every active internal user that can appear in
// the Conversation panel. Unlike GetConversations, this also includes users
// the caller has not messaged yet.
func GetConversationPeople(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	var users []models.User
	if err := config.DB.WithContext(c.Request.Context()).
		Select("id", "name", "role", "image_url").
		Where("deleted_at IS NULL").
		Where("LOWER(role) <> ?", strings.ToLower(rbac.RoleSupplier)).
		Order("name ASC, id ASC").Find(&users).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out := make([]directchat.UserCard, 0, len(users))
	for _, user := range users {
		out = append(out, directchat.UserCard{
			ID: user.ID, Code: directchat.Code(user.ID), Name: user.Name,
			Role: user.Role, ImageURL: user.ImageURL,
		})
	}
	httpx.OK(c, gin.H{"items": out})
}

// queryLimit reads ?limit (def when absent, capped at max); false after a
// 400 for a bad one.
func queryLimit(c *gin.Context, def, maxLimit int) (int, bool) {
	limit, err := strconv.Atoi(c.DefaultQuery("limit", strconv.Itoa(def)))
	if err != nil || limit < 1 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_limit", "limit must be a positive integer")
		return 0, false
	}
	return min(limit, maxLimit), true
}

// queryCursor reads ?cursor (0 when absent); false after a 400 for a bad one.
func queryCursor(c *gin.Context) (uint, bool) {
	raw := strings.TrimSpace(c.Query("cursor"))
	if raw == "" {
		return 0, true
	}
	cursor, err := decodeMessageCursor(raw)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_cursor", "cursor is invalid")
		return 0, false
	}
	return cursor, true
}

// loadChatPartner is the :userId the caller chats with: an existing staff
// user other than the caller. False after answering 400/404.
func loadChatPartner(c *gin.Context, me uint) (directchat.UserCard, bool) {
	id, err := strconv.ParseUint(c.Param("userId"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_user_id", "userId must be a positive integer")
		return directchat.UserCard{}, false
	}
	if uint(id) == me {
		httpx.Fail(c, http.StatusBadRequest, "invalid_user_id", "you cannot chat with yourself")
		return directchat.UserCard{}, false
	}
	var user models.User
	err = config.DB.WithContext(c.Request.Context()).Select("id", "name", "role", "image_url").First(&user, uint(id)).Error
	if errors.Is(err, gorm.ErrRecordNotFound) || (err == nil && strings.EqualFold(strings.TrimSpace(user.Role), rbac.RoleSupplier)) {
		httpx.Fail(c, http.StatusNotFound, "user_not_found", "user not found")
		return directchat.UserCard{}, false
	}
	if err != nil {
		writeServiceError(c, err)
		return directchat.UserCard{}, false
	}
	return directchat.UserCard{
		ID: user.ID, Code: directchat.Code(user.ID), Name: user.Name, Role: user.Role, ImageURL: user.ImageURL,
	}, true
}

// GetConversations lists the people the caller has chatted with, the one
// with the newest message first, each with that message and the caller's
// unread count. ?search narrows by name; paged by ?cursor/?limit.
func GetConversations(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	limit, ok := queryLimit(c, defaultInboxLimit, maxInboxLimit)
	if !ok {
		return
	}
	cursor, ok := queryCursor(c)
	if !ok {
		return
	}
	inbox, err := directchat.Inbox(config.DB.WithContext(c.Request.Context()), claims.UserID, c.Query("search"), limit, cursor)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := directInboxPage{InboxSection: inbox}
	if inbox.Next > 0 {
		out.NextCursor = encodeMessageCursor(inbox.Next)
	}
	httpx.OK(c, out)
}

// GetConversationMessages returns the caller's conversation with :userId,
// newest first, with that user for the chat header. ?q narrows to
// messages containing it; paged by ?cursor/?limit.
func GetConversationMessages(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	partner, ok := loadChatPartner(c, claims.UserID)
	if !ok {
		return
	}
	limit, ok := queryLimit(c, defaultMessageLimit, maxMessageLimit)
	if !ok {
		return
	}
	cursor, ok := queryCursor(c)
	if !ok {
		return
	}
	page, err := directchat.Messages(config.DB.WithContext(c.Request.Context()), claims.UserID, partner.ID, c.Query("q"), limit, cursor)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := directMessagePage{User: partner, Items: page.Items}
	if page.Next > 0 {
		out.NextCursor = encodeMessageCursor(page.Next)
	}
	httpx.OK(c, out)
}

// PostConversationMessage sends :userId a message: text, attachments
// (uploaded first through POST /upload/firebase) or both.
func PostConversationMessage(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	partner, ok := loadChatPartner(c, claims.UserID)
	if !ok {
		return
	}
	var req struct {
		Message     string                  `json:"message"`
		Attachments []directchat.Attachment `json:"attachments"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_request", "body must be {message, attachments}")
		return
	}
	row, err := directchat.NewMessage(claims.UserID, partner.ID, req.Message, req.Attachments)
	if err != nil {
		if dbmodel.IsInvalid(err) {
			httpx.Fail(c, http.StatusBadRequest, "invalid_message", err.Error())
			return
		}
		writeServiceError(c, err)
		return
	}
	if err := config.DB.WithContext(c.Request.Context()).Create(row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishDirectMessage(row)
	httpx.Created(c, directchat.ToMessage(row, claims.UserID))
}

// MarkConversationRead marks everything :userId sent the caller as read,
// and tells them so.
func MarkConversationRead(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	partner, ok := loadChatPartner(c, claims.UserID)
	if !ok {
		return
	}
	now := time.Now()
	updated, err := directchat.MarkRead(config.DB.WithContext(c.Request.Context()), claims.UserID, partner.ID, now)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if updated > 0 && eventHub != nil {
		// The sender's own view of the conversation: seen.
		eventHub.Publish(sse.Event{Topic: sse.TopicUser(partner.ID), Name: "direct_message.read", Data: gin.H{
			"userId": claims.UserID, "readAt": now,
		}})
	}
	httpx.OK(c, gin.H{"userId": partner.ID, "updated": updated, "readAt": now})
}

// publishDirectMessage pushes a new message to both people: the recipient,
// and the sender's other open tabs. Each sees it from their own side
// (mine, and userId the other person).
func publishDirectMessage(row *models.DirectMessage) {
	if eventHub == nil {
		return
	}
	for _, side := range []struct{ viewer, other uint }{
		{row.RecipientID, row.SenderID},
		{row.SenderID, row.RecipientID},
	} {
		eventHub.Publish(sse.Event{Topic: sse.TopicUser(side.viewer), Name: "direct_message.created", Data: gin.H{
			"userId": side.other, "message": directchat.ToMessage(row, side.viewer),
		}})
	}
}
