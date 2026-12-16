package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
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

type fabricReviewPage struct {
	Items []struct {
		CostSheetID  uint   `json:"costSheetId"`
		OrderBookID  uint   `json:"orderBookId"`
		CsNumber     string `json:"csNumber"`
		Buyer        string `json:"buyer"`
		Style        string `json:"style"`
		Material     string `json:"material"`
		Costed       string `json:"costed"`
		Factory      string `json:"factory"`
		Merchant     string `json:"merchant"`
		Assigned     string `json:"assigned"`
		ShipmentDate string `json:"shipmentDate"`
		DueDays      *int   `json:"dueDays"`
		DueDay       string `json:"dueDay"`
		Overdue      bool   `json:"overdue"`
		Status       string `json:"status"`

		ItemID          uint   `json:"itemId"`
		CostSheetStatus string `json:"costSheetStatus"`
		ReviewStatus    string `json:"reviewStatus"`
		Submitted       bool   `json:"submitted"`
		SubmittedByName string `json:"submittedByName"`
	} `json:"items"`
	TotalCount int64 `json:"totalCount"`
}

type fabricReviewEnv struct {
	router                  *gin.Engine
	issuer                  *authn.TokenIssuer
	admin, merch, cad, cad2 uint
	hmSheet, zaraSheet      uint
}

func setupFabricReview(t *testing.T) *fabricReviewEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, append(rbac.AccessModels(),
		&models.User{}, &models.Buyer{}, &models.CostSheet{}, &models.Item{}, &models.OrderBook{},
		&models.FabricReview{}, &models.FabricReviewDocument{}, &models.ItemQuery{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	raw := gdb.Session(&gorm.Session{SkipHooks: true})

	env := &fabricReviewEnv{issuer: authn.NewTokenIssuer("test-secret", time.Hour)}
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

	ship := time.Now().AddDate(0, 0, 10).Format("2006-01-02")
	sheet := func(orderNo, buyer, style, shipment string, orderBook *uint, fabrics ...models.Item) uint {
		cs := models.CostSheet{OrderBookID: orderBook}
		cs.OrderNo, cs.Buyer, cs.Style, cs.Shipment = orderNo, buyer, style, shipment
		cs.Status = models.CostSheetStatusIeReview
		cs.OUId, cs.Visibility = env.merch, true
		require.NoError(t, gdb.Create(&cs).Error)
		for i := range fabrics {
			fabrics[i].CostSheetID = cs.ID
			fabrics[i].Visibility = true
			require.NoError(t, raw.Create(&fabrics[i]).Error)
		}
		return cs.ID
	}
	ob := uint(7)
	env.hmSheet = sheet("G26-0001", " h&m ", "HM-1", ship, &ob,
		models.Item{Category: models.ItemCategoryFabric, Usn: "F1", ItemName: "Single Jersey", Gsm: "160", Yy: 0.286, Um: "KG", Wastage: 5,
			Total: 5000, FinishType: "Peach", ShrinkageLength: 75, ShrinkageWidth: 40,
			Extra: []byte(`{"fiberComposition":"Polyester","countWarp":"40S","countWeft":"40S","epi":"120","ppi":80,` +
				`"cuttableWidth":"58","dyeType":"Reactive","gsmBeforeWash":"150",` +
				`"testRequirement":"Zipper, Trims,Fabric","certificateRequirement":["OEKO-TEX","ISO 9001"]}`)},
		models.Item{Category: models.ItemCategoryFabric, Usn: "F2", ItemName: "Rib", Gsm: "220gsm", Yy: 0.05, Um: "KG"},
		models.Item{Category: models.ItemCategoryTrim, Usn: "T1", ItemName: "Button", Yy: 8},
	)
	env.zaraSheet = sheet("G26-0002", "Zara", "ZR-1", time.Now().AddDate(0, 0, -3).Format("2006-01-02"), nil,
		models.Item{Category: models.ItemCategoryFabric, Usn: "F3", ItemName: "Twill", Yy: 1.2, Um: "YDS", Wastage: 3},
	)

	_, err := rbac.SetCadUserBuyers(ctx, gdb, head, env.cad, []uint{hm.ID})
	require.NoError(t, err)

	env.router = gin.New()
	env.router.Use(authz.AuthMiddleware(env.issuer))
	env.router.GET("/fabric-reviews", controllers.GetFabricReviews)
	env.router.GET("/fabric-reviews/:id", controllers.GetFabricReviewDetails)
	env.router.POST("/fabric-reviews/:id/submit", controllers.SubmitFabricReview)
	env.router.GET("/fabric-reviews/:id/queries", controllers.GetFabricReviewQueries)
	env.router.POST("/fabric-reviews/:id/queries", controllers.CreateFabricReviewQuery)
	env.router.GET("/fabric-reviews/:id/documents", controllers.GetFabricReviewDocuments)
	env.router.POST("/fabric-reviews/:id/documents", controllers.CreateFabricReviewDocument)
	env.router.PATCH("/fabric-reviews/:id/documents/:docId", controllers.UpdateFabricReviewDocument)
	env.router.DELETE("/fabric-reviews/:id/documents/:docId", controllers.DeleteFabricReviewDocument)
	env.router.POST("/item-queries/:id/answer", controllers.AnswerItemQuery)
	env.router.POST("/item-queries/:id/read", controllers.MarkItemQueryRead)
	env.router.POST("/item-queries/:id/confirm", controllers.ConfirmItemQuery)
	return env
}

func (env *fabricReviewEnv) get(t *testing.T, userID uint, role, path string) (int, fabricReviewPage) {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, http.MethodGet, path, nil))
	var page fabricReviewPage
	if w.Code == http.StatusOK {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page), w.Body.String())
	}
	return w.Code, page
}

