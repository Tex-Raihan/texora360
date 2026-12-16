// Package activity turns one record mutation into a complete, field-level
// change list — which field changed, from what, to what — plus the
// human-readable sentence that describes it (see format.go).
//
// Why this is not backend's CompareEntities
// (backend/controllers/activity_controller.go): that one walked top-level
// struct fields with reflect.DeepEqual and then deliberately discarded
// everything except Status ("Skip all other fields (this prevents numeric
// field changes from being logged)"), so it never actually recorded any
// detail. This one records every leaf, at any depth.
//
// Why this is not dbmodel.RecordRevision
// (internal/platform/dbmodel/concurrency.go): that stores only the *names*
// of the fields a write touched, because that's all optimistic-concurrency
// merging needs. It has no values, so it can't answer "what did this change
// to?".
//
// The diff runs on the JSON shape of a record, not its Go struct, for three
// reasons: the field names then match what the API and the frontend already
// use (so a change path is directly meaningful to a client), a jsonb column
// (datatypes.JSON / JSONType[T] — Order, Financials, the PoOrderBook
// matrix, ...) is walked into for free rather than being one opaque blob,
// and nothing here needs to know a single domain type.
package activity

import (
	"bytes"
	"encoding/json"
	"fmt"
	"reflect"
	"sort"
	"strings"
	"unicode/utf8"
)

// A change's Action. A leaf whose old side is absent/blank reads as added
// and one whose new side is absent/blank as removed, so "" -> "A4" is
// "added label" rather than a confusing "updated label from an empty value to 'A4'".
// Numeric 0 and false are real values, not blanks: 0 -> 5 is an update.
const (
	ActionAdded   = "added"
	ActionRemoved = "removed"
	ActionUpdated = "updated"
)

// Defaults for Options. A record mutation must never be able to write an
// unbounded row: one cost-sheet PUT replaces items + order break +
// feasibility + financials at once, and storing both sides of every leaf of
// that, untruncated, is megabytes per save. Diffing to leaf level already
// means an unchanged field costs nothing; these two bound what's left.
const (
	// DefaultMaxValueBytes caps one side of one change (its JSON encoding).
	// Anything longer is cut and flagged Truncated.
	DefaultMaxValueBytes = 4096
	// DefaultMaxChanges caps how many changes one mutation records. Further
	// changes are counted in Result.Overflow instead of being stored.
	DefaultMaxChanges = 200

	redactedValue = "***"
	truncateMark  = "…"
)

// Change is one leaf-level difference between two versions of a record.
type Change struct {
	// Path locates the leaf inside the record, using the record's own JSON
	// names: "status", "order.status", "items[id=12].usn", "childId[0]".
	Path string `json:"path"`
	// Field is the leaf's own name ("usn"), for grouping and display.
	Field string `json:"field"`
	// Action is one of ActionAdded / ActionRemoved / ActionUpdated.
	Action string `json:"action"`
	// OldValue/NewValue are the JSON values either side of the change.
	// Omitted when absent (a created field has no old value).
	OldValue any `json:"oldValue,omitempty"`
	NewValue any `json:"newValue,omitempty"`
	// Truncated reports that a value was too large to store in full.
	Truncated bool `json:"truncated,omitempty"`
}

// Result is a whole mutation's change list.
type Result struct {
	Changes []Change `json:"changes"`
	// Overflow counts the changes past Options.MaxChanges that were found
	// but not stored, so a reader is never misled into thinking a capped
	// diff was the whole story.
	Overflow int `json:"overflow,omitempty"`
}

// IsEmpty reports that nothing recordable changed — the caller should then
// skip writing an activity row at all rather than storing a no-op.
func (r Result) IsEmpty() bool { return len(r.Changes) == 0 && r.Overflow == 0 }

// Options tunes a diff. Skip/Redact are matched against a leaf's own field
// name at any depth (so a nested "version" is skipped too, not just a
// top-level one).
type Options struct {
	// Skip drops a field entirely: it is never walked, compared or stored.
	Skip map[string]bool
	// Redact records that a field changed, but stores "***" for both sides.
	Redact map[string]bool

	MaxValueBytes int
	MaxChanges    int
}

