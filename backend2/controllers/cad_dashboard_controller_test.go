package controllers_test

import (
	"context"
	"encoding/json"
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

type cadOpenTasksPage struct {
	Tab    string           `json:"tab"`
	Counts map[string]int64 `json:"counts"`
	Buyers    []string `json:"buyers"`
	Factories []string `json:"factories"`
	Items  []struct {
		ItemID      uint   `json:"itemId"`
		CostSheetID uint   `json:"costSheetId"`
		OrderBookID uint   `json:"orderBookId"`
		Usn         string `json:"usn"`
		CsNumber    string `json:"csNumber"`
		Buyer       string `json:"buyer"`
		StyleImage  string `json:"styleImage"`
		Material    string `json:"material"`
		MaterialSub string `json:"materialSub"`
		Costed      string `json:"costed"`
		CostedSub   string `json:"costedSub"`
		Factory     string `json:"factory"`
		Merchant    string `json:"merchant"`
		Assigned    string `json:"assigned"`
		DueDay      string `json:"dueDay"`
		Overdue     bool   `json:"overdue"`
		Status      string `json:"status"`
		StatusCode  string `json:"statusCode"`
		OpenQueries int    `json:"openQueries"`
	} `json:"items"`
	TotalCount int64 `json:"totalCount"`
}

type cadDashEnv struct {
	router           *gin.Engine
	issuer           *authn.TokenIssuer
	admin, cad, cad2 uint
	hmSheet          uint
}

// setupCadDashboard builds two sheets whose lines cover every open / closed
// rule and every status:
//
//	H&M (order book 7, GEAL, ships in 10 days)
//	  fabric  F1  no CAD review                    → open, pending approval
//	  fabric  F2  CAD review, no mini marker       → open, marker pending
//	  fabric  F3  CAD review submitted             → closed
//	  fabric  F4  revised above costed             → open, over authority
//	  trim    T1  not reviewed                     → open, pending approval
//	  trim    T2  submitted                        → closed
//	  trim    T3  CCT waste above costed           → open, over authority
//	  packing P1  unanswered query                 → open, awaiting merchant
//	  mis     M1                                   → no tab
//	Zara (no order, shipped 3 days ago)
//	  fabric  Z1                                   → open, overdue
//	  packing Z2                                   → open, overdue
func setupCadDashboard(t *testing.T) *cadDashEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, append(rbac.AccessModels(),
		&models.User{}, &models.Buyer{}, &models.CostSheet{}, &models.Item{}, &models.OrderBook{},
		&models.ReviewInformation{}, &models.TrimsReview{}, &models.FabricReview{}, &models.ItemQuery{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	raw := gdb.Session(&gorm.Session{SkipHooks: true})

	env := &cadDashEnv{issuer: authn.NewTokenIssuer("test-secret", time.Hour)}
	user := func(name, role string) uint {
		u := models.User{Name: name, Email: name + "@example.test", Role: role}
		require.NoError(t, raw.Create(&u).Error)
		return u.ID
	}
	env.admin = user("Admin", "ADMIN")
	merch := user("Sabbir", "Merchandiser")
	env.cad = user("Nasrin", rbac.RoleCAD)
	env.cad2 = user("Rafi", rbac.RoleCAD)
	head := user("Head", rbac.RoleHeadOfCAD)

	hm := models.Buyer{BuyerName: "H&M"}
	require.NoError(t, raw.Create(&hm).Error)
	zara := models.Buyer{BuyerName: "Zara"}
	require.NoError(t, raw.Create(&zara).Error)
	require.NoError(t, gdb.Exec(`INSERT INTO orderbook (id, buyer_id, buyer_name, style_num, factory, ou_id, style_image_thumbnails)
		VALUES (7, ?, 'H&M', 'HM-1', 'GEAL', ?, '["https://img.example/hm-1-thumb.webp"]')`, hm.ID, merch).Error)

	items := map[string]uint{}
	sheet := func(orderNo, buyer, shipment string, orderBook *uint, lines ...models.Item) uint {
		cs := models.CostSheet{OrderBookID: orderBook}
		cs.OrderNo, cs.Buyer, cs.Style, cs.Shipment = orderNo, buyer, "ST-1", shipment
		cs.Status = models.CostSheetStatusIeReview
		cs.OUId, cs.Visibility = merch, true
		require.NoError(t, gdb.Create(&cs).Error)
		for _, l := range lines {
			l.CostSheetID, l.Visibility = cs.ID, true
			require.NoError(t, raw.Create(&l).Error)
			items[l.Usn] = l.ID
		}
		return cs.ID
	}
	ob := uint(7)
	env.hmSheet = sheet("G26-0001", "H&M", time.Now().AddDate(0, 0, 10).Format("2006-01-02"), &ob,
		models.Item{Category: models.ItemCategoryFabric, Usn: "F1", ItemName: "Single Jersey", Gsm: "160", Yy: 0.28, Um: "KG", Wastage: 5},
		models.Item{Category: models.ItemCategoryFabric, Usn: "F2", ItemName: "Rib", Gsm: "220gsm", Yy: 0.05, Um: "KG"},
		models.Item{Category: models.ItemCategoryFabric, Usn: "F3", ItemName: "Fleece", Yy: 0.4, Um: "KG"},
		models.Item{Category: models.ItemCategoryFabric, Usn: "F4", ItemName: "Twill", Yy: 0.3, Um: "KG"},
		models.Item{Category: models.ItemCategoryFabric, Usn: "F5", ItemName: "Denim", Yy: 0.5, Um: "KG"},
		models.Item{Category: models.ItemCategoryTrim, Usn: "T1", ItemName: "Sewing Thread 40/2", ItemType: "Spun Poly", Yy: 145, Um: "M", Wastage: 3},
		models.Item{Category: models.ItemCategoryTrim, Usn: "T2", ItemName: "Button", Yy: 6, Um: "PCS"},
		models.Item{Category: models.ItemCategoryTrim, Usn: "T3", ItemName: "Zipper #5", Description: "Antique Brass", Yy: 1, Um: "PCS", Wastage: 2},
		models.Item{Category: models.ItemCategoryPacking, Usn: "P1", ItemName: "Poly Bag", Yy: 1, Um: "PCS", Wastage: 2},
		models.Item{Category: models.ItemCategoryMis, Usn: "M1", ItemType: "Embroidery", Yy: 1},
	)
	sheet("G26-0002", "Zara", time.Now().AddDate(0, 0, -3).Format("2006-01-02"), nil,
		models.Item{Category: models.ItemCategoryFabric, Usn: "Z1", ItemName: "Linen", Yy: 1.2, Um: "YDS"},
		models.Item{Category: models.ItemCategoryPacking, Usn: "Z2", ItemName: "Carton", Yy: 0.04, Um: "PCS"},
	)

	review := func(usn string, r models.ReviewInformation) {
		r.ItemID, r.Stage = items[usn], models.ReviewStageCAD
		require.NoError(t, raw.Create(&r).Error)
	}
	review("F2", models.ReviewInformation{ReviseConsumption: "0.05"})
	review("F3", models.ReviewInformation{SubmitDate: "2026-12-01", UploadMiniMarker: "https://files.example/m.pdf"})
	review("F4", models.ReviewInformation{ReviseConsumption: "0.35", UploadMiniMarker: "https://files.example/m.pdf"})

	now := time.Now()
	cct := 3.0
	// F5 was submitted on the Fabric Review page (fabric_reviews), so it is done.
	require.NoError(t, raw.Create(&models.FabricReview{ItemID: items["F5"], CostSheetID: env.hmSheet, SubmittedAt: &now}).Error)
	require.NoError(t, raw.Create(&models.TrimsReview{ItemID: items["T2"], CostSheetID: env.hmSheet, Approved: true, SubmittedAt: &now}).Error)
	require.NoError(t, raw.Create(&models.TrimsReview{ItemID: items["T3"], CostSheetID: env.hmSheet, Approved: true, CctWaste: &cct}).Error)
	require.NoError(t, raw.Create(&models.ItemQuery{ItemID: items["P1"], CostSheetID: env.hmSheet, Title: "Quantity", AskedByID: env.cad, AskedAt: now}).Error)

	_, err := rbac.SetCadUserBuyers(ctx, gdb, head, env.cad, []uint{hm.ID})
	require.NoError(t, err)

	env.router = gin.New()
	env.router.Use(authz.AuthMiddleware(env.issuer))
	env.router.GET("/cad-dashboard/open-tasks", controllers.GetCadOpenTasks)
	return env
}

func (env *cadDashEnv) get(t *testing.T, userID uint, role, path string) (int, cadOpenTasksPage) {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, http.MethodGet, path, nil))
	var page cadOpenTasksPage
	if w.Code == http.StatusOK {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page), w.Body.String())
	}
	return w.Code, page
}

