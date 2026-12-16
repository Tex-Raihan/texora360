package listquery

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"

	"backend2/internal/platform/testutil"
)

// openDB is SQLite by default. Set LISTQUERY_TEST_PG_DSN to a throwaway
// Postgres database to run the same tests against Postgres, which is what
// production uses (the table lq_orders is dropped and recreated).
func openDB(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := os.Getenv("LISTQUERY_TEST_PG_DSN")
	if dsn == "" {
		return testutil.SetupDB(t, &lqOrder{})
	}
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	require.NoError(t, err)
	require.NoError(t, db.Migrator().DropTable(&lqOrder{}))
	require.NoError(t, db.AutoMigrate(&lqOrder{}))
	t.Cleanup(func() {
		if sqlDB, err := db.DB(); err == nil {
			_ = sqlDB.Close()
		}
	})
	return db
}

type lqOrder struct {
	ID       uint `gorm:"primaryKey"`
	Buyer    *string
	Category string
	Status   string
	Email    string
	Qty      float64
	PCD      *time.Time `gorm:"column:pcd"`
}

func strp(s string) *string { return &s }

func day(s string) *time.Time {
	d, err := time.Parse("2006-01-02", s)
	if err != nil {
		panic(err)
	}
	d = d.Add(9 * time.Hour) // a time of day, so grouping by DATE() matters
	return &d
}

var lqSpec = Spec{
	Columns: []Column{
		{Key: "buyer", Expr: "buyer", Label: "Buyer"},
		{Key: "category", Expr: "category", Label: "Category"},
		{Key: "status", Expr: "status", Label: "Status"},
		{Key: "email", Expr: "email", Label: "Email"},
		{Key: "qty", Expr: "qty", Type: Number, Label: "Qty"},
		{Key: "pcd", Expr: "pcd", Type: Date, Label: "PCD"},
	},
	SearchColumns:   []string{"buyer", "category", "email"},
	DefaultOrder:    "id ASC",
	DefaultPageSize: 10,
}

func seed(t *testing.T) Base {
	t.Helper()
	db := openDB(t)
	rows := []lqOrder{
		{Buyer: strp("Redtape"), Category: "Fabric", Status: "Approved", Email: "a@x.com", Qty: 1031, PCD: day("2026-01-05")},
		{Buyer: strp("Redtape"), Category: "Trims", Status: "Pending", Email: "b@x.com", Qty: 12, PCD: day("2026-01-05")},
		{Buyer: strp("Redtape"), Category: "Fabric", Status: "Approved", Email: "b@x.com", Qty: 1200, PCD: day("2026-02-10")},
		{Buyer: strp("Sainsbury"), Category: "Fabric", Status: "Pending", Email: "c@x.com", Qty: 130, PCD: day("2025-12-31")},
		{Buyer: strp("Sainsbury"), Category: "Fabric", Status: "Approved", Email: "a@x.com", Qty: 5, PCD: nil},
		{Buyer: nil, Category: "Trims", Status: "Pending", Email: "c@x.com", Qty: 40, PCD: day("2026-03-01")},
		{Buyer: strp("  "), Category: "Fabric", Status: "Pending", Email: "d@x.com", Qty: 7, PCD: day("2026-03-01")},
	}
	require.NoError(t, db.Create(&rows).Error)
	return func() *gorm.DB { return db.Model(&lqOrder{}) }
}

func parse(t *testing.T, raw RawQuery) Query {
	t.Helper()
	q, err := lqSpec.Parse(raw)
	require.NoError(t, err)
	return q
}

func filters(t *testing.T, fs ...Filter) string {
	t.Helper()
	b, err := json.Marshal(fs)
	require.NoError(t, err)
	return string(b)
}

func ids(p Page[lqOrder]) []uint {
	out := []uint{}
	for _, r := range p.Items {
		out = append(out, r.ID)
	}
	return out
}

