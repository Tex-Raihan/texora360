package controllers

import (
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// item_group_controller.go is Sourcing's USN Pool and Item's Groups pages:
// the pool lists every line of a CEO-approved cost sheet that is not in a
// group yet (internal/sourcing); "Add to Group" puts a line in the open
// group of its category and item name, creating that group if there is
// none, and removing a group's last line removes the group.
//
// Like SAP data this is company-wide: any staff token reads it; writes need
// rbac.PermSourcingGroupWrite (routes.go).

var (
	itemGroupResource       = dbmodel.ResourceName[models.ItemGroup]()
	itemGroupMemberResource = dbmodel.ResourceName[models.ItemGroupMember]()
)

const itemGroupDefaultPageSize = 4

var (
	errNotInPool        = errors.New("this USN is not in the USN Pool: its cost sheet is not CEO-approved, or it is already in a group")
	errGroupMismatch    = errors.New("this USN's category, item name or nominated supplier differs from the group's")
	errGroupLocked      = errors.New("this group is out to bid, so its USNs can't change")
	errUnitMismatch     = errors.New("this USN's unit differs from the group's, whose quantities are counted in one unit")
	errCategoryMismatch = errors.New("this USN's category differs from the group's; only USNs of the same category can be added")
	errBuyerMismatch    = errors.New("this group is another buyer's; a nominated group only takes its own buyer's USNs")
	errKindMismatch     = errors.New("a verified nomination and a non-verified one can't share a group")
)

// errSingleNominated: a nominated USN no other USN matches (same item,
// same supplier), or one with no supplier — it is never grouped.
type errSingleNominated struct{ supplier string }

func (e errSingleNominated) Error() string {
	if e.supplier == "" {
		return "this USN is nominated but has no supplier, so it is not grouped"
	}
	return "this USN is nominated to " + e.supplier + " and no other USN matches it, so it is not grouped"
}

// writeItemGroupError answers the pool's own errors, else the usual ones.
func writeItemGroupError(c *gin.Context, err error) {
	var single errSingleNominated
	switch {
	case errors.As(err, &single):
		httpx.Fail(c, http.StatusConflict, "single_nominated", err.Error())
	case errors.Is(err, errNotInPool):
		httpx.Fail(c, http.StatusConflict, "not_in_pool", err.Error())
	case errors.Is(err, errGroupMismatch):
		httpx.Fail(c, http.StatusBadRequest, "group_mismatch", err.Error())
	case errors.Is(err, errUnitMismatch):
		httpx.Fail(c, http.StatusBadRequest, "unit_mismatch", err.Error())
	case errors.Is(err, errCategoryMismatch):
		httpx.Fail(c, http.StatusBadRequest, "category_mismatch", err.Error())
	case errors.Is(err, errBuyerMismatch):
		httpx.Fail(c, http.StatusBadRequest, "buyer_mismatch", err.Error())
	case errors.Is(err, errKindMismatch):
		httpx.Fail(c, http.StatusBadRequest, "group_mismatch", err.Error())
	case errors.Is(err, errGroupLocked):
		httpx.Fail(c, http.StatusConflict, "group_locked", err.Error())
	case errors.Is(err, gorm.ErrDuplicatedKey):
		httpx.Fail(c, http.StatusConflict, "already_grouped", "this USN was just added to a group; reload and try again")
	default:
		writeServiceError(c, err)
	}
}

// stampNew fills a new row's ownership and audit names.
func stampNew(b *models.BaseModel, c *gin.Context, claims *authn.Claims) {
	b.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	b.Visibility = true
	b.CreatedByName, b.CreatedByRole = claims.Name, claims.Role
	b.UpdatedByName, b.UpdatedByRole = claims.Name, claims.Role
}

// GetUnsPool handles GET /api/v0.1/uns-pool?page=&pageSize=&search=&tabSearch=&factory=&dates=&category=&ids=
// — ids (comma-separated item ids) keeps only those lines, for Launch
// Bidding's picked USNs. tabSearch is the Procurement Dashboard tab
// table's own search, ANDed with search.
func GetUnsPool(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	// Access groups: a partial user sees only USNs of their buyers.
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	ids, ok := idsQuery(c)
	if !ok {
		return
	}
	dates, ok := datesQuery(c)
	if !ok {
		return
	}
	lines, total, err := sourcing.Pool(config.DB, sourcing.Filter{
		Search:    c.Query("search"),
		TabSearch: c.Query("tabSearch"),
		Factory:   strings.TrimSpace(c.Query("factory")),
		Category:  strings.TrimSpace(c.Query("category")),
		ItemIDs:   ids,
		Dates:     dates,
		// Item's Groups' top table: only lines taken out of a group.
		RemovedFromGroup: c.Query("removedFromGroup") == "true",
		Buyers:           buyers,
	}, page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[sourcing.Line]{Items: lines, Page: page, PageSize: pageSize, TotalCount: total})
}

// GetUnsStatus handles GET /api/v0.1/uns-pool/:id/status — the Status
// popup of one pool line: every field of its sourcing spec (the fields
// its category has, see internal/sourcing/status.go) with the item's
// value, and the percent the Status column shows.
func GetUnsStatus(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	if _, ok := requireClaims(c); !ok {
		return
	}
	line, err := sourcing.StatusLine(config.DB, itemID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if line == nil {
		httpx.Fail(c, http.StatusNotFound, "sourcing_line_not_found", "this sourcing USN was not found")
		return
	}

	if c.Query("view") == "category" {
		c.JSON(http.StatusOK, line.CategoryStatus().WithPriceText(line.Price))
		return
	}
	c.JSON(http.StatusOK, line.Status().WithPriceText(line.Price))
}

// itemGroupDTO is a group as Item's Groups lists it, with its lines.
type itemGroupDTO struct {
	models.ItemGroup
	Items      []sourcing.Line `json:"items"`
	GrossValue float64         `json:"grossValue"`
}

func toItemGroupDTO(g models.ItemGroup, lines []sourcing.Line) itemGroupDTO {
	if lines == nil {
		lines = []sourcing.Line{}
	}
	dto := itemGroupDTO{ItemGroup: g, Items: lines}
	for _, l := range lines {
		dto.GrossValue += l.TotalValue
	}
	return dto
}

// GetItemGroups handles GET /api/v0.1/item-groups?page=&pageSize=&search=&tabSearch=&factory=&dates=&ids=
// — open groups, newest first, 4 to a page unless pageSize says otherwise;
// ids (comma-separated group ids) keeps only those groups. tabSearch is the
// Procurement Dashboard tab table's own search, ANDed with search.
func GetItemGroups(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if c.Query("pageSize") == "" {
		pageSize = itemGroupDefaultPageSize
	}
	wantIDs, ok := idsQuery(c)
	if !ok {
		return
	}
	dates, ok := datesQuery(c)
	if !ok {
		return
	}
	query, err := sourcing.GroupFilter(config.DB, strings.TrimSpace(c.Query("factory")), dates,
		c.Query("search"), c.Query("tabSearch"))
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if wantIDs != nil {
		query = query.Where("item_groups.id IN ?", wantIDs)
	}
	// Access groups: a partial user sees only groups holding their buyers.
	if buyers != nil {
		query = sourcing.RestrictGroupsToBuyers(config.DB, query, *buyers)
	}
	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var groups []models.ItemGroup
	if err := query.Order("item_groups.id DESC").Offset((page - 1) * pageSize).Limit(pageSize).Find(&groups).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	ids := make([]uint, len(groups))
	for i, g := range groups {
		ids[i] = g.ID
	}
	byGroup, err := sourcing.GroupLines(config.DB, ids)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := make([]itemGroupDTO, len(groups))
	for i, g := range groups {
		out[i] = toItemGroupDTO(g, byGroup[g.ID])
	}
	c.JSON(http.StatusOK, dbmodel.Page[itemGroupDTO]{Items: out, Page: page, PageSize: pageSize, TotalCount: total})
}

// GetItemGroupSuggestions handles GET /api/v0.1/item-groups/:id/suggestions
// ?page=&pageSize=&search= — the pool's lines that fit the group (same
// item, and the same supplier for a nominated group).
//
// With ?scope=all it is the group's "Add Item" list instead: every pending
// pool line of the group's category, best matches first, each with its
// match and what differs from the group (sourcing.Candidate), so Sourcing
// can add one by force (AddItemToGroup's force).
func GetItemGroupSuggestions(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	var group models.ItemGroup
	if err := config.DB.First(&group, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if c.Query("scope") == "all" {
		unit, err := sourcing.GroupUnit(config.DB, group.ID)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		candidates, total, err := sourcing.GroupCandidates(config.DB, group, unit, c.Query("search"), page, pageSize, buyers)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		c.JSON(http.StatusOK, dbmodel.Page[sourcing.Candidate]{Items: candidates, Page: page, PageSize: pageSize, TotalCount: total})
		return
	}
	lines, total, err := sourcing.Suggestions(config.DB, group, c.Query("search"), page, pageSize, buyers)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[sourcing.Line]{Items: lines, Page: page, PageSize: pageSize, TotalCount: total})
}

// groupedResult answers a line being added to a group.
type groupedResult struct {
	Group   models.ItemGroup `json:"group"`
	Item    sourcing.Line    `json:"item"`
	Created bool             `json:"created"`
}

// addLineToGroup puts the pool line itemID in a group, inside one
// transaction: pick(tx, line) chooses (or creates) the group.
// changeReason, when set, is read after pick and stamped on the new
// membership (a forced add says why it didn't match).
func addLineToGroup(c *gin.Context, itemID uint, pick func(tx *gorm.DB, line *sourcing.Line) (models.ItemGroup, bool, error), changeReason *string) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var result groupedResult
	var member models.ItemGroupMember
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		line, err := sourcing.PoolLine(tx, itemID)
		if err != nil {
			return err
		}
		if line == nil {
			return errNotInPool
		}
		group, created, err := pick(tx, line)
		if err != nil {
			return err
		}
		member = models.ItemGroupMember{ItemGroupID: group.ID, ItemID: line.ItemID}
		stampNew(&member.BaseModel, c, claims)
		if changeReason != nil {
			member.ChangeReason = *changeReason
		}
		if err := tx.Create(&member).Error; err != nil {
			return err
		}
		line.SuggestedGroup = nil
		result = groupedResult{Group: group, Item: *line, Created: created}
		return nil
	})
	if err != nil {
		writeItemGroupError(c, err)
		return
	}
	if result.Created {
		logRequestActivity(c, activityEntry{
			EntityType: itemGroupResource, EntityID: result.Group.ID, Action: activity.ActionCreate,
			After: &result.Group, OwnerID: result.Group.OUId, OwnerGroupID: result.Group.OUGid, RecordVersion: result.Group.Version,
		})
	}
	logRequestActivity(c, activityEntry{
		EntityType: itemGroupMemberResource, EntityID: member.ID, Action: activity.ActionCreate,
		After: &member, OwnerID: member.OUId, OwnerGroupID: member.OUGid, RecordVersion: member.Version,
	})
	publishResourceChange("item_group", result.Group.ID, 0, "update", result)
	publishResourceChange("uns_pool", result.Item.ItemID, 0, "delete", result.Item)
	c.JSON(http.StatusOK, result)
}

