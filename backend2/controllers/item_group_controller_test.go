package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// setupSourcingRouter wires the USN Pool, Item's Groups and Launch Bidding
// routes the way routes.go does.
func setupSourcingRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	// The buyer tables: a line's buyer requirements and nominations
	// (nomination.go) are read once its cost sheet has a buyer id.
	gdb := testutil.SetupDB(t, append(append(rbac.AccessModels(), models.BuyerModels()...),
		&models.CostSheet{}, &models.Item{}, &models.ItemSets{}, &models.FileApproval{},
		&models.RevisionLogUpdateOrder{},
		&models.OrderBook{}, &models.PoOrderBook{},
		&models.ItemGroup{}, &models.ItemGroupMember{},
		&models.BiddingEvent{}, &models.BiddingEventItem{}, &models.BiddingOffer{}, &models.GroupOffer{},
		&models.BiddingOfferPrice{}, &models.BiddingEventLog{}, &models.BiddingInvite{}, &models.CommentRead{}, &models.Activity{},
		&models.BiddingInviteMessage{}, &models.BiddingEventDocument{}, &models.ItemQuery{},
		&models.Supplier{}, &models.SupplierBusinessConfig{}, &models.SupplierBusinessConfigChange{}, &models.PriceQuotation{},
		&models.PI{}, &models.BidQuotation{}, &models.BidQuotationAward{}, &models.BidQuotationStep{}, &models.MaterialBooking{}, &models.SupplierPI{}, &models.SupplierPILine{}, &models.SupplierPIStep{}, &models.User{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	// What the server grants at boot from roleTemplateDefaults'
	// "src_verify_usn" (rbac.SeedRoleTemplateDefaults), which this lighter
	// harness does not run. Before InitCache: RequirePermission is handed
	// the cache as it stands when the route is registered.
	require.NoError(t, rbac.NewRolePermissionRepo(gdb).
		Grant(ctx, "Merchandiser", rbac.PermSourcingVerifyUsn))
	require.NoError(t, rbac.NewRolePermissionRepo(gdb).
		Grant(ctx, "Merchandiser", rbac.ResourceCostSheet+":"+dbmodel.ActionViewLess))
	require.NoError(t, rbac.NewRolePermissionRepo(gdb).
		Grant(ctx, "Merchandiser", rbac.ResourceCostSheet+":"+dbmodel.ActionViewAll))
	// The bid quotation decisions, as roleTemplateDefaults gives them.
	for role, keys := range map[string][]string{
		"Audit": {rbac.PermQuotationAuditApprove, rbac.PermQuotationAuditSendBack, rbac.PermPiAuditApprove, rbac.PermPiAuditReturn},
		"CEO":   {rbac.PermQuotationCeoApprove, rbac.PermQuotationCeoSendBack, rbac.PermPiCeoApprove, rbac.PermPiCeoReturn},
	} {
		for _, key := range keys {
			require.NoError(t, rbac.NewRolePermissionRepo(gdb).Grant(ctx, role, key))
		}
	}
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/uns-pool", controllers.GetUnsPool)
	controllers.MountServerLists(staff)
	staff.GET("/cost-sheets/order-book/:id", controllers.GetOrderCostSheet)
	staff.GET("/uns-pool/:id/status", controllers.GetUnsStatus)
	staff.GET("/item-groups", controllers.GetItemGroups)
	staff.GET("/item-group-offers", controllers.GetGroupOffers)
	staff.GET("/item-held-offers", controllers.GetHeldOffers)
	staff.GET("/item-groups/:id/suggestions", controllers.GetItemGroupSuggestions)
	staff.GET("/item-groups/:id/supplier-suggestions", controllers.GetItemGroupSupplierSuggestions)
	staff.GET("/uns-pool/:id/supplier-suggestions", controllers.GetUnsSupplierSuggestions)
	staff.GET("/suppliers/summary", controllers.GetSupplierSummaries)
	staff.GET("/uns-verifications", controllers.GetUnsVerifications)
	usnVerify := staff.Group("")
	usnVerify.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingVerifyUsn))
	usnVerify.POST("/uns-verifications/:id/verify", controllers.ConfirmUnsVerify)
	write := staff.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingGroupWrite))
	write.POST("/uns-pool/:id/add-to-group", controllers.AddUnsToGroup)
	write.POST("/uns-pool/:id/verify-request", controllers.RequestUnsVerify)
	write.DELETE("/uns-pool/:id/verify-request", controllers.CancelUnsVerify)
	write.POST("/item-groups/:id/items", controllers.AddItemToGroup)
	write.DELETE("/item-groups/:id/items/:itemId", controllers.RemoveItemFromGroup)
	staff.GET("/bidding-events", controllers.GetBiddingEvents)
	staff.GET("/bidding-events/:id", controllers.GetBiddingEvent)
	bid := staff.Group("")
	bid.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingBidWrite))
	bid.POST("/bidding-events", controllers.CreateBiddingEvent)
	bid.PUT("/bidding-events/:id", controllers.UpdateBiddingEvent)
	bid.POST("/bidding-events/:id/schedule", controllers.ScheduleBiddingEvent)
	bid.POST("/bidding-events/:id/launch", controllers.LaunchBiddingEvent)
	bid.POST("/bidding-events/:id/cancel", controllers.CancelBiddingEvent)
	bid.DELETE("/bidding-events/:id", controllers.DeleteBiddingEvent)
	staff.GET("/bidding-events/:id/offers", controllers.GetBiddingOffers)
	bid.POST("/bidding-events/:id/offers", controllers.AddBiddingOffers)
	bid.PUT("/bidding-events/:id/offers/:offerId", controllers.UpdateBiddingOffer)
	bid.DELETE("/bidding-events/:id/offers/:offerId", controllers.DeleteBiddingOffer)
	bid.POST("/item-groups/:id/offers", controllers.AddGroupOffers)
	bid.PUT("/item-groups/:id/offers/:offerId", controllers.UpdateGroupOffer)
	bid.DELETE("/item-groups/:id/offers/:offerId", controllers.DeleteGroupOffer)
	bid.DELETE("/item-held-offers/:offerId", controllers.DeleteHeldOffer)
	staff.GET("/bidding-events/:id/details", controllers.GetBiddingEventDetails)
	staff.GET("/bidding-events/:id/invites", controllers.GetBiddingInvites)
	staff.GET("/bidding-events/:id/supplier-suggestions", controllers.GetBiddingSupplierSuggestions)
	staff.GET("/bid-quotations/complete", controllers.GetCompleteBids)
	staff.GET("/bid-quotations/approved", controllers.GetApprovedQuotations)
	staff.GET("/awarded-bids", controllers.GetAwardedBids)
	staff.GET("/awarded-bids/:id", controllers.GetAwardedBid)
	staff.GET("/bidding-events/:id/quotation", controllers.GetBidQuotation)
	staff.POST("/bid-quotations/:id/audit/approve", rbac.RequirePermission(rbac.Cache, rbac.PermQuotationAuditApprove), controllers.AuditApproveBidQuotation)
	staff.POST("/bid-quotations/:id/audit/send-back", rbac.RequirePermission(rbac.Cache, rbac.PermQuotationAuditSendBack), controllers.AuditSendBackBidQuotation)
	staff.POST("/bid-quotations/:id/ceo/approve", rbac.RequirePermission(rbac.Cache, rbac.PermQuotationCeoApprove), controllers.CeoApproveBidQuotation)
	staff.POST("/bid-quotations/:id/ceo/send-back", rbac.RequirePermission(rbac.Cache, rbac.PermQuotationCeoSendBack), controllers.CeoSendBackBidQuotation)
	bid.POST("/bidding-events/:id/pause", controllers.PauseBiddingEvent)
	bid.POST("/bidding-events/:id/resume", controllers.ResumeBiddingEvent)
	bid.POST("/bidding-events/:id/invites", controllers.AddBiddingInvites)
	bid.DELETE("/bidding-events/:id/invites/:supplierId", controllers.DeleteBiddingInvite)
	bid.PUT("/bidding-events/:id/quotation", controllers.SaveBidQuotation)
	bid.POST("/bidding-events/:id/quotation/submit", controllers.SubmitBidQuotation)
	bid.POST("/bidding-events/:id/relaunch", controllers.RelaunchBiddingEvent)
	staff.POST("/activities/:entityType/:entityId/comments", controllers.PostActivityComment)
	staff.POST("/activities/:entityType/:entityId/read", controllers.MarkActivityRead)
	return router, issuer
}

