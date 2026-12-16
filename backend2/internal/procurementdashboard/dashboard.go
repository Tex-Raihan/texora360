// Package procurementdashboard builds the Procurement Dashboard from the
// existing sourcing, item-group and bidding records.
package procurementdashboard

import (
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/sourcing"
	"backend2/models"
)

// Stats are the dashboard's stat cards.
type Stats struct {
	// TotalOpenUSN is the USNs not put in a group yet: the USN Pool.
	TotalOpenUSN int64 `json:"totalOpenUsn"`
	// DueForBidding is the open item groups (grouped, not yet on a bidding
	// event): the Item Groups tab.
	DueForBidding int64 `json:"dueForBidding"`
	// Accumulating is the USNs Sourcing has added to those open groups.
	Accumulating int64 `json:"accumulating"`
	// ActiveBids is the live bidding events.
	ActiveBids int64 `json:"activeBids"`
	// BiddingDueSoon is the live, unpaused bidding events ending within 24h.
	BiddingDueSoon int64 `json:"biddingDueSoon"`
	// QuotesReceived is one per supplier per live bidding event it offered on.
	QuotesReceived int64 `json:"quotesReceived"`
	// Critical is the pool and open-group USNs whose PCD date has passed.
	Critical int64 `json:"critical"`
}

// CategoryTimeline is one material category of the Procurement Timeline.
type CategoryTimeline struct {
	Category string `json:"category"`
	Label    string `json:"label"`
	// TotalUSN is the category's USNs not put in a group yet (USN Pool).
	TotalUSN int64 `json:"totalUsn"`
	// Due is the category's USNs in an open group: grouped, but not yet
	// launched, scheduled or saved as a draft bid.
	Due int64 `json:"due"`
	// Critical is the category's pool and open-group USNs whose PCD date
	// has passed; CriticalDue is how many of them are in an open group.
	Critical    int64 `json:"critical"`
	CriticalDue int64 `json:"criticalDue"`
}

type UpcomingRelease struct {
	EventID    uint      `json:"eventId"`
	EventCode  string    `json:"eventCode"`
	ReleaseAt  time.Time `json:"releaseAt"`
	Category   string    `json:"category"`
	GroupCount int       `json:"groupCount"`
	USNCount   int       `json:"usnCount"`
	TotalValue float64   `json:"totalValue"`
	Currency   string    `json:"currency"`
	Status     string    `json:"status"`
}

// ConsolidationOpportunity is one row of the Group Item Summary (the
// Consolidation Opportunities table): an item — category and item name,
// any source or supplier (sourcing.SameItem) — with USNs still in the pool
// and, all told, at least two USNs in the pool and open groups.
type ConsolidationOpportunity struct {
	Category    string `json:"category"`
	ItemName    string `json:"itemName"`
	Description string `json:"description"`
	// Supplier is the nominated supplier every pool USN of the row shares,
	// if they all share one; empty otherwise.
	Supplier string `json:"supplier"`
	// USNCount is the item's USNs still in the pool (= PoolCount), TotalQty
	// and Unit their quantity; GroupedCount is the USNs of the item already
	// in an open group, not counted in either.
	USNCount     int     `json:"usnCount"`
	PoolCount    int     `json:"poolCount"`
	GroupedCount int     `json:"groupedCount"`
	TotalQty     float64 `json:"totalQty"`
	Unit         string  `json:"unit"`
	MatchPercent int     `json:"matchPercent"`
	// GroupID and GroupCode are the item's open group — the non-nominated
	// one if there is one (anything of the item may join it), else the one
	// holding the most USNs — and GroupCount how many open groups the item
	// has. The row's "View Group" opens GroupID.
	GroupID    uint   `json:"groupId,omitempty"`
	GroupCode  string `json:"groupCode,omitempty"`
	GroupCount int    `json:"groupCount"`
}

