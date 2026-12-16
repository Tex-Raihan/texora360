// Package listquery is the one shared, server-side way every list page in
// Texora360 (ERP and Supplier Portal) filters, sorts, searches, pages and
// exports its rows — Excel AutoFilter semantics, always over the FULL data
// set rather than the rows of the current page.
//
// An endpoint declares a Spec: the columns a user may filter or sort on
// (each with its SQL expression and type), the columns the top search box
// looks in, and a default order. Every request then carries the same query
// parameters:
//
//	page, pageSize    paging over the filtered result (page from 1)
//	search            top search box, contains, any SearchColumns, ignoring case
//	sort, order       a column key, and "asc" (default) or "desc"
//	filters           JSON array of column filters, ANDed together:
//	  {"col":"buyer","values":["Redtape","Next"],"blanks":true}
//	  {"col":"qty","op":"gt","value":100}             gt, gte, lt, lte, eq
//	  {"col":"qty","op":"between","from":10,"to":50}  inclusive
//	  {"col":"pcd","op":"between","from":"2026-01-01","to":"2026-03-31"}
//	  {"col":"pcd","values":["2026-01-05","2026-01-06"]}  picked days
//
// A filter's value list (values/blanks) and its condition (op) are ANDed
// when both are given. "values": [] with no blanks matches nothing, the way
// unticking every box in Excel does.
//
// Endpoints answer three things from one Spec (see handlers.go):
//
//   - the page itself, with totalCount (rows after every filter) and
//     unfilteredCount (rows before any), for "Showing 1–10 of 23
//     (filtered from 85)";
//   - one column's distinct values with counts, under every OTHER filter —
//     Excel's cascading value lists ("Sainsbury (54)", "(Blanks) (3)");
//   - an .xlsx export of exactly the filtered, sorted rows.
//
// Column keys are an allowlist: a request naming any other column is
// rejected, so user input never reaches SQL as anything but a bound value.
// The SQL used works on both Postgres (production) and SQLite (tests).
package listquery

import (
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"gorm.io/gorm"
)

// ColumnType decides how a column is compared, sorted and grouped.
type ColumnType int

const (
	// Text columns match exact values; blanks are NULL or whitespace-only.
	Text ColumnType = iota
	// Number columns sort numerically and accept gt/gte/lt/lte/eq/between.
	Number
	// Date columns compare and group by calendar day (YYYY-MM-DD) and
	// accept the same conditions as numbers.
	Date
)

// Column is one filterable/sortable column of a list.
type Column struct {
	// Key is the name the client uses (normally the JSON field name).
	Key string
	// Expr is the SQL expression read for this column, e.g. "buyer" or
	// "suppliers.email". Written by the developer, never by the user.
	Expr string
	Type ColumnType
	// Label is the Excel export header; defaults to Key.
	Label string
}

func (col Column) label() string {
	if col.Label != "" {
		return col.Label
	}
	return col.Key
}

// Spec describes one list endpoint.
type Spec struct {
	Columns []Column
	// SearchColumns are SQL expressions the top search box looks in.
	SearchColumns []string
	// DefaultOrder is the ORDER BY used when no sort is asked for, and the
	// tie-breaker after a requested sort, e.g. "id DESC". Required so paging
	// is stable.
	DefaultOrder string
	// Select, when set, is the column list read for a page's rows (counts
	// and value lists ignore it), e.g. "id, supplier_name, email".
	Select string
	// DefaultPageSize defaults to 20, MaxPageSize to 100.
	DefaultPageSize int
	MaxPageSize     int
}

const (
	defaultPageSize     = 20
	defaultMaxPageSize  = 100
	defaultDistinctMax  = 1000
	maxDistinctLimit    = 5000
	maxExportRows       = 50000
	dateLayout          = "2006-01-02"
	numberCompareFormat = 'f'
)

// ErrBadQuery wraps every client mistake in the query parameters; handlers
// answer it with 400.
var ErrBadQuery = errors.New("invalid list query")

func badQuery(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrBadQuery, fmt.Sprintf(format, args...))
}