func TestListColumnFiltersAreANDed(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Filters: filters(t,
		Filter{Col: "buyer", Values: []string{"Redtape"}},
		Filter{Col: "category", Values: []string{"Fabric"}},
	)})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{1, 3}, ids(page))
	assert.EqualValues(t, 2, page.TotalCount)
	assert.EqualValues(t, 7, page.UnfilteredCount)
	assert.True(t, page.Filtered)
}

func TestListSearchCombinesWithFilters(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Search: "B@X", Filters: filters(t, Filter{Col: "status", Values: []string{"Approved"}})})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{3}, ids(page))
}

func TestSearchEscapesLikeWildcards(t *testing.T) {
	base := seed(t)
	page, err := List[lqOrder](base, lqSpec, parse(t, RawQuery{Search: "%"}))
	require.NoError(t, err)
	assert.Empty(t, page.Items)
}

func TestBlanksMatchNullAndWhitespace(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Filters: filters(t, Filter{Col: "buyer", Blanks: true})})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{6, 7}, ids(page))

	q = parse(t, RawQuery{Filters: filters(t, Filter{Col: "pcd", Values: []string{"2026-01-05"}, Blanks: true})})
	page, err = List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{1, 2, 5}, ids(page))
}

func TestEmptyValueListMatchesNothing(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Filters: `[{"col":"buyer","values":[]}]`})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Empty(t, page.Items)
	assert.EqualValues(t, 0, page.TotalCount)
}

func TestNumberConditions(t *testing.T) {
	base := seed(t)
	cases := map[string][]uint{
		`[{"col":"qty","op":"gt","value":130}]`:                                   {1, 3},
		`[{"col":"qty","op":"lte","value":"12"}]`:                                 {2, 5, 7},
		`[{"col":"qty","op":"between","from":12,"to":130}]`:                       {2, 4, 6},
		`[{"col":"qty","op":"between","from":1000}]`:                              {1, 3},
		`[{"col":"qty","values":["12","1200"]}]`:                                  {2, 3},
		`[{"col":"qty","op":"gt","value":10},{"col":"qty","op":"lt","value":50}]`: {2, 6},
	}
	for raw, want := range cases {
		page, err := List[lqOrder](base, lqSpec, parse(t, RawQuery{Filters: raw}))
		require.NoError(t, err, raw)
		assert.Equal(t, want, ids(page), raw)
	}
}

func TestDateBetweenIsByDay(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Filters: `[{"col":"pcd","op":"between","from":"2026-01-01","to":"2026-02-10"}]`})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{1, 2, 3}, ids(page)) // 2026-02-10 09:00 counts as the 10th
}

func TestSortNumbersAsNumbersBlanksLast(t *testing.T) {
	base := seed(t)
	page, err := List[lqOrder](base, lqSpec, parse(t, RawQuery{Sort: "qty"}))
	require.NoError(t, err)
	var qtys []float64
	for _, r := range page.Items {
		qtys = append(qtys, r.Qty)
	}
	assert.Equal(t, []float64{5, 7, 12, 40, 130, 1031, 1200}, qtys)

	page, err = List[lqOrder](base, lqSpec, parse(t, RawQuery{Sort: "pcd", Order: "desc"}))
	require.NoError(t, err)
	assert.Equal(t, []uint{6, 7, 3, 1, 2, 4, 5}, ids(page)) // newest first, no date last
}

func TestPagingIsOverTheFilteredResult(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Page: "2", PageSize: "2", Filters: filters(t, Filter{Col: "category", Values: []string{"Fabric"}})})
	page, err := List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, []uint{4, 5}, ids(page))
	assert.EqualValues(t, 5, page.TotalCount)

	// A page past the filtered result's end comes back as its last page.
	q = parse(t, RawQuery{Page: "9", PageSize: "2", Filters: filters(t, Filter{Col: "category", Values: []string{"Fabric"}})})
	page, err = List[lqOrder](base, lqSpec, q)
	require.NoError(t, err)
	assert.Equal(t, 3, page.Page)
	assert.Equal(t, []uint{7}, ids(page))
}