// DateOptions is every calendar day the dashboard's data holds, for its
// Excel-style date filter to list (Year > Month > Day): the PCD dates of the
// lines it counts and lists, and the start, end and approval dates of the
// bids it lists. It follows the Factory filter but not the date filter
// itself, as Excel lists a column's values under the other columns'
// filters. HasBlanks is whether some line has no (or no readable) PCD date.
type DateOptions struct {
	Dates     []string `json:"dates"` // YYYY-MM-DD, oldest first
	HasBlanks bool     `json:"hasBlanks"`
}

type Dashboard struct {
	Stats                      Stats                      `json:"stats"`
	Timeline                   []CategoryTimeline         `json:"timeline"`
	UpcomingReleases           []UpcomingRelease          `json:"upcomingReleases"`
	ConsolidationOpportunities []ConsolidationOpportunity `json:"consolidationOpportunities"`
	DateOptions                DateOptions                `json:"dateOptions"`
}

// Options are the dashboard's header filters. Factory and Dates narrow every
// part of it; Search narrows the upcoming releases and the consolidation
// opportunities (the stat cards and the timeline are counts, and the tabs
// search on their own endpoints).
type Options struct {
	Factory string
	Search  string
	Dates   *sourcing.DateSelection
	// Buyers narrows the USN and group figures to a partial user's buyers
	// (rbac access groups); nil: every buyer.
	Buyers *[]uint
}

// dateSet collects DateOptions.
type dateSet struct {
	days   map[string]bool
	blanks bool
}

func (s *dateSet) addTime(t time.Time) {
	if !t.IsZero() {
		s.days[sourcing.LocalDay(t).Format(time.DateOnly)] = true
	}
}

func (s *dateSet) addPCD(raw string) {
	if d, ok := sourcing.ParsePCD(raw, time.Local); ok {
		s.days[d.Format(time.DateOnly)] = true
	} else {
		s.blanks = true
	}
}

func (s *dateSet) options() DateOptions {
	out := DateOptions{Dates: make([]string, 0, len(s.days)), HasBlanks: s.blanks}
	for d := range s.days {
		out.Dates = append(out.Dates, d)
	}
	sort.Strings(out.Dates)
	return out
}

