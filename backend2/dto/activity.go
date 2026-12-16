package dto

import (
	"encoding/json"
	"time"

	"backend2/internal/platform/activity"
	"backend2/models"
)

// ActivitySummaryDTO is the feed-row shape for models.Activity. Unlike
// every other summary DTO here it is not a *reduced* view: an activity row
// exists to be read in full, and the change list is the point of it, so
// Changes comes back decoded rather than as a raw jsonb blob the client has
// to parse out of a string.
//
// What it does drop is the audited record's ownership stamp (OUId/OUGid) —
// that is used to decide whether the caller may see the row at all (see
// controllers/activity_controller.go), not something a feed needs to
// render.
type ActivitySummaryDTO struct {
	ID uint `json:"id"`

	EntityType  string `json:"entityType"`
	EntityID    uint   `json:"entityId"`
	EntityLabel string `json:"entityLabel,omitempty"`

	Action string `json:"action"`
	Status string `json:"status"`

	Message string `json:"message"`

	// CommentTitle is the subject a comment was posted under, when the
	// screen that posted it asked for one (see models.Activity). Empty —
	// and so omitted — on an audit row and on a plain comment.
	CommentTitle string `json:"commentTitle,omitempty"`

	// Changes is the complete field-level detail: path, old value, new
	// value, per changed leaf. ChangedFields is the distinct top-level
	// field list, for filtering/badging without walking Changes.
	Changes       []activity.Change `json:"changes"`
	ChangedFields []string          `json:"changedFields"`
	ChangeCount   int               `json:"changeCount"`
	// Overflow is how many further changes the write produced beyond the
	// stored cap — 0 normally, non-zero only for a very large save.
	Overflow int `json:"overflow,omitempty"`

	// ActorRole is the role the request was authorized under (the token's
	// claim, i.e. users.role); ActorGroupRole is the role the actor had been
	// assigned through a group at the time. See models.Activity.
	ActorUserID    uint   `json:"actorUserId"`
	ActorName      string `json:"actorName"`
	ActorRole      string `json:"actorRole,omitempty"`
	ActorGroupID   uint   `json:"actorGroupId,omitempty"`
	ActorGroupName string `json:"actorGroupName,omitempty"`
	ActorGroupRole string `json:"actorGroupRole,omitempty"`

	RecordVersion int       `json:"recordVersion"`
	CreatedAt     time.Time `json:"createdAt"`

	// ParentID is set on a reply: the row it answers (see
	// models.Activity.ParentID). Threads are two levels deep, so ThreadID —
	// the thread's top-level row — is the parent for a first-level reply and
	// the parent's parent for a second-level one; nil on a top-level row.
	// ReplyCount is how many replies a row has (a top-level row counts both
	// levels); Replies holds its direct replies, oldest first, each with its
	// own, when the feed was asked for them (?withReplies).
	ParentID   *uint                `json:"parentId,omitempty"`
	ThreadID   *uint                `json:"threadId,omitempty"`
	ReplyCount int                  `json:"replyCount"`
	Replies    []ActivitySummaryDTO `json:"replies,omitempty"`

	// The cost sheet screen a row belongs to, so a feed (the dashboard's)
	// can link straight to it: the page is addressed by order book, and an
	// item line inside it by its USN. Filled from the row's metadata, or
	// looked up by the feed for rows written without it.
	CostSheetID uint   `json:"costSheetId,omitempty"`
	OrderBookID uint   `json:"orderBookId,omitempty"`
	ItemUsn     string `json:"itemUsn,omitempty"`

	// The file sent with a comment: its hosted URL and its own name.
	AttachmentURL  string `json:"attachmentUrl,omitempty"`
	AttachmentName string `json:"attachmentName,omitempty"`
}

// activityLinks is the subset of models.Activity.Metadata the DTO's link
// and attachment fields are read from.
type activityLinks struct {
	CostSheetID uint   `json:"costSheetId"`
	OrderBookID uint   `json:"orderBookId"`
	ItemUsn     string `json:"itemUsn"`

	AttachmentURL  string `json:"attachmentUrl"`
	AttachmentName string `json:"attachmentName"`
}

func ToActivitySummaryDTO(a *models.Activity) ActivitySummaryDTO {
	changes := activity.DecodeChanges(a.Changes)
	if changes == nil {
		changes = []activity.Change{}
	}
	fields := activity.DecodeFields(a.ChangedFields)
	if fields == nil {
		fields = []string{}
	}
	var links activityLinks
	if len(a.Metadata) > 0 {
		_ = json.Unmarshal(a.Metadata, &links)
	}
	return ActivitySummaryDTO{
		ParentID:       a.ParentID,
		CostSheetID:    links.CostSheetID,
		OrderBookID:    links.OrderBookID,
		ItemUsn:        links.ItemUsn,
		AttachmentURL:  links.AttachmentURL,
		AttachmentName: links.AttachmentName,
		ID:             a.ID,
		EntityType:     a.EntityType,
		EntityID:       a.EntityID,
		EntityLabel:    a.EntityLabel,
		Action:         a.Action,
		Status:         a.Status,
		Message:        a.Message,
		CommentTitle:   a.CommentTitle,
		Changes:        changes,
		ChangedFields:  fields,
		ChangeCount:    a.ChangeCount,
		Overflow:       a.Overflow,
		ActorUserID:    a.ActorUserID,
		ActorName:      a.ActorName,
		ActorRole:      a.ActorRole,
		ActorGroupID:   a.ActorGroupID,
		ActorGroupName: a.ActorGroupName,
		ActorGroupRole: a.ActorGroupRole,
		RecordVersion:  a.RecordVersion,
		CreatedAt:      a.CreatedAt,
	}
}

// ToActivitySummaryDTOs shapes a whole page of rows.
func ToActivitySummaryDTOs(rows []models.Activity) []ActivitySummaryDTO {
	out := make([]ActivitySummaryDTO, len(rows))
	for i := range rows {
		out[i] = ToActivitySummaryDTO(&rows[i])
	}
	return out
}
