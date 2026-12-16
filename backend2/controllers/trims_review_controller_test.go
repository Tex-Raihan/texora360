package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

type trimsListPage struct {
	Items []struct {
		ItemID        uint   `json:"itemId"`
		CostSheetID   uint   `json:"costSheetId"`
		CsNumber      string `json:"csNumber"`
		Usn           string `json:"usn"`
		Category      string `json:"category"`
		CategoryLabel string `json:"categoryLabel"`
		Material      string `json:"material"`
		Costed        string `json:"costed"`
		Factory       string `json:"factory"`
		Merchant      string `json:"merchant"`
		Assigned      string `json:"assigned"`
		DueDay        string `json:"dueDay"`
		Submitted     bool   `json:"submitted"`
		Status        string `json:"status"`
	} `json:"items"`
	TotalCount int64 `json:"totalCount"`
}

type trimsDetails struct {
	CostSheetID uint `json:"costSheetId"`
	OrderBookID uint `json:"orderBookId"`
	Summary     struct {
		Total           int  `json:"total"`
		Submitted       int  `json:"submitted"`
		Pending         int  `json:"pending"`
		Approved        int  `json:"approved"`
		NotApproved     int  `json:"notApproved"`
		OpenQueries     int  `json:"openQueries"`
		UnreadResponses int  `json:"unreadResponses"`
		AllSubmitted    bool `json:"allSubmitted"`
	} `json:"summary"`
	CsNumber string         `json:"csNumber"`
	Buyer    string         `json:"buyer"`
	Factory  string         `json:"factory"`
	CanEdit  bool           `json:"canEdit"`
	Counts   map[string]int `json:"counts"`
	Items    []trimsItem    `json:"items"`
}

type trimsItem struct {
	ID                  uint    `json:"id"`
	Usn                 string  `json:"usn"`
	Category            string  `json:"category"`
	CategoryLabel       string  `json:"categoryLabel"`
	ItemName            string  `json:"itemName"`
	Uom                 string  `json:"uom"`
	BudgetedConsumption float64 `json:"budgetedConsumption"`
	RequiredQty         float64 `json:"requiredQty"`
	CostedWaste         float64 `json:"costedWaste"`
	CctWaste            float64 `json:"cctWaste"`
	VsCosted            float64 `json:"vsCosted"`
	Approved            bool    `json:"approved"`
	Status              string  `json:"status"`
	Submitted           bool    `json:"submitted"`
	QueryCount          int     `json:"queryCount"`
	OpenQueryCount      int     `json:"openQueryCount"`
	HasResponse         bool    `json:"hasResponse"`
	HasUnreadResponse   bool    `json:"hasUnreadResponse"`
	ResponsePreview     string  `json:"responsePreview"`
	QueryTitles         []string `json:"queryTitles"`
}

type itemQuery struct {
	ID         uint   `json:"id"`
	Title      string `json:"title"`
	Answer     string `json:"answer"`
	Answered   bool   `json:"answered"`
	HasUnread  bool   `json:"hasUnread"`
	Confirmed  bool   `json:"confirmed"`
	Attachment string `json:"attachmentUrl"`
}

type trimsEnv struct {
	router                  *gin.Engine
	issuer                  *authn.TokenIssuer
	admin, merch, cad, cad2 uint
	hmSheet, zaraSheet      uint
	button, carton, embroid uint
}