// Scalar is a filter value sent as either a JSON string or a JSON number.
type Scalar string

func (s *Scalar) UnmarshalJSON(b []byte) error {
	if string(b) == "null" {
		*s = ""
		return nil
	}
	var str string
	if err := json.Unmarshal(b, &str); err == nil {
		*s = Scalar(str)
		return nil
	}
	var num json.Number
	if err := json.Unmarshal(b, &num); err != nil {
		return fmt.Errorf("filter value must be a string or a number")
	}
	*s = Scalar(num.String())
	return nil
}

// Filter is one column's filter. See the package doc for the JSON shape.
type Filter struct {
	Col    string   `json:"col"`
	Values []string `json:"values,omitempty"`
	Blanks bool     `json:"blanks,omitempty"`
	Op     string   `json:"op,omitempty"`
	Value  Scalar   `json:"value,omitempty"`
	From   Scalar   `json:"from,omitempty"`
	To     Scalar   `json:"to,omitempty"`
}

// Query is a parsed, validated list request.
type Query struct {
	Page     int
	PageSize int
	Search   string
	Sort     string // column key; "" for DefaultOrder
	Desc     bool
	Filters  []Filter
}

// RawQuery is the request as the client sent it, before validation.
type RawQuery struct {
	Page     string
	PageSize string
	Search   string
	Sort     string
	Order    string
	Filters  string // JSON array
}

func (s Spec) column(key string) (Column, bool) {
	for _, col := range s.Columns {
		if col.Key == key {
			return col, true
		}
	}
	return Column{}, false
}

func (s Spec) pageSizes() (def, max int) {
	def, max = s.DefaultPageSize, s.MaxPageSize
	if max <= 0 {
		max = defaultMaxPageSize
	}
	if def <= 0 {
		def = min(defaultPageSize, max)
	}
	return def, max
}

// Parse validates raw against the Spec.
func (s Spec) Parse(raw RawQuery) (Query, error) {
	def, maxSize := s.pageSizes()
	q := Query{Page: 1, PageSize: def, Search: strings.TrimSpace(raw.Search)}

	if raw.Page != "" {
		v, err := strconv.Atoi(raw.Page)
		if err != nil || v < 1 {
			return Query{}, badQuery("page must be a positive integer")
		}
		q.Page = v
	}
	if raw.PageSize != "" {
		v, err := strconv.Atoi(raw.PageSize)
		if err != nil || v < 1 {
			return Query{}, badQuery("pageSize must be a positive integer")
		}
		q.PageSize = min(v, maxSize)
	}

	if raw.Sort != "" {
		if _, ok := s.column(raw.Sort); !ok {
			return Query{}, badQuery("cannot sort on %q", raw.Sort)
		}
		q.Sort = raw.Sort
	}
	switch strings.ToLower(raw.Order) {
	case "", "asc":
	case "desc":
		q.Desc = true
	default:
		return Query{}, badQuery("order must be asc or desc")
	}

	if strings.TrimSpace(raw.Filters) != "" {
		if err := json.Unmarshal([]byte(raw.Filters), &q.Filters); err != nil {
			return Query{}, badQuery("filters must be a JSON array of filters: %v", err)
		}
	}
	for _, f := range q.Filters {
		if err := s.validateFilter(f); err != nil {
			return Query{}, err
		}
	}
	return q, nil
}

func (s Spec) validateFilter(f Filter) error {
	col, ok := s.column(f.Col)
	if !ok {
		return badQuery("cannot filter on %q", f.Col)
	}
	for _, v := range f.Values {
		if _, err := parseValue(col, v); err != nil {
			return err
		}
	}
	switch f.Op {
	case "":
	case "gt", "gte", "lt", "lte", "eq":
		if col.Type == Text {
			return badQuery("%q is a text column; use values instead of %q", f.Col, f.Op)
		}
		if f.Value == "" {
			return badQuery("filter %q %s needs a value", f.Col, f.Op)
		}
		if _, err := parseValue(col, string(f.Value)); err != nil {
			return err
		}
	case "between":
		if col.Type == Text {
			return badQuery("%q is a text column; use values instead of between", f.Col)
		}
		if f.From == "" && f.To == "" {
			return badQuery("filter %q between needs from and/or to", f.Col)
		}
		for _, v := range []Scalar{f.From, f.To} {
			if v == "" {
				continue
			}
			if _, err := parseValue(col, string(v)); err != nil {
				return err
			}
		}
	default:
		return badQuery("unknown filter op %q", f.Op)
	}
	return nil
}