// Build returns one consistent snapshot for the Procurement Dashboard.
// The dashboard is company-wide, like the existing USN Pool and Item Groups,
// narrowed by opts.
func Build(db *gorm.DB, now time.Time, opts Options) (Dashboard, error) {
	out := Dashboard{
		Timeline:                   make([]CategoryTimeline, 0, 5),
		UpcomingReleases:           []UpcomingRelease{},
		ConsolidationOpportunities: []ConsolidationOpportunity{},
		DateOptions:                DateOptions{Dates: []string{}},
	}
	if db == nil {
		return out, fmt.Errorf("procurement dashboard: database is nil")
	}
	opts.Factory = strings.TrimSpace(opts.Factory)
	dates := dateSet{days: map[string]bool{}}

	// The USN cards and the timeline count the lines not yet out to bid:
	// the USN Pool's (not grouped yet) and the open groups' (grouped, but
	// not yet launched, scheduled or saved as a draft bid). A line on a
	// bidding event, of any status, is the bid cards' business instead.
	lines, err := sourcing.OpenLines(db, opts.Factory, opts.Buyers)
	if err != nil {
		return out, err
	}

	categoryIndex := map[string]int{}
	for _, category := range []CategoryTimeline{
		{Category: "fabric", Label: "Fabric"},
		{Category: "trim", Label: "Stitching Trims"},
		{Category: "packing", Label: "Packing Trims"},
		{Category: "mis", Label: "Accessories"},
		{Category: "other", Label: "Others"},
	} {
		categoryIndex[category.Category] = len(out.Timeline)
		out.Timeline = append(out.Timeline, category)
	}

	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	for _, line := range lines {
		dates.addPCD(line.PcdDate)
		if opts.Dates != nil && !opts.Dates.MatchPCD(line.PcdDate) {
			continue
		}
		idx, ok := categoryIndex[strings.ToLower(strings.TrimSpace(line.Category))]
		if !ok {
			idx = categoryIndex["other"]
		}
		category := &out.Timeline[idx]
		if line.Grouped {
			out.Stats.Accumulating++
			category.Due++
		} else {
			out.Stats.TotalOpenUSN++
			category.TotalUSN++
		}
		if pcd, ok := parsePCD(line.PcdDate, now.Location()); ok && pcd.Before(today) {
			out.Stats.Critical++
			category.Critical++
			if line.Grouped {
				category.CriticalDue++
			}
		}
	}

	// Due for Bidding counts the open groups, as the Item Groups tab lists
	// them under the same filters.
	groups, err := sourcing.GroupFilter(db, opts.Factory, opts.Dates)
	if err != nil {
		return out, err
	}
	if opts.Buyers != nil {
		groups = sourcing.RestrictGroupsToBuyers(db, groups, *opts.Buyers)
	}
	if err := groups.Count(&out.Stats.DueForBidding).Error; err != nil {
		return out, err
	}

	// The bid cards count the live bids the filters keep: holding a line of
	// the factory, and starting or ending on a selected day.
	events := func() *gorm.DB {
		q := sourcing.EventFactory(db.Model(&models.BiddingEvent{}), "bidding_events.id", opts.Factory)
		return opts.Dates.Apply(q, "bidding_events.start_at", "bidding_events.end_at")
	}
	if err := events().Where("status = ?", models.BiddingStatusLive).
		Count(&out.Stats.ActiveBids).Error; err != nil {
		return out, err
	}
	soon := now.Add(24 * time.Hour)
	if err := events().
		Where("status = ? AND paused_at IS NULL AND end_at > ? AND end_at <= ?", models.BiddingStatusLive, now, soon).
		Count(&out.Stats.BiddingDueSoon).Error; err != nil {
		return out, err
	}
	// One quote per supplier per live bid.
	quotes := db.Table("bidding_offers AS bo").
		Select("DISTINCT bo.bidding_event_id, bo.supplier_id").
		Where("bo.deleted_at IS NULL AND bo.bidding_event_id IN (?)",
			events().Where("status = ?", models.BiddingStatusLive).Select("bidding_events.id"))
	if err := db.Table("(?) AS quotes", quotes).Count(&out.Stats.QuotesReceived).Error; err != nil {
		return out, err
	}

	if err := loadUpcomingReleases(db, now, opts, &out); err != nil {
		return out, err
	}
	if err := loadConsolidationOpportunities(db, opts, &out); err != nil {
		return out, err
	}
	if err := collectBidDates(db, opts.Factory, &dates); err != nil {
		return out, err
	}
	out.DateOptions = dates.options()
	return out, nil
}

// collectBidDates adds to s the dates of the bids the dashboard lists (the
// USN Pool's and open groups' PCD dates are added while counting them):
// live and scheduled bids' start and end, and the Pending Approvals and
// Awarded lists' completion and approval dates; narrowed to factory, not to
// the date filter.
func collectBidDates(db *gorm.DB, factory string, s *dateSet) error {
	var bids []struct {
		StartAt *time.Time
		EndAt   *time.Time
	}
	if err := sourcing.EventFactory(db.Model(&models.BiddingEvent{}), "bidding_events.id", factory).
		Where("status IN ?", []string{models.BiddingStatusLive, models.BiddingStatusScheduled}).
		Select("start_at, end_at").Scan(&bids).Error; err != nil {
		return err
	}
	for _, b := range bids {
		if b.StartAt != nil {
			s.addTime(*b.StartAt)
		}
		if b.EndAt != nil {
			s.addTime(*b.EndAt)
		}
	}
	for _, kind := range []sourcing.QuotationListKind{sourcing.CompleteBids, sourcing.ApprovedQuotations} {
		ts, err := sourcing.QuotationDates(db, kind, factory)
		if err != nil {
			return err
		}
		for _, t := range ts {
			s.addTime(t)
		}
	}
	return nil
}