func setupTrimsReview(t *testing.T) *trimsEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, append(rbac.AccessModels(),
		&models.User{}, &models.Buyer{}, &models.CostSheet{}, &models.Item{}, &models.OrderBook{},
		&models.TrimsReview{}, &models.ItemQuery{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	raw := gdb.Session(&gorm.Session{SkipHooks: true})

	env := &trimsEnv{issuer: authn.NewTokenIssuer("test-secret", time.Hour)}
	user := func(name, role string) uint {
		u := models.User{Name: name, Email: name + "@example.test", Role: role}
		require.NoError(t, raw.Create(&u).Error)
		return u.ID
	}
	env.admin = user("Admin", "ADMIN")
	env.merch = user("Sabbir", "Merchandiser")
	env.cad = user("Nasrin", rbac.RoleCAD)
	env.cad2 = user("Rafi", rbac.RoleCAD)
	head := user("Head", rbac.RoleHeadOfCAD)

	hm := models.Buyer{BuyerName: "H&M"}
	require.NoError(t, raw.Create(&hm).Error)
	zara := models.Buyer{BuyerName: "Zara"}
	require.NoError(t, raw.Create(&zara).Error)

	require.NoError(t, gdb.Exec(
		`INSERT INTO orderbook (id, buyer_id, buyer_name, style_num, factory, ou_id) VALUES (7, ?, 'H&M', 'HM-1', 'GEAL', ?)`,
		hm.ID, env.merch).Error)

	sheet := func(orderNo, buyer string, orderBook *uint, items ...*models.Item) uint {
		cs := models.CostSheet{OrderBookID: orderBook}
		cs.OrderNo, cs.Buyer, cs.Style = orderNo, buyer, "ST-1"
		cs.Shipment = time.Now().AddDate(0, 0, 10).Format("2006-01-02")
		cs.Status = models.CostSheetStatusIeReview
		cs.OUId, cs.Visibility = env.merch, true
		require.NoError(t, gdb.Create(&cs).Error)
		for _, it := range items {
			it.CostSheetID = cs.ID
			it.Visibility = true
			require.NoError(t, raw.Create(it).Error)
		}
		return cs.ID
	}
	button := &models.Item{Category: models.ItemCategoryTrim, Usn: "T1", ItemName: "Main button 20L", Yy: 6, Um: "pcs", Wastage: 2, TotalReq: 22950}
	carton := &models.Item{Category: models.ItemCategoryPacking, Usn: "P1", ItemName: "Carton", Yy: 0.1, Um: "pcs", Wastage: 1.5}
	embroid := &models.Item{Category: models.ItemCategoryMis, Usn: "M1", ItemType: "Chest Embroidery", Yy: 1, Wastage: 1}
	ob := uint(7)
	env.hmSheet = sheet("G26-0001", "H&M", &ob,
		&models.Item{Category: models.ItemCategoryFabric, Usn: "F1", ItemName: "Single Jersey", Yy: 0.3, Um: "KG"},
		button, carton, embroid,
		&models.Item{Category: models.ItemCategoryOther, Usn: "O1", ItemName: "Lab Test", Yy: 1},
	)
	env.button, env.carton, env.embroid = button.ID, carton.ID, embroid.ID
	env.zaraSheet = sheet("G26-0002", "Zara", nil,
		&models.Item{Category: models.ItemCategoryTrim, Usn: "T9", ItemName: "Zipper", Yy: 1, Um: "pcs"},
	)

	_, err := rbac.SetCadUserBuyers(ctx, gdb, head, env.cad, []uint{hm.ID})
	require.NoError(t, err)

	env.router = gin.New()
	env.router.Use(authz.AuthMiddleware(env.issuer))
	env.router.GET("/trims-and-others", controllers.GetTrimsReviews)
	env.router.GET("/trims-and-others/order-book/:id", controllers.GetTrimsReviewDetailsByOrderBook)
	env.router.POST("/trims-and-others/order-book/:id/submit", controllers.SubmitTrimsReviewByOrderBook)
	env.router.GET("/trims-and-others/:id", controllers.GetTrimsReviewDetails)
	env.router.POST("/trims-and-others/:id/submit", controllers.SubmitTrimsReview)
	env.router.PATCH("/trims-and-others/items/:id", controllers.PatchTrimsReviewItem)
	env.router.GET("/trims-and-others/items/:id/queries", controllers.GetItemQueries)
	env.router.POST("/trims-and-others/items/:id/queries", controllers.CreateItemQuery)
	env.router.POST("/item-queries/:id/answer", controllers.AnswerItemQuery)
	env.router.POST("/item-queries/:id/read", controllers.MarkItemQueryRead)
	env.router.POST("/item-queries/:id/confirm", controllers.ConfirmItemQuery)
	return env
}

func (env *trimsEnv) do(t *testing.T, userID uint, role, method, path string, body any, out any) int {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, method, path, body))
	if out != nil && w.Code < 300 {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), out), w.Body.String())
	}
	return w.Code
}

func (env *trimsEnv) details(t *testing.T, userID uint, role string) trimsDetails {
	t.Helper()
	var d trimsDetails
	require.Equal(t, http.StatusOK, env.do(t, userID, role, http.MethodGet, fmt.Sprintf("/trims-and-others/%d", env.hmSheet), nil, &d))
	return d
}