// AddUnsToGroup handles POST /api/v0.1/uns-pool/:id/add-to-group — the
// pool line (item id) joins the open group with its group key (see
// internal/sourcing/rule.go), which is created first if there is none. A
// single nominated line joins its item's non-nominated group instead when
// other USNs of the item exist (Line.MatchCount), and is refused (409
// single_nominated) when none do.
func AddUnsToGroup(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	addLineToGroup(c, itemID, func(tx *gorm.DB, line *sourcing.Line) (models.ItemGroup, bool, error) {
		var group models.ItemGroup
		key, _ := line.Key()
		if !line.Groupable {
			return group, false, errSingleNominated{supplier: line.Supplier}
		}
		group, err := sourcing.FindOpenGroup(tx, key, 0)
		if err == nil {
			return group, false, nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return group, false, err
		}
		group = models.ItemGroup{
			Category:    line.Category,
			ItemName:    strings.TrimSpace(line.ItemName),
			Kind:        key.Kind,
			BuyerID:     key.BuyerID,
			SupplierKey: key.SupplierKey,
			Subtitle:    truncate(strings.TrimSpace(line.Description), 255),
		}
		if key.Nominated() {
			// Buyer > Item: the group is the line's buyer's.
			group.BuyerName = truncate(strings.TrimSpace(line.Buyer), 150)
		}
		if key.Kind == sourcing.NominationVerified {
			// The buyer profile's suppliers, by name, for display.
			var names []string
			if err := tx.Model(&models.Supplier{}).Where("id IN ?", line.NominatedSupplierIDs).
				Order("id ASC").Pluck("supplier_name", &names).Error; err != nil {
				return group, false, err
			}
			group.SupplierName = truncate(strings.Join(names, ", "), 255)
		}
		stampNew(&group.BaseModel, c, claims)
		if err := tx.Create(&group).Error; err != nil {
			return group, false, err
		}
		group.Code = models.ItemGroupCode(group.Category, group.ID)
		if err := tx.Model(&group).UpdateColumn("code", group.Code).Error; err != nil {
			return group, false, err
		}
		return group, true, nil
	}, nil)
}