func TestDistinctCountsAndBlanks(t *testing.T) {
	base := seed(t)
	vals, err := Distinct(base, lqSpec, parse(t, RawQuery{}), "buyer", "", 0)
	require.NoError(t, err)
	assert.Equal(t, "text", vals.Type)
	assert.Equal(t, []ValueCount{
		{Value: "Redtape", Count: 3},
		{Value: "Sainsbury", Count: 2},
		{Value: "", Count: 2, Blank: true},
	}, vals.Values)
}

func TestDistinctCascadesFromOtherFiltersOnly(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Filters: filters(t,
		Filter{Col: "email", Values: []string{"a@x.com"}},
		Filter{Col: "status", Values: []string{"Approved", "Pending"}},
	)})
	vals, err := Distinct(base, lqSpec, q, "status", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{{Value: "Approved", Count: 2}}, vals.Values)

	// The column's own filter is ignored, so the user can widen it again.
	vals, err = Distinct(base, lqSpec, q, "email", "", 0)
	require.NoError(t, err)
	assert.Len(t, vals.Values, 4)
}

func TestDistinctSortsNumbersAndDatesByValue(t *testing.T) {
	base := seed(t)
	vals, err := Distinct(base, lqSpec, parse(t, RawQuery{}), "qty", "", 0)
	require.NoError(t, err)
	var got []string
	for _, v := range vals.Values {
		got = append(got, v.Value)
	}
	assert.Equal(t, []string{"5", "7", "12", "40", "130", "1031", "1200"}, got)

	vals, err = Distinct(base, lqSpec, parse(t, RawQuery{}), "pcd", "", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{
		{Value: "2025-12-31", Count: 1},
		{Value: "2026-01-05", Count: 2},
		{Value: "2026-02-10", Count: 1},
		{Value: "2026-03-01", Count: 2},
		{Value: "", Count: 1, Blank: true},
	}, vals.Values)
}

func TestDistinctSearchAndLimit(t *testing.T) {
	base := seed(t)
	vals, err := Distinct(base, lqSpec, parse(t, RawQuery{}), "email", "X.COM", 2)
	require.NoError(t, err)
	assert.Len(t, vals.Values, 2)
	assert.True(t, vals.Truncated)

	vals, err = Distinct(base, lqSpec, parse(t, RawQuery{}), "buyer", "sain", 0)
	require.NoError(t, err)
	assert.Equal(t, []ValueCount{{Value: "Sainsbury", Count: 2}}, vals.Values)
}

func TestParseRejectsUnknownColumnsAndBadValues(t *testing.T) {
	bad := []RawQuery{
		{Sort: "password"},
		{Order: "sideways"},
		{Page: "0"},
		{Filters: `{"col":"buyer"}`},
		{Filters: `[{"col":"password","values":["x"]}]`},
		{Filters: `[{"col":"qty","values":["ten"]}]`},
		{Filters: `[{"col":"pcd","op":"gt","value":"05/01/2026"}]`},
		{Filters: `[{"col":"buyer","op":"gt","value":"a"}]`},
		{Filters: `[{"col":"qty","op":"like","value":"1"}]`},
		{Filters: `[{"col":"qty","op":"between"}]`},
	}
	for _, raw := range bad {
		_, err := lqSpec.Parse(raw)
		assert.True(t, errors.Is(err, ErrBadQuery), "%+v: %v", raw, err)
	}
	q, err := lqSpec.Parse(RawQuery{PageSize: "1000"})
	require.NoError(t, err)
	assert.Equal(t, defaultMaxPageSize, q.PageSize)
}

