package listquery

import (
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/xuri/excelize/v2"

	"backend2/internal/platform/httpx"
)

// ParseRequest reads the standard list parameters (see the package doc)
// from the request and validates them against s.
func (s Spec) ParseRequest(c *gin.Context) (Query, error) {
	return s.Parse(rawQuery(c))
}

// Fail answers err from Parse/List/Distinct: 400 for a bad query, 500
// (logged) otherwise.
func Fail(c *gin.Context, err error) {
	if errors.Is(err, ErrBadQuery) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_list_query", err.Error())
		return
	}
	slog.Error("list query failed", "err", err, "path", c.Request.URL.Path)
	httpx.Fail(c, http.StatusInternalServerError, "internal_error", "something went wrong")
}

// HandleList answers GET <list>?page=&pageSize=&search=&sort=&order=&filters=
// with a Page[T]. Callers check auth first and build base from the caller's
// scope.
func HandleList[T any](c *gin.Context, s Spec, base Base) {
	q, err := s.ParseRequest(c)
	if err != nil {
		Fail(c, err)
		return
	}
	page, err := List[T](base, s, q)
	if err != nil {
		Fail(c, err)
		return
	}
	httpx.OK(c, page)
}

// HandleDistinct answers GET <list>/values?column=&valueSearch=&limit= plus
// the list parameters, with the column's cascading value list (Values).
func HandleDistinct(c *gin.Context, s Spec, base Base) {
	q, err := s.ParseRequest(c)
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
	values, err := Distinct(base, s, q, c.Query("column"), c.Query("valueSearch"), limit)
	if err != nil {
		Fail(c, err)
		return
	}
	httpx.OK(c, values)
}

// HandleExport answers GET <list>/export?columns=key1,key2 plus the list
// parameters with an .xlsx of every filtered row, in the requested sort,
// paging ignored. columns picks and orders the exported columns (the
// table's visible ones); all of s.Columns when omitted. name is the file
// and sheet name, e.g. "Supplier List".
func HandleExport(c *gin.Context, s Spec, base Base, name string) {
	q, err := s.ParseRequest(c)
	if err != nil {
		Fail(c, err)
		return
	}
	cols, err := s.exportColumns(c.Query("columns"))
	if err != nil {
		Fail(c, err)
		return
	}
	rows, err := ExportRows(base, s, q, cols)
	if err != nil {
		Fail(c, err)
		return
	}
	writeExport(c, name, cols, rows)
}

func (s Spec) exportColumns(raw string) ([]Column, error) {
	if strings.TrimSpace(raw) == "" {
		return s.Columns, nil
	}
	var cols []Column
	for _, key := range strings.Split(raw, ",") {
		key = strings.TrimSpace(key)
		if key == "" {
			continue
		}
		col, ok := s.column(key)
		if !ok {
			return nil, badQuery("cannot export column %q", key)
		}
		cols = append(cols, col)
	}
	if len(cols) == 0 {
		return nil, badQuery("columns names no column")
	}
	return cols, nil
}

// ExportRows reads cols of every row matching q, sorted as q asks, at most
// 50,000 rows. Each row holds one value per column, in cols order.
func ExportRows(base Base, s Spec, q Query, cols []Column) ([][]any, error) {
	selects := make([]string, len(cols))
	for i, col := range cols {
		selects[i] = col.Expr + " AS lq_c" + strconv.Itoa(i)
	}
	rows, err := s.Order(s.Apply(base(), q, ""), q).
		Select(strings.Join(selects, ", ")).
		Limit(maxExportRows).Rows()
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out [][]any
	for rows.Next() {
		vals := make([]any, len(cols))
		ptrs := make([]any, len(cols))
		for i := range vals {
			ptrs[i] = &vals[i]
		}
		if err := rows.Scan(ptrs...); err != nil {
			return nil, err
		}
		out = append(out, vals)
	}
	return out, rows.Err()
}