func statusByUsn(p cadOpenTasksPage) map[string]string {
	out := map[string]string{}
	for _, it := range p.Items {
		out[it.Usn] = it.StatusCode
	}
	return out
}

func TestCadOpenTasks_FabricTab(t *testing.T) {
	env := setupCadDashboard(t)

	code, page := env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?scope=all")
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, "fabric", page.Tab, "fabric is the default tab")
	require.Equal(t, map[string]int64{"fabric": 4, "stitching": 2, "packing": 2}, page.Counts)
	require.EqualValues(t, 4, page.TotalCount)
	require.Equal(t, map[string]string{
		"Z1": "overdue", "F1": "pending_approval", "F2": "marker_pending", "F4": "over_authority",
	}, statusByUsn(page), "F3's CAD review is submitted")
	require.Equal(t, "Z1", page.Items[0].Usn, "most urgent first")
	require.Equal(t, "Overdue", page.Items[0].Status)
	require.Equal(t, "3 Days overdue", page.Items[0].DueDay)

	var jersey = page.Items[1]
	require.Equal(t, "F1", jersey.Usn)
	require.Equal(t, "G26-0001", jersey.CsNumber)
	require.EqualValues(t, 7, jersey.OrderBookID)
	require.Equal(t, "Single Jersey", jersey.Material)
	require.Equal(t, "160gsm", jersey.MaterialSub)
	require.Equal(t, "0.28 kg/pc", jersey.Costed)
	require.Equal(t, "+5%", jersey.CostedSub)
	require.Equal(t, "GEAL", jersey.Factory)
	require.Equal(t, "Sabbir", jersey.Merchant)
	require.Equal(t, "Nasrin", jersey.Assigned)
	require.Equal(t, "10 Days", jersey.DueDay)
	require.Equal(t, "Pending approval", jersey.Status)
	require.Equal(t, "https://img.example/hm-1-thumb.webp", jersey.StyleImage)
}