func (d trimsDetails) item(t *testing.T, id uint) trimsItem {
	t.Helper()
	for _, it := range d.Items {
		if it.ID == id {
			return it
		}
	}
	t.Fatalf("item %d not in details", id)
	return trimsItem{}
}

func TestTrimsReviews_ListCoversTheFourSections(t *testing.T) {
	env := setupTrimsReview(t)

	var page trimsListPage
	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all", nil, &page))
	require.EqualValues(t, 5, page.TotalCount, "every trim line, the fabric left out")
	require.Equal(t, "G26-0002", page.Items[0].CsNumber, "newest sheet first")

	byUsn := map[string]int{}
	for i, r := range page.Items {
		byUsn[r.Usn] = i
	}
	btn := page.Items[byUsn["T1"]]
	require.Equal(t, "trim", btn.Category)
	require.Equal(t, "Stitching Trims", btn.CategoryLabel)
	require.Equal(t, "Main button 20L", btn.Material)
	require.Equal(t, "6 pcs +2%", btn.Costed)
	require.Equal(t, "GEAL", btn.Factory)
	require.Equal(t, "Sabbir", btn.Merchant)
	require.Equal(t, "Nasrin", btn.Assigned)
	require.Equal(t, "10 Days", btn.DueDay)
	require.False(t, btn.Submitted)
	require.Equal(t, "Value Addition", page.Items[byUsn["M1"]].CategoryLabel)
	require.Equal(t, "Chest Embroidery", page.Items[byUsn["M1"]].Material, "falls back to the item type")
	require.Equal(t, "Other Charge", page.Items[byUsn["O1"]].CategoryLabel)

	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&category=packing,mis", nil, &page))
	require.EqualValues(t, 2, page.TotalCount)
	require.Equal(t, http.StatusBadRequest, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?category=fabric", nil, nil))

	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&q=zipper", nil, &page))
	require.EqualValues(t, 1, page.TotalCount)
}

func TestTrimsReviews_CadSeesAssignedBuyersOnly(t *testing.T) {
	env := setupTrimsReview(t)

	var page trimsListPage
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, "/trims-and-others", nil, &page))
	require.EqualValues(t, 4, page.TotalCount)
	for _, r := range page.Items {
		require.Equal(t, env.hmSheet, r.CostSheetID)
	}
	require.Equal(t, http.StatusOK, env.do(t, env.cad2, rbac.RoleCAD, http.MethodGet, "/trims-and-others", nil, &page))
	require.Zero(t, page.TotalCount)

	d := env.details(t, env.cad, rbac.RoleCAD)
	require.Len(t, d.Items, 4)
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodGet, fmt.Sprintf("/trims-and-others/%d", env.hmSheet), nil, nil))
	require.Equal(t, http.StatusNotFound, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others/9999", nil, nil))
}

func TestTrimsReviewDetails_DefaultsAndTabs(t *testing.T) {
	env := setupTrimsReview(t)

	d := env.details(t, env.merch, "Merchandiser")
	require.Equal(t, "G26-0001", d.CsNumber)
	require.Equal(t, "GEAL", d.Factory)
	require.True(t, d.CanEdit)
	require.Equal(t, map[string]int{"all": 4, "trim": 1, "packing": 1, "mis": 1, "other": 1}, d.Counts)
	require.Equal(t, []string{"trim", "packing", "mis", "other"},
		[]string{d.Items[0].Category, d.Items[1].Category, d.Items[2].Category, d.Items[3].Category}, "tab order")

	btn := d.item(t, env.button)
	require.Equal(t, "T1", btn.Usn)
	require.Equal(t, "pcs", btn.Uom)
	require.Equal(t, 6.0, btn.BudgetedConsumption)
	require.Equal(t, 22950.0, btn.RequiredQty)
	require.Equal(t, 2.0, btn.CostedWaste)
	require.Equal(t, 2.0, btn.CctWaste, "not reviewed yet: the costed waste")
	require.Zero(t, btn.VsCosted)
	require.True(t, btn.Approved)

	var only trimsDetails
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/trims-and-others/%d?category=packing", env.hmSheet), nil, &only))
	require.Len(t, only.Items, 1)
	require.Equal(t, 4, only.Counts["trim"]+only.Counts["packing"]+only.Counts["mis"]+only.Counts["other"], "counts cover every tab")
}