func parsePCD(raw string, loc *time.Location) (time.Time, bool) {
	return sourcing.ParsePCD(raw, loc)
}

func loadUpcomingReleases(db *gorm.DB, now time.Time, opts Options, out *Dashboard) error {
	q := db.Model(&models.BiddingEvent{}).
		Where("bidding_events.status = ? AND bidding_events.start_at > ?", models.BiddingStatusScheduled, now)
	q = sourcing.EventFactory(q, "bidding_events.id", opts.Factory)
	q = sourcing.EventSearch(q, opts.Search)
	q = opts.Dates.Apply(q, "bidding_events.start_at")
	var events []models.BiddingEvent
	if err := q.Order("bidding_events.start_at ASC").Limit(10).Find(&events).Error; err != nil {
		return err
	}
	ids := make([]uint, 0, len(events))
	for _, event := range events {
		ids = append(ids, event.ID)
	}
	linesByEvent, err := sourcing.EventLines(db, ids)
	if err != nil {
		return err
	}
	for _, event := range events {
		lines := linesByEvent[event.ID]
		groups := map[uint]struct{}{}
		categories := map[string]struct{}{}
		var totalValue float64
		for _, line := range lines {
			totalValue += line.TotalValue
			categories[strings.ToLower(strings.TrimSpace(line.Category))] = struct{}{}
			if line.ItemGroupID != nil {
				groups[*line.ItemGroupID] = struct{}{}
			}
		}
		category := "Mixed"
		if len(categories) == 1 {
			for key := range categories {
				category = categoryLabel(key)
			}
		}
		release := UpcomingRelease{
			EventID: event.ID, EventCode: event.Code, Category: category,
			GroupCount: len(groups), USNCount: len(lines), TotalValue: totalValue,
			Currency: event.Currency, Status: "Scheduled",
		}
		if event.StartAt != nil {
			release.ReleaseAt = *event.StartAt
		}
		out.UpcomingReleases = append(out.UpcomingReleases, release)
	}
	return nil
}

