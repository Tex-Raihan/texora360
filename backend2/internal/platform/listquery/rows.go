package listquery

import (
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/httpx"
)

// This file is listquery's in-memory engine: the same request contract
// and answers as the SQL engine (Spec/List/Distinct), applied to rows an
// endpoint has already built in Go. Use it for lists whose columns are
// worked out after the query (attached revisions, offer counts, lines,
// rebased figures…), which SQL cannot filter on. Every column of such a
// list then filters, sorts and exports exactly like a SQL column.

// RowColumn is one filterable/sortable column of an in-memory list.
type RowColumn[T any] struct {
	Key   string
	Label string
	Type  ColumnType
	// Get reads the column's value from a row: a string (or *string) for
	// Text; any integer/float (or pointer to one) or numeric string for
	// Number; a time.Time, *time.Time or "YYYY-MM-DD…" string for Date.
	// nil, "", a zero time and a nil pointer are blank.
	Get func(T) any
	// GetValues reads a multi-value column, such as the item lines in a
	// grouped row. A row matches when any value matches; values and exports
	// are flattened across rows.
	GetValues func(T) []any
}

// RowSpec describes an in-memory list.
type RowSpec[T any] struct {
	Columns []RowColumn[T]
	// SearchKeys are the column keys the top search box looks in; every
	// column when empty.
	SearchKeys []string
	// PageParams are the request parameters of the page's own filter bar
	// (e.g. "factory", "dates"). The loader applies them; when any is
	// present the rows are also loaded without them, so unfilteredCount
	// covers the whole list.
	PageParams      []string
	DefaultPageSize int
	MaxPageSize     int
}

// Loader builds every row of the list the caller may see. pageFilters
// false asks it to ignore the PageParams. ok false means it has already
// answered the request (e.g. 400/401).
type Loader[T any] func(c *gin.Context, pageFilters bool) (rows []T, ok bool)

func (s RowSpec[T]) spec() Spec {
	cols := make([]Column, len(s.Columns))
	for i, col := range s.Columns {
		cols[i] = Column{Key: col.Key, Type: col.Type, Label: col.Label}
	}
	return Spec{Columns: cols, DefaultPageSize: s.DefaultPageSize, MaxPageSize: s.MaxPageSize}
}

func (s RowSpec[T]) column(key string) (RowColumn[T], bool) {
	for _, col := range s.Columns {
		if col.Key == key {
			return col, true
		}
	}
	return RowColumn[T]{}, false
}

// Parse validates raw against the columns.
func (s RowSpec[T]) Parse(raw RawQuery) (Query, error) { return s.spec().Parse(raw) }

// cell is a column value normalised for comparing: text as is, numbers as
// float64, dates as YYYY-MM-DD. blank marks an empty cell.
type cell struct {
	text  string
	num   float64
	blank bool
}

func (s RowSpec[T]) cellOf(col RowColumn[T], row T) cell {
	cells := s.cellsOf(col, row)
	if len(cells) == 0 {
		return cell{blank: true}
	}
	best := cells[0]
	for _, current := range cells[1:] {
		if best.blank || (!current.blank && compareCells(col.Type, current, best) < 0) {
			best = current
		}
	}
	return best
}

func (s RowSpec[T]) cellsOf(col RowColumn[T], row T) []cell {
	if col.GetValues == nil {
		return []cell{normalise(col.Type, col.Get(row))}
	}
	values := col.GetValues(row)
	if len(values) == 0 {
		return []cell{{blank: true}}
	}
	cells := make([]cell, len(values))
	for i, value := range values {
		cells[i] = normalise(col.Type, value)
	}
	return cells
}

func normalise(t ColumnType, v any) cell {
	v = deref(v)
	switch t {
	case Number:
		f, ok := toFloat(v)
		if !ok {
			return cell{blank: true}
		}
		return cell{num: f, text: strconv.FormatFloat(f, 'f', -1, 64)}
	case Date:
		d := toDay(v)
		return cell{text: d, blank: d == ""}
	default:
		s := toText(v)
		return cell{text: s, blank: strings.TrimSpace(s) == ""}
	}
}

func deref(v any) any {
	switch p := v.(type) {
	case *string:
		if p == nil {
			return nil
		}
		return *p
	case *time.Time:
		if p == nil {
			return nil
		}
		return *p
	case *int:
		if p == nil {
			return nil
		}
		return *p
	case *int64:
		if p == nil {
			return nil
		}
		return *p
	case *uint:
		if p == nil {
			return nil
		}
		return *p
	case *float64:
		if p == nil {
			return nil
		}
		return *p
	case *bool:
		if p == nil {
			return nil
		}
		return *p
	}
	return v
}

