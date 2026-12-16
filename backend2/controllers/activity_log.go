package controllers

// activity_log.go is the one place that knows how a record mutation becomes
// an activity row — the same role sse_publish.go plays for SSE events. Every
// writer (registry.go's generic OnActivity wiring, plus the hand-written
// CostSheet/Buyer/Factory/... controllers) goes through recordActivity
// rather than building a models.Activity itself, so the diff options, the
// message wording, the ownership stamp and the "never fail the request over
// the log" rule are defined once.
//
// Timing: the row is written *after* the mutation's own transaction has
// committed, because that is when dbmodel.GenericService fires its hook
// (same as OnChange/SSE). The trade-off is deliberate — a process that dies
// in the gap loses the log line but keeps the data, which is the right way
// round; writing inside the transaction would mean a failing audit insert
// could roll back a legitimate save.

import (
	"context"
	"encoding/json"
	"log/slog"
	"strconv"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/rbac"
	"backend2/models"
)

// activityEntry is one mutation as a caller describes it. Only EntityType,
// EntityID and Action are required; everything else is derived from the
// snapshots or the request context when left zero.
type activityEntry struct {
	EntityType string
	EntityID   uint
	// EntityLabel overrides the label read out of the record itself
	// (activity.LabelFrom) — worth setting only when a controller knows a
	// better one.
	EntityLabel string

	// Action is activity.ActionCreate/Update/Patch/Delete.
	Action string
	// Status defaults to "success". A caller logging a rejected write sets
	// activityStatusFailed and puts the reason in Metadata.
	Status string

	// BeforeJSON is the record before the write (nil on a create) — it must
	// be captured before any request body was overlaid onto the loaded row,
	// see dbmodel.ActivityEvent.BeforeJSON. After is the record as stored
	// now (nil on a delete).
	BeforeJSON []byte
	After      any

	// ChangedKeys is the field set the request named, when it named one (a
	// PATCH). Recorded as metadata; the change list itself comes from the
	// diff, not from this.
	ChangedKeys []string

	// OwnerID/OwnerGroupID are the *audited record's* owner and group, not
	// the actor's — read access to the log is scoped by them, so that
	// someone who cannot see a record cannot see its history either. Left
	// zero, they are read out of the snapshots.
	OwnerID      uint
	OwnerGroupID uint

	// RecordVersion is the version the write produced. Left zero, it is
	// taken from the stored row, then from WriteInfo.
	RecordVersion int

	// Actor* identify who wrote. Left zero, they come from the request
	// context's dbmodel.WriteInfo (which the generic controller fills for
	// every write — see generic.go's writeContext/actorContext).
	ActorUserID uint
	ActorName   string
	ActorRole   string

	Metadata map[string]any

	// Message overrides the generated feed sentence — for a workflow step
	// ("Rafi approved PO 4500123") that reads better spelled out than as a
	// field diff.
	Message string
}

const (
	activityStatusSuccess = "success"
	activityStatusFailed  = "failed"
)