// loadConsolidationOpportunities fills the Group Item Summary: by item
// (category and item name, any source or supplier — the rule a single
// nominated USN goes with a group by, "Next" in the pool), the USNs still
// in the pool and those already in an open group. An item is listed while
// at least one of its USNs is in the pool and it has two or more in all;
// the most USNs first, then the most quantity, at most ten. The header's
// factory, search and date filters narrow both the pool and the grouped
// USNs, as the USN Pool and Item's Groups tabs do.
func loadConsolidationOpportunities(db *gorm.DB, opts Options, out *Dashboard) error {
	// Every page of the pool, so the rows are not limited to whichever
	// USNs happen to be on the first page.
	const pageSize = 500
	filter := sourcing.Filter{Factory: opts.Factory, Search: opts.Search, Dates: opts.Dates, Buyers: opts.Buyers}
	var pool []sourcing.Line
	for page := 1; ; page++ {
		rows, total, err := sourcing.Pool(db, filter, page, pageSize)
		if err != nil {
			return err
		}
		pool = append(pool, rows...)
		if int64(len(pool)) >= total || len(rows) == 0 {
			break
		}
	}
	grouped, err := sourcing.OpenGroupedLines(db, filter)
	if err != nil {
		return err
	}

	type openGroup struct {
		id, order  uint
		code       string
		nominated  bool
		usnInGroup int
	}
	type aggregate struct {
		category, itemName string
		poolCount, grouped int
		qty                float64
		units              map[string]int
		suppliers          map[string]string // key -> as written
		groups             map[uint]*openGroup
	}
	items := map[sourcing.SameItem]*aggregate{}
	entryOf := func(category, itemName string) *aggregate {
		key := sourcing.SameItemOf(category, itemName)
		entry := items[key]
		if entry == nil {
			entry = &aggregate{
				category: category, itemName: strings.TrimSpace(itemName),
				units: map[string]int{}, suppliers: map[string]string{}, groups: map[uint]*openGroup{},
			}
			items[key] = entry
		}
		return entry
	}
	note := func(entry *aggregate, qty float64, unit, supplier string) {
		entry.qty += qty
		if u := strings.TrimSpace(unit); u != "" {
			entry.units[u]++
		}
		key := strings.ToLower(strings.TrimSpace(supplier))
		if _, seen := entry.suppliers[key]; !seen {
			entry.suppliers[key] = strings.TrimSpace(supplier)
		}
	}
	for _, line := range pool {
		entry := entryOf(line.Category, line.ItemName)
		entry.poolCount++
		note(entry, line.Qty, line.Unit, line.Supplier)
	}
	// Grouped USNs only decide whether an item is listed and which group
	// its row opens; the row's USN count and quantity are the pool's.
	for i, line := range grouped {
		entry := entryOf(line.Category, line.ItemName)
		entry.grouped++
		g := entry.groups[line.GroupID]
		if g == nil {
			g = &openGroup{id: line.GroupID, order: uint(i), code: line.GroupCode, nominated: line.GroupNominated}
			entry.groups[line.GroupID] = g
		}
		g.usnInGroup++
	}

	for _, entry := range items {
		if entry.poolCount == 0 || entry.poolCount+entry.grouped < 2 {
			continue
		}
		// The supplier, when every USN shares one.
		supplier := ""
		if len(entry.suppliers) == 1 {
			for _, s := range entry.suppliers {
				supplier = s
			}
		}
		description := entry.itemName
		if supplier != "" {
			description += " - " + supplier
		}
		// The most used unit (alphabetical on a tie, so it is stable).
		unit, best := "", 0
		for u, n := range entry.units {
			if n > best || (n == best && u < unit) {
				unit, best = u, n
			}
		}
		opportunity := ConsolidationOpportunity{
			Category: categoryLabel(entry.category), ItemName: entry.itemName,
			Description: description, Supplier: supplier,
			USNCount: entry.poolCount, PoolCount: entry.poolCount, GroupedCount: entry.grouped,
			TotalQty: entry.qty, Unit: unit,
			MatchPercent: 100, // same item, as the grouping rules match it
			GroupCount:   len(entry.groups),
		}
		// The non-nominated group, else the fullest; the oldest on a tie.
		var pick *openGroup
		for _, g := range entry.groups {
			better := pick == nil ||
				(!g.nominated && pick.nominated) ||
				(g.nominated == pick.nominated && (g.usnInGroup > pick.usnInGroup ||
					(g.usnInGroup == pick.usnInGroup && g.order < pick.order)))
			if better {
				pick = g
			}
		}
		if pick != nil {
			opportunity.GroupID, opportunity.GroupCode = pick.id, pick.code
		}
		out.ConsolidationOpportunities = append(out.ConsolidationOpportunities, opportunity)
	}
	sort.Slice(out.ConsolidationOpportunities, func(i, j int) bool {
		a, b := out.ConsolidationOpportunities[i], out.ConsolidationOpportunities[j]
		if a.USNCount != b.USNCount {
			return a.USNCount > b.USNCount
		}
		if a.TotalQty != b.TotalQty {
			return a.TotalQty > b.TotalQty
		}
		return strings.ToLower(a.ItemName) < strings.ToLower(b.ItemName)
	})
	if len(out.ConsolidationOpportunities) > 10 {
		out.ConsolidationOpportunities = out.ConsolidationOpportunities[:10]
	}
	return nil
}

func categoryLabel(category string) string {
	switch strings.ToLower(strings.TrimSpace(category)) {
	case "fabric":
		return "Fabric"
	case "trim":
		return "Stitching Trims"
	case "packing":
		return "Packing Trims"
	case "mis":
		return "Accessories"
	default:
		return "Others"
	}
}