func TestTrimsReview_PatchAndSubmit(t *testing.T) {
	env := setupTrimsReview(t)
	path := fmt.Sprintf("/trims-and-others/items/%d", env.button)

	var it trimsItem
	// Any role that can edit the sheet may change CCT waste.
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPatch, path,
		map[string]any{"cctWaste": 3.5}, &it))
	require.Equal(t, 3.5, it.CctWaste)
	require.Equal(t, -1.5, it.VsCosted, "costed minus CCT waste: over budget is negative")
	require.True(t, it.Approved, "approval kept")
	require.Equal(t, 3.5, trimsApprovedConsumption(t, env.button), "approved: the CCT waste goes to the cost sheet")

	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPatch, path,
		map[string]any{"approved": false}, &it))
	require.False(t, it.Approved)
	require.Equal(t, 3.5, it.CctWaste, "waste kept")
	require.Zero(t, trimsApprovedConsumption(t, env.button), "not approved: cleared")

	require.Equal(t, http.StatusBadRequest, env.do(t, env.admin, "ADMIN", http.MethodPatch, path, map[string]any{"cctWaste": -1}, nil))
	require.Equal(t, http.StatusBadRequest, env.do(t, env.merch, "Merchandiser", http.MethodPatch, path, map[string]any{}, nil))
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodPatch, path, map[string]any{"approved": true}, nil))
	// CAD reviews the sheets of the buyers it is assigned, CCT waste included.
	embroid := fmt.Sprintf("/trims-and-others/items/%d", env.embroid)
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPatch, embroid, map[string]any{"cctWaste": 1.25}, &it))
	require.Equal(t, 1.25, it.CctWaste)
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPatch, embroid, map[string]any{"approved": false}, &it))
	require.False(t, it.Approved)
	cadView := env.details(t, env.cad, rbac.RoleCAD)
	require.True(t, cadView.CanEdit)
	require.Equal(t, http.StatusNotFound, env.do(t, env.admin, "ADMIN", http.MethodPatch, "/trims-and-others/items/9999", map[string]any{"cctWaste": 1}, nil))

	d := env.details(t, env.merch, "Merchandiser")
	require.Equal(t, 3.5, d.item(t, env.button).CctWaste)
	require.False(t, d.item(t, env.button).Approved)

	// Submit one line, then the rest.
	submit := fmt.Sprintf("/trims-and-others/%d/submit", env.hmSheet)
	var res struct {
		Submitted        int `json:"submitted"`
		AlreadySubmitted int `json:"alreadySubmitted"`
	}
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPost, submit,
		map[string]any{"itemIds": []uint{env.button}}, &res))
	require.Equal(t, 1, res.Submitted)
	require.Equal(t, http.StatusConflict, env.do(t, env.merch, "Merchandiser", http.MethodPatch, path,
		map[string]any{"approved": true}, nil), "a submitted line is locked")

	// View Submit lists the caller's own submissions; Head of CAD / ADMIN
	// may ask for everyone's.
	var page trimsListPage
	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&submitted=true", nil, &page))
	require.Zero(t, page.TotalCount, "the admin submitted nothing")
	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&submitted=true&submittedBy=all", nil, &page))
	require.EqualValues(t, 1, page.TotalCount)
	require.True(t, page.Items[0].Submitted)
	require.Equal(t, models.ReviewStatusCadApproved, page.Items[0].Status)
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodGet, "/trims-and-others?submitted=true", nil, &page))
	require.EqualValues(t, 1, page.TotalCount, "the merchandiser's own submission")
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, "/trims-and-others?submitted=true&submittedBy=all", nil, &page))
	require.Zero(t, page.TotalCount, "a CAD user may not widen it to everyone's")
	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&status=cad_approved", nil, &page))
	require.EqualValues(t, 1, page.TotalCount, "status=cad_approved is the submitted lines")
	d = env.details(t, env.merch, "Merchandiser")
	require.Equal(t, models.ReviewStatusCadApproved, d.item(t, env.button).Status)

	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPost, submit, nil, &res))
	require.Equal(t, 3, res.Submitted)
	require.Equal(t, 1, res.AlreadySubmitted)
	require.Equal(t, http.StatusOK, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others?scope=all&submitted=false", nil, &page))
	require.EqualValues(t, 1, page.TotalCount, "only the Zara line is left")

	zaraTrim := page.Items[0].ItemID
	require.Equal(t, http.StatusBadRequest, env.do(t, env.merch, "Merchandiser", http.MethodPost, submit,
		map[string]any{"itemIds": []uint{zaraTrim}}, nil), "another sheet's line")
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodPost, submit, nil, nil))
}