// seedSheet adds a cost sheet in status on an order book of factory.
func seedSheet(t *testing.T, id uint, status, factory, pcd string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, buyer_id, buyer_name, style_num, factory, version) VALUES (?, 1, 'Acme', ?, ?, 1)`,
		id, fmt.Sprintf("ST-%d", id), factory).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_no, buyer, style, status, order_book_id, pcddate, ou_id, version) VALUES (?, ?, 'Acme', 'S', ?, ?, ?, 1, 1)`,
		id, fmt.Sprintf("G26-%d", id), status, id, pcd).Error)
}

// seedLine adds a line to cost sheet sheetID and returns its id. qty goes
// into items.total (what Cost Details saves); total_req gets a stale value
// the Sourcing pages must not show.
func seedLine(t *testing.T, sheetID uint, category, usn, name string, qty, price float64, visible bool) uint {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO items (cost_sheet_id, category, usn, item_name, description, total, total_req, um, price, visibility, version)
		 VALUES (?, ?, ?, ?, 'Main Fabric', ?, 999999, 'MTR', ?, ?, 1)`,
		sheetID, category, usn, name, qty, price, visible).Error)
	var id uint
	require.NoError(t, config.DB.Raw(`SELECT id FROM items WHERE usn = ? AND category = ?`, usn, category).Scan(&id).Error)
	return id
}

func poolPage(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) dbmodel.Page[sourcing.Line] {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/uns-pool"+query, nil), http.StatusOK)
	var page dbmodel.Page[sourcing.Line]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	return page
}

type groupPage struct {
	Items []struct {
		ID         uint            `json:"id"`
		Code       string          `json:"code"`
		ItemName   string          `json:"itemName"`
		Items      []sourcing.Line `json:"items"`
		GrossValue float64         `json:"grossValue"`
	} `json:"items"`
	TotalCount int64 `json:"totalCount"`
}

func TestSourcing_PoolShowsOnlyCeoApprovedLines(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	pcd := time.Now().AddDate(0, 0, 10).Format(time.DateOnly)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", pcd)
	seedSheet(t, 2, models.CostSheetStatusCeoReview, "Factory 1", pcd)
	seedSheet(t, 3, models.CostSheetStatusCeoApproved, "Factory 2", "")

	cotton := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 12, 1.25, true)
	seedLine(t, 1, "fabric", "F1-HIDE", "Hidden", 1, 1, false)               // deleted from the sheet
	seedLine(t, 1, "revision_old", "F1-AAAA", "100% Cotton", 13, 1.25, true) // a change copy
	seedLine(t, 2, "fabric", "F2-WAIT", "Waiting", 1, 1, true)               // sheet not approved yet
	seedLine(t, 3, "trim", "T3-BBBB", "Button", 100, 0.1, true)

	page := poolPage(t, router, issuer, "")
	require.Equal(t, int64(2), page.TotalCount)
	byUsn := map[string]sourcing.Line{}
	for _, l := range page.Items {
		byUsn[l.Usn] = l
	}
	line := byUsn["F1-AAAA"]
	require.Equal(t, cotton, line.ItemID)
	require.Equal(t, "G26-1", line.CsNumber)
	require.Equal(t, "Factory 1", line.Factory)
	// Qty is items.total, the Total Required Quantity Cost Details saves —
	// not items.total_req (seeded stale here).
	require.Equal(t, 12.0, line.Qty)
	require.Equal(t, 15.0, line.TotalValue)
	require.Equal(t, "MTR", line.Unit)
	require.NotNil(t, line.DueDays)
	require.Equal(t, 10, *line.DueDays)
	require.Nil(t, line.SuggestedGroup)
	require.Nil(t, byUsn["T3-BBBB"].DueDays, "no PCD date")

	// Filters and search.
	require.Equal(t, int64(1), poolPage(t, router, issuer, "?factory=Factory+2").TotalCount)
	require.Equal(t, int64(1), poolPage(t, router, issuer, "?search=cotton").TotalCount)
	require.Equal(t, int64(1), poolPage(t, router, issuer, "?search=g26-3").TotalCount)

	// A supplier login is kept off the pool.
	sapDo(t, router, authedRequest(issuer, 9, rbac.RoleSupplier, http.MethodGet, "/uns-pool", nil), http.StatusForbidden)
}

func TestSourcing_PoolStatus(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "2026-07-07")
	fabric := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 5000, 1.25, true)
	require.NoError(t, config.DB.Exec(
		`UPDATE items SET source = 'Nominated', gsm = '180', shrinkage_length = 75, shrinkage_width = 40,
		 extra = '{"fiberComposition":"Polyester","countWarp":"60S","countWeft":"40S","epi":"120","ppi":"80"}'
		 WHERE id = ?`, fabric).Error)

	// Woven fabric: 19 fields. Filled: Quantity, Compositions, Count Warp,
	// Count Weft, Fabric Construction, GSM, Shrinkage, Source, Yarn Count
	// (from the counts) and UM — 10.
	page := poolPage(t, router, issuer, "")
	require.Len(t, page.Items, 1)
	require.Equal(t, 10*100/19, page.Items[0].StatusPercent)

	// The sheet's buyer (Acme, brand Acme Kids) has a fabric test and a
	// certificate for the brand: Test and Certificate Requirement are
	// filled too (#1853). Another brand's or category's rows don't count.
	seedBuyerRow(t, 1, "Acme")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET buyer_id = 1 WHERE id = 1`).Error)
	require.NoError(t, config.DB.Exec(`UPDATE orderbook SET brand = 'Acme Kids' WHERE id = 1`).Error)
	raw := config.DB.Session(&gorm.Session{SkipHooks: true})
	for _, r := range []models.BuyerTestingRequirement{
		{ItemCategory: "Zipper", TestSpecimen: "Pull strength"},
		{ItemCategory: "Fabric", TestSpecimen: "Shrinkage", Brand: "Acme Men"},
	} {
		r.BuyerID = 1
		require.NoError(t, raw.Create(&r).Error)
	}
	cert := models.BuyerCertificateRequirement{Requirement: "GOTS", Brand: "Acme Men"}
	cert.BuyerID = 1
	require.NoError(t, raw.Create(&cert).Error)
	require.Equal(t, 10*100/19, poolPage(t, router, issuer, "").Items[0].StatusPercent)

	for _, r := range []models.BuyerTestingRequirement{
		{ItemCategory: "fabric", TestSpecimen: "Colour fastness", AcceptanceCriteria: "Grade 4", Lab: "SGS"},
	} {
		r.BuyerID = 1
		require.NoError(t, raw.Create(&r).Error)
	}
	cert = models.BuyerCertificateRequirement{Requirement: "OEKO-TEX", RequiredCondition: "Class 1", Brand: "Acme Kids"}
	cert.BuyerID = 1
	require.NoError(t, raw.Create(&cert).Error)
	require.Equal(t, 12*100/19, poolPage(t, router, issuer, "").Items[0].StatusPercent)

	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/uns-pool/%d/status", fabric), nil), http.StatusOK)
	var popup sourcing.StatusDetail
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &popup))
	require.Equal(t, 12*100/19, popup.Percent)
	fields := map[string]sourcing.StatusField{}
	for _, f := range popup.Fields {
		fields[f.Key] = f
	}
	require.True(t, fields["testRequirement"].Filled)
	require.Equal(t, "Colour fastness (fabric): Grade 4 · SGS", fields["testRequirement"].Value)
	require.True(t, fields["certificateRequirement"].Filled)
	require.Equal(t, "OEKO-TEX: Class 1", fields["certificateRequirement"].Value)
	require.False(t, fields["paymentTerms"].Filled)
}

