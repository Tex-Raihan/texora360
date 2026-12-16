// Package sourcing is the USN Pool and item groups behind the Sourcing
// pages (controllers/item_group_controller.go).
//
// The pool is not stored: it is every line (USN) of a CEO-approved cost
// sheet that is not in an item group or a bidding event yet, read straight
// from items and
// cost_sheets. So every way a sheet reaches 400_cs_ceo_approved (PUT,
// PATCH, the order-book save) puts its lines in the pool, and the pool
// always shows the lines' current figures.
package sourcing

import (
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// Line is one cost sheet line as the Sourcing pages list it — a pool row,
// or an item inside a group.
type Line struct {
	ItemID      uint `json:"itemId"`
	CostSheetID uint `json:"costSheetId"`
	// OrderBookID is the cost sheet's order: the cost sheet page opens by it
	// (the USN Pool's CS Number link). 0 when the sheet has none.
	OrderBookID uint    `json:"orderBookId"`
	CsNumber    string  `json:"csNumber"`
	Buyer       string  `json:"buyer"`
	Factory     string  `json:"factory"`
	Category    string  `json:"category"`
	Usn         string  `json:"usn"`
	ItemName    string  `json:"itemName"`
	Description string  `json:"description"`
	Qty         float64 `json:"qty"`
	Unit        string  `json:"unit"`
	Price       float64 `json:"price"`
	TotalValue  float64 `json:"totalValue"`
	PcdDate     string  `json:"pcdDate"`
	// DueDays is the days left until the cost sheet's PCD date (negative
	// once it has passed); nil when the sheet has no readable PCD date.
	DueDays *int `json:"dueDays"`
	// DueSince is the days from the cost sheet's approved date until today
	// (0 on the day it was approved); nil when the sheet has no readable
	// approved date. Item's Groups' "Due Since" column.
	DueSince *int `json:"dueSince"`
	// Nominated is the line's Source; Supplier is its nominated supplier
	// (its Develop Supplier), empty when not nominated.
	Nominated bool   `json:"nominated"`
	Supplier  string `json:"supplier"`
	// GroupRule is how the line groups (RuleNonNominated, RuleNominated,
	// RuleSingleNominated — see rule.go); Groupable is false for a single
	// nominated line, which is never added to a group. Set on pool rows.
	GroupRule string `json:"groupRule"`
	Groupable bool   `json:"groupable"`
	// MatchCount is, for a single nominated pool line, how many other USNs
	// of the same category (any item name, source or supplier)
	// are in the pool or in an open group: when there are some, the line
	// may still go with a group of that category ("Next" in the pool, see
	// MatchingGroups). 0 on every other line.
	MatchCount int `json:"matchCount"`
	// SuggestedGroup is the open group with the line's group key; set on
	// pool rows only.
	SuggestedGroup *GroupRef `json:"suggestedGroup,omitempty"`
	// StatusPercent is how much of the line's sourcing spec is filled in,
	// 0-100 (see status.go).
	StatusPercent int `json:"statusPercent"`
	// VerifyStatus is where the line stands with the merchandiser:
	// models.ItemVerifyNone (no request sent, so the pool offers "Verify
	// Request"), models.ItemVerifyVerified (sent, waiting — the line stays
	// in the pool, tagged "Non-Verified") or
	// models.ItemVerifyMerchantVerified (answered).
	VerifyStatus string `json:"verifyStatus"`
	// VerifyRequested is true once the request has been sent, answered or
	// not: the pool stops offering "Verify Request".
	VerifyRequested bool `json:"verifyRequested"`
	// Verified is true once the merchandiser has answered this line's
	// verification request (models.ItemVerifyMerchantVerified): the pool
	// then stops tagging it "Non-Verified".
	Verified bool `json:"verified"`
	// NominationKind is whether the buyer profile backs a nominated line
	// (NominationVerified / NominationNonVerified, else
	// NominationNonNominated; see nomination.go). Only a non-verified line
	// goes through Verify Request.
	NominationKind string `json:"nominationKind"`
	// NominationType is a verified line's (S)/(M): models.NominationSingle
	// or NominationMultiple, from the buyer profile's supplier count; ""
	// otherwise.
	NominationType string `json:"nominationType"`
	// NominatedSupplierIDs are the suppliers the buyer profile nominates
	// for a verified line (sorted); empty otherwise.
	NominatedSupplierIDs []uint `json:"nominatedSupplierIds"`

	groupID uint
	// key and keyOK are set once the line is classified
	// (attachNominations): the key depends on its nomination kind.
	key        GroupKey
	keyOK      bool
	classified bool
	status     statusInputs
	// buyerID and brand are the cost sheet's buyer and the line's brand.
	buyerID *uint
	brand   string
}

// BuyerID is the line's cost sheet buyer id; 0 for a legacy free-text
// buyer.
func (l Line) BuyerID() uint {
	if l.buyerID == nil {
		return 0
	}
	return *l.buyerID
}

// Key is the line's group key; ok is false when it can never be grouped.
func (l Line) Key() (GroupKey, bool) { return l.key, l.keyOK }

// IsNonVerifiedKeyed reports whether the line is a non-verified nomination
// of a known buyer: the pool's "Next" offers it the Group Suggestion
// (Individual Bid, its buyer and item's group, or a new one).
func (l Line) IsNonVerifiedKeyed() bool {
	return l.keyOK && l.key.Kind == NominationNonVerified
}

// GroupRef names a group.
type GroupRef struct {
	ID   uint   `json:"id"`
	Code string `json:"code"`
}

// Filter narrows the pool. Zero values mean "any".
type Filter struct {
	Search string
	// TabSearch is a second search, ANDed with Search: the Procurement
	// Dashboard's tab-table box, which narrows only the tabs.
	TabSearch string
	Factory   string
	Category  string
	// NameKey matches the item name the way groups do
	// (models.ItemGroupNameKey); used with Category for a group's
	// suggestions.
	NameKey string
	// ItemID is one line, for checking it is in the pool.
	ItemID uint
	// ItemIDs keeps only these lines (Launch Bidding's picked USNs).
	ItemIDs []uint
	// Dates keeps lines whose cost sheet PCD date is selected; nil: any.
	Dates *DateSelection
	// RemovedFromGroup keeps only lines that were once in a group and were
	// taken out of it: a soft-deleted item_group_members row exists for them.
	// Item's Groups' top table lists just these.
	RemovedFromGroup bool
	// OpenQueryOnly lists, for VerifyTasks, the lines with an unanswered
	// query instead of those waiting on a verification.
	OpenQueryOnly bool
	// Buyers keeps only lines whose cost sheet is for one of these buyers
	// (a partial user, rbac access groups); nil: any buyer.
	Buyers *[]uint
}

// restrictLineBuyers applies f.Buyers to a query over cost_sheets AS cs.
func restrictLineBuyers(q *gorm.DB, buyers *[]uint) *gorm.DB {
	if buyers == nil {
		return q
	}
	return dbmodel.RestrictToBuyers(q, "cs.buyer_id", *buyers)
}

// RestrictGroupsToBuyers keeps the groups a partial user may see: a group
// of one of buyerIDs, or a group with no buyer of its own (non-nominated,
// which can mix buyers) holding at least one line of one of them.
func RestrictGroupsToBuyers(db, q *gorm.DB, buyerIDs []uint) *gorm.DB {
	if len(buyerIDs) == 0 {
		return q.Where("1 = 0")
	}
	member := lines(db).
		Joins("JOIN item_group_members AS bm ON bm.item_id = i.id AND bm.deleted_at IS NULL").
		Where("bm.item_group_id = item_groups.id AND cs.buyer_id IN ?", buyerIDs).Select("1")
	return q.Where("(item_groups.buyer_id IN ? OR (item_groups.buyer_id = 0 AND EXISTS (?)))", buyerIDs, member)
}

// now is today's clock; tests replace it.
var now = time.Now

// lineColumns are a Line's fields, read from items i, cost_sheets cs and
// orderbook ob. Qty is items.total: the Total Required Quantity the Cost
// Details page saves for the line (its requiredQty), so the Sourcing pages
// show the same figure. items.total_req is not written by cost sheet saves.
const lineColumns = `i.id AS item_id, cs.id AS cost_sheet_id, COALESCE(cs.order_book_id, 0) AS order_book_id,
	cs.order_no AS cs_number, cs.buyer AS buyer,
	COALESCE(ob.factory, '') AS factory, i.category AS category, i.usn AS usn, i.item_name AS item_name,
	i.description AS description, i.total AS qty, i.um AS unit, i.price AS price, cs.pcddate AS pcd_date,
	COALESCE(cs.approved_date, '') AS approved_date,
	i.source AS source, i.develop_supplier AS develop_supplier, i.extra AS extra,
	i.gsm AS gsm, i.finish_type AS finish_type, i.shrinkage_length AS shrinkage_length,
	i.shrinkage_width AS shrinkage_width, i.yarn_count AS yarn_count,
	i.item_type AS item_type, i.loop_length AS loop_length, i.gauge AS gauge,
	i.yy AS yy, i.wastage AS wastage, i.item_image AS item_image,
	COALESCE(i.verify_status, '') AS verify_status,
	cs.buyer_id AS buyer_id, ` + itemBrandColumn + ` AS brand`

// nominatedSource is IsNominated in SQL: Source without spaces, dashes or
// underscores, lowercased, is "nominated".
const nominatedSource = `LOWER(REPLACE(REPLACE(REPLACE(TRIM(i.source), ' ', ''), '-', ''), '_', '')) = 'nominated'`

type lineRow struct {
	ItemID          uint
	CostSheetID     uint
	OrderBookID     uint
	CsNumber        string
	Buyer           string
	Factory         string
	Category        string
	Usn             string
	ItemName        string
	Description     string
	Qty             float64
	Unit            string
	Price           float64
	PcdDate         string
	ApprovedDate    string
	Source          string
	DevelopSupplier string
	// Extra is read as text: it may be NULL, which datatypes.JSON can't scan.
	Extra *string
	// Read for the line's Status only (see status.go).
	Gsm             *string
	FinishType      *string
	ShrinkageLength *float64
	ShrinkageWidth  *float64
	YarnCount       *float64
	ItemType        string
	LoopLength      *float64
	Gauge           *float64
	Yy              *float64
	Wastage         *float64
	ItemImage       string
	VerifyStatus    string
	// BuyerID and Brand match the line to its buyer's requirements
	// (attachBuyerRequirements); BuyerID is nil for a legacy free-text buyer.
	BuyerID     *uint
	Brand       string
	ItemGroupID uint
	// Set by EventLines only.
	BiddingEventID uint
	GroupCode      string
}

func (r lineRow) line() Line {
	l := Line{
		ItemID: r.ItemID, CostSheetID: r.CostSheetID, OrderBookID: r.OrderBookID, CsNumber: r.CsNumber, Buyer: r.Buyer,
		Factory: r.Factory, Category: r.Category, Usn: r.Usn, ItemName: r.ItemName,
		Description: r.Description, Qty: r.Qty, Unit: r.Unit, Price: r.Price,
		TotalValue: r.Qty * r.Price, PcdDate: r.PcdDate, DueDays: DueDays(r.PcdDate),
		DueSince:        DueSince(r.ApprovedDate),
		VerifyStatus:    r.VerifyStatus,
		VerifyRequested: r.VerifyStatus != models.ItemVerifyNone,
		Verified:        r.VerifyStatus == models.ItemVerifyMerchantVerified,
		groupID:         r.ItemGroupID,
		buyerID:         r.BuyerID,
		brand:           r.Brand,
	}
	supplier := lineSupplier(r.DevelopSupplier, r.Extra)
	l.Nominated = IsNominated(r.Source)
	l.GroupRule = RuleNonNominated
	if l.Nominated {
		l.Supplier = supplier
		l.GroupRule = RuleNominated
	}
	l.status = statusInputs{
		Category: r.Category, Extra: parseExtra(r.Extra),
		TotalReq: r.Qty, Gsm: deref(r.Gsm), FinishType: deref(r.FinishType),
		ShrinkageLength: deref(r.ShrinkageLength), ShrinkageWidth: deref(r.ShrinkageWidth),
		Source: r.Source, YarnCount: deref(r.YarnCount), Um: r.Unit,
		ItemType: r.ItemType, ItemName: r.ItemName, Description: r.Description,
		DevelopSupplier: r.DevelopSupplier,
		LoopLength:      deref(r.LoopLength), Gauge: deref(r.Gauge),
		Consumption: deref(r.Yy), Wastage: deref(r.Wastage), Price: r.Price,
		ItemImage: r.ItemImage,
	}
	l.StatusPercent = StatusPercent(l.status)
	return l
}

// deref is *p, or the zero value for nil (a NULL column).
func deref[T any](p *T) T {
	var zero T
	if p == nil {
		return zero
	}
	return *p
}

func toLines(rows []lineRow) []Line {
	out := make([]Line, len(rows))
	for i, r := range rows {
		out[i] = r.line()
	}
	return out
}

// lines is every live line with its cost sheet and order book.
func lines(db *gorm.DB) *gorm.DB {
	return db.Table("items AS i").
		Joins("JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id AND cs.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook AS ob ON ob.id = cs.order_book_id").
		Where("i.deleted_at IS NULL")
}

// usnLines is every USN of a CEO-approved cost sheet: the lines the
// Sourcing pages know about, before the pool's own exclusions (in a
// group, out to bid, waiting on the merchandiser). revision_old (and the
// older revision) rows are change copies of a line already on the sheet,
// so they are left out rather than counted twice.
func usnLines(db *gorm.DB) *gorm.DB {
	return lines(db).
		Where("cs.status = ?", models.CostSheetStatusCeoApproved).
		Where("i.visibility = ?", true).
		Where("i.usn <> ''").
		Where("i.category NOT IN ?", []string{string(models.ItemCategoryRevisionOld), string(models.ItemCategoryRevision)})
}

// USNLines is usnLines for other packages: every USN line of a
// CEO-approved cost sheet over items AS i, cost_sheets AS cs and the LEFT
// JOINed orderbook AS ob. The Merchant Dashboard's Price Approval reads
// the same lines Sourcing works on.
func USNLines(db *gorm.DB) *gorm.DB { return usnLines(db) }

// poolQuery is the pool narrowed by f.
func poolQuery(db *gorm.DB, f Filter) *gorm.DB {
	// A line sent to the merchandiser to verify stays in the pool and
	// keeps its whole flow (grouping, bidding); it is only tagged
	// "Non-Verified" in Source Type until the merchandiser answers
	// (verify.go). It is also the merchandiser's open task
	// (GET /uns-verifications), which is the same line seen from there.
	q := usnLines(db).
		Where("NOT EXISTS (SELECT 1 FROM item_group_members m WHERE m.item_id = i.id AND m.deleted_at IS NULL)").
		Where("NOT EXISTS (SELECT 1 FROM bidding_event_items b WHERE b.item_id = i.id AND b.deleted_at IS NULL)")
	if f.Factory != "" {
		q = q.Where("ob.factory = ?", f.Factory)
	}
	if f.Category != "" {
		q = q.Where("i.category = ?", f.Category)
	}
	if f.NameKey != "" {
		q = q.Where("LOWER(TRIM(i.item_name)) = ?", f.NameKey)
	}
	if f.ItemID != 0 {
		q = q.Where("i.id = ?", f.ItemID)
	}
	if f.ItemIDs != nil {
		q = q.Where("i.id IN ?", f.ItemIDs)
	}
	if f.RemovedFromGroup {
		q = q.Where("EXISTS (SELECT 1 FROM item_group_members m WHERE m.item_id = i.id AND m.deleted_at IS NOT NULL)")
	}
	q = restrictLineBuyers(q, f.Buyers)
	return searchLines(searchLines(q, f.Search), f.TabSearch)
}

// lineSourceSQL matches a line's Source (Nominated, Non-Nominated, TBA)
// and its nominated supplier — the develop_supplier column, or
// extra.developSupplier where the simpler trim and packing lines keep it
// (see lineSupplier) — against three placeholders. The pages show both as
// the line's Source Type.
const lineSourceSQL = `LOWER(COALESCE(i.source, '')) LIKE ?
	OR LOWER(COALESCE(i.develop_supplier, '')) LIKE ?
	OR LOWER(COALESCE(i.extra->>'developSupplier', '')) LIKE ?`

// searchLines narrows q to lines whose CS number, buyer, style, factory,
// USN, category, item name, description, source or nominated supplier
// contains search, ignoring case. Every caller builds on lines(), so cs
// and ob are joined. The figures (qty, price, total value, due days) are
// not matched: they are numbers, computed and formatted on the way out, so
// a typed-in digit would match by luck rather than by what the page shows.
func searchLines(q *gorm.DB, search string) *gorm.DB {
	search = strings.ToLower(strings.TrimSpace(search))
	if search == "" {
		return q
	}
	p := "%" + search + "%"
	return q.Where(`(LOWER(cs.order_no) LIKE ? OR LOWER(cs.buyer) LIKE ?
		OR LOWER(COALESCE(cs.style, '')) LIKE ? OR LOWER(COALESCE(ob.factory, '')) LIKE ?
		OR LOWER(i.usn) LIKE ? OR LOWER(i.category) LIKE ?
		OR LOWER(i.item_name) LIKE ? OR LOWER(i.description) LIKE ?
		OR `+lineSourceSQL+`)`,
		p, p, p, p, p, p, p, p, p, p, p)
}

// datedPool is poolQuery narrowed by f.Dates too: the lines whose PCD date
// is selected (matched in Go, see pcdItemIDs).
func datedPool(db *gorm.DB, f Filter) (*gorm.DB, error) {
	q := poolQuery(db, f)
	if f.Dates == nil {
		return q, nil
	}
	ids, err := pcdItemIDs(poolQuery(db, f), f.Dates)
	if err != nil {
		return nil, err
	}
	return keepIDs(q, "i.id", ids), nil
}

// Pool answers one page of the pool (newest cost sheet first), each row
// with its suggested group, and the pool's total size.
func Pool(db *gorm.DB, f Filter, page, pageSize int) ([]Line, int64, error) {
	q, err := datedPool(db, f)
	if err != nil {
		return nil, 0, err
	}
	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return nil, 0, err
	}
	var rows []lineRow
	if err := q.Session(&gorm.Session{}).Select(lineColumns).
		Order("cs.id DESC, i.id ASC").Offset((page - 1) * pageSize).Limit(pageSize).
		Scan(&rows).Error; err != nil {
		return nil, 0, err
	}
	out := toLines(rows)
	if err := attachPoolDetails(db, out); err != nil {
		return nil, 0, err
	}
	return out, total, nil
}