func TestTrimsReview_QueryThread(t *testing.T) {
	env := setupTrimsReview(t)
	queries := fmt.Sprintf("/trims-and-others/items/%d/queries", env.carton)

	require.Equal(t, http.StatusBadRequest, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "", "description": "x"}, nil))
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "Quantity", "description": "x"}, nil))

	var q itemQuery
	require.Equal(t, http.StatusCreated, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "Quantity", "description": "Cartons per 100 pcs?"}, &q))
	require.Equal(t, "Quantity", q.Title)
	require.False(t, q.Answered)

	it := env.details(t, env.merch, "Merchandiser").item(t, env.carton)
	require.Equal(t, 1, it.QueryCount)
	require.Equal(t, 1, it.OpenQueryCount)
	require.False(t, it.HasResponse)
	require.Contains(t, it.QueryTitles, "Construction", "a packing trim's own popup fields")
	require.Contains(t, it.QueryTitles, "UOM")
	require.NotContains(t, it.QueryTitles, "Cuttable Width (Inch)", "not the fabric list")

	// A title of the user's own (the dropdown's "+") is accepted too, and a
	// second query can follow the first.
	require.Equal(t, http.StatusCreated, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "Carton Ply", "description": "5 ply or 7 ply?"}, nil))
	it = env.details(t, env.merch, "Merchandiser").item(t, env.carton)
	require.Equal(t, 2, it.QueryCount)
	require.Equal(t, 2, it.OpenQueryCount)

	confirm := fmt.Sprintf("/item-queries/%d/confirm", q.ID)
	require.Equal(t, http.StatusConflict, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, confirm, nil, nil), "nothing to confirm yet")

	answer := fmt.Sprintf("/item-queries/%d/answer", q.ID)
	require.Equal(t, http.StatusBadRequest, env.do(t, env.merch, "Merchandiser", http.MethodPost, answer, map[string]any{}, nil))
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPost, answer, map[string]any{
		"answer": "One carton per 24 pcs", "attachmentUrl": "https://files.example/carton.pdf",
		"attachmentName": "carton.pdf", "attachmentSize": 2048,
	}, &q))
	require.True(t, q.Answered)
	require.True(t, q.HasUnread)
	require.Equal(t, "https://files.example/carton.pdf", q.Attachment)

	it = env.details(t, env.merch, "Merchandiser").item(t, env.carton)
	require.Equal(t, 1, it.OpenQueryCount, "the second query is still open")
	require.True(t, it.HasResponse)
	require.True(t, it.HasUnreadResponse)
	require.Equal(t, "One carton per 24 pcs", it.ResponsePreview)

	read := fmt.Sprintf("/item-queries/%d/read", q.ID)
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPost, read, nil, &q))
	require.True(t, q.HasUnread, "the one who answered opening it changes nothing")
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, read, nil, &q))
	require.False(t, q.HasUnread)

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, confirm, nil, &q))
	require.True(t, q.Confirmed)
	require.Equal(t, http.StatusConflict, env.do(t, env.merch, "Merchandiser", http.MethodPost, answer,
		map[string]any{"answer": "changed"}, nil), "a confirmed query is closed")

	var list struct {
		Items []itemQuery `json:"items"`
	}
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, queries, nil, &list))
	require.Len(t, list.Items, 2)
	require.True(t, list.Items[0].Confirmed)
	require.Equal(t, "Carton Ply", list.Items[1].Title)
	require.False(t, list.Items[1].Confirmed)
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodGet, queries, nil, nil))
}

