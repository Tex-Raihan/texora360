// Package directchat is the one-to-one chat between staff users behind the
// Merchant Dashboard's Conversation panel: the inbox (one row per person,
// their latest message first), a conversation's messages, sending and
// marking read. Its SQL runs on Postgres and on SQLite (the tests).
package directchat

import (
	"encoding/json"
	"fmt"
	"net/url"
	"strings"
	"time"
	"unicode/utf8"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

const (
	// MaxMessageRunes is the longest message text.
	MaxMessageRunes = 4000
	// MaxAttachments is the most files one message carries.
	MaxAttachments = 10
	// PreviewRunes is how much of the last message an inbox row shows.
	PreviewRunes = 140
	// UserCodePrefix prefixes a user's id in their code ("GEAL-265").
	UserCodePrefix = "GEAL-"
)

// Attachment is one file sent with a message, uploaded beforehand.
type Attachment struct {
	URL         string `json:"url"`
	Name        string `json:"name,omitempty"`
	ContentType string `json:"contentType,omitempty"`
	Size        int64  `json:"size,omitempty"`
}

// UserCard is the other person of a conversation, as the list and the
// chat header show them.
type UserCard struct {
	ID       uint   `json:"id"`
	Code     string `json:"code"`
	Name     string `json:"name"`
	Role     string `json:"role"`
	ImageURL string `json:"imageUrl"`
}

// Message is one message of a conversation. Mine is whether the caller
// sent it.
type Message struct {
	ID          uint         `json:"id"`
	SenderID    uint         `json:"senderId"`
	RecipientID uint         `json:"recipientId"`
	Message     string       `json:"message"`
	Attachments []Attachment `json:"attachments"`
	Mine        bool         `json:"mine"`
	ReadAt      *time.Time   `json:"readAt"`
	CreatedAt   time.Time    `json:"createdAt"`
}

// LastMessage is the newest message of a conversation, cut to a preview.
type LastMessage struct {
	ID             uint      `json:"id"`
	SenderID       uint      `json:"senderId"`
	Mine           bool      `json:"mine"`
	Preview        string    `json:"preview"`
	HasAttachments bool      `json:"hasAttachments"`
	CreatedAt      time.Time `json:"createdAt"`
}

// InboxRow is one person the caller has chatted with.
type InboxRow struct {
	User         UserCard    `json:"user"`
	MessageCount int64       `json:"messageCount"`
	UnreadCount  int64       `json:"unreadCount"`
	LastMessage  LastMessage `json:"lastMessage"`
}

// InboxSection is the caller's conversations: Threads is the people they
// have chatted with, UnreadThreads those with an unread message, Unread
// the unread messages — all over every conversation matching the search,
// not just the rows returned. Next is the cursor of the following page
// (0 for none).
type InboxSection struct {
	Threads       int64      `json:"threads"`
	UnreadThreads int64      `json:"unreadThreads"`
	Unread        int64      `json:"unread"`
	Items         []InboxRow `json:"items"`
	Next          uint       `json:"-"`
}

// MessagePage is a page of one conversation's messages, newest first.
type MessagePage struct {
	Items []Message `json:"items"`
	Next  uint      `json:"-"`
}

// Code is a user's display code: UserCodePrefix and their id.
func Code(userID uint) string { return fmt.Sprintf("%s%d", UserCodePrefix, userID) }

// Preview is body cut to PreviewRunes runes, with an ellipsis when cut.
func Preview(body string) string {
	if utf8.RuneCountInString(body) <= PreviewRunes {
		return body
	}
	r := []rune(body)
	return string(r[:PreviewRunes]) + "…"
}

// counterparts is one row per person me has chatted with: user_id, the
// message count, the newest message id and the unread messages (sent to
// me, not read yet).
func counterparts(db *gorm.DB, me uint) *gorm.DB {
	pairs := db.Table("direct_messages AS m").
		Select("m.id, m.recipient_id, m.read_at, CASE WHEN m.sender_id = ? THEN m.recipient_id ELSE m.sender_id END AS user_id", me).
		Where("m.sender_id = ? OR m.recipient_id = ?", me, me)
	return db.Table("(?) AS d", pairs).
		Select(`d.user_id, COUNT(*) AS message_count, MAX(d.id) AS last_id,
			SUM(CASE WHEN d.recipient_id = ? AND d.read_at IS NULL THEN 1 ELSE 0 END) AS unread_count`, me).
		Group("d.user_id")
}

// threads is counterparts with each person's user row, leaving out deleted
// users, narrowed to names containing search.
func threads(db *gorm.DB, me uint, search string) *gorm.DB {
	q := db.Table("(?) AS t", counterparts(db, me)).
		Joins("JOIN users AS u ON u.id = t.user_id AND u.deleted_at IS NULL")
	if s := strings.ToLower(strings.TrimSpace(search)); s != "" {
		q = q.Where(`LOWER(u.name) LIKE ? ESCAPE '\'`, "%"+escapeLike(s)+"%")
	}
	return q
}

// Inbox is me's conversations, latest first: at most limit of them, older
// than the one whose newest message id is before (0 for the first page).
func Inbox(db *gorm.DB, me uint, search string, limit int, before uint) (InboxSection, error) {
	out := InboxSection{Items: []InboxRow{}}
	var totals struct {
		Threads, UnreadThreads, Unread int64
	}
	if err := threads(db, me, search).
		Select(`COUNT(*) AS threads,
			COALESCE(SUM(CASE WHEN t.unread_count > 0 THEN 1 ELSE 0 END), 0) AS unread_threads,
			COALESCE(SUM(t.unread_count), 0) AS unread`).
		Scan(&totals).Error; err != nil {
		return out, err
	}
	out.Threads, out.UnreadThreads, out.Unread = totals.Threads, totals.UnreadThreads, totals.Unread
	if out.Threads == 0 || limit < 1 {
		return out, nil
	}

	q := threads(db, me, search)
	if before > 0 {
		q = q.Where("t.last_id < ?", before)
	}
	var rows []struct {
		UserID       uint
		MessageCount int64
		LastID       uint
		UnreadCount  int64
		Name         *string
		Role         *string
		ImageURL     *string
	}
	if err := q.Select("t.user_id, t.message_count, t.last_id, t.unread_count, u.name, u.role, u.image_url").
		Order("t.last_id DESC").Limit(limit + 1).Scan(&rows).Error; err != nil {
		return out, err
	}
	if len(rows) > limit {
		rows = rows[:limit]
		out.Next = rows[len(rows)-1].LastID
	}
	if len(rows) == 0 {
		return out, nil
	}

	lastIDs := make([]uint, len(rows))
	for i, r := range rows {
		lastIDs[i] = r.LastID
	}
	var last []models.DirectMessage
	if err := db.Where("id IN ?", lastIDs).Find(&last).Error; err != nil {
		return out, err
	}
	byID := make(map[uint]models.DirectMessage, len(last))
	for _, m := range last {
		byID[m.ID] = m
	}
	for _, r := range rows {
		m := byID[r.LastID]
		out.Items = append(out.Items, InboxRow{
			User: UserCard{
				ID: r.UserID, Code: Code(r.UserID), Name: deref(r.Name), Role: deref(r.Role), ImageURL: deref(r.ImageURL),
			},
			MessageCount: r.MessageCount,
			UnreadCount:  r.UnreadCount,
			LastMessage: LastMessage{
				ID: m.ID, SenderID: m.SenderID, Mine: m.SenderID == me, Preview: Preview(m.Body),
				HasAttachments: len(decodeAttachments(m.Attachments)) > 0, CreatedAt: m.CreatedAt,
			},
		})
	}
	return out, nil
}

// Messages is the conversation between me and other, newest first: at most
// limit messages older than before (0 for the newest), narrowed to texts
// containing search.
func Messages(db *gorm.DB, me, other uint, search string, limit int, before uint) (MessagePage, error) {
	out := MessagePage{Items: []Message{}}
	q := db.Model(&models.DirectMessage{}).
		Where("(sender_id = ? AND recipient_id = ?) OR (sender_id = ? AND recipient_id = ?)", me, other, other, me)
	if s := strings.ToLower(strings.TrimSpace(search)); s != "" {
		q = q.Where(`LOWER(body) LIKE ? ESCAPE '\'`, "%"+escapeLike(s)+"%")
	}
	if before > 0 {
		q = q.Where("id < ?", before)
	}
	var rows []models.DirectMessage
	if err := q.Order("id DESC").Limit(limit + 1).Find(&rows).Error; err != nil {
		return out, err
	}
	if len(rows) > limit {
		rows = rows[:limit]
		out.Next = rows[len(rows)-1].ID
	}
	for i := range rows {
		out.Items = append(out.Items, ToMessage(&rows[i], me))
	}
	return out, nil
}

// NewMessage validates a message from sender to recipient and builds its
// row. The text is trimmed; it or an attachment is required.
func NewMessage(sender, recipient uint, body string, attachments []Attachment) (*models.DirectMessage, error) {
	body = strings.TrimSpace(body)
	if !utf8.ValidString(body) || utf8.RuneCountInString(body) > MaxMessageRunes {
		return nil, dbmodel.Invalid("message must be at most %d characters", MaxMessageRunes)
	}
	if len(attachments) > MaxAttachments {
		return nil, dbmodel.Invalid("a message carries at most %d attachments", MaxAttachments)
	}
	clean := make([]Attachment, 0, len(attachments))
	for i, a := range attachments {
		a.URL, a.Name, a.ContentType = strings.TrimSpace(a.URL), strings.TrimSpace(a.Name), strings.TrimSpace(a.ContentType)
		u, err := url.Parse(a.URL)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return nil, dbmodel.Invalid("attachments[%d].url must be an http(s) URL", i)
		}
		if utf8.RuneCountInString(a.Name) > 255 || utf8.RuneCountInString(a.ContentType) > 255 {
			return nil, dbmodel.Invalid("attachments[%d] name and contentType must be at most 255 characters", i)
		}
		if a.Size < 0 {
			return nil, dbmodel.Invalid("attachments[%d].size cannot be negative", i)
		}
		clean = append(clean, a)
	}
	if body == "" && len(clean) == 0 {
		return nil, dbmodel.Invalid("a message needs text or an attachment")
	}
	row := &models.DirectMessage{SenderID: sender, RecipientID: recipient, Body: body}
	if len(clean) > 0 {
		raw, err := json.Marshal(clean)
		if err != nil {
			return nil, err
		}
		row.Attachments = datatypes.JSON(raw)
	}
	return row, nil
}

// MarkRead marks every message other sent me and I have not read as read
// at now, returning how many there were.
func MarkRead(db *gorm.DB, me, other uint, now time.Time) (int64, error) {
	res := db.Model(&models.DirectMessage{}).
		Where("sender_id = ? AND recipient_id = ? AND read_at IS NULL", other, me).
		Update("read_at", now)
	return res.RowsAffected, res.Error
}

// ToMessage is row as viewer sees it.
func ToMessage(row *models.DirectMessage, viewer uint) Message {
	return Message{
		ID: row.ID, SenderID: row.SenderID, RecipientID: row.RecipientID, Message: row.Body,
		Attachments: decodeAttachments(row.Attachments), Mine: row.SenderID == viewer,
		ReadAt: row.ReadAt, CreatedAt: row.CreatedAt,
	}
}

func decodeAttachments(raw datatypes.JSON) []Attachment {
	out := []Attachment{}
	if len(raw) == 0 {
		return out
	}
	if err := json.Unmarshal(raw, &out); err != nil {
		return []Attachment{}
	}
	return out
}

// escapeLike keeps a search term's own % and _ from acting as wildcards.
var likeEscaper = strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`)

func escapeLike(s string) string { return likeEscaper.Replace(s) }

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}