// skipFields are the housekeeping columns every write touches by
// definition. Recording them would mean every activity row reports
// "updated updatedAt" and "updated version" alongside the change the user
// actually made — noise that buries the signal. Who/when/which-version is
// already stored as its own columns on the activity row itself (see
// models.Activity), so nothing is lost by leaving them out of the diff.
// Both the JSON and snake_case spellings are listed since a record can be
// marshalled from either a model (json tags) or a raw row.
var skipFields = map[string]bool{
	"createdAt": true, "created_at": true,
	"updatedAt": true, "updated_at": true,
	"deletedAt": true, "deleted_at": true,
	"createdByName": true, "created_by_name": true,
	"createdByRole": true, "created_by_role": true,
	"updatedByName": true, "updated_by_name": true,
	"updatedByRole": true, "updated_by_role": true,
	"version":    true,
	"visibility": true,
	"ouId":       true, "ou_id": true,
	"ouName": true, "ou_name": true,
	"ouGid": true, "ou_gid": true,
}

// redactFields are recorded as having changed but never stored in the
// clear — an activity log is read by more people than the record is.
var redactFields = map[string]bool{
	"password": true, "passwordHash": true, "password_hash": true,
	"newPassword": true, "oldPassword": true, "confirmPassword": true,
	"token": true, "accessToken": true, "refreshToken": true,
	"access_token": true, "refresh_token": true,
	"secret": true, "otp": true,
	// models.User's reset/verification fields carry no json tag, so they
	// marshal under their Go names — listed in both spellings so a snapshot
	// of a raw User can never leak them (a caller should snapshot
	// dto.UserProfileDTO instead; this is the backstop if one doesn't).
	"verificationCode": true, "VerificationCode": true,
	"passwordResetToken": true, "PasswordResetToken": true,
	"tokenHash": true, "TokenHash": true,
}

// DefaultOptions is the diff every caller should use unless it has a
// specific reason not to.
func DefaultOptions() Options {
	return Options{
		Skip:          skipFields,
		Redact:        redactFields,
		MaxValueBytes: DefaultMaxValueBytes,
		MaxChanges:    DefaultMaxChanges,
	}
}

// Snapshot is the canonical way to capture one side of a diff: the JSON
// encoding of a record as it stands right now. A caller must take the
// "before" snapshot *before* it overlays a request body onto the loaded
// row — a shallow struct copy is not enough, because json.Unmarshal writes
// into the existing backing array of a slice field and into the existing
// map of a map field, so a copy taken that way would report the new value
// as the old one for exactly the nested jsonb fields that matter most.
func Snapshot(v any) []byte {
	if v == nil {
		return nil
	}
	raw, err := json.Marshal(v)
	if err != nil {
		return nil
	}
	return raw
}

// Diff compares two record snapshots with DefaultOptions. A nil/empty
// before means the record was created (every non-blank leaf reads as
// added); a nil/empty after means it was deleted.
func Diff(beforeJSON, afterJSON []byte) Result {
	return DiffWith(beforeJSON, afterJSON, DefaultOptions())
}

// DiffWith is Diff with explicit options.
func DiffWith(beforeJSON, afterJSON []byte, opt Options) Result {
	if opt.MaxValueBytes <= 0 {
		opt.MaxValueBytes = DefaultMaxValueBytes
	}
	if opt.MaxChanges <= 0 {
		opt.MaxChanges = DefaultMaxChanges
	}

	before, err := decode(beforeJSON)
	if err != nil {
		return Result{}
	}
	after, err := decode(afterJSON)
	if err != nil {
		return Result{}
	}

	d := &differ{opt: opt}
	d.walk("", "", before, after)
	return Result{Changes: d.out, Overflow: d.overflow}
}

