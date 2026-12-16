package dbmodel

// Optimistic concurrency with field-level auto-merge.
//
// Every row carries a Version (1 on create, +1 per successful write). A
// client sends the version it loaded as If-Match. When it is behind the
// stored version the server consults record_revisions — which fields each
// intermediate version changed — and either:
//
//   - merges: the stale write touches none of those fields, so it is applied
//     on top of the latest row and the version moves C -> C+1, or
//   - rejects with *VersionConflictError naming the clashing fields.
//
// A PUT or DELETE has no per-field "changed" set, so any stale one conflicts.
// The version check and the write are one atomic UPDATE ... WHERE version = ?
// (see SaveVersioned), so two writers racing on the same version cannot both
// win.

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math/rand/v2"
	"sort"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// RequireVersion makes a missing If-Match an error (428) instead of a
// last-write-wins write. Left false while older clients still exist.
const RequireVersion = false

// maxWriteAttempts bounds how often a write is re-evaluated after losing the
// compare-and-swap to a concurrent writer. Every lost swap means another
// writer committed, so contention always makes progress; the bound only has
// to outlast the number of writers racing on one row at the same instant.
const maxWriteAttempts = 10

// allFields is stored as the changed-field set of a write that replaced the
// whole row (PUT, row sync) — it conflicts with every later stale write.
const allFields = "*"

var (
	// ErrVersionRequired: the request carried no version and RequireVersion
	// is on. 428.
	ErrVersionRequired = errors.New("dbmodel: version required (send If-Match)")
	// ErrStaleWrite: the compare-and-swap lost to a concurrent writer. Internal
	// to WithRetry; callers only see it if every attempt lost.
	ErrStaleWrite = errors.New("dbmodel: row changed while saving")
)

// RecordRevision is one row of record_revisions: which fields the write that
// produced Version changed, and who made it.
type RecordRevision struct {
	ID            uint           `gorm:"primaryKey;autoIncrement"`
	ResourceType  string         `gorm:"not null;uniqueIndex:ux_record_revision"`
	ResourceID    uint           `gorm:"not null;uniqueIndex:ux_record_revision"`
	Version       int            `gorm:"not null;uniqueIndex:ux_record_revision"`
	ChangedFields datatypes.JSON `gorm:"column:changed_fields"`
	ActorUserID   uint           `gorm:"not null;default:0"`
	ActorName     string
	CreatedAt     time.Time
}

func (RecordRevision) TableName() string { return "record_revisions" }

// ConflictRow names the row a conflict is about: the record itself for a
// plain write, or the child row (item, operational-breakdown row) when a
// sheet-level save found one of its rows changed underneath it.
type ConflictRow struct {
	Resource string `json:"resource"`
	ID       uint   `json:"id"`
}

// ConflictDetails is the "details" payload of a 409 version_conflict.
type ConflictDetails struct {
	CurrentVersion int          `json:"currentVersion"`
	YourVersion    int          `json:"yourVersion"`
	Fields         []string     `json:"fields"`
	Row            *ConflictRow `json:"row,omitempty"`
	UpdatedBy      string       `json:"updatedBy"`
	UpdatedAt      time.Time    `json:"updatedAt"`
	// Record is the latest stored record, so the client can refresh itself.
	// Filled in by whoever can render the DTO (service or controller).
	Record any `json:"record,omitempty"`
}

// VersionConflictError is returned when a stale write touches a field that
// changed since the client's version.
type VersionConflictError struct{ Details ConflictDetails }

func (e *VersionConflictError) Error() string {
	who := e.Details.UpdatedBy
	if who == "" {
		who = "Someone else"
	}
	msg := who + " already updated this record"
	if len(e.Details.Fields) > 0 && e.Details.Fields[0] != allFields {
		msg += " (" + strings.Join(e.Details.Fields, ", ") + ")"
	}
	return msg + ", so your change was not saved. The latest data has been loaded."
}

// AsVersionConflict unwraps err to a *VersionConflictError.
func AsVersionConflict(err error) (*VersionConflictError, bool) {
	var ce *VersionConflictError
	if errors.As(err, &ce) {
		return ce, true
	}
	return nil, false
}

// WriteInfo carries a write's version context through context.Context: the
// controller fills the inputs, the guard fills the outputs.
type WriteInfo struct {
	ExpectedVersion int // 0 = the client sent none
	ActorUserID     uint
	ActorName       string
	// ActorRole is carried for the audit log only (see
	// controllers/activity_log.go) — the revision log doesn't record it,
	// since a role is not part of deciding whether a write conflicts.
	ActorRole string

	MergedFrom int // set when the write was merged over newer changes
	NewVersion int // set on a successful write
}

type writeInfoKey struct{}

// WithWriteInfo attaches info to ctx.
func WithWriteInfo(ctx context.Context, info *WriteInfo) context.Context {
	return context.WithValue(ctx, writeInfoKey{}, info)
}

// WriteInfoFrom returns the WriteInfo on ctx, or a zero one (no version,
// no actor) so callers never nil-check.
func WriteInfoFrom(ctx context.Context) *WriteInfo {
	if info, ok := ctx.Value(writeInfoKey{}).(*WriteInfo); ok && info != nil {
		return info
	}
	return &WriteInfo{}
}