func toFloat(v any) (float64, bool) {
	switch n := v.(type) {
	case nil:
		return 0, false
	case float64:
		return n, !math.IsNaN(n)
	case float32:
		return float64(n), true
	case int:
		return float64(n), true
	case int8:
		return float64(n), true
	case int16:
		return float64(n), true
	case int32:
		return float64(n), true
	case int64:
		return float64(n), true
	case uint:
		return float64(n), true
	case uint8:
		return float64(n), true
	case uint16:
		return float64(n), true
	case uint32:
		return float64(n), true
	case uint64:
		return float64(n), true
	case string:
		f, err := strconv.ParseFloat(strings.TrimSpace(strings.ReplaceAll(n, ",", "")), 64)
		return f, err == nil
	}
	return 0, false
}

func toDay(v any) string {
	switch d := v.(type) {
	case nil:
		return ""
	case time.Time:
		if d.IsZero() {
			return ""
		}
		return d.Format(dateLayout)
	case string:
		d = strings.TrimSpace(d)
		if len(d) >= len(dateLayout) {
			if _, err := time.Parse(dateLayout, d[:len(dateLayout)]); err == nil {
				return d[:len(dateLayout)]
			}
		}
		for _, layout := range textDateLayouts {
			if t, err := time.Parse(layout, d); err == nil {
				return t.Format(dateLayout)
			}
		}
	}
	return ""
}

// textDateLayouts are the day-first layouts date text is stored in besides
// ISO (YYYY-MM-DD…), e.g. a cost sheet's PCD date.
var textDateLayouts = []string{"02/01/2006", "02-01-2006", "02-Jan-2006", "02 Jan 2006", "2 Jan 2006", "Jan 2, 2006", "2006/01/02"}

func toText(v any) string {
	switch s := v.(type) {
	case nil:
		return ""
	case string:
		return s
	case time.Time:
		if s.IsZero() {
			return ""
		}
		return s.Format(dateLayout)
	case float64:
		return strconv.FormatFloat(s, 'f', -1, 64)
	}
	return fmt.Sprint(v)
}

// compareCells orders two non-blank cells of one column type.
func compareCells(t ColumnType, a, b cell) int {
	if t == Number {
		switch {
		case a.num < b.num:
			return -1
		case a.num > b.num:
			return 1
		}
		return 0
	}
	if t == Text {
		if c := strings.Compare(strings.ToLower(a.text), strings.ToLower(b.text)); c != 0 {
			return c
		}
	}
	return strings.Compare(a.text, b.text)
}

// matches reports whether row passes q's search and every filter except
// the one on exceptCol.
func (s RowSpec[T]) matches(row T, q Query, exceptCol string) bool {
	if q.Search != "" && !s.searchHit(row, strings.ToLower(q.Search)) {
		return false
	}
	for _, f := range q.Filters {
		if f.Col == exceptCol {
			continue
		}
		col, _ := s.column(f.Col) // validated by Parse
		hit := false
		for _, value := range s.cellsOf(col, row) {
			if filterHit(col.Type, value, f) {
				hit = true
				break
			}
		}
		if !hit {
			return false
		}
	}
	return true
}

func (s RowSpec[T]) searchHit(row T, needle string) bool {
	keys := s.SearchKeys
	if len(keys) == 0 {
		for _, col := range s.Columns {
			keys = append(keys, col.Key)
		}
	}
	for _, key := range keys {
		col, ok := s.column(key)
		if !ok {
			continue
		}
		for _, value := range s.cellsOf(col, row) {
			if strings.Contains(strings.ToLower(value.text), needle) {
				return true
			}
		}
	}
	return false
}

func filterHit(t ColumnType, c cell, f Filter) bool {
	if f.Values != nil || f.Blanks {
		hit := f.Blanks && c.blank
		if !hit && !c.blank {
			for _, v := range f.Values {
				want := normalise(t, v)
				if !want.blank && compareCells(t, c, want) == 0 && (t != Text || c.text == want.text) {
					hit = true
					break
				}
			}
		}
		if !hit {
			return false
		}
	}
	if f.Op == "" {
		return true
	}
	if c.blank {
		return false
	}
	cmp := func(v Scalar) int { return compareCells(t, c, normalise(t, string(v))) }
	switch f.Op {
	case "gt":
		return cmp(f.Value) > 0
	case "gte":
		return cmp(f.Value) >= 0
	case "lt":
		return cmp(f.Value) < 0
	case "lte":
		return cmp(f.Value) <= 0
	case "eq":
		return cmp(f.Value) == 0
	case "between":
		return (f.From == "" || cmp(f.From) >= 0) && (f.To == "" || cmp(f.To) <= 0)
	}
	return true
}