func TestSourcing_AddToGroupRemoveAndSuggest(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	seedSheet(t, 2, models.CostSheetStatusCeoApproved, "Factory 2", "")
	first := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	second := seedLine(t, 2, "fabric", "F2-BBBB", " 100% cotton ", 5, 2, true)
	other := seedLine(t, 2, "fabric", "F2-CCCC", "Denim", 1, 1, true)

	addPath := func(id uint) string { return fmt.Sprintf("/uns-pool/%d/add-to-group", id) }
	// Grouping needs sourcing:group.write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, addPath(first), nil), http.StatusForbidden)

	// The first Add to Group creates the group.
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, addPath(first), nil), http.StatusOK)
	var res struct {
		Group   models.ItemGroup `json:"group"`
		Created bool             `json:"created"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.True(t, res.Created)
	require.Equal(t, fmt.Sprintf("BG-FAB-%03d", res.Group.ID), res.Group.Code)
	require.Equal(t, "Main Fabric", res.Group.Subtitle)
	groupID := res.Group.ID

	// Status details remain readable after the line moves into a group; the
	// Item's Groups Source Type popup uses the same read-only detail.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/uns-pool/%d/status", first), nil), http.StatusOK)

	// The line left the pool; the same-named line now suggests that group.
	page := poolPage(t, router, issuer, "")
	require.Equal(t, int64(2), page.TotalCount)
	for _, l := range page.Items {
		if l.ItemID == second {
			require.NotNil(t, l.SuggestedGroup)
			require.Equal(t, res.Group.Code, l.SuggestedGroup.Code)
		} else {
			require.Nil(t, l.SuggestedGroup)
		}
	}

	// Adding it again: it is no longer in the pool.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, addPath(first), nil), http.StatusConflict)

	// The group's suggestions are the matching pool line only.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/item-groups/%d/suggestions", groupID), nil), http.StatusOK)
	var sugg dbmodel.Page[sourcing.Line]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &sugg))
	require.Len(t, sugg.Items, 1)
	require.Equal(t, second, sugg.Items[0].ItemID)

	itemsPath := fmt.Sprintf("/item-groups/%d/items", groupID)
	// A different item name doesn't fit the group.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, itemsPath, map[string]any{"itemId": other}), http.StatusBadRequest)
	// The matching one joins it (Add Item), not a new group.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, itemsPath, map[string]any{"itemId": second}), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.False(t, res.Created)
	require.Equal(t, groupID, res.Group.ID)

	var groups groupPage
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Equal(t, int64(1), groups.TotalCount)
	require.Len(t, groups.Items[0].Items, 2)
	require.Equal(t, 30.0, groups.Items[0].GrossValue)
	// Search and factory reach into the group's lines.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups?search=f2-bbbb&factory=Factory+2", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Equal(t, int64(1), groups.TotalCount)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups?factory=Factory+3", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Zero(t, groups.TotalCount)

	// Removing a line returns it to the pool; removing the last removes the group.
	remove := func(id uint) bool {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("%s/%d", itemsPath, id), nil), http.StatusOK)
		var out struct {
			GroupDeleted bool `json:"groupDeleted"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out.GroupDeleted
	}
	require.False(t, remove(first))
	require.True(t, remove(second))
	require.Equal(t, int64(3), poolPage(t, router, issuer, "").TotalCount)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Zero(t, groups.TotalCount)

	// With the old group gone, Add to Group starts a new one.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, addPath(first), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.True(t, res.Created)
	require.NotEqual(t, groupID, res.Group.ID)
}