// PoolLine is one line, if it is in the pool (nil when it is not), with its
// suggestion and whether it may be grouped.
func PoolLine(db *gorm.DB, itemID uint) (*Line, error) {
	var rows []lineRow
	if err := poolQuery(db, Filter{ItemID: itemID}).Select(lineColumns).Limit(1).Scan(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return nil, nil
	}
	out := toLines(rows)
	if err := attachPoolDetails(db, out); err != nil {
		return nil, err
	}
	return &out[0], nil
}

// StatusLine is one sourcing USN whether it is still in the pool or has
// already joined a group. Status details remain useful after that move.
func StatusLine(db *gorm.DB, itemID uint) (*Line, error) {
	var rows []lineRow
	if err := usnLines(db).Where("i.id = ?", itemID).
		Select(lineColumns).Limit(1).Scan(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return nil, nil
	}
	line := rows[0].line()
	if err := attachBuyerRequirements(db, []*Line{&line}); err != nil {
		return nil, err
	}
	return &line, nil
}

// Suggestions is one page of the pool lines that fit group: its key
// (rule.go) — same category and item name, and for a nominated group the
// same buyer and nomination kind (and, verified, suppliers).
//
// buyers keeps only lines of those buyers (a partial user); nil: any.
func Suggestions(db *gorm.DB, group models.ItemGroup, search string, page, pageSize int, buyers *[]uint) ([]Line, int64, error) {
	var rows []lineRow
	if err := poolQuery(db, Filter{Search: search, Category: group.Category, NameKey: group.ItemNameKey, Buyers: buyers}).
		Select(lineColumns).Order("cs.id DESC, i.id ASC").Scan(&rows).Error; err != nil {
		return nil, 0, err
	}
	// The key depends on the nomination kind, so every row is classified
	// before it is matched.
	all := toLines(rows)
	if err := attachNominationsTo(db, all); err != nil {
		return nil, 0, err
	}
	want := GroupKeyOf(group)
	var fit []Line
	for _, l := range all {
		if key, ok := l.Key(); ok && key == want {
			fit = append(fit, l)
		}
	}
	total := int64(len(fit))
	start := min((page-1)*pageSize, len(fit))
	out := fit[start:min(start+pageSize, len(fit))]
	if err := attachPoolDetails(db, out); err != nil {
		return nil, 0, err
	}
	return out, total, nil
}