// parseValue turns one client value into the bound SQL argument for col.
func parseValue(col Column, v string) (any, error) {
	switch col.Type {
	case Number:
		n, err := strconv.ParseFloat(strings.TrimSpace(v), 64)
		if err != nil {
			return nil, badQuery("%q is a number column; %q is not a number", col.Key, v)
		}
		return n, nil
	case Date:
		d, err := time.Parse(dateLayout, strings.TrimSpace(v))
		if err != nil {
			return nil, badQuery("%q is a date column; %q is not a YYYY-MM-DD date", col.Key, v)
		}
		return d.Format(dateLayout), nil
	default:
		return v, nil
	}
}

// valueExpr is the expression a column's values are compared and grouped
// by: the calendar day for dates, the column itself otherwise.
func valueExpr(col Column) string {
	if col.Type == Date {
		return "DATE(" + col.Expr + ")"
	}
	return col.Expr
}

// placeholder is the bound-argument slot for col's values. Numbers are
// cast to NUMERIC so an integer column still compares with 12.5 on
// Postgres (which would otherwise type the argument as integer).
func placeholder(col Column) string {
	if col.Type == Number {
		return "CAST(? AS NUMERIC)"
	}
	return "?"
}

func blankExpr(col Column) string {
	if col.Type == Text {
		return "(" + col.Expr + " IS NULL OR TRIM(" + col.Expr + ") = '')"
	}
	return "(" + col.Expr + " IS NULL)"
}

// Apply narrows db by the search box and every column filter, skipping the
// filter on exceptCol (pass "" to apply them all). Distinct uses exceptCol
// so a column's value list reflects every other filter but its own.
func (s Spec) Apply(db *gorm.DB, q Query, exceptCol string) *gorm.DB {
	db = s.applySearch(db, q.Search)
	for _, f := range q.Filters {
		if f.Col == exceptCol {
			continue
		}
		col, _ := s.column(f.Col) // validated by Parse
		db = applyFilter(db, col, f)
	}
	return db
}

func (s Spec) applySearch(db *gorm.DB, search string) *gorm.DB {
	if search == "" || len(s.SearchColumns) == 0 {
		return db
	}
	pattern := "%" + escapeLike(strings.ToLower(search)) + "%"
	clauses := make([]string, len(s.SearchColumns))
	args := make([]any, len(s.SearchColumns))
	for i, expr := range s.SearchColumns {
		clauses[i] = "LOWER(CAST(" + expr + " AS TEXT)) LIKE ? ESCAPE '\\'"
		args[i] = pattern
	}
	return db.Where("("+strings.Join(clauses, " OR ")+")", args...)
}

