package listquery

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"
)

// memRow is a row an endpoint built in Go: its Offers count and Value
// exist nowhere in SQL.
type memRow struct {
	ID     int
	Buyer  *string
	Status string
	Offers int
	Value  float64
	Due    *time.Time
}

type multiRow struct {
	ID     int
	Values []string
	Nums   []int
}

var multiSpec = RowSpec[multiRow]{
	Columns: []RowColumn[multiRow]{
		{Key: "values", GetValues: func(r multiRow) []any {
			values := make([]any, len(r.Values))
			for i, value := range r.Values {
				values[i] = value
			}
			return values
		}},
		{Key: "nums", Type: Number, GetValues: func(r multiRow) []any {
			values := make([]any, len(r.Nums))
			for i, value := range r.Nums {
				values[i] = value
			}
			return values
		}},
	},
}

var memSpec = RowSpec[memRow]{
	Columns: []RowColumn[memRow]{
		{Key: "buyer", Label: "Buyer", Get: func(r memRow) any { return r.Buyer }},
		{Key: "status", Label: "Status", Get: func(r memRow) any { return r.Status }},
		{Key: "offers", Label: "Offers", Type: Number, Get: func(r memRow) any { return r.Offers }},
		{Key: "value", Label: "Value", Type: Number, Get: func(r memRow) any { return r.Value }},
		{Key: "due", Label: "Due", Type: Date, Get: func(r memRow) any { return r.Due }},
	},
	SearchKeys:      []string{"buyer", "status"},
	PageParams:      []string{"factory"},
	DefaultPageSize: 10,
}

func memRows() []memRow {
	return []memRow{
		{ID: 1, Buyer: strp("Redtape"), Status: "Approved", Offers: 3, Value: 1031, Due: day("2026-01-05")},
		{ID: 2, Buyer: strp("Redtape"), Status: "Pending", Offers: 0, Value: 12, Due: day("2026-01-05")},
		{ID: 3, Buyer: strp("Sainsbury"), Status: "Approved", Offers: 5, Value: 1200, Due: nil},
		{ID: 4, Buyer: nil, Status: "Pending", Offers: 1, Value: 130, Due: day("2025-12-31")},
		{ID: 5, Buyer: strp(" "), Status: "Approved", Offers: 2, Value: 5, Due: day("2026-02-10")},
	}
}

func memIDs(rows []memRow) []int {
	out := []int{}
	for _, r := range rows {
		out = append(out, r.ID)
	}
	return out
}

func memParse(t *testing.T, raw RawQuery) Query {
	t.Helper()
	q, err := memSpec.Parse(raw)
	require.NoError(t, err)
	return q
}

func TestRowsFiltersAND(t *testing.T) {
	q := memParse(t, RawQuery{Filters: `[{"col":"buyer","values":["Redtape"]},{"col":"status","values":["Approved"]}]`})
	assert.Equal(t, []int{1}, memIDs(memSpec.FilterRows(memRows(), q)))

	q = memParse(t, RawQuery{Search: "PEND", Filters: `[{"col":"offers","op":"gte","value":1}]`})
	assert.Equal(t, []int{4}, memIDs(memSpec.FilterRows(memRows(), q)))
}

func TestRowsBlanksConditionsAndDates(t *testing.T) {
	cases := map[string][]int{
		`[{"col":"buyer","blanks":true}]`:                                      {4, 5},
		`[{"col":"buyer","values":[]}]`:                                        {},
		`[{"col":"value","op":"between","from":12,"to":1031}]`:                 {1, 2, 4},
		`[{"col":"value","values":["1200","5"]}]`:                              {3, 5},
		`[{"col":"due","op":"between","from":"2026-01-01","to":"2026-02-10"}]`: {1, 2, 5},
		`[{"col":"due","values":["2026-01-05"],"blanks":true}]`:                {1, 2, 3},
		`[{"col":"due","op":"lt","value":"2026-01-01"}]`:                       {4},
	}
	for raw, want := range cases {
		got := memIDs(memSpec.FilterRows(memRows(), memParse(t, RawQuery{Filters: raw})))
		assert.Equal(t, want, got, raw)
	}
}

func TestRowsSortTypedBlanksLast(t *testing.T) {
	got := memIDs(memSpec.FilterRows(memRows(), memParse(t, RawQuery{Sort: "value"})))
	assert.Equal(t, []int{5, 2, 4, 1, 3}, got)

	got = memIDs(memSpec.FilterRows(memRows(), memParse(t, RawQuery{Sort: "due", Order: "desc"})))
	assert.Equal(t, []int{5, 1, 2, 4, 3}, got)

	got = memIDs(memSpec.FilterRows(memRows(), memParse(t, RawQuery{Sort: "buyer"})))
	assert.Equal(t, []int{1, 2, 3, 4, 5}, got) // Redtape, Redtape, Sainsbury, then blanks
}

func TestRowsPageAfterFilter(t *testing.T) {
	q := memParse(t, RawQuery{Page: "2", PageSize: "2", Filters: `[{"col":"status","values":["Approved"]}]`})
	p := memSpec.PageRows(memRows(), q, 5)
	assert.Equal(t, []int{5}, memIDs(p.Items))
	assert.EqualValues(t, 3, p.TotalCount)
	assert.EqualValues(t, 5, p.UnfilteredCount)
	assert.True(t, p.Filtered)

	q = memParse(t, RawQuery{Page: "7", PageSize: "2"})
	p = memSpec.PageRows(memRows(), q, 5)
	assert.Equal(t, 3, p.Page)
	assert.False(t, p.Filtered)
}