// CheckVersion decides whether a write that expects `expected` may proceed
// on a row now at `current`. keys are the JSON fields the write changes; nil
// means "unknown / the whole row". merged reports that the write is
// proceeding over newer changes that do not overlap it.
func CheckVersion(db *gorm.DB, resource string, id uint, expected, current int, keys []string) (merged bool, err error) {
	switch {
	case expected == 0:
		if RequireVersion {
			return false, ErrVersionRequired
		}
		return false, nil
	case expected == current:
		return false, nil
	case expected > current:
		return false, Invalid("version %d does not exist (current is %d)", expected, current)
	}

	var revs []RecordRevision
	if err := db.Where("resource_type = ? AND resource_id = ? AND version > ? AND version <= ?", resource, id, expected, current).
		Order("version asc").Find(&revs).Error; err != nil {
		return false, err
	}

	conflict := &VersionConflictError{Details: ConflictDetails{
		CurrentVersion: current, YourVersion: expected, Row: &ConflictRow{Resource: resource, ID: id},
	}}
	changed := map[string]bool{}
	lastTouch := map[string]RecordRevision{} // field -> the newest revision that changed it
	for _, r := range revs {
		var fields []string
		_ = json.Unmarshal(r.ChangedFields, &fields)
		for _, f := range fields {
			changed[f] = true
			lastTouch[f] = r
		}
	}
	// Name whoever actually changed the clashing fields, not merely whoever
	// wrote last: a later, unrelated merge must not take the blame.
	attribute := func(fields []string) {
		var who RecordRevision
		for _, f := range fields {
			if r, ok := lastTouch[f]; ok && r.Version > who.Version {
				who = r
			}
		}
		if who.Version == 0 && len(revs) > 0 {
			who = revs[len(revs)-1]
		}
		conflict.Details.UpdatedBy, conflict.Details.UpdatedAt = who.ActorName, who.CreatedAt
	}

	// History has a gap (pruned, or the rows predate the revision log):
	// merging blind could clobber a change, so refuse.
	if len(revs) != current-expected || keys == nil || changed[allFields] {
		conflict.Details.Fields = clashing(keys, changed)
		attribute(append([]string{allFields}, conflict.Details.Fields...))
		return false, conflict
	}
	if fields := clashing(keys, changed); len(fields) > 0 {
		conflict.Details.Fields = fields
		attribute(fields)
		return false, conflict
	}
	return true, nil
}

// clashing lists the keys that also changed; with no key list (whole-row
// write) or a whole-row earlier write, it lists everything that changed.
func clashing(keys []string, changed map[string]bool) []string {
	out := []string{}
	if keys != nil && !changed[allFields] {
		for _, k := range keys {
			if changed[k] {
				out = append(out, k)
			}
		}
	} else {
		for f := range changed {
			out = append(out, f)
		}
	}
	sort.Strings(out)
	return out
}

// SaveVersioned persists entity (already overlaid with the change) as version
// current+1, but only if the row is still at `current`. It runs CheckVersion
// first, writes the revision row in the same transaction, and fills
// WriteInfo's outputs. tx must be a transaction.
//
// keys nil means the whole row was replaced.
func SaveVersioned[T any, PT Model[T]](ctx context.Context, tx *gorm.DB, resource string, entity *T, current int, keys []string) error {
	info := WriteInfoFrom(ctx)
	id := PT(entity).GetID()

	merged, err := CheckVersion(tx, resource, id, info.ExpectedVersion, current, keys)
	if err != nil {
		return err
	}

	PT(entity).SetVersion(current + 1)
	res := tx.Model(entity).Select("*").Omit(clause.Associations).Where("version = ?", current).Updates(entity)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return ErrStaleWrite
	}

	changed := keys
	if changed == nil {
		changed = []string{allFields}
	}
	raw, err := json.Marshal(changed)
	if err != nil {
		return err
	}
	if err := tx.Create(&RecordRevision{
		ResourceType: resource, ResourceID: id, Version: current + 1,
		ChangedFields: raw, ActorUserID: info.ActorUserID, ActorName: info.ActorName,
	}).Error; err != nil {
		return err
	}

	info.NewVersion = current + 1
	if merged {
		info.MergedFrom = info.ExpectedVersion
	}
	return nil
}

// GuardDelete checks a soft delete against the client's version: deleting a
// row edited since the client loaded it is a conflict. It also records the
// delete as a revision.
func GuardDelete(ctx context.Context, tx *gorm.DB, resource string, id uint, current int) error {
	info := WriteInfoFrom(ctx)
	if _, err := CheckVersion(tx, resource, id, info.ExpectedVersion, current, nil); err != nil {
		return err
	}
	return tx.Create(&RecordRevision{
		ResourceType: resource, ResourceID: id, Version: current + 1,
		ChangedFields: datatypes.JSON(fmt.Sprintf("[%q]", allFields)),
		ActorUserID:   info.ActorUserID, ActorName: info.ActorName,
	}).Error
}

// WithRetry runs fn (a complete load -> overlay -> SaveVersioned unit) again
// when it lost the compare-and-swap, so the retry re-reads the newer row and
// re-evaluates the merge rule. After maxWriteAttempts it gives up with a
// conflict that carries no field list.
func WithRetry(fn func() error) error {
	var err error
	for i := 0; i < maxWriteAttempts; i++ {
		if err = fn(); !errors.Is(err, ErrStaleWrite) {
			return err
		}
		// A little jitter so racing writers do not retry in lock step.
		time.Sleep(time.Duration(1+rand.IntN(4)) * time.Millisecond)
	}
	return &VersionConflictError{}
}