// recordActivity diffs the two snapshots and stores the result. It never
// returns an error and never aborts the response: the mutation it describes
// has already been committed, so failing the request now would report a
// false failure to the client. A failure here is logged instead.
func recordActivity(ctx context.Context, db *gorm.DB, e activityEntry) {
	if db == nil || e.EntityType == "" || e.Action == "" {
		return
	}

	afterJSON := activity.Snapshot(e.After)
	diff := activity.Diff(e.BeforeJSON, afterJSON)

	// An update that changed nothing a reader would care about (only the
	// housekeeping columns every write touches) is not worth a feed row.
	// A create, a delete and a failed write are always recorded — "this
	// happened" is the information, whether or not any field moved.
	if diff.IsEmpty() && e.Status != activityStatusFailed &&
		(e.Action == activity.ActionUpdate || e.Action == activity.ActionPatch) {
		return
	}

	info := dbmodel.WriteInfoFrom(ctx)
	row := models.Activity{
		EntityType:    e.EntityType,
		EntityID:      e.EntityID,
		EntityLabel:   firstNonEmpty(e.EntityLabel, activity.LabelFrom(afterJSON), activity.LabelFrom(e.BeforeJSON)),
		Action:        e.Action,
		Status:        firstNonEmpty(e.Status, activityStatusSuccess),
		Changes:       datatypes.JSON(activity.EncodeChanges(diff.Changes)),
		ChangedFields: datatypes.JSON(activity.EncodeFields(activity.Fields(diff))),
		ChangeCount:   len(diff.Changes),
		Overflow:      diff.Overflow,
		ActorUserID:   firstNonZero(e.ActorUserID, info.ActorUserID),
		ActorName:     firstNonEmpty(e.ActorName, info.ActorName),
		ActorRole:     firstNonEmpty(e.ActorRole, info.ActorRole),
		RecordVersion: firstNonZeroInt(e.RecordVersion, activity.VersionFrom(afterJSON), info.NewVersion),
	}

	// The role the actor had been *assigned* (through a group), as opposed
	// to the one their token carries. Looked up at write time because a
	// group-role edit takes effect immediately, while the token's claim only
	// catches up at the actor's next login or refresh — so without this, the
	// log would keep reporting a role an admin had already changed. One
	// indexed single-row read per audited write; see rbac.PrimaryMembership.
	if membership, ok := rbac.PrimaryMembership(db, row.ActorUserID); ok {
		row.ActorGroupID = membership.GroupID
		row.ActorGroupName = membership.GroupName
		row.ActorGroupRole = membership.RoleName
	}
	row.Message = activity.Message(row.ActorName, e.Action, activityEntityLabel(row), diff)
	if e.Message != "" {
		row.Message = e.Message
	}

	ownerID, ownerGroupID := e.OwnerID, e.OwnerGroupID
	if ownerID == 0 && ownerGroupID == 0 {
		ownerID, ownerGroupID = activity.OriginFrom(afterJSON)
		if ownerID == 0 && ownerGroupID == 0 {
			ownerID, ownerGroupID = activity.OriginFrom(e.BeforeJSON)
		}
	}
	// OUId/OUGid on an activity row describe the audited record, not the
	// writer — see activityEntry.OwnerID.
	row.OUId, row.OUGid = ownerID, ownerGroupID
	row.OUName = row.EntityType

	metadata := e.Metadata
	if len(e.ChangedKeys) > 0 {
		if metadata == nil {
			metadata = map[string]any{}
		}
		metadata["requestedFields"] = e.ChangedKeys
	}
	if len(metadata) > 0 {
		if raw, err := json.Marshal(metadata); err == nil {
			row.Metadata = datatypes.JSON(raw)
		}
	}

	row.StampAuthor()
	if err := db.WithContext(ctx).Create(&row).Error; err != nil {
		slog.Error("activity log write failed",
			"entityType", e.EntityType, "entityId", e.EntityID, "action", e.Action, "err", err)
	}
}

// activityEntityLabel is how the audited record is named inside the
// sentence: "cost sheet ORD-1024" when it has a label, "cost sheet #37"
// when it doesn't.
func activityEntityLabel(row models.Activity) string {
	name := activity.Label(row.EntityType)
	if row.EntityLabel != "" {
		return name + " " + row.EntityLabel
	}
	if row.EntityID != 0 {
		return name + " #" + strconv.FormatUint(uint64(row.EntityID), 10)
	}
	return name
}

// logActivity adapts recordActivity into a dbmodel.GenericService.OnActivity
// closure — one line per model in registry.go, exactly like
// sse_publish.go's publishChanges. resource is the same name the SSE topics
// and dbmodel.RecordRevision already use for the model, so all three agree
// on one vocabulary.
func logActivity[T any, PT dbmodel.Model[T]](db *gorm.DB, resource string) func(context.Context, dbmodel.ActivityEvent[T]) {
	return func(ctx context.Context, ev dbmodel.ActivityEvent[T]) {
		e := activityEntry{
			EntityType:  resource,
			EntityID:    ev.ID,
			Action:      ev.Action,
			BeforeJSON:  ev.BeforeJSON,
			ChangedKeys: ev.ChangedKeys,
		}
		// A delete has no "after": its owner/version come from the snapshot
		// instead (see activity.OriginFrom).
		if ev.After != nil {
			e.After = ev.After
			origin := PT(ev.After).GetOrigin()
			e.OwnerID, e.OwnerGroupID = origin.UserID, origin.GroupID
			e.RecordVersion = PT(ev.After).GetVersion()
		}
		recordActivity(ctx, db, e)
	}
}