func TestFabricReviews_AdminSeesEveryFabricLine(t *testing.T) {
	env := setupFabricReview(t)
	code, page := env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all")
	require.Equal(t, http.StatusOK, code)
	require.EqualValues(t, 3, page.TotalCount, "fabric lines only, the trim is left out")
	require.Len(t, page.Items, 3)

	// Newest sheet first.
	zara := page.Items[0]
	require.Equal(t, "G26-0002", zara.CsNumber)
	require.Equal(t, "Twill", zara.Material)
	require.Equal(t, "1.2 YDS +3%", zara.Costed)
	require.Equal(t, "", zara.Assigned)
	require.True(t, zara.Overdue)
	require.Equal(t, -3, *zara.DueDays)
	require.Equal(t, "3 Days overdue", zara.DueDay)
	require.Zero(t, zara.OrderBookID)

	jersey := page.Items[1]
	require.Equal(t, env.hmSheet, jersey.CostSheetID)
	require.EqualValues(t, 7, jersey.OrderBookID)
	require.Equal(t, "Single Jersey 160gsm", jersey.Material)
	require.Equal(t, "0.286 KG +5%", jersey.Costed)
	require.Equal(t, "GEAL", jersey.Factory)
	require.Equal(t, "Sabbir", jersey.Merchant)
	require.Equal(t, "Nasrin", jersey.Assigned)
	require.Equal(t, "10 Days", jersey.DueDay)
	require.False(t, jersey.Overdue)
	require.Equal(t, models.CostSheetStatusIeReview, jersey.Status)
	require.Equal(t, "Rib 220gsm", page.Items[2].Material)
	require.Equal(t, "0.05 KG", page.Items[2].Costed)
}

func TestFabricReviews_CadSeesAssignedBuyersOnly(t *testing.T) {
	env := setupFabricReview(t)

	code, page := env.get(t, env.cad, rbac.RoleCAD, "/fabric-reviews")
	require.Equal(t, http.StatusOK, code)
	require.EqualValues(t, 2, page.TotalCount)
	for _, row := range page.Items {
		require.Equal(t, env.hmSheet, row.CostSheetID, "only the H&M sheet")
	}

	code, page = env.get(t, env.cad2, rbac.RoleCAD, "/fabric-reviews")
	require.Equal(t, http.StatusOK, code)
	require.Zero(t, page.TotalCount, "no buyers assigned, nothing to review")

	code, _ = env.get(t, env.cad, rbac.RoleCAD, "/fabric-reviews?scope=all")
	require.Equal(t, http.StatusOK, code, "scope=all still lists the assigned buyers' sheets")
}

