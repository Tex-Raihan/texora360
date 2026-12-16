package models

import (
	"gorm.io/datatypes"

	"backend2/internal/platform/activity"
)

// Activity is one durable, human-readable record of something that
// happened to a record: who did it, to what, when, and — in full — which
// field changed from what to what.
//
// It replaces backend's models.Activity
// (backend/model/activity.go) with three differences that matter:
//
//   - EntityID is a uint, not an int, matching every id in backend2.
//   - EntityType reuses the resource vocabulary that already exists
//     ("costsheet", "item", "orderbook", ... — see
//     dbmodel.ResourceName[T]() and controllers/sse_publish.go) instead of
//     introducing a second set of names for the same things.
//   - backend stored everything-but-the-type inside one `comments` jsonb
//     blob (a message, a change list and arbitrary metadata, all in one
//     column), so nothing in it could be queried or indexed. Here the
//     message, the change list and the metadata are separate columns, and
//     the actor is three plain columns rather than a uuid buried in JSON.
//
// It is append-only: nothing updates or re-versions an activity row, so
// BaseModel's Version/ChangeReason come along with the embed but stay at
// their defaults. Its CreatedBy*/UpdatedBy* are stamped from the actor like
// any other table's (see StampAuthor) — written once, so the two always
// agree. OUId/OUGid are set to the *audited
// record's* owner and group, not the actor's — that's what lets a read be
// scoped to what the caller is allowed to see (a user who cannot see a cost
// sheet must not see its history either).
type Activity struct {
	BaseModel

	// EntityType + EntityID identify the audited record. Indexed together,
	// since the per-record timeline ("show me this cost sheet's history")
	// is the query this table exists to serve.
	EntityType string `json:"entityType" gorm:"type:varchar(80);not null;index:idx_activity_entity,priority:1"`
	EntityID   uint   `json:"entityId" gorm:"not null;index:idx_activity_entity,priority:2"`

	// EntityLabel is how the record identifies itself to a human (a cost
	// sheet's order no., a factory's name), captured at the time of the
	// write so the feed stays readable even after the record is renamed or
	// deleted.
	EntityLabel string `json:"entityLabel" gorm:"type:varchar(200)"`

	// Action is create/update/patch/delete (activity.ActionCreate etc.),
	// or comment for a row a user wrote (see
	// controllers/activity_comment_controller.go).
	Action string `json:"action" gorm:"type:varchar(40);not null;index"`
	// Status is success or failed — a rejected write is worth recording too
	// (backend logged failed deletes the same way).
	Status string `json:"status" gorm:"type:varchar(20);not null;default:'success'"`

	// Message is the one-line sentence for a feed row
	// (activity.Message). Display only — Changes is the source of truth.
	Message string `json:"message"`

	// CommentTitle is the subject a comment was written under, on the
	// screens that ask for one. The USN Pool's Status popup does: a query
	// there is a question about one named field of the item ("GSM", "Dye
	// Type"), and that field's name is the title — which is what lets the
	// popup head the query "Q 1. GSM" and the cost sheet item's comment
	// pane show the same subject above the message. Empty on an audit row
	// and on a comment written without one, so every row already in the
	// log and every plain comment box is unaffected.
	CommentTitle string `json:"commentTitle" gorm:"type:varchar(200)"`

	// Changes is the complete field-level change list: one entry per
	// changed leaf, each with its path, old value and new value (see
	// activity.Change). Stored as jsonb so it can be queried, not just
	// read back.
	Changes datatypes.JSON `json:"changes" gorm:"type:jsonb"`
	// ChangedFields lists the distinct top-level fields the write touched,
	// for filtering and badges without parsing Changes.
	ChangedFields datatypes.JSON `json:"changedFields" gorm:"type:jsonb"`
	// ChangeCount is len(Changes) and Overflow is how many further changes
	// were found but not stored (see activity.Result.Overflow), so a capped
	// diff never reads as the whole story.
	ChangeCount int `json:"changeCount"`
	Overflow    int `json:"overflow"`

	// Actor* is who performed the write, denormalized on purpose: an
	// activity row must still read correctly years later, after the user
	// has been renamed, had their role changed, or been removed.
	//
	// There are two roles here because backend2 has two, and they can
	// disagree:
	//
	//   - ActorRole is users.role, which is what the caller's token
	//     carries (authn.Claims.Role) and therefore what the request was
	//     authorized under.
	//   - ActorGroupRole is the role an admin assigned them through a group
	//     (rbac.GroupMember), looked up when the row is written. It is the
	//     role an administrator sees and edits on the role-permission
	//     screen, and it changes the moment that edit is made, whereas
	//     ActorRole only changes once the user's next login or token
	//     refresh re-issues their claims.
	//
	// Recording both means the log can answer "what capacity were they
	// acting in" and "what had they been assigned" without one silently
	// standing in for the other. See docs/activity.md.
	ActorUserID    uint   `json:"actorUserId" gorm:"index"`
	ActorName      string `json:"actorName" gorm:"type:varchar(150)"`
	ActorRole      string `json:"actorRole" gorm:"type:varchar(100)"`
	ActorGroupID   uint   `json:"actorGroupId"`
	ActorGroupName string `json:"actorGroupName" gorm:"type:varchar(150)"`
	ActorGroupRole string `json:"actorGroupRole" gorm:"type:varchar(100)"`

	// RecordVersion is the version of the audited record this write
	// produced, tying the row to its dbmodel.RecordRevision counterpart
	// (internal/platform/dbmodel/concurrency.go).
	RecordVersion int `json:"recordVersion"`

	// ParentID makes a comment a reply: it points at the thread's root row
	// (an audit row or another comment) on the same record. Replies are
	// one row each rather than an array on the root, so posting one is a
	// single insert however long the thread gets, and nothing ever
	// rewrites a row already in the log. Nil for every top-level row.
	ParentID *uint `json:"parentId" gorm:"index"`

	// Metadata carries anything route-specific a caller wants to attach
	// (which endpoint, a reason, an SSE topic).
	Metadata datatypes.JSON `json:"metadata" gorm:"type:jsonb"`
}

func (Activity) TableName() string { return "activities" }

// ReadOnlyFields keeps every column off-limits to a client payload — an
// activity row is written by the server, from what actually happened, and
// is never patchable. (The read API exposes no write route at all; this is
// defense in depth if one is ever registered through the generic
// controller.)
func (a *Activity) ReadOnlyFields() []string {
	return []string{
		"entityType", "entityId", "entityLabel", "action", "status", "message",
		"commentTitle", "changes", "changedFields", "changeCount", "overflow",
		"actorUserId", "actorName", "actorRole",
		"actorGroupId", "actorGroupName", "actorGroupRole",
		"recordVersion", "parentId", "metadata",
	}
}

// StampAuthor fills BaseModel's created-by/updated-by columns from the
// actor, the same name and token role every other table records for the
// user who wrote it. Both pairs get the actor, since an activity row is
// written once and never updated.
func (a *Activity) StampAuthor() {
	a.CreatedByName, a.CreatedByRole = a.ActorName, a.ActorRole
	a.UpdatedByName, a.UpdatedByRole = a.ActorName, a.ActorRole
}

// ChangeList decodes Changes back into the typed change list — used by the
// read API and tests rather than having each caller unmarshal the column
// itself.
func (a *Activity) ChangeList() []activity.Change {
	return activity.DecodeChanges(a.Changes)
}