func TestTrimsReviewDetails_ByOrderBook(t *testing.T) {
	env := setupTrimsReview(t)
	// An order book with no cost sheet yet.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, buyer_name, style_num, ou_id) VALUES (8, 'H&M', 'HM-2', ?)`, env.merch).Error)

	var d trimsDetails
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, "/trims-and-others/order-book/7", nil, &d))
	require.Equal(t, env.hmSheet, d.CostSheetID)
	require.EqualValues(t, 7, d.OrderBookID)
	require.Equal(t, "G26-0001", d.CsNumber)
	require.Equal(t, map[string]int{"all": 4, "trim": 1, "packing": 1, "mis": 1, "other": 1}, d.Counts)
	require.Len(t, d.Items, 4)
	require.Equal(t, 4, d.Summary.Total)
	require.Equal(t, 4, d.Summary.Pending)
	require.Equal(t, 4, d.Summary.Approved)
	require.False(t, d.Summary.AllSubmitted)

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, "/trims-and-others/order-book/7?category=trim", nil, &d))
	require.Len(t, d.Items, 1)
	require.Equal(t, 4, d.Counts["all"], "tab counts stay whole")

	require.Equal(t, http.StatusNotFound, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others/order-book/999", nil, nil))
	require.Equal(t, http.StatusNotFound, env.do(t, env.admin, "ADMIN", http.MethodGet, "/trims-and-others/order-book/8", nil, nil), "no cost sheet yet")
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodGet, "/trims-and-others/order-book/7", nil, nil))

	// A query left unanswered shows in the summary.
	require.Equal(t, http.StatusCreated, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost,
		fmt.Sprintf("/trims-and-others/items/%d/queries", env.carton), map[string]any{"title": "Quantity", "description": "?"}, nil))
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, "/trims-and-others/order-book/7", nil, &d))
	require.Equal(t, 1, d.Summary.OpenQueries)
}

func TestTrimsReview_SubmitByOrderBookWithEditedValues(t *testing.T) {
	env := setupTrimsReview(t)
	submit := "/trims-and-others/order-book/7/submit"

	require.Equal(t, http.StatusBadRequest, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, submit,
		map[string]any{"items": []map[string]any{{"itemId": env.button, "cctWaste": 101}}}, nil))
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodPost, submit, nil, nil))

	// The page's in-place edits go with the submit, in one call.
	var res struct {
		Submitted        int    `json:"submitted"`
		AlreadySubmitted int    `json:"alreadySubmitted"`
		ItemIDs          []uint `json:"itemIds"`
	}
	// CAD sets CCT waste along with the submit.
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, submit, map[string]any{
		"items":   []map[string]any{{"itemId": env.button, "cctWaste": 4, "approved": false}},
		"itemIds": []uint{env.carton, env.button},
	}, &res))
	require.Equal(t, 2, res.Submitted)
	require.ElementsMatch(t, []uint{env.button, env.carton}, res.ItemIDs)
	require.Zero(t, trimsApprovedConsumption(t, env.button), "submitted not approved")
	require.Equal(t, 1.5, trimsApprovedConsumption(t, env.carton), "approved, CCT waste unchanged: the costed wastage")

	d := env.details(t, env.cad, rbac.RoleCAD)
	btn := d.item(t, env.button)
	require.Equal(t, 4.0, btn.CctWaste)
	require.Equal(t, -2.0, btn.VsCosted)
	require.False(t, btn.Approved)
	require.True(t, btn.Submitted)
	require.True(t, d.item(t, env.carton).Submitted)
	require.Equal(t, 2, d.Summary.Submitted)
	require.Equal(t, 2, d.Summary.Pending)
	require.Equal(t, 1, d.Summary.NotApproved)

	require.Equal(t, http.StatusConflict, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, submit,
		map[string]any{"items": []map[string]any{{"itemId": env.button, "approved": true}}}, nil), "a submitted line keeps its values")

	// Submit All with nothing ticked: the rest.
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, submit, nil, &res))
	require.Equal(t, 2, res.Submitted)
	require.Equal(t, 2, res.AlreadySubmitted)
	require.True(t, env.details(t, env.cad, rbac.RoleCAD).Summary.AllSubmitted)
}

// trimsApprovedConsumption reads cost sheet item id's Approved Consumption.
func trimsApprovedConsumption(t *testing.T, id uint) float64 {
	t.Helper()
	var it models.Item
	require.NoError(t, config.DB.First(&it, id).Error)
	return it.ApprovedConsumption
}