func TestRowsDistinctCascades(t *testing.T) {
	q := memParse(t, RawQuery{Filters: `[{"col":"buyer","values":["Redtape"]},{"col":"status","values":["Pending"]}]`})
	vals, err := memSpec.DistinctRows(memRows(), q, "status", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{{Value: "Approved", Count: 1}, {Value: "Pending", Count: 1}}, vals.Values)

	vals, err = memSpec.DistinctRows(memRows(), memParse(t, RawQuery{}), "value", "", 0)
	require.NoError(t, err)
	var got []string
	for _, v := range vals.Values {
		got = append(got, v.Value)
	}
	assert.Equal(t, []string{"5", "12", "130", "1031", "1200"}, got)

	vals, err = memSpec.DistinctRows(memRows(), memParse(t, RawQuery{}), "buyer", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{
		{Value: "Redtape", Count: 2}, {Value: "Sainsbury", Count: 1}, {Value: "", Count: 2, Blank: true},
	}, vals.Values)

	vals, err = memSpec.DistinctRows(memRows(), memParse(t, RawQuery{}), "due", "", 1)
	require.NoError(t, err)
	assert.True(t, vals.Truncated)
	assert.Equal(t, "2025-12-31", vals.Values[0].Value)
}

func TestRowsMultiValueColumns(t *testing.T) {
	rows := []multiRow{
		{ID: 1, Values: []string{"A", "B"}, Nums: []int{1, 3}},
		{ID: 2, Values: []string{"B", "C"}, Nums: []int{2, 4}},
		{ID: 3},
	}

	q := multiSpec.Parse
	query, err := q(RawQuery{Filters: `[{"col":"values","values":["B"]}]`})
	require.NoError(t, err)
	assert.Equal(t, []int{1, 2}, func() []int {
		var ids []int
		for _, row := range multiSpec.FilterRows(rows, query) {
			ids = append(ids, row.ID)
		}
		return ids
	}())

	query, err = q(RawQuery{Filters: `[{"col":"nums","op":"between","from":2,"to":3}]`})
	require.NoError(t, err)
	assert.Equal(t, []int{1, 2}, func() []int {
		var ids []int
		for _, row := range multiSpec.FilterRows(rows, query) {
			ids = append(ids, row.ID)
		}
		return ids
	}())

	query, err = q(RawQuery{})
	require.NoError(t, err)
	values, err := multiSpec.DistinctRows(rows, query, "values", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{
		{Value: "A", Count: 1}, {Value: "B", Count: 2}, {Value: "C", Count: 1},
		{Value: "", Count: 1, Blank: true},
	}, values.Values)

	values, err = multiSpec.DistinctRows(rows, query, "nums", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{
		{Value: "1", Count: 1}, {Value: "2", Count: 1}, {Value: "3", Count: 1},
		{Value: "4", Count: 1}, {Value: "", Count: 1, Blank: true},
	}, values.Values)
}

func TestDateTextLayouts(t *testing.T) {
	for in, want := range map[string]string{
		"2026-01-05": "2026-01-05", "2026-01-05T10:00:00Z": "2026-01-05", "05/01/2026": "2026-01-05",
		"05-01-2026": "2026-01-05", "05-Jan-2026": "2026-01-05", "": "", "soon": "",
	} {
		assert.Equal(t, want, toDay(in), in)
	}
}

func TestRowHandlers(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	loads := 0
	Mount(r, "/bids", memSpec, "Bids", func(c *gin.Context, pageFilters bool) ([]memRow, bool) {
		loads++
		rows := memRows()
		if pageFilters && c.Query("factory") == "F1" {
			rows = rows[:3] // the page's factory filter keeps rows 1–3
		}
		return rows, true
	})
	get := func(path string, params url.Values) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, path+"?"+params.Encode(), nil))
		return w
	}

	w := get("/bids", url.Values{"factory": {"F1"}, "filters": {`[{"col":"status","values":["Approved"]}]`}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var page Page[memRow]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	assert.Equal(t, []int{1, 3}, memIDs(page.Items))
	assert.EqualValues(t, 5, page.UnfilteredCount, "counted without the page's factory filter")
	assert.Equal(t, 2, loads)

	w = get("/bids/values", url.Values{"column": {"offers"}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = get("/bids", url.Values{"filters": {`[{"col":"nope","values":["x"]}]`}})
	assert.Equal(t, http.StatusBadRequest, w.Code)

	w = get("/bids/export", url.Values{"sort": {"value"}, "order": {"desc"}, "columns": {"buyer,value,due"}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	f, err := excelize.OpenReader(w.Body)
	require.NoError(t, err)
	rows, err := f.GetRows("Bids")
	require.NoError(t, err)
	require.Len(t, rows, 6)
	assert.Equal(t, []string{"Buyer", "Value", "Due"}, rows[0])
	assert.Equal(t, []string{"Sainsbury", "1200"}, rows[1]) // blank due cell left empty
}