func TestFabricReviews_SearchStatusAndPaging(t *testing.T) {
	env := setupFabricReview(t)

	_, page := env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&q=jersey")
	require.EqualValues(t, 1, page.TotalCount)
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&q=sabbir")
	require.EqualValues(t, 3, page.TotalCount, "merchant name")
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&q=geal")
	require.EqualValues(t, 2, page.TotalCount, "factory")
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&status="+models.CostSheetStatusCeoReview)
	require.Zero(t, page.TotalCount)

	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&pageSize=2&page=2")
	require.EqualValues(t, 3, page.TotalCount)
	require.Len(t, page.Items, 1)
}

type fabricReviewDetails struct {
	FinalConsumption struct {
		ApprovedConsumption float64  `json:"approvedConsumption"`
		Unit                string   `json:"unit"`
		Wastage             float64  `json:"wastage"`
		ShrinkageLength     float64  `json:"shrinkageLength"`
		ShrinkageWidth      float64  `json:"shrinkageWidth"`
		Comments            string   `json:"comments"`
		Units               []string `json:"units"`
	} `json:"finalConsumption"`
	Status           string `json:"status"`
	CostSheetStatus  string `json:"costSheetStatus"`
	ReviewStatus     string `json:"reviewStatus"`
	Submitted        bool   `json:"submitted"`
	SubmittedByName  string `json:"submittedByName"`
	CompletedThrough int    `json:"completedThrough"`
	History          []struct {
		Key   string     `json:"key"`
		Label string     `json:"label"`
		Name  string     `json:"name"`
		At    *time.Time `json:"at"`
		Done  bool       `json:"done"`
	} `json:"history"`
	Usn         string `json:"usn"`
	CsNumber    string `json:"csNumber"`
	OrderBookID uint   `json:"orderBookId"`
	Info        struct {
		Quantity                string   `json:"quantity"`
		Compositions            string   `json:"compositions"`
		CountWeft               string   `json:"countWeft"`
		Construction            string   `json:"construction"`
		Gsm                     string   `json:"gsm"`
		CuttableWidth           string   `json:"cuttableWidth"`
		DyeType                 string   `json:"dyeType"`
		FinishType              string   `json:"finishType"`
		Shrinkage               string   `json:"shrinkage"`
		YarnCount               string   `json:"yarnCount"`
		Um                      string   `json:"um"`
		TestRequirements        []string `json:"testRequirements"`
		CertificateRequirements []string `json:"certificateRequirements"`
		DeliveryDate            string   `json:"deliveryDate"`
	} `json:"info"`
	Fields []struct {
		Key   string   `json:"key"`
		Value string   `json:"value"`
		Chips []string `json:"chips"`
		Side  string   `json:"side"`
	} `json:"fields"`
}

func (env *fabricReviewEnv) itemID(t *testing.T, usn string) uint {
	t.Helper()
	var item models.Item
	require.NoError(t, config.DB.Where("usn = ?", usn).Take(&item).Error)
	return item.ID
}

func (env *fabricReviewEnv) details(t *testing.T, userID uint, role string, itemID uint) (int, fabricReviewDetails) {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, http.MethodGet,
		"/fabric-reviews/"+strconv.FormatUint(uint64(itemID), 10), nil))
	var out fabricReviewDetails
	if w.Code == http.StatusOK {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	}
	return w.Code, out
}

func TestFabricReviewDetails_InfoCard(t *testing.T) {
	env := setupFabricReview(t)
	code, d := env.details(t, env.admin, "ADMIN", env.itemID(t, "F1"))
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, "F1", d.Usn)
	require.Equal(t, "G26-0001", d.CsNumber)
	require.EqualValues(t, 7, d.OrderBookID)

	info := d.Info
	require.Equal(t, "5,000.00 KG", info.Quantity)
	require.Equal(t, "Polyester", info.Compositions)
	require.Equal(t, "40S", info.CountWeft)
	require.Equal(t, "EPI: 120, PPI: 80", info.Construction)
	require.Equal(t, "BW 150 | AW 160", info.Gsm)
	require.Equal(t, "58", info.CuttableWidth)
	require.Equal(t, "Reactive", info.DyeType)
	require.Equal(t, "Peach", info.FinishType)
	require.Equal(t, "Length: 75, Width: 40", info.Shrinkage)
	require.Equal(t, "WARP: 40S, WEFT: 40S", info.YarnCount)
	require.Equal(t, "KG", info.Um)
	require.Equal(t, []string{"Zipper", "Trims", "Fabric"}, info.TestRequirements)
	require.Equal(t, []string{"OEKO-TEX", "ISO 9001"}, info.CertificateRequirements)
	require.Equal(t, time.Now().AddDate(0, 0, 10).Format("2 Jan, 2006"), info.DeliveryDate, "the sheet's shipment")

	require.Len(t, d.Fields, 14)
	require.Equal(t, "quantity", d.Fields[0].Key)
	require.Equal(t, "left", d.Fields[0].Side)
	require.Equal(t, "deliveryDate", d.Fields[13].Key)
	require.Equal(t, "right", d.Fields[13].Side)

	// A line with nothing recorded reads blank, chips as [].
	code, d = env.details(t, env.admin, "ADMIN", env.itemID(t, "F2"))
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, "", d.Info.Quantity)
	require.Equal(t, "220gsm", d.Info.Gsm)
	require.NotNil(t, d.Info.TestRequirements)
	require.Empty(t, d.Info.TestRequirements)
}