func TestCadOpenTasks_TrimTabs(t *testing.T) {
	env := setupCadDashboard(t)

	_, page := env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?scope=all&tab=stitching")
	require.Equal(t, "stitching", page.Tab)
	require.Equal(t, map[string]string{"T1": "pending_approval", "T3": "over_authority"}, statusByUsn(page), "T2 is submitted")
	for _, it := range page.Items {
		switch it.Usn {
		case "T1":
			require.Equal(t, "Sewing Thread 40/2", it.Material)
			require.Equal(t, "Spun Poly", it.MaterialSub)
			require.Equal(t, "145 m/pc", it.Costed)
			require.Equal(t, "+3%", it.CostedSub)
		case "T3":
			require.Equal(t, "Antique Brass", it.MaterialSub)
			require.Equal(t, "Over authority", it.Status)
		}
	}

	_, page = env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?scope=all&tab=packing")
	require.Equal(t, map[string]string{"Z2": "overdue", "P1": "awaiting_merchant"}, statusByUsn(page))
	require.Equal(t, 1, page.Items[1].OpenQueries)
	require.Equal(t, "Awaiting merchant", page.Items[1].Status)
}

func TestCadOpenTasks_ScopedToAssignedBuyers(t *testing.T) {
	env := setupCadDashboard(t)

	code, page := env.get(t, env.cad, rbac.RoleCAD, "/cad-dashboard/open-tasks")
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, map[string]int64{"fabric": 3, "stitching": 2, "packing": 1}, page.Counts, "H&M only")
	for _, it := range page.Items {
		require.Equal(t, env.hmSheet, it.CostSheetID)
	}

	_, page = env.get(t, env.cad2, rbac.RoleCAD, "/cad-dashboard/open-tasks")
	require.Equal(t, map[string]int64{"fabric": 0, "stitching": 0, "packing": 0}, page.Counts)
	require.Empty(t, page.Items)
}

func TestCadOpenTasks_Filters(t *testing.T) {
	env := setupCadDashboard(t)
	get := func(query string) cadOpenTasksPage {
		t.Helper()
		code, page := env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?scope=all&"+query)
		require.Equal(t, http.StatusOK, code, query)
		return page
	}

	require.Equal(t, map[string]int64{"fabric": 1, "stitching": 0, "packing": 1}, get("buyer=zara").Counts)
	require.EqualValues(t, 4, get("buyer=All+Buyers").TotalCount, "the dropdown's All means every buyer")
	// The dropdown options ignore every filter: Zara (no factory) and H&M (GEAL).
	require.Equal(t, []string{"H&M", "Zara"}, get("buyer=zara").Buyers)
	require.Equal(t, []string{"GEAL"}, get("buyer=zara").Factories)
	require.EqualValues(t, 4, get("buyer=Buyer").TotalCount, "so does its placeholder")
	require.Equal(t, map[string]int64{"fabric": 3, "stitching": 2, "packing": 1}, get("factory=geal").Counts)

	today := time.Now().Format("2006-01-02")
	require.EqualValues(t, 3, get("from="+today).TotalCount, "ships from today on: H&M only")
	require.EqualValues(t, 1, get("to="+today).TotalCount, "shipped by today: Zara only")
	require.EqualValues(t, 1, get("q=jersey").TotalCount)
	require.EqualValues(t, 4, get("q=sabbir").TotalCount, "merchant name: both sheets are Sabbir's")

	p := get("pageSize=2&page=2")
	require.EqualValues(t, 4, p.TotalCount)
	require.Len(t, p.Items, 2)

	code, _ := env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?tab=value")
	require.Equal(t, http.StatusBadRequest, code)
	code, _ = env.get(t, env.admin, "ADMIN", "/cad-dashboard/open-tasks?from=12/01/2026")
	require.Equal(t, http.StatusBadRequest, code)
}