// AddItemToGroup handles POST /api/v0.1/item-groups/:id/items
// {itemId} — only a pool line of the group's item joins it (#1955: no
// force-add; a force flag is ignored): one with the group's key (rule.go:
// category and item name; for a nominated group also its buyer and kind,
// and for a verified one its suppliers), or a single nominated line (no
// buyer id) with an open nominated group of its item and supplier
// (sourcing.MayGoWithGroup).
//
// Anything else is refused with 400: another buyer's line in a nominated
// group buyer_mismatch, a verified and a non-verified nomination
// group_mismatch (they never share a group), the rest group_mismatch.
func AddItemToGroup(c *gin.Context) {
	groupID, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body struct {
		ItemID uint `json:"itemId"`
		Force  bool `json:"force"`
	}
	if err := c.ShouldBindJSON(&body); err != nil || body.ItemID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "send the USN's itemId")
		return
	}
	addLineToGroup(c, body.ItemID, func(tx *gorm.DB, line *sourcing.Line) (models.ItemGroup, bool, error) {
		var group models.ItemGroup
		if err := tx.First(&group, groupID).Error; err != nil {
			return group, false, err
		}
		if group.Status != models.ItemGroupStatusOpen {
			return group, false, errGroupLocked
		}
		want := sourcing.GroupKeyOf(group)
		key, keyed := line.Key()
		if keyed && key == want {
			return group, false, nil
		}
		// A nominated group is one buyer's (Buyer > Item): another buyer's
		// line never joins it.
		if want.BuyerID != 0 && line.BuyerID() != want.BuyerID {
			return group, false, errBuyerMismatch
		}
		// A single nominated line may go with a nominated group of its item
		// and supplier.
		if sourcing.MayGoWithGroup(*line, group) {
			return group, false, nil
		}
		// Verified and non-verified nominations don't mix: a verified
		// group's bid goes to its buyer profile's suppliers only.
		if keyed && key.Nominated() && want.Nominated() && key.Kind != want.Kind {
			return group, false, errKindMismatch
		}
		return group, false, errGroupMismatch
	}, nil)
}