// attachPoolDetails fills in what a page of pool lines shows beyond their
// rows: their buyers' requirements (and their Status with them) and their
// group suggestions.
func attachPoolDetails(db *gorm.DB, out []Line) error {
	if err := attachBuyerRequirementsTo(db, out); err != nil {
		return err
	}
	return attachSuggestions(db, out)
}

// attachSuggestions sets each line's group rule, Groupable and
// SuggestedGroup (the open group with its key, rule.go), for the whole page
// in at most two queries:
//
//   - a line whose key has a group is suggested that group;
//   - any other line with a key is groupable (Add to Group starts its
//     group), nominated or not: a verified line groups with lines of its
//     buyer and suppliers, a non-verified one with lines of its buyer;
//   - a nominated line with no key (its sheet has no buyer id) is single
//     nominated and never grouped by key; MatchCount says how many other
//     USNs of its category it may still go with ("Next").
//
// The lines must be classified (attachNominations) first.
func attachSuggestions(db *gorm.DB, out []Line) error {
	if len(out) == 0 {
		return nil
	}
	cats := map[string]bool{}
	for _, l := range out {
		cats[l.Category] = true
	}
	catList := make([]string, 0, len(cats))
	for c := range cats {
		catList = append(catList, c)
	}
	var groups []models.ItemGroup
	if err := db.Where("category IN ? AND status = ?", catList, models.ItemGroupStatusOpen).Find(&groups).Error; err != nil {
		return err
	}
	byKey := make(map[GroupKey]GroupRef, len(groups))
	for _, g := range groups {
		if _, taken := byKey[GroupKeyOf(g)]; !taken {
			byKey[GroupKeyOf(g)] = GroupRef{ID: g.ID, Code: g.Code}
		}
	}

	var single []int // nominated lines with no key
	for i := range out {
		l := &out[i]
		if !l.keyOK {
			l.GroupRule, l.Groupable = RuleSingleNominated, false
			single = append(single, i)
			continue
		}
		l.Groupable = true
		if ref, ok := byKey[l.key]; ok {
			l.SuggestedGroup = &ref
		}
	}
	if len(single) == 0 {
		return nil
	}

	items, err := sameCategoryCounts(db, catList)
	if err != nil {
		return err
	}
	for _, i := range single {
		l := &out[i]
		// The line is a pool line, so it counted itself.
		if n := items[l.Category] - 1; n > 0 {
			l.MatchCount = n
		}
	}
	return nil
}