// seedSourcedLine adds a line with a Source and a Develop Supplier — the
// column, or extra.developSupplier when inExtra.
func seedSourcedLine(t *testing.T, sheetID uint, usn, name, source, supplier string, inExtra bool) uint {
	t.Helper()
	column, extra := supplier, "{}"
	if inExtra {
		column, extra = "", fmt.Sprintf(`{"developSupplier":%q}`, supplier)
	}
	require.NoError(t, config.DB.Exec(
		`INSERT INTO items (cost_sheet_id, category, usn, item_name, description, total, um, price, visibility, version, source, develop_supplier, extra)
		 VALUES (?, 'fabric', ?, ?, 'Main Fabric', 10, 'MTR', 1, true, 1, ?, ?, ?)`,
		sheetID, usn, name, source, column, extra).Error)
	var id uint
	require.NoError(t, config.DB.Raw(`SELECT id FROM items WHERE usn = ?`, usn).Scan(&id).Error)
	return id
}

// Groups match on the buyer (rule.go): a verified nominated USN groups
// Buyer > Item > Supplier (the buyer profile's suppliers), a non-verified
// one Buyer > Item whatever supplier the merchant typed, and a
// non-nominated one by item across buyers. A nominated group never takes
// another buyer's USN, and verified and non-verified never mix.
// seedTwoBuyers seeds buyers 1 Acme (sheets 1 and 2) and 2 Brio (sheet 3),
// Active suppliers 11 Zip Co and 13 Other Zip, and both buyers' profile
// nominating Zip Co for Woven Fabric; line adds a Woven Fabric USN.
func seedTwoBuyers(t *testing.T) (line func(sheet uint, usn, source, supplier string) uint) {
	t.Helper()
	seedBuyerRow(t, 1, "Acme")
	seedBuyerRow(t, 2, "Brio")
	for id, buyer := range map[uint]uint{1: 1, 2: 1, 3: 2} {
		seedSheet(t, id, models.CostSheetStatusCeoApproved, "Factory 1", "")
		require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET buyer_id = ?, buyer = ? WHERE id = ?`,
			buyer, map[uint]string{1: "Acme", 2: "Brio"}[buyer], id).Error)
	}
	for id, name := range map[uint]string{11: "Zip Co", 13: "Other Zip"} {
		require.NoError(t, config.DB.Exec(
			`INSERT INTO suppliers (id, supplier_name, status, version) VALUES (?, ?, ?, 1)`,
			id, name, models.SupplierStatusActive).Error)
	}
	for _, buyer := range []uint{1, 2} {
		require.NoError(t, config.DB.Exec(
			`INSERT INTO buyer_nominated_items (buyer_id, item_category, nominated_supplier_id, supplier_name, version)
			 VALUES (?, 'Woven Fabric', 11, 'Zip Co', 1)`, buyer).Error)
	}
	return func(sheet uint, usn, source, supplier string) uint {
		id := seedSourcedLine(t, sheet, usn, "Woven Fabric", source, supplier, false)
		require.NoError(t, config.DB.Exec(`UPDATE items SET extra = '{"fabricCategory":"Woven Fabric"}' WHERE id = ?`, id).Error)
		return id
	}
}

func TestSourcing_GroupsMatchBuyer(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	line := seedTwoBuyers(t)
	v1 := line(1, "F1-V01", "Nominated", "Zip Co")
	v2 := line(2, "F2-V02", "Nominated", "zip co")
	v3 := line(2, "F2-V03", "Nominated", "Zip Co")
	vB := line(3, "F3-V01", "Nominated", "Zip Co")
	n1 := line(1, "F1-N01", "Nominated", "Mill A")
	n2 := line(2, "F2-N02", "Nominated", "Mill B")
	nB := line(3, "F3-N01", "Nominated", "Mill A")
	p1 := line(1, "F1-P01", "Non-Nominated", "")
	p2 := line(3, "F3-P01", "Non-Nominated", "")

	rows := func() map[uint]sourcing.Line {
		out := map[uint]sourcing.Line{}
		for _, l := range poolPage(t, router, issuer, "").Items {
			out[l.ItemID] = l
		}
		return out
	}
	pool := rows()
	require.Len(t, pool, 9)
	for _, id := range []uint{v1, v2, v3, vB, n1, n2, nB, p1, p2} {
		require.True(t, pool[id].Groupable, "every line with a buyer can start or join its group")
	}
	require.Equal(t, sourcing.NominationVerified, pool[v1].NominationKind)
	require.Equal(t, sourcing.NominationNonVerified, pool[n1].NominationKind)

	type result struct {
		Group struct {
			ID           uint   `json:"id"`
			Kind         string `json:"kind"`
			BuyerID      uint   `json:"buyerId"`
			BuyerName    string `json:"buyerName"`
			Nominated    bool   `json:"nominated"`
			SupplierName string `json:"supplierName"`
		} `json:"group"`
		Created bool `json:"created"`
	}
	add := func(id uint) result {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
		var res result
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
		return res
	}

	// Verified: Buyer > Item > Supplier.
	verified := add(v1)
	require.True(t, verified.Created)
	require.Equal(t, sourcing.NominationVerified, verified.Group.Kind)
	require.Equal(t, uint(1), verified.Group.BuyerID)
	require.Equal(t, "Acme", verified.Group.BuyerName)
	require.Equal(t, "Zip Co", verified.Group.SupplierName)
	require.True(t, verified.Group.Nominated)
	pool = rows()
	require.NotNil(t, pool[v2].SuggestedGroup)
	require.Equal(t, verified.Group.ID, pool[v2].SuggestedGroup.ID)
	require.Nil(t, pool[vB].SuggestedGroup, "another buyer's line isn't suggested the group")
	require.Nil(t, pool[n1].SuggestedGroup, "nor a non-verified one")
	require.Equal(t, verified.Group.ID, add(v2).Group.ID)
	otherBuyer := add(vB)
	require.True(t, otherBuyer.Created)
	require.Equal(t, uint(2), otherBuyer.Group.BuyerID)

	// Non-verified: Buyer > Item, whatever supplier the merchant typed.
	nonVerified := add(n1)
	require.True(t, nonVerified.Created)
	require.Equal(t, sourcing.NominationNonVerified, nonVerified.Group.Kind)
	require.Equal(t, uint(1), nonVerified.Group.BuyerID)
	require.Empty(t, nonVerified.Group.SupplierName)
	require.NotEqual(t, verified.Group.ID, nonVerified.Group.ID)
	joined := add(n2)
	require.False(t, joined.Created)
	require.Equal(t, nonVerified.Group.ID, joined.Group.ID)

	// No force-add (#1955): another buyer's USN, or a verified one in a
	// non-verified group, is refused, force flag or not.
	force := func(groupID, itemID uint, code string) {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/item-groups/%d/items", groupID),
			map[string]any{"itemId": itemID, "force": true}), http.StatusBadRequest)
		require.Contains(t, w.Body.String(), code)
	}
	force(nonVerified.Group.ID, nB, "buyer_mismatch")
	force(nonVerified.Group.ID, v3, "group_mismatch")
	require.True(t, add(nB).Created, "the other buyer's non-verified line starts its own group")

	// Non-nominated: one group across buyers.
	plain := add(p1)
	require.True(t, plain.Created)
	require.Equal(t, sourcing.NominationNonNominated, plain.Group.Kind)
	require.Zero(t, plain.Group.BuyerID)
	require.False(t, plain.Group.Nominated)
	require.Equal(t, plain.Group.ID, add(p2).Group.ID)

	// The groups list says whose group it is.
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups", nil), http.StatusOK)
	require.Contains(t, w.Body.String(), `"buyerName":"Acme"`)
	require.Contains(t, w.Body.String(), `"kind":"verified"`)
}

// matchingJSON is GET /uns-pool/:id/matching-groups.
type matchingJSON struct {
	Groups []struct {
		ID           uint   `json:"id"`
		Code         string `json:"code"`
		Nominated    bool   `json:"nominated"`
		SupplierName string `json:"supplierName"`
		ItemCount    int64  `json:"itemCount"`
	} `json:"groups"`
	CanStartGroup bool `json:"canStartGroup"`
	IndividualBid bool `json:"individualBid"`
}

// The pool's "Next" for a non-verified line (Group Suggestion): its
// buyer and item's open non-verified group, or a new one when there is
// none, or Individual Bid; whether the merchandiser has answered the
// verification request or not.
func TestSourcing_NonVerifiedMatchingGroups(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	router.GET("/uns-pool/:id/matching-groups", authz.AuthMiddleware(issuer), controllers.GetUnsMatchingGroups)
	line := seedTwoBuyers(t)
	n1 := line(1, "F1-N01", "Nominated", "Mill A")
	n2 := line(2, "F2-N02", "Nominated", "Mill B")
	n3 := line(1, "F1-N03", "Nominated", "Mill C")
	nB := line(3, "F3-N01", "Nominated", "Mill A")
	v1 := line(1, "F1-V01", "Nominated", "Zip Co")
	v2 := line(2, "F2-V02", "Nominated", "Zip Co")

	matches := func(id uint) matchingJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, fmt.Sprintf("/uns-pool/%d/matching-groups", id), nil), http.StatusOK)
		var m matchingJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &m))
		return m
	}
	post := func(path string, body any, want int) groupedResultJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, body), want)
		var res groupedResultJSON
		_ = json.Unmarshal(w.Body.Bytes(), &res)
		return res
	}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/verify-request", n1), nil), http.StatusOK)

	// No group yet: a new group or Individual Bid.
	m := matches(n1)
	require.Empty(t, m.Groups)
	require.True(t, m.CanStartGroup)
	require.True(t, m.IndividualBid)

	// Another buyer's non-verified group and a verified group of the item
	// are never offered.
	post(fmt.Sprintf("/uns-pool/%d/add-to-group", nB), nil, http.StatusOK)
	post(fmt.Sprintf("/uns-pool/%d/add-to-group", v1), nil, http.StatusOK)
	m = matches(n1)
	require.Empty(t, m.Groups)
	require.True(t, m.CanStartGroup)

	// The buyer's item group, once started, is the one to assign: one
	// open at a time, so no new group alongside it.
	started := post(fmt.Sprintf("/uns-pool/%d/add-to-group", n2), nil, http.StatusOK)
	require.True(t, started.Created)
	m = matches(n1)
	require.Len(t, m.Groups, 1)
	require.Equal(t, started.Group.ID, m.Groups[0].ID)
	require.True(t, m.Groups[0].Nominated)
	require.EqualValues(t, 1, m.Groups[0].ItemCount)
	require.False(t, m.CanStartGroup)
	require.True(t, m.IndividualBid)
	// Assign existing group, whatever supplier the merchant typed.
	require.Equal(t, started.Group.ID, post(fmt.Sprintf("/item-groups/%d/items", started.Group.ID), map[string]any{"itemId": n1}, http.StatusOK).Group.ID)
	require.Equal(t, started.Group.ID, post(fmt.Sprintf("/item-groups/%d/items", started.Group.ID), map[string]any{"itemId": n3}, http.StatusOK).Group.ID)

	// A verified line isn't offered the Group Suggestion.
	m = matches(v2)
	require.Empty(t, m.Groups)
	require.False(t, m.CanStartGroup)
	require.False(t, m.IndividualBid)
}

// A nominated line whose sheet has no buyer id (a legacy free-text buyer)
// has no group key: it is single nominated and non-verified, "Next" offers
// Individual Bid and only an open nominated group of its item and supplier
// (#1955), and it never starts a group.
func TestSourcing_SingleNominatedMatchingGroups(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	router.GET("/uns-pool/:id/matching-groups", authz.AuthMiddleware(issuer), controllers.GetUnsMatchingGroups)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	single := seedSourcedLine(t, 1, "F1-SN01", "Button", "Nominated", "YKK", false)
	plain := seedSourcedLine(t, 1, "F1-BT01", "button", "Non-Nominated", "", false)

	rows := map[uint]sourcing.Line{}
	for _, l := range poolPage(t, router, issuer, "").Items {
		rows[l.ItemID] = l
	}
	require.Equal(t, sourcing.RuleSingleNominated, rows[single].GroupRule)
	require.False(t, rows[single].Groupable)

	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, fmt.Sprintf("/uns-pool/%d/matching-groups", single), nil), http.StatusOK)
	var m matchingJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &m))
	require.Empty(t, m.Groups)
	require.False(t, m.CanStartGroup)
	require.True(t, m.IndividualBid)

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", single), nil), http.StatusConflict)
	// The item's non-nominated group doesn't take it either.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", plain), nil), http.StatusOK)
	var started groupedResultJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &started))
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/item-groups/%d/items", started.Group.ID),
		map[string]any{"itemId": single}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "group_mismatch")
}

type groupedResultJSON struct {
	Group struct {
		ID           uint   `json:"id"`
		Nominated    bool   `json:"nominated"`
		SupplierName string `json:"supplierName"`
	} `json:"group"`
	Created bool `json:"created"`
}

// #1468: a group's "Add Item" lists every pending pool line, best matches
// first; only an exact fit joins (#1955: no force-add).
func TestItemGroups_AddItemCandidatesAndForce(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	seedSheet(t, 2, models.CostSheetStatusCeoApproved, "Factory 1", "")
	first := seedLine(t, 1, "trim", "T1-AAAA", "Woven Main Label", 100, 0.1, true)
	exact := seedLine(t, 2, "trim", "T2-BBBB", "woven main label ", 50, 0.1, true)
	nominated := seedLine(t, 2, "trim", "T2-CCCC", "Woven Main Label", 10, 0.1, true)
	care := seedLine(t, 2, "trim", "T2-DDDD", "Woven Care Label", 20, 0.2, true)
	cone := seedLine(t, 2, "trim", "T2-EEEE", "Sewing Thread", 5, 0.5, true)
	carton := seedLine(t, 2, "packing", "P2-FFFF", "Carton 5 Ply", 8, 1.4, true)
	exec := func(sql string, args ...any) { require.NoError(t, config.DB.Exec(sql, args...).Error) }
	exec(`UPDATE items SET source = 'Nominated', develop_supplier = 'ABC Ltd' WHERE id = ?`, nominated)
	exec(`UPDATE items SET um = 'CONE' WHERE id = ?`, cone)

	var started groupedResultJSON
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", first), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &started))
	groupID := started.Group.ID

	list := func(query string) dbmodel.Page[sourcing.Candidate] {
		t.Helper()
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
			fmt.Sprintf("/item-groups/%d/suggestions?scope=all%s", groupID, query), nil), http.StatusOK)
		var page dbmodel.Page[sourcing.Candidate]
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		return page
	}

	// Every pending line of the group's category, best match first; the
	// Packing carton is another category, so it isn't listed.
	page := list("")
	require.Equal(t, int64(4), page.TotalCount)
	var order []uint
	for _, c := range page.Items {
		order = append(order, c.ItemID)
	}
	require.Equal(t, []uint{exact, nominated, care, cone}, order)
	byID := map[uint]sourcing.Candidate{}
	for _, c := range page.Items {
		byID[c.ItemID] = c
	}
	require.Equal(t, sourcing.MatchExact, byID[exact].MatchLevel)
	require.Equal(t, 100, byID[exact].MatchPercent)
	require.Empty(t, byID[exact].Differences)
	require.Equal(t, sourcing.MatchSameItem, byID[nominated].MatchLevel)
	require.Equal(t, 90, byID[nominated].MatchPercent)
	require.Equal(t, []string{"Source: Nominated – ABC Ltd (group: Non-nominated)"}, byID[nominated].Differences)
	// "Woven Care Label" shares 2 of the 4 distinct words: 20 + 60 × 0.5.
	require.Equal(t, sourcing.MatchSameCategory, byID[care].MatchLevel)
	require.Equal(t, 50, byID[care].MatchPercent)
	require.Equal(t, sourcing.MatchSameCategory, byID[cone].MatchLevel)
	require.True(t, byID[cone].UnitMismatch)
	require.Contains(t, byID[cone].Differences, "Unit: CONE (group: MTR)")
	require.Equal(t, "MTR", byID[cone].GroupUnit)

	// The search narrows it; another category stays out even when asked for.
	page = list("&search=care")
	require.Len(t, page.Items, 1)
	require.Equal(t, care, page.Items[0].ItemID)
	page = list("&search=carton")
	require.Empty(t, page.Items)
	page = list("&page=2&pageSize=2")
	require.Equal(t, int64(4), page.TotalCount)
	require.Equal(t, []uint{care, cone}, []uint{page.Items[0].ItemID, page.Items[1].ItemID})

	// Without scope the suggestions are still the exact fits only.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/item-groups/%d/suggestions", groupID), nil), http.StatusOK)
	var exactOnly dbmodel.Page[sourcing.Line]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &exactOnly))
	require.Len(t, exactOnly.Items, 1)
	require.Equal(t, exact, exactOnly.Items[0].ItemID)

	itemsPath := fmt.Sprintf("/item-groups/%d/items", groupID)
	add := func(itemID uint, force bool, status int) string {
		t.Helper()
		return sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, itemsPath,
			map[string]any{"itemId": itemID, "force": force}), status).Body.String()
	}
	// An exact match joins without force.
	add(exact, false, http.StatusOK)
	// Nothing else joins, force or not: another item, another category,
	// another unit.
	require.Contains(t, add(care, false, http.StatusBadRequest), "group_mismatch")
	require.Contains(t, add(care, true, http.StatusBadRequest), "group_mismatch")
	require.Contains(t, add(carton, true, http.StatusBadRequest), "group_mismatch")
	require.Contains(t, add(cone, true, http.StatusBadRequest), "group_mismatch")

	page = list("")
	require.Equal(t, int64(3), page.TotalCount, "the added line left the pool")
}

// #1452: a pool line carries its cost sheet's order (the CS Number link opens
// the sheet by it) and its Due Day: the days since the sheet was approved.
func TestUnsPool_OrderBookAndDueSince(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	seedLine(t, 1, "trim", "T1-AAAA", "Woven Main Label", 100, 0.1, true)
	approved := time.Now().AddDate(0, 0, -3).Format("2006-01-02")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET approved_date = ? WHERE id = 1`, approved).Error)

	page := poolPage(t, router, issuer, "")
	require.Len(t, page.Items, 1)
	require.Equal(t, uint(1), page.Items[0].OrderBookID)
	require.NotNil(t, page.Items[0].DueSince)
	require.Equal(t, 3, *page.Items[0].DueSince)
}
