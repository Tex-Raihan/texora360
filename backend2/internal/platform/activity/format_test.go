package activity

import (
	"testing"

	"github.com/stretchr/testify/require"
)

func TestMessageSingleScalarChange(t *testing.T) {
	r := Diff([]byte(`{"status":"Pending"}`), []byte(`{"status":"Approved"}`))

	require.Equal(t,
		"Esrat Jahan updated Status from 'Pending' to 'Approved'",
		Message("Esrat Jahan", ActionUpdate, "cost sheet G25-7", r))
}

func TestMessageAddedAndRemovedScalars(t *testing.T) {
	added := Diff([]byte(`{"label":""}`), []byte(`{"label":"A4"}`))
	require.Equal(t, "Riyad added Label 'A4'", Message("Riyad", ActionPatch, "cost sheet", added))

	removed := Diff([]byte(`{"label":"A4"}`), []byte(`{"label":""}`))
	require.Equal(t, "Riyad removed Label", Message("Riyad", ActionPatch, "cost sheet", removed))
}

func TestMessageGroupsNestedChangesPerField(t *testing.T) {
	before := []byte(`{"items":[{"id":1,"usn":"A","price":10},{"id":2,"usn":"B","price":20}]}`)
	after := []byte(`{"items":[{"id":1,"usn":"A","price":11},{"id":2,"usn":"C","price":20}]}`)

	// Two leaves changed inside one top-level field, so the sentence counts
	// them instead of spelling out a paragraph — the detail is in Changes.
	require.Equal(t, "Riyad updated Items (2 changes)", Message("Riyad", ActionUpdate, "cost sheet", Diff(before, after)))
}

func TestMessageJoinsSeveralFields(t *testing.T) {
	before := []byte(`{"status":"a","label":"L","season":"SS25"}`)
	after := []byte(`{"status":"b","label":"","season":"AW25"}`)

	msg := Message("Riyad", ActionUpdate, "cost sheet", Diff(before, after))

	// Order follows the diff, which sorts field names: label, season, status.
	require.Equal(t,
		"Riyad removed Label, updated Season from 'SS25' to 'AW25' and updated Status from 'a' to 'b'",
		msg)
}

func TestMessageUsesFriendlyFieldNames(t *testing.T) {
	r := Diff([]byte(`{"orderbreak":[{"id":1,"qty":1}]}`), []byte(`{"orderbreak":[{"id":1,"qty":2}]}`))

	require.Equal(t, "Riyad updated Order Break Down (1 change)", Message("Riyad", ActionUpdate, "cost sheet", r))
}

func TestMessageCreateAndDelete(t *testing.T) {
	r := Diff(nil, []byte(`{"orderNo":"G25-7"}`))

	require.Equal(t, "Riyad created cost sheet G25-7", Message("Riyad", ActionCreate, "cost sheet G25-7", r))
	require.Equal(t, "Riyad deleted cost sheet G25-7", Message("Riyad", ActionDelete, "cost sheet G25-7", Result{}))
}

func TestMessageFallbacks(t *testing.T) {
	// No recordable change, and no actor name.
	require.Equal(t, "Someone updated cost sheet", Message("", ActionUpdate, "cost sheet", Result{}))
	require.Equal(t, "Riyad updated record", Message("Riyad", ActionUpdate, "", Result{}))
}

func TestMessageReportsOverflow(t *testing.T) {
	opt := DefaultOptions()
	opt.MaxChanges = 1

	r := DiffWith([]byte(`{"a":"1","b":"1","c":"1"}`), []byte(`{"a":"2","b":"2","c":"2"}`), opt)

	require.Contains(t, Message("Riyad", ActionUpdate, "cost sheet", r), "and 2 more changes")
}

func TestLabelAndHumanize(t *testing.T) {
	require.Equal(t, "Order Break Down", Label("orderbreak"), "a mapped name wins")
	require.Equal(t, "Sales Contract", Label("salesContract"))
	require.Equal(t, "Qty", Label("qty"))
	require.Equal(t, "Line Efficiency Pct", Label("lineEfficiencyPct"))
	require.Equal(t, "Working Hours Day", Label("working_hours_day"))
	require.Equal(t, "CM", Label("cm"), "a mapped acronym keeps its casing")
	// Not mapped, so it is humanized from the JSON name as written —
	// "Cm" in the source stays "Cm".
	require.Equal(t, "Per Pcs Cm Ptwo", Label("perPcsCmPtwo"))
	require.Equal(t, "Total Raw Mat", Label("totalRawMat"))
}

func TestFieldsListsDistinctTopLevelFields(t *testing.T) {
	before := []byte(`{"status":"a","items":[{"id":1,"usn":"A","price":1}]}`)
	after := []byte(`{"status":"b","items":[{"id":1,"usn":"B","price":2}]}`)

	require.Equal(t, []string{"items", "status"}, Fields(Diff(before, after)))
	require.Empty(t, Fields(Result{}))
}