// matchingGroupDTO is one open group a single nominated line may join.
type matchingGroupDTO struct {
	ID           uint   `json:"id"`
	Code         string `json:"code"`
	ItemName     string `json:"itemName"`
	Nominated    bool   `json:"nominated"`
	SupplierName string `json:"supplierName"`
	ItemCount    int64  `json:"itemCount"`
}

// GetUnsMatchingGroups handles GET /api/v0.1/uns-pool/:id/matching-groups —
// the pool's "Next" (sourcing.MatchingGroups):
//
//   - for a non-verified line, the Group Suggestion: the open non-verified
//     group of its buyer and item, canStartGroup when there is none yet
//     (one open at a time), and individualBid (it may go to Launch Bidding
//     alone);
//   - for a single nominated line (no buyer id, so non-verified too): the
//     open nominated groups of its item and supplier it may go with, and
//     individualBid; it never starts a group.
//
// Whether the merchandiser has answered its verification request does not
// matter.
func GetUnsMatchingGroups(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	line, err := sourcing.PoolLine(config.DB, itemID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if line == nil {
		writeItemGroupError(c, errNotInPool)
		return
	}
	groups := []matchingGroupDTO{}
	canStart := false
	keyed := line.IsNonVerifiedKeyed()
	if keyed || line.GroupRule == sourcing.RuleSingleNominated {
		found, err := sourcing.MatchingGroups(config.DB, *line)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		ids := make([]uint, len(found))
		for i, g := range found {
			ids[i] = g.ID
		}
		var counts []struct {
			ItemGroupID uint
			N           int64
		}
		if len(ids) > 0 {
			if err := config.DB.Model(&models.ItemGroupMember{}).
				Select("item_group_id, COUNT(*) AS n").Where("item_group_id IN ?", ids).
				Group("item_group_id").Scan(&counts).Error; err != nil {
				writeServiceError(c, err)
				return
			}
		}
		byGroup := map[uint]int64{}
		for _, r := range counts {
			byGroup[r.ItemGroupID] = r.N
		}
		canStart = keyed && len(found) == 0
		for _, g := range found {
			groups = append(groups, matchingGroupDTO{
				ID: g.ID, Code: g.Code, ItemName: g.ItemName, Nominated: g.Nominated,
				SupplierName: g.SupplierName, ItemCount: byGroup[g.ID],
			})
		}
	}
	c.JSON(http.StatusOK, gin.H{"item": line, "groups": groups, "canStartGroup": canStart, "individualBid": line.NominationKind == sourcing.NominationNonVerified})
}

// RemoveItemFromGroup handles DELETE /api/v0.1/item-groups/:id/items/:itemId
// — the line goes back to the pool; a group left empty is removed too.
func RemoveItemFromGroup(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	groupID, ok := parseIDParam(c)
	if !ok {
		return
	}
	itemID, err := strconv.ParseUint(c.Param("itemId"), 10, 64)
	if err != nil || itemID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "itemId must be a positive integer")
		return
	}
	var member models.ItemGroupMember
	var group models.ItemGroup
	groupDeleted := false
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&group, groupID).Error; err != nil {
			return err
		}
		if group.Status != models.ItemGroupStatusOpen {
			return errGroupLocked
		}
		if err := tx.Where("item_group_id = ? AND item_id = ?", groupID, itemID).First(&member).Error; err != nil {
			return err
		}
		if err := tx.Delete(&member).Error; err != nil {
			return err
		}
		// Suppliers that bid on this USN no longer have it to bid on.
		if err := sourcing.DropGroupOffers(tx, groupID, uint(itemID)); err != nil {
			return err
		}
		var left int64
		if err := tx.Model(&models.ItemGroupMember{}).Where("item_group_id = ?", groupID).Count(&left).Error; err != nil {
			return err
		}
		if left == 0 {
			groupDeleted = true
			if err := sourcing.DropGroupOffers(tx, groupID, 0); err != nil {
				return err
			}
			return tx.Delete(&group).Error
		}
		return nil
	})
	if err != nil {
		writeItemGroupError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: itemGroupMemberResource, EntityID: member.ID, Action: activity.ActionDelete,
		BeforeJSON: activity.Snapshot(&member),
	})
	if groupDeleted {
		logRequestActivity(c, activityEntry{
			EntityType: itemGroupResource, EntityID: group.ID, Action: activity.ActionDelete,
			BeforeJSON: activity.Snapshot(&group),
		})
	}
	publishResourceChange("item_group", group.ID, 0, "update", gin.H{"itemId": itemID, "groupDeleted": groupDeleted})
	publishResourceChange("uns_pool", uint(itemID), 0, "create", gin.H{"itemId": itemID})
	c.JSON(http.StatusOK, gin.H{"groupDeleted": groupDeleted})
}

