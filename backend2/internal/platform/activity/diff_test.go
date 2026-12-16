package activity

import (
	"encoding/json"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

// changeAt finds the change for one path, so a test asserts on the change
// it means rather than on a slice index that shifts when the diff's
// ordering changes.
func changeAt(t *testing.T, r Result, path string) Change {
	t.Helper()
	for _, c := range r.Changes {
		if c.Path == path {
			return c
		}
	}
	var paths []string
	for _, c := range r.Changes {
		paths = append(paths, c.Path)
	}
	t.Fatalf("no change at %q; got %v", path, paths)
	return Change{}
}

func paths(r Result) []string {
	out := make([]string, 0, len(r.Changes))
	for _, c := range r.Changes {
		out = append(out, c.Path)
	}
	return out
}

func TestDiffScalarFields(t *testing.T) {
	before := []byte(`{"status":"pending","label":"","qty":10,"comment":"keep"}`)
	after := []byte(`{"status":"approved","label":"A4","qty":12,"comment":"keep"}`)

	r := Diff(before, after)

	require.ElementsMatch(t, []string{"status", "label", "qty"}, paths(r), "an unchanged field must not be recorded")

	status := changeAt(t, r, "status")
	require.Equal(t, ActionUpdated, status.Action)
	require.Equal(t, "pending", status.OldValue)
	require.Equal(t, "approved", status.NewValue)

	// "" -> "A4" reads as added, not as an update from an empty string.
	require.Equal(t, ActionAdded, changeAt(t, r, "label").Action)

	// A number keeps its own value, not a float64 round-trip.
	qty := changeAt(t, r, "qty")
	require.Equal(t, json.Number("10"), qty.OldValue)
	require.Equal(t, json.Number("12"), qty.NewValue)
	require.Equal(t, ActionUpdated, qty.Action, "0 and other numbers are values, not blanks")
}

func TestDiffZeroIsNotBlank(t *testing.T) {
	r := Diff([]byte(`{"qty":0,"approved":false}`), []byte(`{"qty":5,"approved":true}`))

	require.Equal(t, ActionUpdated, changeAt(t, r, "qty").Action)
	require.Equal(t, ActionUpdated, changeAt(t, r, "approved").Action)
}

func TestDiffNestedObject(t *testing.T) {
	before := []byte(`{"order":{"status":"draft","qty":10},"financials":{"fob":1.5}}`)
	after := []byte(`{"order":{"status":"submitted","qty":10},"financials":{"fob":2.0}}`)

	r := Diff(before, after)

	require.ElementsMatch(t, []string{"order.status", "financials.fob"}, paths(r),
		"a jsonb column must be walked into, not stored as one opaque blob")
	require.Equal(t, "status", changeAt(t, r, "order.status").Field)
}

func TestDiffArrayMatchedByID(t *testing.T) {
	before := []byte(`{"items":[{"id":1,"usn":"A","price":10},{"id":2,"usn":"B","price":20}]}`)
	// Row 2 moved to the front and row 1's price changed.
	after := []byte(`{"items":[{"id":2,"usn":"B","price":20},{"id":1,"usn":"A","price":11}]}`)

	r := Diff(before, after)

	require.Equal(t, []string{"items[id=1].price"}, paths(r),
		"reordering a grid must not read as every row having been rewritten")
}

func TestDiffArrayRowAddedAndRemoved(t *testing.T) {
	before := []byte(`{"items":[{"id":1,"usn":"A"}]}`)
	after := []byte(`{"items":[{"id":2,"usn":"B"}]}`)

	r := Diff(before, after)

	// Each row is reported leaf by leaf, against an empty row.
	require.Equal(t, ActionRemoved, changeAt(t, r, "items[id=1].usn").Action)
	require.Equal(t, ActionAdded, changeAt(t, r, "items[id=2].usn").Action)
}

func TestDiffArrayWithoutIDsFallsBackToPosition(t *testing.T) {
	r := Diff([]byte(`{"childId":["a","b"]}`), []byte(`{"childId":["a","c"]}`))

	require.Equal(t, []string{"childId[1]"}, paths(r))
	require.Equal(t, "c", changeAt(t, r, "childId[1]").NewValue)
}

func TestDiffArrayOfRowsWithoutIDsFallsBackToPosition(t *testing.T) {
	// Unsaved rows carry id 0, which can't identify anything.
	before := []byte(`{"rows":[{"id":0,"name":"x"}]}`)
	after := []byte(`{"rows":[{"id":0,"name":"y"}]}`)

	require.Equal(t, []string{"rows[0].name"}, paths(Diff(before, after)))
}

func TestDiffCreateRecordsEveryNonBlankField(t *testing.T) {
	after := []byte(`{"orderNo":"G25-7","status":"created","qty":0,"label":"","items":[],"notes":null}`)

	r := Diff(nil, after)

	require.ElementsMatch(t, []string{"orderNo", "status"}, paths(r),
		"a field that was never set and is still blank carries no information")
	require.Equal(t, ActionAdded, changeAt(t, r, "orderNo").Action)
}

func TestDiffDeleteRecordsWhatWasThere(t *testing.T) {
	r := Diff([]byte(`{"orderNo":"G25-7","qty":12}`), nil)

	require.ElementsMatch(t, []string{"orderNo", "qty"}, paths(r))
	require.Equal(t, ActionRemoved, changeAt(t, r, "qty").Action)
	require.Equal(t, json.Number("12"), changeAt(t, r, "qty").OldValue)
	require.Nil(t, changeAt(t, r, "qty").NewValue)
}

func TestDiffSkipsHousekeepingFields(t *testing.T) {
	before := []byte(`{"status":"a","updatedAt":"2026-01-01T00:00:00Z","version":1,"updatedByName":"X","ouId":3}`)
	after := []byte(`{"status":"b","updatedAt":"2026-02-02T00:00:00Z","version":2,"updatedByName":"Y","ouId":4}`)

	require.Equal(t, []string{"status"}, paths(Diff(before, after)),
		"who/when/which-version are their own columns on the activity row")
}

func TestDiffSkipsNestedHousekeepingFields(t *testing.T) {
	before := []byte(`{"items":[{"id":1,"usn":"A","version":1,"updatedAt":"x"}]}`)
	after := []byte(`{"items":[{"id":1,"usn":"B","version":2,"updatedAt":"y"}]}`)

	require.Equal(t, []string{"items[id=1].usn"}, paths(Diff(before, after)))
}

func TestDiffRedactsSecrets(t *testing.T) {
	r := Diff([]byte(`{"password":"old-secret"}`), []byte(`{"password":"new-secret"}`))

	require.Len(t, r.Changes, 1, "the change is recorded")
	require.Equal(t, redactedValue, r.Changes[0].OldValue, "but never the value")
	require.Equal(t, redactedValue, r.Changes[0].NewValue)
}

func TestDiffTruncatesOversizedValues(t *testing.T) {
	long := strings.Repeat("x", 200)
	opt := DefaultOptions()
	opt.MaxValueBytes = 50

	r := DiffWith([]byte(`{"comment":"short"}`), []byte(`{"comment":"`+long+`"}`), opt)

	require.Len(t, r.Changes, 1)
	c := r.Changes[0]
	require.True(t, c.Truncated)
	require.Less(t, len(c.NewValue.(string)), 200)
	require.True(t, strings.HasSuffix(c.NewValue.(string), truncateMark))
	require.Equal(t, "short", c.OldValue, "the side that fits is stored whole")
}

func TestDiffCapsChangeCountAndReportsOverflow(t *testing.T) {
	opt := DefaultOptions()
	opt.MaxChanges = 2

	r := DiffWith(
		[]byte(`{"a":"1","b":"1","c":"1","d":"1","e":"1"}`),
		[]byte(`{"a":"2","b":"2","c":"2","d":"2","e":"2"}`),
		opt,
	)

	require.Len(t, r.Changes, 2)
	require.Equal(t, 3, r.Overflow, "a capped diff must not read as the whole story")
}

func TestDiffIdenticalRecordsIsEmpty(t *testing.T) {
	raw := []byte(`{"status":"a","items":[{"id":1,"usn":"A"}]}`)

	require.True(t, Diff(raw, raw).IsEmpty())
	require.True(t, Diff(nil, nil).IsEmpty())
}

func TestDiffMalformedJSONIsEmpty(t *testing.T) {
	require.True(t, Diff([]byte(`{not json`), []byte(`{"a":1}`)).IsEmpty())
}

func TestDiffTypeChangeIsOneLeafChange(t *testing.T) {
	r := Diff([]byte(`{"paths":"one"}`), []byte(`{"paths":["one","two"]}`))

	require.Equal(t, []string{"paths"}, paths(r))
	require.Equal(t, ActionUpdated, changeAt(t, r, "paths").Action)
}

// Snapshot is the only safe way to capture a "before" side: a shallow
// struct copy shares its slice/map memory with the row the request body is
// unmarshalled onto, so values read back from it are the *new* ones.
func TestSnapshotIsTakenByValue(t *testing.T) {
	type row struct {
		Tags []string `json:"tags"`
	}
	stored := &row{Tags: []string{"a", "b"}}

	beforeJSON := Snapshot(stored)
	shallow := *stored

	// Simulate the overlay: json.Unmarshal writes into the existing backing
	// array, which the shallow copy also points at.
	require.NoError(t, json.Unmarshal([]byte(`{"tags":["a","z"]}`), stored))

	require.Equal(t, "z", shallow.Tags[1], "the shallow copy was mutated underneath us")

	r := Diff(beforeJSON, Snapshot(stored))
	require.Equal(t, []string{"tags[1]"}, paths(r))
	require.Equal(t, "b", changeAt(t, r, "tags[1]").OldValue, "the snapshot still holds the real old value")
}

func TestLabelFrom(t *testing.T) {
	require.Equal(t, "G25-7", LabelFrom([]byte(`{"orderNo":"G25-7","style":"S1"}`)))
	require.Equal(t, "Acme Ltd", LabelFrom([]byte(`{"fullName":"Acme Ltd"}`)))
	require.Equal(t, "", LabelFrom([]byte(`{"qty":3}`)))
	require.Equal(t, "", LabelFrom(nil))
}

func TestOriginAndVersionFrom(t *testing.T) {
	raw := []byte(`{"ouId":7,"ouGid":3,"version":5}`)

	ownerID, groupID := OriginFrom(raw)
	require.Equal(t, uint(7), ownerID)
	require.Equal(t, uint(3), groupID)
	require.Equal(t, 5, VersionFrom(raw))

	ownerID, groupID = OriginFrom(nil)
	require.Zero(t, ownerID)
	require.Zero(t, groupID)
}

func TestEncodeDecodeChangesRoundTrip(t *testing.T) {
	r := Diff([]byte(`{"status":"a"}`), []byte(`{"status":"b"}`))

	decoded := DecodeChanges(EncodeChanges(r.Changes))
	require.Equal(t, r.Changes, decoded)

	require.Equal(t, "[]", string(EncodeChanges(nil)), "an empty list is [] in the column, never NULL")
	require.Nil(t, DecodeChanges([]byte(`not json`)))
}