// decode parses a snapshot into a generic tree. UseNumber keeps numbers as
// their literal text, so comparing two sides never goes through float64
// (where a big int64 id would lose precision and two different ids could
// compare equal).
func decode(raw []byte) (any, error) {
	if len(bytes.TrimSpace(raw)) == 0 {
		return nil, nil
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.UseNumber()
	var v any
	if err := dec.Decode(&v); err != nil {
		return nil, err
	}
	return v, nil
}

type differ struct {
	opt      Options
	out      []Change
	overflow int
}

func (d *differ) add(c Change) {
	if len(d.out) >= d.opt.MaxChanges {
		d.overflow++
		return
	}
	d.out = append(d.out, c)
}

// walk compares one position in the two trees. field is the leaf's own
// name; path is where it sits in the record.
func (d *differ) walk(path, field string, before, after any) {
	if field != "" && d.opt.Skip[field] {
		return
	}
	if reflect.DeepEqual(before, after) {
		return
	}
	if field != "" && d.opt.Redact[field] {
		d.add(Change{
			Path: path, Field: field, Action: actionFor(before, after),
			OldValue: redactedValue, NewValue: redactedValue,
		})
		return
	}

	// Objects: recurse into the union of both sides' keys, so a key present
	// on only one side still produces a change.
	beforeMap, beforeIsMap := before.(map[string]any)
	afterMap, afterIsMap := after.(map[string]any)
	if beforeIsMap || afterIsMap {
		// A whole object appearing or disappearing is still reported leaf by
		// leaf (against an empty object) rather than as one opaque blob —
		// that's the point of recording every detail.
		if !beforeIsMap && before != nil {
			d.add(d.leaf(path, field, before, after)) // type changed, e.g. string -> object
			return
		}
		if !afterIsMap && after != nil {
			d.add(d.leaf(path, field, before, after))
			return
		}
		if beforeMap == nil {
			beforeMap = map[string]any{}
		}
		if afterMap == nil {
			afterMap = map[string]any{}
		}
		d.walkMap(path, beforeMap, afterMap)
		return
	}

	// Arrays.
	beforeSlice, beforeIsSlice := before.([]any)
	afterSlice, afterIsSlice := after.([]any)
	if beforeIsSlice || afterIsSlice {
		if !beforeIsSlice && before != nil {
			d.add(d.leaf(path, field, before, after))
			return
		}
		if !afterIsSlice && after != nil {
			d.add(d.leaf(path, field, before, after))
			return
		}
		d.walkSlice(path, field, beforeSlice, afterSlice)
		return
	}

	// Scalars. A leaf that is absent on one side and at its zero value on
	// the other carries no information: on a create it would mean "this
	// field, which nobody set, is 0/''/false", which is every unused column
	// of the record. This suppression applies only when one side is wholly
	// absent — an ordinary 0 -> 5 is still an update, and 5 -> 0 still a
	// change, because then neither side is absent.
	if before == nil && isZeroValue(after) {
		return
	}
	if after == nil && isZeroValue(before) {
		return
	}
	d.add(d.leaf(path, field, before, after))
}

func (d *differ) walkMap(path string, before, after map[string]any) {
	for _, key := range unionKeys(before, after) {
		d.walk(joinPath(path, key), key, before[key], after[key])
	}
}

// walkSlice diffs two arrays. Rows carrying their own "id" (items, PO
// matrix entries, order-break rows — anything the client edits as a grid)
// are matched by that id, so reordering a grid is not reported as every row
// having been rewritten; the id also makes a change path stable across
// saves ("items[id=12].usn" always means the same row). Arrays without ids
// (string lists, number lists) fall back to position.
func (d *differ) walkSlice(path, field string, before, after []any) {
	if beforeByID, afterByID, ok := indexByID(before, after); ok {
		for _, id := range idOrder(after, before) {
			b, inBefore := beforeByID[id]
			a, inAfter := afterByID[id]
			if !inBefore {
				b = nil
			}
			if !inAfter {
				a = nil
			}
			d.walk(fmt.Sprintf("%s[id=%s]", path, id), field, b, a)
		}
		return
	}

	for i := 0; i < max(len(before), len(after)); i++ {
		var b, a any
		if i < len(before) {
			b = before[i]
		}
		if i < len(after) {
			a = after[i]
		}
		d.walk(fmt.Sprintf("%s[%d]", path, i), field, b, a)
	}
}

func (d *differ) leaf(path, field string, before, after any) Change {
	c := Change{Path: path, Field: field, Action: actionFor(before, after)}
	oldValue, oldCut := d.capValue(before)
	newValue, newCut := d.capValue(after)
	c.OldValue, c.NewValue = oldValue, newValue
	c.Truncated = oldCut || newCut
	return c
}

// capValue bounds one stored value. An over-long value is stored as the
// leading bytes of its JSON encoding plus an ellipsis — enough to recognise
// what it was, without the row carrying a whole grid's worth of data.
func (d *differ) capValue(v any) (any, bool) {
	if v == nil {
		return nil, false
	}
	raw, err := json.Marshal(v)
	if err != nil {
		return fmt.Sprintf("%v", v), false
	}
	if len(raw) <= d.opt.MaxValueBytes {
		return v, false
	}
	cut := raw[:d.opt.MaxValueBytes]
	for len(cut) > 0 && !utf8.Valid(cut) { // never cut a rune in half
		cut = cut[:len(cut)-1]
	}
	return string(cut) + truncateMark, true
}

func actionFor(before, after any) string {
	switch {
	case before == nil || isBlank(before):
		return ActionAdded
	case after == nil || isBlank(after):
		return ActionRemoved
	default:
		return ActionUpdated
	}
}

// isBlank reports a value that carries no content: absent, an empty string,
// an empty array or an empty object. Numeric 0 and false are deliberately
// not blank — they are values a user can mean.
func isBlank(v any) bool {
	switch t := v.(type) {
	case nil:
		return true
	case string:
		return strings.TrimSpace(t) == ""
	case []any:
		return len(t) == 0
	case map[string]any:
		return len(t) == 0
	default:
		return false
	}
}

// isZeroValue is isBlank plus the zero of the other scalar types: a
// numeric 0 and false. Used only to decide whether a field that exists on
// one side alone is worth recording — never to classify a real change.
func isZeroValue(v any) bool {
	if isBlank(v) {
		return true
	}
	switch t := v.(type) {
	case bool:
		return !t
	case json.Number:
		f, err := t.Float64()
		return err == nil && f == 0
	default:
		return false
	}
}

func unionKeys(before, after map[string]any) []string {
	seen := make(map[string]bool, len(before)+len(after))
	keys := make([]string, 0, len(before)+len(after))
	for _, m := range []map[string]any{before, after} {
		for k := range m {
			if !seen[k] {
				seen[k] = true
				keys = append(keys, k)
			}
		}
	}
	sort.Strings(keys) // stable output, so two diffs of the same change match
	return keys
}

func joinPath(path, key string) string {
	if path == "" {
		return key
	}
	return path + "." + key
}

// indexByID keys both sides of an array by their rows' "id". It reports
// false — and the caller falls back to positional diffing — unless every
// row on both sides is an object with a usable, unique id. Anything less
// and matching by id would silently pair up the wrong rows.
func indexByID(before, after []any) (map[string]any, map[string]any, bool) {
	if len(before) == 0 && len(after) == 0 {
		return nil, nil, false
	}
	beforeByID, ok := idMap(before)
	if !ok {
		return nil, nil, false
	}
	afterByID, ok := idMap(after)
	if !ok {
		return nil, nil, false
	}
	return beforeByID, afterByID, true
}

func idMap(rows []any) (map[string]any, bool) {
	out := make(map[string]any, len(rows))
	for _, row := range rows {
		obj, isObj := row.(map[string]any)
		if !isObj {
			return nil, false
		}
		id, ok := idOf(obj)
		if !ok {
			return nil, false
		}
		if _, dup := out[id]; dup {
			return nil, false
		}
		out[id] = row
	}
	return out, true
}

// idOf reads a row's identity. A zero/absent id means the row was never
// persisted, so it can't be matched against anything.
func idOf(obj map[string]any) (string, bool) {
	raw, ok := obj["id"]
	if !ok {
		return "", false
	}
	switch v := raw.(type) {
	case json.Number:
		if v.String() == "" || v.String() == "0" {
			return "", false
		}
		return v.String(), true
	case string:
		if strings.TrimSpace(v) == "" {
			return "", false
		}
		return v, true
	default:
		return "", false
	}
}

// idOrder lists every id once: the new side's rows in their stored order
// first (so a reader sees changes in the order the grid shows them), then
// whatever only the old side had — the rows that were removed.
func idOrder(after, before []any) []string {
	order := make([]string, 0, len(after)+len(before))
	seen := make(map[string]bool, len(after)+len(before))
	for _, rows := range [][]any{after, before} {
		for _, row := range rows {
			obj, isObj := row.(map[string]any)
			if !isObj {
				continue
			}
			id, ok := idOf(obj)
			if !ok || seen[id] {
				continue
			}
			seen[id] = true
			order = append(order, id)
		}
	}
	return order
}
