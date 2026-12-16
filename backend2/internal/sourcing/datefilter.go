package sourcing

import (
	"errors"
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"
)

// datefilter.go is the Procurement Dashboard's date filter, the server half
// of its Excel-style date AutoFilter. The page resolves whatever the user
// picked (ticked days in the Year > Month > Day tree, or a rule such as
// "This Month" or "Before 10 Nov") to the days that exist in the data, and
// sends them as one query parameter:
//
//	dates=2026-11-10,2026-11-12~2026-11-20,blank
//
// Each token is one day (YYYY-MM-DD), an inclusive run of days
// (YYYY-MM-DD~YYYY-MM-DD), "blank" for records with no date, or "none" alone
// for a filter that keeps nothing (a custom rule whose two conditions can't
// both hold). Days are calendar days in the server's time zone. An absent
// parameter means no date filter.

// maxDateTokens caps a dates parameter; the page squeezes runs of days into
// ranges, so a real selection stays far below it.
const maxDateTokens = 1000

// DayRange is an inclusive run of calendar days, each at local midnight.
type DayRange struct {
	From, To time.Time
}

// DateSelection is a parsed dates parameter: the days kept, and whether a
// record with no date is kept too.
type DateSelection struct {
	Ranges []DayRange
	Blank  bool
}

// ErrInvalidDates is a dates parameter that isn't a list of days, ranges or
// "blank".
var ErrInvalidDates = errors.New("dates must be comma-separated days (YYYY-MM-DD), ranges (YYYY-MM-DD~YYYY-MM-DD), blank or none")

// ParseDates reads a dates parameter; nil (and no error) when it is empty,
// which means no date filter.
func ParseDates(raw string) (*DateSelection, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return nil, nil
	}
	parts := strings.Split(raw, ",")
	if len(parts) > maxDateTokens {
		return nil, fmt.Errorf("%w: at most %d entries", ErrInvalidDates, maxDateTokens)
	}
	sel := &DateSelection{}
	sawNone := false
	for _, part := range parts {
		part = strings.TrimSpace(part)
		switch {
		case part == "":
			continue
		case strings.EqualFold(part, "blank"):
			sel.Blank = true
			continue
		case strings.EqualFold(part, "none"):
			sawNone = true
			continue
		}
		from, to, isRange := strings.Cut(part, "~")
		if !isRange {
			to = from
		}
		a, errA := time.ParseInLocation(time.DateOnly, strings.TrimSpace(from), time.Local)
		b, errB := time.ParseInLocation(time.DateOnly, strings.TrimSpace(to), time.Local)
		if errA != nil || errB != nil || b.Before(a) {
			return nil, ErrInvalidDates
		}
		sel.Ranges = append(sel.Ranges, DayRange{From: a, To: b})
	}
	if len(sel.Ranges) == 0 && !sel.Blank && !sawNone {
		return nil, ErrInvalidDates
	}
	sort.Slice(sel.Ranges, func(i, j int) bool { return sel.Ranges[i].From.Before(sel.Ranges[j].From) })
	return sel, nil
}

// localDay is LocalDay.
func localDay(t time.Time) time.Time {
	t = t.In(time.Local)
	return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.Local)
}

// pcdLayouts are the date formats cost sheets' PCD dates arrive in.
var pcdLayouts = []string{time.DateOnly, "02/01/2006", "02-01-2006", time.RFC3339, "2006-01-02T15:04:05"}

// ParsePCD is a cost sheet's PCD date (free text in one of pcdLayouts) as a
// calendar day at midnight in loc; false when it is empty or not a date.
func ParsePCD(raw string, loc *time.Location) (time.Time, bool) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return time.Time{}, false
	}
	for _, layout := range pcdLayouts {
		if v, err := time.ParseInLocation(layout, raw, loc); err == nil {
			return time.Date(v.Year(), v.Month(), v.Day(), 0, 0, 0, 0, loc), true
		}
	}
	return time.Time{}, false
}

// MatchDay is whether day t is one of the selected days.
func (s *DateSelection) MatchDay(t time.Time) bool {
	d := localDay(t)
	for _, r := range s.Ranges {
		if !d.Before(r.From) && !d.After(r.To) {
			return true
		}
	}
	return false
}

// MatchPCD is whether a PCD date is selected: its day, or "blank" when it
// is empty or not a date.
func (s *DateSelection) MatchPCD(raw string) bool {
	d, ok := ParsePCD(raw, time.Local)
	if !ok {
		return s.Blank
	}
	return s.MatchDay(d)
}

// MatchAny is whether a record with these dates is selected: one of them is
// on a selected day, or "blank" when it has none.
func (s *DateSelection) MatchAny(ts ...*time.Time) bool {
	has := false
	for _, t := range ts {
		if t == nil || t.IsZero() {
			continue
		}
		has = true
		if s.MatchDay(*t) {
			return true
		}
	}
	return !has && s.Blank
}