func TestExportWritesFilteredSortedRows(t *testing.T) {
	base := seed(t)
	q := parse(t, RawQuery{Sort: "qty", Order: "desc", Filters: filters(t, Filter{Col: "buyer", Values: []string{"Redtape"}})})
	cols, err := lqSpec.exportColumns("buyer,qty,pcd")
	require.NoError(t, err)
	rows, err := ExportRows(base, lqSpec, q, cols)
	require.NoError(t, err)
	require.Len(t, rows, 3)

	f, err := WriteXLSX("Orders: Redtape", cols, rows)
	require.NoError(t, err)
	got, err := f.GetRows("Orders- Redtape")
	require.NoError(t, err)
	require.Len(t, got, 4)
	assert.Equal(t, []string{"Buyer", "Qty", "PCD"}, got[0])
	assert.Equal(t, "Redtape", got[1][0])
	assert.Equal(t, "1200", got[1][1])
	assert.Equal(t, "12", got[3][1])
}

// Dates used to land in default-width (8.43) columns with locale format
// 14, which shows as ######## once the date is wider than the column.
func TestWriteXLSXDateColumnsFitTheirValues(t *testing.T) {
	cols := []Column{
		{Key: "createdAt", Label: "Created", Type: Date},
		{Key: "buyer", Label: "Buyer"},
	}
	rows := [][]any{
		{time.Date(2026, 10, 20, 9, 30, 0, 0, time.UTC), "Sunrise Kids International"},
		{"2026-11-09T00:00:00Z", "Esrat"},
	}
	f, err := WriteXLSX("Cost Sheets", cols, rows)
	require.NoError(t, err)

	got, err := f.GetRows("Cost Sheets")
	require.NoError(t, err)
	assert.Equal(t, "20 Oct 2026", got[1][0])
	assert.Equal(t, "09 Nov 2026", got[2][0])

	dateWidth, err := f.GetColWidth("Cost Sheets", "A")
	require.NoError(t, err)
	assert.GreaterOrEqual(t, dateWidth, float64(len("20 Oct 2026")+1))
	buyerWidth, err := f.GetColWidth("Cost Sheets", "B")
	require.NoError(t, err)
	assert.GreaterOrEqual(t, buyerWidth, float64(len("Sunrise Kids International")))
}

func TestHandlers(t *testing.T) {
	gin.SetMode(gin.TestMode)
	base := seed(t)
	r := gin.New()
	r.GET("/orders", func(c *gin.Context) { HandleList[lqOrder](c, lqSpec, base) })
	r.GET("/orders/values", func(c *gin.Context) { HandleDistinct(c, lqSpec, base) })
	r.GET("/orders/export", func(c *gin.Context) { HandleExport(c, lqSpec, base, "Orders") })

	get := func(path string, params url.Values) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, path+"?"+params.Encode(), nil)
		r.ServeHTTP(w, req)
		return w
	}
	fs := `[{"col":"category","values":["Fabric"]}]`

	w := get("/orders", url.Values{"filters": {fs}, "pageSize": {"2"}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var page Page[lqOrder]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	assert.EqualValues(t, 5, page.TotalCount)
	assert.EqualValues(t, 7, page.UnfilteredCount)
	assert.Len(t, page.Items, 2)

	w = get("/orders/values", url.Values{"filters": {fs}, "column": {"status"}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var vals Values
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &vals))
	assert.Equal(t, []ValueCount{{Value: "Approved", Count: 3}, {Value: "Pending", Count: 2}}, vals.Values)

	w = get("/orders", url.Values{"sort": {"password"}})
	assert.Equal(t, http.StatusBadRequest, w.Code)

	w = get("/orders/export", url.Values{"filters": {fs}, "columns": {"buyer,qty"}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	assert.Contains(t, w.Header().Get("Content-Disposition"), "Orders ")
	f, err := excelize.OpenReader(w.Body)
	require.NoError(t, err)
	got, err := f.GetRows("Orders")
	require.NoError(t, err)
	assert.Len(t, got, 6) // header + 5 Fabric rows
}