func escapeLike(s string) string {
	return strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`).Replace(s)
}

func applyFilter(db *gorm.DB, col Column, f Filter) *gorm.DB {
	expr := valueExpr(col)

	if f.Values != nil || f.Blanks {
		var parts []string
		var args []any
		var values []any
		for _, v := range f.Values {
			if col.Type == Text && strings.TrimSpace(v) == "" {
				continue // "" is the blank entry, covered by Blanks
			}
			parsed, _ := parseValue(col, v) // validated by Parse
			values = append(values, parsed)
		}
		if len(values) > 0 {
			holders := make([]string, len(values))
			for i := range values {
				holders[i] = placeholder(col)
			}
			parts = append(parts, expr+" IN ("+strings.Join(holders, ", ")+")")
			args = append(args, values...)
		}
		if f.Blanks {
			parts = append(parts, blankExpr(col))
		}
		if len(parts) == 0 {
			db = db.Where("1 = 0")
		} else {
			db = db.Where("("+strings.Join(parts, " OR ")+")", args...)
		}
	}

	ph := placeholder(col)
	arg := func(v Scalar) any {
		parsed, _ := parseValue(col, string(v))
		return parsed
	}
	switch f.Op {
	case "gt":
		db = db.Where(expr+" > "+ph, arg(f.Value))
	case "gte":
		db = db.Where(expr+" >= "+ph, arg(f.Value))
	case "lt":
		db = db.Where(expr+" < "+ph, arg(f.Value))
	case "lte":
		db = db.Where(expr+" <= "+ph, arg(f.Value))
	case "eq":
		db = db.Where(expr+" = "+ph, arg(f.Value))
	case "between":
		if f.From != "" {
			db = db.Where(expr+" >= "+ph, arg(f.From))
		}
		if f.To != "" {
			db = db.Where(expr+" <= "+ph, arg(f.To))
		}
	}
	return db
}

// Order sorts db by the requested column — blanks last either way, as
// Excel does — then by DefaultOrder so paging is stable.
func (s Spec) Order(db *gorm.DB, q Query) *gorm.DB {
	if q.Sort != "" {
		col, _ := s.column(q.Sort)
		dir := "ASC"
		if q.Desc {
			dir = "DESC"
		}
		db = db.Order(blankExpr(col) + " ASC").Order(col.Expr + " " + dir)
	}
	if s.DefaultOrder != "" {
		db = db.Order(s.DefaultOrder)
	}
	return db
}

// Base builds a fresh, scoped query for a list — the rows the caller may
// see at all, before any user filter (tenant/role/tab scoping, joins).
// It must return a new statement on every call.
type Base func() *gorm.DB

// Page is one page of a filtered list. It keeps dbmodel.Page's fields so
// existing clients keep working: TotalCount is the count AFTER filtering,
// which is what paging needs.
type Page[T any] struct {
	Items           []T   `json:"items"`
	Page            int   `json:"page"`
	PageSize        int   `json:"pageSize"`
	TotalCount      int64 `json:"totalCount"`
	UnfilteredCount int64 `json:"unfilteredCount"`
	Filtered        bool  `json:"filtered"`
}

// Active reports whether q narrows the list at all.
func (q Query) Active() bool {
	return q.Search != "" || len(q.Filters) > 0
}

// List answers one page of the filtered, sorted rows. A page past the end
// of the filtered result is pulled back to its last page.
func List[T any](base Base, s Spec, q Query) (Page[T], error) {
	out := Page[T]{Items: []T{}, Page: q.Page, PageSize: q.PageSize, Filtered: q.Active()}

	if err := s.Apply(base(), q, "").Count(&out.TotalCount).Error; err != nil {
		return out, err
	}
	if out.Filtered {
		if err := base().Count(&out.UnfilteredCount).Error; err != nil {
			return out, err
		}
	} else {
		out.UnfilteredCount = out.TotalCount
	}

	if last := int((out.TotalCount + int64(q.PageSize) - 1) / int64(q.PageSize)); out.Page > last {
		out.Page = max(last, 1)
	}
	query := s.Order(s.Apply(base(), q, ""), q)
	if s.Select != "" {
		query = query.Select(s.Select)
	}
	err := query.Offset((out.Page - 1) * q.PageSize).Limit(q.PageSize).
		Find(&out.Items).Error
	return out, err
}

// MapPage converts a page's rows (e.g. models to DTOs), keeping its counts.
func MapPage[T, U any](p Page[T], f func(T) U) Page[U] {
	items := make([]U, len(p.Items))
	for i, item := range p.Items {
		items[i] = f(item)
	}
	return Page[U]{Items: items, Page: p.Page, PageSize: p.PageSize,
		TotalCount: p.TotalCount, UnfilteredCount: p.UnfilteredCount, Filtered: p.Filtered}
}

// ValueCount is one entry of a column's value list. Blank marks the
// "(Blanks)" entry, whose Value is "".
type ValueCount struct {
	Value string `json:"value"`
	Count int64  `json:"count"`
	Blank bool   `json:"blank,omitempty"`
}

// Values is a column's value list. Truncated says more distinct values
// exist than Limit; the client should ask the user to search.
type Values struct {
	Column    string       `json:"column"`
	Type      string       `json:"type"`
	Values    []ValueCount `json:"values"`
	Truncated bool         `json:"truncated"`
}

func (t ColumnType) String() string {
	switch t {
	case Number:
		return "number"
	case Date:
		return "date"
	default:
		return "text"
	}
}

// Distinct answers column's distinct values over every row matching q's
// search and every filter except column's own, with how many rows hold
// each, sorted ascending as the column's type sorts (numbers as numbers,
// dates as dates) with "(Blanks)" last. valueSearch narrows the list
// (contains, ignoring case); limit caps it (default 1000, at most 5000).
func Distinct(base Base, s Spec, q Query, column, valueSearch string, limit int) (Values, error) {
	col, ok := s.column(column)
	if !ok {
		return Values{}, badQuery("no column %q", column)
	}
	if limit <= 0 {
		limit = defaultDistinctMax
	}
	limit = min(limit, maxDistinctLimit)
	out := Values{Column: col.Key, Type: col.Type.String(), Values: []ValueCount{}}

	scoped := s.Apply(base(), q, col.Key)
	expr := valueExpr(col)

	var blanks int64
	if err := s.Apply(base(), q, col.Key).Where(blankExpr(col)).Count(&blanks).Error; err != nil {
		return out, err
	}

	valueSearch = strings.TrimSpace(valueSearch)
	if valueSearch != "" {
		scoped = scoped.Where("LOWER(CAST("+expr+" AS TEXT)) LIKE ? ESCAPE '\\'",
			"%"+escapeLike(strings.ToLower(valueSearch))+"%")
	}
	rows, err := scoped.Where("NOT " + blankExpr(col)).
		Select(expr + " AS lq_value, COUNT(*) AS lq_count").
		Group(expr).Order(expr + " ASC").
		Limit(limit + 1).Rows()
	if err != nil {
		return out, err
	}
	defer rows.Close()
	for rows.Next() {
		var raw any
		var n int64
		if err := rows.Scan(&raw, &n); err != nil {
			return out, err
		}
		if len(out.Values) == limit {
			out.Truncated = true
			break
		}
		out.Values = append(out.Values, ValueCount{Value: formatValue(col, raw), Count: n})
	}
	if err := rows.Err(); err != nil {
		return out, err
	}

	if blanks > 0 && (valueSearch == "" || strings.Contains("(blanks)", strings.ToLower(valueSearch))) {
		out.Values = append(out.Values, ValueCount{Value: "", Count: blanks, Blank: true})
	}
	return out, nil
}

// formatValue renders a scanned database value the way the client sends
// it back in a filter: YYYY-MM-DD for dates, shortest decimal for numbers.
func formatValue(col Column, raw any) string {
	switch v := raw.(type) {
	case nil:
		return ""
	case time.Time:
		if col.Type == Date {
			return v.Format(dateLayout)
		}
		return v.Format(time.RFC3339)
	case []byte:
		return formatValue(col, string(v))
	case string:
		switch col.Type {
		case Date:
			if len(v) >= len(dateLayout) {
				return v[:len(dateLayout)]
			}
		case Number:
			if f, err := strconv.ParseFloat(v, 64); err == nil {
				return strconv.FormatFloat(f, numberCompareFormat, -1, 64)
			}
		}
		return v
	case float64:
		return strconv.FormatFloat(v, numberCompareFormat, -1, 64)
	case float32:
		return strconv.FormatFloat(float64(v), numberCompareFormat, -1, 32)
	case int64:
		return strconv.FormatInt(v, 10)
	case bool:
		return strconv.FormatBool(v)
	default:
		return fmt.Sprint(v)
	}
}
