package merchantdashboard

import (
	"time"
	"unicode/utf8"

	"gorm.io/gorm"
)

// ChatReadEntity is the comment_reads.entity_type under which a user's
// read mark on a cost sheet's chat (cost_sheet_messages) is kept, one row
// per user and sheet. POST /cost-sheets/:id/messages/read moves it.
const ChatReadEntity = "costsheet_chat"

// previewRunes is how much of the last message a conversation row shows.
const previewRunes = 140

// LastMessage is the newest message of a conversation.
type LastMessage struct {
	ID         uint      `json:"id"`
	SenderID   uint      `json:"senderId"`
	SenderName string    `json:"senderName"`
	Preview    string    `json:"preview"`
	CreatedAt  time.Time `json:"createdAt"`
}

// CostSheetChatRow is one cost sheet's chat in the merchant's inbox.
type CostSheetChatRow struct {
	CostSheetID  uint        `json:"costSheetId"`
	OrderBookID  *uint       `json:"orderBookId"`
	OrderNo      string      `json:"orderNo"`
	Buyer        string      `json:"buyer"`
	Style        string      `json:"style"`
	MessageCount int64       `json:"messageCount"`
	UnreadCount  int64       `json:"unreadCount"`
	LastMessage  LastMessage `json:"lastMessage"`
}

// CostSheetChatSection is the dashboard's costSheetChats: the caller's cost
// sheet chats counted, and the ones needing attention first — those with
// unread messages, then the rest, each latest first.
type CostSheetChatSection struct {
	// Threads is the cost sheets in scope with at least one message;
	// UnreadThreads those with an unread one; Unread the unread messages.
	Threads       int64              `json:"threads"`
	UnreadThreads int64              `json:"unreadThreads"`
	Unread        int64              `json:"unread"`
	Items         []CostSheetChatRow `json:"items"`
}

// threads is one row per scoped cost sheet with a message: its message
// count, newest message id and the messages userID has not read — someone
// else's, newer than the user's read mark. Buyer narrows it; factory does
// not apply to a chat.
func threads(db *gorm.DB, s Scope, f Filter, userID uint) *gorm.DB {
	q := db.Table("cost_sheet_messages AS m").
		Joins("JOIN cost_sheets AS cs ON cs.id = m.cost_sheet_id AND cs.deleted_at IS NULL").
		Joins("LEFT JOIN comment_reads AS r ON r.user_id = ? AND r.entity_type = ? AND r.entity_id = m.cost_sheet_id",
			userID, ChatReadEntity).
		Where("m.cost_sheet_id IN (?)", s.Sheets)
	q = byBuyer(q, "cs.buyer_id", "cs.buyer", f)
	return q.Select(`m.cost_sheet_id, cs.order_book_id, cs.order_no, cs.buyer, cs.style,
			COUNT(*) AS message_count, MAX(m.id) AS last_id,
			SUM(CASE WHEN m.sender_id <> ? AND (r.last_read_at IS NULL OR m.created_at > r.last_read_at)
				THEN 1 ELSE 0 END) AS unread_count`, userID).
		Group("m.cost_sheet_id, cs.order_book_id, cs.order_no, cs.buyer, cs.style")
}

// costSheetChatSection is userID's chat inbox: totals over every thread,
// and the limit threads to show.
func costSheetChatSection(db *gorm.DB, s Scope, f Filter, userID uint, limit int) (CostSheetChatSection, error) {
	out := CostSheetChatSection{Items: []CostSheetChatRow{}}
	var totals struct {
		Threads, UnreadThreads, Unread int64
	}
	if err := db.Table("(?) AS t", threads(db, s, f, userID)).
		Select(`COUNT(*) AS threads,
			COALESCE(SUM(CASE WHEN t.unread_count > 0 THEN 1 ELSE 0 END), 0) AS unread_threads,
			COALESCE(SUM(t.unread_count), 0) AS unread`).
		Scan(&totals).Error; err != nil {
		return out, err
	}
	out.Threads, out.UnreadThreads, out.Unread = totals.Threads, totals.UnreadThreads, totals.Unread
	if out.Threads == 0 {
		return out, nil
	}

	var rows []struct {
		CostSheetID  uint
		OrderBookID  *uint
		OrderNo      string
		Buyer        string
		Style        string
		MessageCount int64
		LastID       uint
		UnreadCount  int64
	}
	if err := db.Table("(?) AS t", threads(db, s, f, userID)).Select("t.*").
		Order("CASE WHEN t.unread_count > 0 THEN 0 ELSE 1 END, t.last_id DESC").Limit(limit).
		Scan(&rows).Error; err != nil {
		return out, err
	}
	lastIDs := make([]uint, len(rows))
	for i, r := range rows {
		lastIDs[i] = r.LastID
	}
	var last []struct {
		ID         uint
		SenderID   uint
		SenderName *string
		Body       string
		CreatedAt  time.Time
	}
	if err := db.Table("cost_sheet_messages AS m").
		Joins("LEFT JOIN users AS u ON u.id = m.sender_id").
		Select("m.id, m.sender_id, u.name AS sender_name, m.body, m.created_at").
		Where("m.id IN ?", lastIDs).Scan(&last).Error; err != nil {
		return out, err
	}
	byID := make(map[uint]LastMessage, len(last))
	for _, m := range last {
		byID[m.ID] = LastMessage{
			ID: m.ID, SenderID: m.SenderID, SenderName: deref(m.SenderName),
			Preview: preview(m.Body), CreatedAt: m.CreatedAt,
		}
	}
	for _, r := range rows {
		out.Items = append(out.Items, CostSheetChatRow{
			CostSheetID: r.CostSheetID, OrderBookID: r.OrderBookID, OrderNo: r.OrderNo,
			Buyer: r.Buyer, Style: r.Style, MessageCount: r.MessageCount, UnreadCount: r.UnreadCount,
			LastMessage: byID[r.LastID],
		})
	}
	return out, nil
}

// preview is body cut to previewRunes runes, with an ellipsis when cut.
func preview(body string) string {
	if utf8.RuneCountInString(body) <= previewRunes {
		return body
	}
	r := []rune(body)
	return string(r[:previewRunes]) + "…"
}