// WriteXLSX lays rows out under a bold header row of the columns' labels.
// Numbers stay numbers and dates stay dates, so the sheet sorts and sums
// in Excel.
func WriteXLSX(name string, cols []Column, rows [][]any) (*excelize.File, error) {
	f := excelize.NewFile()
	sheet := sanitizeSheetName(name)
	if err := f.SetSheetName(f.GetSheetName(0), sheet); err != nil {
		return nil, err
	}
	bold, err := f.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true}})
	if err != nil {
		return nil, err
	}
	// An explicit format, not built-in 14: 14 follows the viewer's locale
	// (2026/10/20, 20-10-2026, ...) and its width with it.
	dateFmt := exportDateFormat
	dateStyle, err := f.NewStyle(&excelize.Style{CustomNumFmt: &dateFmt})
	if err != nil {
		return nil, err
	}

	header := make([]any, len(cols))
	for i, col := range cols {
		header[i] = col.label()
	}
	if err := f.SetSheetRow(sheet, "A1", &header); err != nil {
		return nil, err
	}
	if last, err := excelize.CoordinatesToCellName(len(cols), 1); err == nil {
		_ = f.SetCellStyle(sheet, "A1", last, bold)
	}

	for r, row := range rows {
		cells := make([]any, len(cols))
		for i, col := range cols {
			cells[i] = exportCell(col, row[i])
		}
		cell, _ := excelize.CoordinatesToCellName(1, r+2)
		if err := f.SetSheetRow(sheet, cell, &cells); err != nil {
			return nil, err
		}
	}
	for i, col := range cols {
		if col.Type != Date || len(rows) == 0 {
			continue
		}
		top, _ := excelize.CoordinatesToCellName(i+1, 2)
		bottom, _ := excelize.CoordinatesToCellName(i+1, len(rows)+1)
		_ = f.SetCellStyle(sheet, top, bottom, dateStyle)
	}
	// Excel's default column (8.43 chars) is narrower than a date, which
	// then shows as ########, and cuts off longer text — size each column
	// to its widest cell instead.
	for i, col := range cols {
		name, _ := excelize.ColumnNumberToName(i + 1)
		_ = f.SetColWidth(sheet, name, name, exportColWidth(col, rows, i))
	}
	_ = f.AutoFilter(sheet, "A1:"+mustCell(len(cols), max(len(rows)+1, 1)), nil)
	return f, nil
}

// exportDateFormat is how date cells display: "20 Oct 2026".
const exportDateFormat = "dd mmm yyyy"

const (
	minExportColWidth = 8
	maxExportColWidth = 60
	// Room for the header's autofilter arrow.
	filterArrowWidth = 3
)

// exportColWidth is column i's width in characters: its widest value or
// its header plus the filter arrow, within [minExportColWidth,
// maxExportColWidth].
func exportColWidth(col Column, rows [][]any, i int) float64 {
	width := utf8.RuneCountInString(col.label()) + filterArrowWidth
	for _, row := range rows {
		var n int
		switch v := exportCell(col, row[i]).(type) {
		case time.Time:
			n = len("20 Oct 2026")
		case float64:
			n = len(strconv.FormatFloat(v, 'f', -1, 64))
		case nil:
		default:
			n = utf8.RuneCountInString(fmt.Sprint(v))
		}
		width = max(width, n+1)
	}
	return float64(min(max(width, minExportColWidth), maxExportColWidth))
}

func mustCell(col, row int) string {
	cell, _ := excelize.CoordinatesToCellName(col, row)
	return cell
}

// exportCell converts a scanned value to what the sheet should hold.
func exportCell(col Column, raw any) any {
	if b, ok := raw.([]byte); ok {
		raw = string(b)
	}
	switch col.Type {
	case Number:
		switch v := raw.(type) {
		case string:
			if n, err := strconv.ParseFloat(v, 64); err == nil {
				return n
			}
		}
		return raw
	case Date:
		switch v := raw.(type) {
		case time.Time:
			return time.Date(v.Year(), v.Month(), v.Day(), 0, 0, 0, 0, time.UTC)
		case string:
			if len(v) >= len(dateLayout) {
				if d, err := time.Parse(dateLayout, v[:len(dateLayout)]); err == nil {
					return d
				}
			}
		}
		return raw
	default:
		if raw == nil {
			return ""
		}
		return raw
	}
}

// sanitizeSheetName makes name a legal Excel sheet name: no []:*?/\ and
// at most 31 characters.
func sanitizeSheetName(name string) string {
	name = strings.Map(func(r rune) rune {
		if strings.ContainsRune(`[]:*?/\`, r) {
			return '-'
		}
		return r
	}, strings.TrimSpace(name))
	if name == "" {
		name = "Sheet1"
	}
	if r := []rune(name); len(r) > 31 {
		name = string(r[:31])
	}
	return name
}