// SQL is the WHERE clause keeping rows where one of the timestamp columns
// cols is on a selected day, or (with "blank") where all of them are NULL.
func (s *DateSelection) SQL(cols ...string) (string, []any) {
	var parts []string
	var args []any
	for _, col := range cols {
		for _, r := range s.Ranges {
			parts = append(parts, fmt.Sprintf("(%s >= ? AND %s < ?)", col, col))
			args = append(args, r.From, r.To.AddDate(0, 0, 1))
		}
	}
	if s.Blank && len(cols) > 0 {
		nulls := make([]string, len(cols))
		for i, col := range cols {
			nulls[i] = col + " IS NULL"
		}
		parts = append(parts, "("+strings.Join(nulls, " AND ")+")")
	}
	if len(parts) == 0 {
		return "1 = 0", nil
	}
	return "(" + strings.Join(parts, " OR ") + ")", args
}

// Apply narrows q with SQL(cols...); a nil selection leaves q as it is.
func (s *DateSelection) Apply(q *gorm.DB, cols ...string) *gorm.DB {
	if s == nil {
		return q
	}
	clause, args := s.SQL(cols...)
	return q.Where(clause, args...)
}

// pcdItemIDs is the lines of q (a query built on lines(), so i and cs are
// joined) whose PCD date sel keeps. PCD dates are free text in several
// formats, so they are matched here rather than in SQL.
func pcdItemIDs(q *gorm.DB, sel *DateSelection) ([]uint, error) {
	var rows []struct {
		ItemID  uint
		PcdDate string
	}
	if err := q.Select("i.id AS item_id, COALESCE(cs.pcddate, '') AS pcd_date").Scan(&rows).Error; err != nil {
		return nil, err
	}
	ids := []uint{}
	for _, r := range rows {
		if sel.MatchPCD(r.PcdDate) {
			ids = append(ids, r.ItemID)
		}
	}
	return ids, nil
}

// keepIDs narrows q to i.id in ids (nothing when ids is empty).
func keepIDs(q *gorm.DB, col string, ids []uint) *gorm.DB {
	if len(ids) == 0 {
		return q.Where("1 = 0")
	}
	return q.Where(col+" IN ?", ids)
}

// LocalDay is t's calendar day in the server's time zone, at midnight.
func LocalDay(t time.Time) time.Time { return localDay(t) }

// OpenLine is a line not yet out to bid: in the USN Pool (Grouped false) or
// in an open item group (Grouped true).
type OpenLine struct {
	ItemID uint
	// Category is the material category the line counts under; a
	// revision_new line counts under the category it revises.
	Category string
	PcdDate  string // raw cost-sheet text, "" when none
	Grouped  bool
}

// openLineColumns selects an OpenLine (without Grouped) from a lines() query.
const openLineColumns = `i.id AS item_id,
	CASE WHEN i.category = 'revision_new'
		THEN COALESCE(NULLIF(i.extra->>'revisionCategory', ''), 'other')
		ELSE i.category END AS category,
	COALESCE(cs.pcddate, '') AS pcd_date`

// OpenLines is every line the USN Pool or an open group holds, narrowed to
// factory (empty: every factory): the USNs the Procurement Dashboard counts
// as not yet out to bid, and the PCD dates its date filter lists for them.
//
// buyers keeps only lines of those buyers (a partial user); nil: any.
func OpenLines(db *gorm.DB, factory string, buyers *[]uint) ([]OpenLine, error) {
	factory = strings.TrimSpace(factory)
	var pool []OpenLine
	if err := poolQuery(db, Filter{Factory: factory, Buyers: buyers}).
		Select(openLineColumns).Scan(&pool).Error; err != nil {
		return nil, err
	}
	grouped := restrictLineBuyers(openGroupLines(db), buyers)
	if factory != "" {
		grouped = grouped.Where("ob.factory = ?", factory)
	}
	var inGroups []OpenLine
	if err := grouped.Select(openLineColumns).Scan(&inGroups).Error; err != nil {
		return nil, err
	}
	for i := range inGroups {
		inGroups[i].Grouped = true
	}
	return append(pool, inGroups...), nil
}

// QuotationDates is the dates kind's list filters its rows on (see
// ListQuotations): each bid's completion and, on the Approved list, its
// approval; narrowed to factory.
func QuotationDates(db *gorm.DB, kind QuotationListKind, factory string) ([]time.Time, error) {
	var rows []struct {
		EndAt      *time.Time
		ApprovedAt *time.Time
	}
	if err := EventFactory(listEvents(db, kind), "e.id", factory).
		Select("e.end_at AS end_at, q.approved_at AS approved_at").Scan(&rows).Error; err != nil {
		return nil, err
	}
	var out []time.Time
	for _, r := range rows {
		if r.EndAt != nil {
			out = append(out, *r.EndAt)
		}
		if kind == ApprovedQuotations && r.ApprovedAt != nil {
			out = append(out, *r.ApprovedAt)
		}
	}
	return out, nil
}