// itemKey is what "the same item" means for dashboard summaries,
// using category and item name, whatever the source or supplier.
type itemKey struct{ category, nameKey string }

func itemKeyOf(category, itemName string) itemKey {
	return itemKey{category: category, nameKey: models.ItemGroupNameKey(itemName)}
}

// sameCategoryCounts counts, by category, the USNs that are in the
// pool or in an open group: the ones a single nominated line may still go
// with.
func sameCategoryCounts(db *gorm.DB, categories []string) (map[string]int, error) {
	type row struct {
		Category string
		N        int
	}
	const cols = "i.category AS category, COUNT(*) AS n"
	const by = "i.category"
	var pool, grouped []row
	if err := poolQuery(db, Filter{}).Where("i.category IN ?", categories).
		Select(cols).Group(by).Scan(&pool).Error; err != nil {
		return nil, err
	}
	if err := openGroupLines(db).Where("i.category IN ?", categories).
		Select(cols).Group(by).Scan(&grouped).Error; err != nil {
		return nil, err
	}
	out := map[string]int{}
	for _, r := range append(pool, grouped...) {
		out[r.Category] += r.N
	}
	return out, nil
}

// openGroupLines is every line in an open group (built on lines()).
func openGroupLines(db *gorm.DB) *gorm.DB {
	return lines(db).
		Joins("JOIN item_group_members AS m ON m.item_id = i.id AND m.deleted_at IS NULL").
		Joins("JOIN item_groups AS g ON g.id = m.item_group_id AND g.deleted_at IS NULL").
		Where("g.status = ?", models.ItemGroupStatusOpen)
}