// datesQuery reads ?dates= (the Procurement Dashboard's date filter, see
// internal/sourcing/datefilter.go); nil when absent. A malformed value is
// answered with 400 invalid_filter.
func datesQuery(c *gin.Context) (*sourcing.DateSelection, bool) {
	sel, err := sourcing.ParseDates(c.Query("dates"))
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_filter", err.Error())
		return nil, false
	}
	return sel, true
}

// idsQuery reads ?ids=1,2,3; nil when absent.
func idsQuery(c *gin.Context) ([]uint, bool) { return idListQuery(c, "ids") }

// idListQuery reads the comma-separated ids of query parameter name; nil
// when absent. A bad id is a 400 invalid_ids.
func idListQuery(c *gin.Context, name string) ([]uint, bool) {
	raw := strings.TrimSpace(c.Query(name))
	if raw == "" {
		return nil, true
	}
	ids := []uint{}
	for _, part := range strings.Split(raw, ",") {
		id, err := strconv.ParseUint(strings.TrimSpace(part), 10, 64)
		if err != nil || id == 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_ids", name+" must be comma-separated positive integers")
			return nil, false
		}
		ids = append(ids, uint(id))
	}
	return ids, true
}

// truncate cuts s to at most n bytes without splitting a character.
func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	for n > 0 && !utf8RuneStart(s[n]) {
		n--
	}
	return s[:n]
}