// FilterRows keeps the rows matching q (search and every filter), sorted
// as q asks — blanks last either way — or in rows' own order without a
// sort.
func (s RowSpec[T]) FilterRows(rows []T, q Query) []T {
	out := make([]T, 0, len(rows))
	for _, row := range rows {
		if s.matches(row, q, "") {
			out = append(out, row)
		}
	}
	if q.Sort != "" {
		col, _ := s.column(q.Sort)
		cells := make(map[int]cell, len(out))
		idx := make([]int, len(out))
		for i := range out {
			idx[i] = i
			cells[i] = s.cellOf(col, out[i])
		}
		sort.SliceStable(idx, func(a, b int) bool {
			ca, cb := cells[idx[a]], cells[idx[b]]
			if ca.blank != cb.blank {
				return cb.blank
			}
			if ca.blank {
				return false
			}
			c := compareCells(col.Type, ca, cb)
			if q.Desc {
				return c > 0
			}
			return c < 0
		})
		sorted := make([]T, len(out))
		for i, j := range idx {
			sorted[i] = out[j]
		}
		out = sorted
	}
	return out
}

// PageRows answers one page of the rows matching q. unfiltered is the
// list's size before any filter.
func (s RowSpec[T]) PageRows(rows []T, q Query, unfiltered int) Page[T] {
	matched := s.FilterRows(rows, q)
	out := Page[T]{
		Page: q.Page, PageSize: q.PageSize,
		TotalCount: int64(len(matched)), UnfilteredCount: int64(unfiltered),
		Filtered: q.Active() || unfiltered != len(rows),
	}
	last := max((len(matched)+q.PageSize-1)/q.PageSize, 1)
	out.Page = min(out.Page, last)
	start := min((out.Page-1)*q.PageSize, len(matched))
	end := min(start+q.PageSize, len(matched))
	out.Items = append([]T{}, matched[start:end]...)
	return out
}

// DistinctRows is Distinct for in-memory rows.
func (s RowSpec[T]) DistinctRows(rows []T, q Query, column, valueSearch string, limit int) (Values, error) {
	col, ok := s.column(column)
	if !ok {
		return Values{}, badQuery("no column %q", column)
	}
	if limit <= 0 {
		limit = defaultDistinctMax
	}
	limit = min(limit, maxDistinctLimit)
	needle := strings.ToLower(strings.TrimSpace(valueSearch))

	type entry struct {
		c cell
		n int64
	}
	byKey := map[string]*entry{}
	var blanks int64
	for _, row := range rows {
		if !s.matches(row, q, col.Key) {
			continue
		}
		for _, c := range s.cellsOf(col, row) {
			if c.blank {
				blanks++
				continue
			}
			if needle != "" && !strings.Contains(strings.ToLower(c.text), needle) {
				continue
			}
			if e, ok := byKey[c.text]; ok {
				e.n++
			} else {
				byKey[c.text] = &entry{c: c, n: 1}
			}
		}
	}
	entries := make([]*entry, 0, len(byKey))
	for _, e := range byKey {
		entries = append(entries, e)
	}
	sort.Slice(entries, func(a, b int) bool { return compareCells(col.Type, entries[a].c, entries[b].c) < 0 })

	out := Values{Column: col.Key, Type: col.Type.String(), Values: []ValueCount{}}
	for i, e := range entries {
		if i == limit {
			out.Truncated = true
			break
		}
		out.Values = append(out.Values, ValueCount{Value: e.c.text, Count: e.n})
	}
	if blanks > 0 && (needle == "" || strings.Contains("(blanks)", needle)) {
		out.Values = append(out.Values, ValueCount{Value: "", Count: blanks, Blank: true})
	}
	return out, nil
}

// exportValues lays the matched rows out for WriteXLSX.
func (s RowSpec[T]) exportValues(rows []T, cols []RowColumn[T]) [][]any {
	out := make([][]any, 0, min(len(rows), maxExportRows))
	for i, row := range rows {
		if i == maxExportRows {
			break
		}
		vals := make([]any, len(cols))
		for j, col := range cols {
			if col.GetValues != nil {
				values := s.cellsOf(col, row)
				text := make([]string, 0, len(values))
				for _, value := range values {
					if !value.blank {
						text = append(text, value.text)
					}
				}
				if len(text) > 0 {
					vals[j] = strings.Join(text, ", ")
				}
				continue
			}
			c := s.cellOf(col, row)
			switch {
			case c.blank:
				vals[j] = nil
			case col.Type == Number:
				vals[j] = c.num
			default:
				vals[j] = c.text
			}
		}
		out = append(out, vals)
	}
	return out
}