// SameItem is the key two lines share when they are "the same item":
// category and item name (trimmed, any case), whatever their source or
// supplier — used by
// the Procurement Dashboard's Group Item Summary rows.
type SameItem struct{ Category, NameKey string }

// SameItemOf is category and itemName's SameItem.
func SameItemOf(category, itemName string) SameItem {
	k := itemKeyOf(category, itemName)
	return SameItem{Category: k.category, NameKey: k.nameKey}
}

// GroupedLine is a line in an open group, with its group.
type GroupedLine struct {
	ItemID         uint
	Category       string
	ItemName       string
	Supplier       string
	Qty            float64
	Unit           string
	PcdDate        string
	GroupID        uint
	GroupCode      string
	GroupNominated bool
}

// OpenGroupedLines is every line in an open group, narrowed as the pool is
// by f's Factory, Search, TabSearch and Dates (the other fields are not
// used), oldest member first.
func OpenGroupedLines(db *gorm.DB, f Filter) ([]GroupedLine, error) {
	q := openGroupLines(db)
	if factory := strings.TrimSpace(f.Factory); factory != "" {
		q = q.Where("ob.factory = ?", factory)
	}
	q = restrictLineBuyers(q, f.Buyers)
	q = searchLines(searchLines(q, f.Search), f.TabSearch)
	var rows []struct {
		ItemID          uint
		Category        string
		ItemName        string
		DevelopSupplier string
		Extra           *string
		Qty             float64
		Unit            string
		PcdDate         string
		GroupID         uint
		GroupCode       string
		GroupNominated  bool
	}
	if err := q.Select(`i.id AS item_id, i.category AS category, i.item_name AS item_name,
		COALESCE(i.develop_supplier, '') AS develop_supplier, i.extra AS extra,
		COALESCE(i.total, 0) AS qty, COALESCE(i.um, '') AS unit, COALESCE(cs.pcddate, '') AS pcd_date,
		g.id AS group_id, COALESCE(g.code, '') AS group_code, g.nominated AS group_nominated`).
		Order("m.id ASC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := make([]GroupedLine, 0, len(rows))
	for _, r := range rows {
		if f.Dates != nil && !f.Dates.MatchPCD(r.PcdDate) {
			continue
		}
		out = append(out, GroupedLine{
			ItemID: r.ItemID, Category: r.Category, ItemName: r.ItemName,
			Supplier: lineSupplier(r.DevelopSupplier, r.Extra),
			Qty:      r.Qty, Unit: r.Unit, PcdDate: r.PcdDate,
			GroupID: r.GroupID, GroupCode: r.GroupCode, GroupNominated: r.GroupNominated,
		})
	}
	return out, nil
}

// MatchingGroups is the open groups the pool's "Next" offers a line,
// oldest first:
//
//   - a non-verified line (Group Suggestion): the open non-verified group of
//     its buyer and item, if there is one (Buyer > Item; the open-group
//     index allows one);
//   - a single nominated line (no buyer id, so no key): the open nominated
//     groups of its item and supplier.
func MatchingGroups(db *gorm.DB, line Line) ([]models.ItemGroup, error) {
	var groups []models.ItemGroup
	if line.IsNonVerifiedKeyed() {
		key := line.key
		err := db.Where("category = ? AND item_name_key = ? AND kind = ? AND buyer_id = ? AND status = ?",
			key.Category, key.NameKey, NominationNonVerified, key.BuyerID, models.ItemGroupStatusOpen).
			Order("id ASC").Find(&groups).Error
		return groups, err
	}
	err := db.Where("category = ? AND item_name_key = ? AND supplier_name = ? AND kind <> ? AND status = ?",
		line.Category, models.ItemGroupNameKey(line.ItemName), line.Supplier, NominationNonNominated, models.ItemGroupStatusOpen).
		Order("id ASC").Find(&groups).Error
	return groups, err
}

// MayGoWithGroup reports whether line, single nominated, may join group:
// an open group of the same category, when other USNs of that category exist.
func MayGoWithGroup(line Line, group models.ItemGroup) bool {
	return line.GroupRule == RuleSingleNominated &&
		group.Status == models.ItemGroupStatusOpen &&
		group.Category == line.Category &&
		group.ItemNameKey == models.ItemGroupNameKey(line.ItemName) &&
		group.Nominated && strings.EqualFold(strings.TrimSpace(group.SupplierName), strings.TrimSpace(line.Supplier))
}

// GroupLines is every line in each of groupIDs, keyed by group, oldest
// first. A line stays in its group even if its cost sheet changes later.
func GroupLines(db *gorm.DB, groupIDs []uint) (map[uint][]Line, error) {
	out := map[uint][]Line{}
	if len(groupIDs) == 0 {
		return out, nil
	}
	var rows []lineRow
	if err := lines(db).
		Joins("JOIN item_group_members AS m ON m.item_id = i.id AND m.deleted_at IS NULL").
		Where("m.item_group_id IN ?", groupIDs).
		Select(lineColumns + ", m.item_group_id AS item_group_id").
		Order("m.id ASC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		l := r.line()
		out[l.groupID] = append(out[l.groupID], l)
	}
	var all []*Line
	for gid := range out {
		for i := range out[gid] {
			all = append(all, &out[gid][i])
		}
	}
	if err := attachBuyerRequirements(db, all); err != nil {
		return nil, err
	}
	return out, nil
}

// GroupFilter narrows the group list to open groups (a group out to bid is
// on its bidding event instead): factory keeps groups holding a line of
// that factory, dates groups holding a line whose PCD date is selected
// (nil: any), and each of searches (ANDed; empty ones are skipped) groups
// whose code, item name, category, subtitle or nominated supplier, or any
// of whose lines, matches it.
func GroupFilter(db *gorm.DB, factory string, dates *DateSelection, searches ...string) (*gorm.DB, error) {
	q := db.Model(&models.ItemGroup{}).Where("item_groups.status = ?", models.ItemGroupStatusOpen)
	member := func(inner *gorm.DB) *gorm.DB {
		return inner.Joins("JOIN item_group_members AS m ON m.item_id = i.id AND m.deleted_at IS NULL").
			Where("m.item_group_id = item_groups.id").Select("1")
	}
	if factory != "" {
		q = q.Where("EXISTS (?)", member(lines(db)).Where("ob.factory = ?", factory))
	}
	if dates != nil {
		ids, err := pcdItemIDs(lines(db).
			Joins("JOIN item_group_members AS m ON m.item_id = i.id AND m.deleted_at IS NULL"), dates)
		if err != nil {
			return nil, err
		}
		q = q.Where("EXISTS (?)", keepIDs(member(lines(db)), "i.id", ids))
	}
	for _, search := range searches {
		s := strings.ToLower(strings.TrimSpace(search))
		if s == "" {
			continue
		}
		p := "%" + s + "%"
		q = q.Where(`(LOWER(item_groups.code) LIKE ? OR LOWER(item_groups.item_name) LIKE ?
			OR LOWER(item_groups.category) LIKE ? OR LOWER(item_groups.subtitle) LIKE ?
			OR LOWER(item_groups.supplier_name) LIKE ? OR EXISTS (?))`,
			p, p, p, p, p, member(searchLines(lines(db), s)))
	}
	return q, nil
}

// DueSince is the days from the approved date until today (0 on the day it
// was approved), or nil when it is empty or not a date.
func DueSince(approved string) *int {
	approved = strings.TrimSpace(approved)
	if approved == "" {
		return nil
	}
	for _, layout := range pcdLayouts {
		t, err := time.ParseInLocation(layout, approved, time.Local)
		if err != nil {
			continue
		}
		day := func(t time.Time) time.Time {
			return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC)
		}
		d := int(day(now()).Sub(day(t)).Hours() / 24)
		return &d
	}
	return nil
}

// DueDays is the days from today until pcd, or nil when pcd is empty or
// not a date.
func DueDays(pcd string) *int {
	pcd = strings.TrimSpace(pcd)
	if pcd == "" {
		return nil
	}
	for _, layout := range pcdLayouts {
		t, err := time.ParseInLocation(layout, pcd, time.Local)
		if err != nil {
			continue
		}
		today := now()
		day := func(t time.Time) time.Time { return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC) }
		d := int(day(t).Sub(day(today)).Hours() / 24)
		return &d
	}
	return nil
}