func utf8RuneStart(b byte) bool { return b&0xC0 != 0x80 }

// itemApprovedAward is one approved supplier for this USN line, with its own totals.
type itemApprovedAward struct {
	// EventID and QuotationNo open the bid's Price Quotation Approval page.
	EventID       uint    `json:"eventId"`
	QuotationNo   string  `json:"quotationNo"`
	SupplierID    uint    `json:"supplierId"`
	SupplierName  string  `json:"supplierName"`
	Qty           float64 `json:"qty"`
	ApprovedPrice float64 `json:"approvedPrice"`
	Value         float64 `json:"value"`
}

// GetItemApprovedAwards returns only the suppliers awarded this item,
// with quantities, prices and values calculated from this item alone.
func GetItemApprovedAwards(c *gin.Context) {
	itemID, ok := parseIDParam(c)
	if !ok {
		return
	}
	rows := []itemApprovedAward{}
	err := config.DB.Raw(`
		SELECT b.bidding_event_id AS event_id,
		       q.code AS quotation_no,
		       a.supplier_id AS supplier_id,
		       a.supplier_name AS supplier_name,
		       SUM(a.qty) AS qty,
		       COALESCE(SUM(a.value) / NULLIF(SUM(a.qty), 0), AVG(a.approved_price)) AS approved_price,
		       SUM(a.value) AS value
		FROM bidding_event_items b
		JOIN bid_quotations q ON q.bidding_event_id = b.bidding_event_id
		JOIN bid_quotation_awards a ON a.bid_quotation_id = q.id AND a.item_id = b.item_id
		WHERE b.item_id = ? AND b.deleted_at IS NULL
		  AND q.deleted_at IS NULL AND q.status = ?
		  AND a.deleted_at IS NULL
		GROUP BY b.bidding_event_id, q.code, a.supplier_id, a.supplier_name
		ORDER BY MIN(a.id)`, itemID, models.BidQuotationStatusApproved).
		Scan(&rows).Error
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to load approved prices"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"items": rows})
}