func (s RowSpec[T]) exportColumns(raw string) ([]RowColumn[T], []Column, error) {
	keys := []string{}
	for _, key := range strings.Split(raw, ",") {
		if key = strings.TrimSpace(key); key != "" {
			keys = append(keys, key)
		}
	}
	if len(keys) == 0 {
		for _, col := range s.Columns {
			keys = append(keys, col.Key)
		}
	}
	rowCols := make([]RowColumn[T], 0, len(keys))
	cols := make([]Column, 0, len(keys))
	for _, key := range keys {
		col, ok := s.column(key)
		if !ok {
			return nil, nil, badQuery("cannot export column %q", key)
		}
		rowCols = append(rowCols, col)
		label := col.Label
		if label == "" {
			label = col.Key
		}
		cols = append(cols, Column{Key: col.Key, Type: col.Type, Label: label})
	}
	return rowCols, cols, nil
}

// load runs the loader, and once more without the page's own filter bar
// when one is in use, to count the whole list.
func (s RowSpec[T]) load(c *gin.Context, load Loader[T]) (rows []T, unfiltered int, ok bool) {
	rows, ok = load(c, true)
	if !ok {
		return nil, 0, false
	}
	unfiltered = len(rows)
	for _, p := range s.PageParams {
		if strings.TrimSpace(c.Query(p)) == "" {
			continue
		}
		all, ok := load(c, false)
		if !ok {
			return nil, 0, false
		}
		unfiltered = len(all)
		break
	}
	return rows, unfiltered, true
}

// RowHandlers returns the three handlers of an in-memory list — the page,
// a column's value list and the .xlsx export (name is the file/sheet
// name) — to mount at <path>, <path>/values and <path>/export.
func RowHandlers[T any](s RowSpec[T], name string, load Loader[T]) (list, values, export gin.HandlerFunc) {
	list = func(c *gin.Context) {
		q, err := s.Parse(rawQuery(c))
		if err != nil {
			Fail(c, err)
			return
		}
		rows, unfiltered, ok := s.load(c, load)
		if !ok {
			return
		}
		httpx.OK(c, s.PageRows(rows, q, unfiltered))
	}
	values = func(c *gin.Context) {
		q, err := s.Parse(rawQuery(c))
		if err != nil {
			Fail(c, err)
			return
		}
		limit := 0
		if raw := c.Query("limit"); raw != "" {
			if limit, err = strconv.Atoi(raw); err != nil || limit < 1 {
				Fail(c, badQuery("limit must be a positive integer"))
				return
			}
		}
		rows, ok := load(c, true)
		if !ok {
			return
		}
		vals, err := s.DistinctRows(rows, q, c.Query("column"), c.Query("valueSearch"), limit)
		if err != nil {
			Fail(c, err)
			return
		}
		httpx.OK(c, vals)
	}
	export = func(c *gin.Context) {
		q, err := s.Parse(rawQuery(c))
		if err != nil {
			Fail(c, err)
			return
		}
		rowCols, cols, err := s.exportColumns(c.Query("columns"))
		if err != nil {
			Fail(c, err)
			return
		}
		rows, ok := load(c, true)
		if !ok {
			return
		}
		writeExport(c, name, cols, s.exportValues(s.FilterRows(rows, q), rowCols))
	}
	return list, values, export
}

// Mount registers an in-memory list's three routes on group: GET path,
// path+"/values" and path+"/export", each behind middleware (e.g. a
// permission gate).
func Mount[T any](group gin.IRoutes, path string, s RowSpec[T], name string, load Loader[T], middleware ...gin.HandlerFunc) {
	list, values, export := RowHandlers(s, name, load)
	group.GET(path, append(middleware, list)...)
	group.GET(path+"/values", append(middleware, values)...)
	group.GET(path+"/export", append(middleware, export)...)
}

func rawQuery(c *gin.Context) RawQuery {
	return RawQuery{
		Page:     c.Query("page"),
		PageSize: c.Query("pageSize"),
		Search:   c.Query("search"),
		Sort:     c.Query("sort"),
		Order:    c.Query("order"),
		Filters:  c.Query("filters"),
	}
}

// writeExport answers an .xlsx download of rows under cols' headers.
func writeExport(c *gin.Context, name string, cols []Column, rows [][]any) {
	file, err := WriteXLSX(name, cols, rows)
	if err != nil {
		Fail(c, err)
		return
	}
	defer file.Close()
	filename := fmt.Sprintf("%s %s.xlsx", name, time.Now().Format(dateLayout))
	c.Header("Content-Disposition", fmt.Sprintf(`attachment; filename=%q`, filename))
	c.Header("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	c.Status(http.StatusOK)
	if err := file.Write(c.Writer); err != nil {
		slog.Error("list export write failed", "err", err, "path", c.Request.URL.Path)
	}
}