// logRequestActivity is what a hand-written controller calls: same as
// recordActivity, but it takes the actor from the request's claims (a
// bespoke handler may not have gone through writeContext) and uses the
// application database handle.
func logRequestActivity(c *gin.Context, e activityEntry) {
	if claims, ok := authz.ClaimsFromContext(c); ok {
		if e.ActorUserID == 0 {
			e.ActorUserID = claims.UserID
		}
		if e.ActorName == "" {
			e.ActorName = claims.Name
		}
		if e.ActorRole == "" {
			e.ActorRole = claims.Role
		}
	}
	if e.Metadata == nil {
		e.Metadata = map[string]any{}
	}
	e.Metadata["route"] = c.Request.Method + " " + c.FullPath()
	recordActivity(c.Request.Context(), config.DB, e)
}

// logAccessActivity records a change to who can do what: a role's or a
// group's permissions, a group's own lifecycle, a cost-sheet share.
//
// Group *membership* changes (member added/removed, a member's role changed
// — access_controller.go's AddGroupMember/ChangeGroupMemberRole/
// RemoveGroupMember) are deliberately not recorded here: they stay in
// rbac.AccessAudit alone, which is where they already were. Say the word if
// they should join the feed.
//
// These already land in rbac.AccessAudit (internal/rbac's writeAudit),
// which is the RBAC domain's own tamper-evident record and stays as it is.
// They are mirrored here as well so that one feed answers "who changed
// what" for everything — including who changed someone's access — and so
// that a cost sheet's own history shows it being shared, next to the edits
// that followed. The two are written independently on purpose: AccessAudit
// is inside the membership service's transaction, this is after it.
//
// before/after are small gin.H snapshots of just the access fact that
// changed (the group, the role, the permission key), not whole rows — the
// RBAC tables carry nothing else worth diffing.
func logAccessActivity(c *gin.Context, entityType string, entityID uint, label, action string, before, after any, metadata map[string]any) {
	logRequestActivity(c, activityEntry{
		EntityType: entityType, EntityID: entityID, EntityLabel: label,
		Action:     action,
		BeforeJSON: activity.Snapshot(before),
		After:      after,
		Metadata:   metadata,
	})
}

// logMonthGridActivity records a whole-year month-grid save (Monthly
// Capacity / Monthly Performance — see monthly_capacity_controller.go).
// Those screens have no single record id: one PUT upserts up to twelve rows
// for a (factory, year) pair in one transaction. So the activity row is
// keyed on the factory, with the year in its metadata, and the diff is over
// the whole month set — which the id-matched array diff reports per row
// ("[id=41].workingDays"), with months the save introduced reading as
// added.
//
// before/after are the stored rows either side of the save, which the
// caller reads with the same query its GET uses.
func logMonthGridActivity(c *gin.Context, entityType string, factoryID uint, year int, before, after any) {
	logRequestActivity(c, activityEntry{
		EntityType: entityType,
		EntityID:   factoryID,
		Action:     activity.ActionUpdate,
		BeforeJSON: activity.Snapshot(before),
		After:      after,
		Metadata:   map[string]any{"year": year},
	})
}

func firstNonEmpty(values ...string) string {
	for _, v := range values {
		if v != "" {
			return v
		}
	}
	return ""
}

func firstNonZero(values ...uint) uint {
	for _, v := range values {
		if v != 0 {
			return v
		}
	}
	return 0
}

func firstNonZeroInt(values ...int) int {
	for _, v := range values {
		if v != 0 {
			return v
		}
	}
	return 0
}