func TestFabricReviewDetails_AccessAndNotFound(t *testing.T) {
	env := setupFabricReview(t)
	code, _ := env.details(t, env.admin, "ADMIN", env.itemID(t, "T1"))
	require.Equal(t, http.StatusNotFound, code, "a trim is not a fabric line")
	code, _ = env.details(t, env.admin, "ADMIN", 99999)
	require.Equal(t, http.StatusNotFound, code)

	code, _ = env.details(t, env.cad, rbac.RoleCAD, env.itemID(t, "F1"))
	require.Equal(t, http.StatusOK, code, "assigned buyer")
	code, _ = env.details(t, env.cad2, rbac.RoleCAD, env.itemID(t, "F1"))
	require.Equal(t, http.StatusForbidden, code, "buyer not assigned")
}

func (env *fabricReviewEnv) submit(t *testing.T, userID uint, role string, itemID uint) (int, fabricReviewDetails, string) {
	t.Helper()
	return env.submitWith(t, userID, role, itemID, nil)
}

// submitWith submits fabric line itemID with body as the Final Consumption
// card (nil: no body).
func (env *fabricReviewEnv) submitWith(t *testing.T, userID uint, role string, itemID uint, body any) (int, fabricReviewDetails, string) {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, http.MethodPost,
		"/fabric-reviews/"+strconv.FormatUint(uint64(itemID), 10)+"/submit", body))
	var out fabricReviewDetails
	if w.Code == http.StatusOK {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	}
	return w.Code, out, w.Body.String()
}

func TestFabricReviewDetails_TaskHistory(t *testing.T) {
	env := setupFabricReview(t)
	jersey := env.itemID(t, "F1")

	// Not CEO-approved yet: nothing done, but the assigned CAD user is known.
	_, d := env.details(t, env.admin, "ADMIN", jersey)
	require.Len(t, d.History, 3)
	require.Equal(t, -1, d.CompletedThrough)
	require.Equal(t, "created", d.History[0].Key)
	require.False(t, d.History[0].Done)
	require.Nil(t, d.History[0].At)
	require.Equal(t, "Assigned to Nasrin", d.History[1].Label)
	require.Equal(t, "Head", d.History[1].Name)
	require.False(t, d.History[1].Done)

	// Submitting before the task exists is refused.
	code, _, body := env.submit(t, env.admin, "ADMIN", jersey)
	require.Equal(t, http.StatusConflict, code, body)
	require.Contains(t, body, "task_not_created")

	// The CEO approves the sheet.
	approvedAt := time.Now().Add(-time.Hour).UTC().Truncate(time.Second)
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ?, approved_date = ?, ceo_approved_at = ?, ceo_approved_by = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, approvedAt.Format("2006-01-02"), approvedAt.Format(time.RFC3339), "Karim CEO", env.hmSheet).Error)

	_, d = env.details(t, env.admin, "ADMIN", jersey)
	require.Equal(t, 1, d.CompletedThrough)
	require.Equal(t, "Karim CEO", d.History[0].Name)
	require.True(t, d.History[0].At.Equal(approvedAt))
	require.True(t, d.History[1].Done)
	require.False(t, d.History[1].At.Before(approvedAt), "assigned no earlier than the task was created")
	require.False(t, d.History[2].Done)
	require.False(t, d.Submitted)

	// The CAD user submits.
	code, d, body = env.submit(t, env.admin, "ADMIN", jersey)
	require.Equal(t, http.StatusOK, code, body)
	require.True(t, d.Submitted)
	require.Equal(t, "Admin", d.SubmittedByName)
	require.Equal(t, 2, d.CompletedThrough)
	require.Equal(t, "Reviewed By", d.History[2].Label)
	require.Equal(t, "Admin", d.History[2].Name)
	require.True(t, d.History[2].Done)
	require.NotNil(t, d.History[2].At)

	code, _, body = env.submit(t, env.admin, "ADMIN", jersey)
	require.Equal(t, http.StatusConflict, code, body)
	require.Contains(t, body, "fabric_review_submitted")

	// Another line of the same sheet is still to review.
	_, d = env.details(t, env.admin, "ADMIN", env.itemID(t, "F2"))
	require.Equal(t, 1, d.CompletedThrough)
}

func TestFabricReviewDetails_OlderApprovalFallsBackToApprovedDate(t *testing.T) {
	env := setupFabricReview(t)
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ?, approved_date = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, "2026-10-15", env.zaraSheet).Error)
	_, d := env.details(t, env.admin, "ADMIN", env.itemID(t, "F3"))
	require.Equal(t, 0, d.CompletedThrough, "created, but Zara has no CAD user assigned")
	require.Equal(t, "CEO", d.History[0].Name)
	require.Equal(t, "2026-10-15", d.History[0].At.Format("2006-01-02"))
	require.Equal(t, "Assigned to", d.History[1].Label)
	require.False(t, d.History[1].Done)
}

func TestFabricReviews_ViewSubmitAndCadApproved(t *testing.T) {
	env := setupFabricReview(t)
	jersey := env.itemID(t, "F1")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ?, approved_date = '2026-12-01' WHERE id = ?`,
		models.CostSheetStatusCeoApproved, env.hmSheet).Error)

	// Nothing submitted yet.
	_, page := env.get(t, env.cad, rbac.RoleCAD, "/fabric-reviews?submitted=true")
	require.Zero(t, page.TotalCount)

	// The assigned CAD user submits the Single Jersey line.
	code, d, body := env.submit(t, env.cad, rbac.RoleCAD, jersey)
	require.Equal(t, http.StatusOK, code, body)
	require.Equal(t, models.ReviewStatusCadApproved, d.Status)
	require.Equal(t, models.ReviewStatusCadApproved, d.ReviewStatus)
	require.Equal(t, models.CostSheetStatusCeoApproved, d.CostSheetStatus)
	var stored models.FabricReview
	require.NoError(t, config.DB.Where("item_id = ?", jersey).Take(&stored).Error)
	require.Equal(t, models.ReviewStatusCadApproved, stored.Status)

	// Their View Submit page lists it.
	_, page = env.get(t, env.cad, rbac.RoleCAD, "/fabric-reviews?submitted=true")
	require.EqualValues(t, 1, page.TotalCount)
	row := page.Items[0]
	require.Equal(t, jersey, row.ItemID)
	require.True(t, row.Submitted)
	require.Equal(t, "Nasrin", row.SubmittedByName)
	require.Equal(t, models.ReviewStatusCadApproved, row.Status)
	require.Equal(t, models.ReviewStatusCadApproved, row.ReviewStatus)
	require.Equal(t, models.CostSheetStatusCeoApproved, row.CostSheetStatus)

	// Someone else's View Submit does not; ADMIN may ask for everyone's.
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&submitted=true")
	require.Zero(t, page.TotalCount)
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&submitted=true&submittedBy=all")
	require.EqualValues(t, 1, page.TotalCount)

	// The main list: unsubmitted lines keep the sheet's status.
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&submitted=false")
	require.EqualValues(t, 2, page.TotalCount)
	for _, r := range page.Items {
		require.False(t, r.Submitted)
		require.Equal(t, r.CostSheetStatus, r.Status)
	}
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&status=cad_approved")
	require.EqualValues(t, 1, page.TotalCount)
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&status="+models.CostSheetStatusCeoApproved)
	require.EqualValues(t, 1, page.TotalCount, "the Rib line; the submitted Jersey line now reads cad_approved")
	_, page = env.get(t, env.admin, "ADMIN", "/fabric-reviews?scope=all&status=cad_approved,"+models.CostSheetStatusIeReview)
	require.EqualValues(t, 2, page.TotalCount, "Jersey and the Zara Twill")
}

func TestFabricReviewDetails_FinalConsumption(t *testing.T) {
	env := setupFabricReview(t)
	jersey, rib := env.itemID(t, "F1"), env.itemID(t, "F2")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ?, approved_date = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, "2026-10-15", env.hmSheet).Error)

	// Before the submit: the costed figures to start from.
	_, d := env.details(t, env.admin, "ADMIN", jersey)
	fc := d.FinalConsumption
	require.Equal(t, 0.286, fc.ApprovedConsumption)
	require.Equal(t, "KG", fc.Unit)
	require.Equal(t, 5.0, fc.Wastage)
	require.Equal(t, 75.0, fc.ShrinkageLength)
	require.Equal(t, 40.0, fc.ShrinkageWidth)
	require.Empty(t, fc.Comments)
	require.Equal(t, []string{"YRD", "MTR", "KG"}, fc.Units)

	// Invalid values are refused and nothing is submitted.
	for _, bad := range []map[string]any{
		{"approvedConsumption": -1},
		{"unit": "PCS"},
		{"wastage": 101},
		{"shrinkageLength": -0.5},
		{"shrinkageWidth": 120},
		{"comments": strings.Repeat("x", 2001)},
	} {
		code, _, body := env.submitWith(t, env.admin, "ADMIN", jersey, bad)
		require.Equal(t, http.StatusBadRequest, code, body)
	}
	code, _, body := env.submitWith(t, env.cad2, rbac.RoleCAD, jersey, map[string]any{"approvedConsumption": 1})
	require.Equal(t, http.StatusForbidden, code, body)
	_, d = env.details(t, env.admin, "ADMIN", jersey)
	require.False(t, d.Submitted)

	// The card's values are saved with the submit.
	code, d, body = env.submitWith(t, env.cad, rbac.RoleCAD, jersey, map[string]any{
		"approvedConsumption": 0.31, "unit": "mtr", "wastage": 4.5,
		"shrinkageLength": 3, "shrinkageWidth": 5, "comments": "  Agreed with merchant  ",
	})
	require.Equal(t, http.StatusOK, code, body)
	require.True(t, d.Submitted)
	fc = d.FinalConsumption
	require.Equal(t, 0.31, fc.ApprovedConsumption)
	require.Equal(t, "MTR", fc.Unit)
	require.Equal(t, 4.5, fc.Wastage)
	require.Equal(t, 3.0, fc.ShrinkageLength)
	require.Equal(t, 5.0, fc.ShrinkageWidth)
	require.Equal(t, "Agreed with merchant", fc.Comments)

	var review models.FabricReview
	require.NoError(t, config.DB.Where("item_id = ?", jersey).Take(&review).Error)
	require.Equal(t, 0.31, *review.ApprovedConsumption)
	require.Equal(t, "MTR", review.ConsumptionUnit)
	require.Equal(t, "Agreed with merchant", review.Comments)

	// The cost sheet line gets the approved consumption; its costing stays.
	var item models.Item
	require.NoError(t, config.DB.First(&item, jersey).Error)
	require.Equal(t, 0.31, item.ApprovedConsumption)
	require.Equal(t, 0.286, item.Yy)
	require.Equal(t, 5.0, item.Wastage)
	require.Equal(t, 75.0, item.ShrinkageLength)

	// Read back as submitted.
	_, d = env.details(t, env.cad, rbac.RoleCAD, jersey)
	require.Equal(t, 0.31, d.FinalConsumption.ApprovedConsumption)
	require.Equal(t, "Agreed with merchant", d.FinalConsumption.Comments)

	// No body: the costed figures are submitted as they are.
	code, d, body = env.submit(t, env.cad, rbac.RoleCAD, rib)
	require.Equal(t, http.StatusOK, code, body)
	require.Equal(t, 0.05, d.FinalConsumption.ApprovedConsumption)
	require.Equal(t, "KG", d.FinalConsumption.Unit)
	var ribItem models.Item
	require.NoError(t, config.DB.First(&ribItem, rib).Error)
	require.Equal(t, 0.05, ribItem.ApprovedConsumption)
}
