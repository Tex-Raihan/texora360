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
	"gorm.io/datatypes"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupCapacityBoardRouter wires /capacity-board the same way
// routes/routes.go does, over the tables it reads.
func setupCapacityBoardRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	db := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.Factory{}, &models.MonthlyCapacity{}, &models.MonthlyPerformance{},
		&models.OrderBook{}, &models.PoOrderBook{}, &models.OrderProjection{}, &models.CostSheet{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
	)...)
	config.DB = db
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	// Pin "today" to 2026-03-15: heatmap = Mar-Aug 2026, YTD = Jan-Mar.
	t.Cleanup(controllers.SetCapacityBoardNow(time.Date(2026, 3, 15, 0, 0, 0, 0, time.UTC)))

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)
	router = gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	protected.GET("/capacity-board", controllers.GetCapacityBoard)
	protected.GET("/capacity-board/year", controllers.GetCapacityBoardYear)
	return router, issuer
}

func seedBuyer(t *testing.T, name string) uint {
	t.Helper()
	return seedReadyBuyer(t, name)
}

// seedCapacity stores a month whose server-computed available minutes come
// out as `minutes`: with 1 manpower × 1 line × 25 days, working hours are
// back-solved from minutes = hours × 60 × 25 × efficiency%.
func seedCapacity(t *testing.T, factoryID uint, year int, month int16, minutes, efficiency float64) {
	t.Helper()
	row := models.MonthlyCapacity{
		FactoryID: factoryID, Year: year, Month: month, WorkingDays: 25,
		ManpowerPerLine: 1, SewingLines: 1, LineEfficiencyPct: efficiency,
		WorkingHoursDay: minutes / (60 * 25 * efficiency / 100),
	}
	require.NoError(t, config.DB.Create(&row).Error)
	require.InDelta(t, minutes, row.TotalMonthlyCapacity, 1e-6, "BeforeSave computes the total")
}

// order is one order line for the seed helpers. Factory is the free-text
// name the order/projection carries (matched to factories by name).
type order struct {
	Factory   string
	Buyer     uint
	Pcd       string
	Qty       int
	Smv       float64
	Fob       float64
	Cm        float64
	McEarning float64 // projections only
	Category  string  // Order Book department / projection product
}

// seedConfirmed stores a confirmed order the way the app does: an Order
// Book row (SMV/FOB/CM/factory) plus one PO (PCD + qty matrix) on it.
func seedConfirmed(t *testing.T, o order, matrix ...models.PoOrderBookMatrixEntry) uint {
	t.Helper()
	ob := models.OrderBook{
		BuyerID: o.Buyer, StyleNum: "STY", Factory: o.Factory,
		Smv: o.Smv, Fob: o.Fob, Cm: o.Cm, Department: o.Category,
	}
	// A live order must now be booked with SMV, FOB and CM (#1566), but rows
	// from before that rule may lack them. Book it with stand-ins, then store
	// the values the test asked for, as such an older row holds them.
	if ob.Smv <= 0 || ob.Cm <= 0 || ob.Cm >= ob.Fob {
		ob.Smv, ob.Fob, ob.Cm = 1, 2, 1
	}
	require.NoError(t, config.DB.Create(&ob).Error)
	require.NoError(t, config.DB.Model(&models.OrderBook{}).Where("id = ?", ob.ID).UpdateColumns(map[string]any{
		"smv": o.Smv, "fob": o.Fob, "cm": o.Cm,
	}).Error)
	if len(matrix) == 0 {
		matrix = []models.PoOrderBookMatrixEntry{{Colour: "Assorted", Size: "All", Qty: o.Qty, OrderQty: o.Qty}}
	}
	raw, err := json.Marshal(matrix)
	require.NoError(t, err)
	po := models.PoOrderBook{
		OrderBookID: ob.ID, BuyerID: o.Buyer, PoNumber: "PO", Pcd: o.Pcd, Matrix: datatypes.JSON(raw),
	}
	require.NoError(t, config.DB.Create(&po).Error)
	return ob.ID
}

// seedProjection stores an active Order Projection; edit tweaks it first.
func seedProjection(t *testing.T, o order, edit ...func(*models.OrderProjection)) {
	t.Helper()
	p := models.OrderProjection{
		Type: models.OrderProjectionTypeProjection, BuyerID: o.Buyer, Style: "STY", Factory: o.Factory,
		OrderType: models.OrderProjectionTypeNewOrder, OrderStatus: models.OrderProjectionStatusInDiscussion,
		OrderQty: o.Qty, PcdDate: o.Pcd, Smv: o.Smv, Fob: o.Fob, Cm: o.Cm,
		MachineEarning: o.McEarning, Product: o.Category,
	}
	for _, e := range edit {
		e(&p)
	}
	require.NoError(t, config.DB.Create(&p).Error)
}

func getBoard(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) dto.CapacityBoardDTO {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board"+query, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var board dto.CapacityBoardDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &board))
	return board
}

func getBoardYear(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) dto.CapacityBoardYearDTO {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board/year"+query, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var board dto.CapacityBoardYearDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &board))
	return board
}

// requireSameJSON compares two values by their JSON form, numbers within a
// small tolerance — the all-factories sums add factories in map order, so
// the last float bits can differ between two requests.
func requireSameJSON(t *testing.T, want, got any, msg string) {
	t.Helper()
	norm := func(v any) any {
		raw, err := json.Marshal(v)
		require.NoError(t, err)
		var out any
		require.NoError(t, json.Unmarshal(raw, &out))
		return out
	}
	var walk func(path string, w, g any)
	walk = func(path string, w, g any) {
		switch wv := w.(type) {
		case map[string]any:
			gv, ok := g.(map[string]any)
			require.True(t, ok, "%s %s: not an object", msg, path)
			require.Len(t, gv, len(wv), "%s %s: keys", msg, path)
			for k, x := range wv {
				walk(path+"."+k, x, gv[k])
			}
		case []any:
			gv, ok := g.([]any)
			require.True(t, ok, "%s %s: not an array", msg, path)
			require.Len(t, gv, len(wv), "%s %s: length", msg, path)
			for i := range wv {
				walk(fmt.Sprintf("%s[%d]", path, i), wv[i], gv[i])
			}
		case float64:
			gv, ok := g.(float64)
			require.True(t, ok, "%s %s: not a number", msg, path)
			require.InDelta(t, wv, gv, 1e-6, "%s %s", msg, path)
		default:
			require.Equal(t, w, g, "%s %s", msg, path)
		}
	}
	walk("", norm(want), norm(got))
}

// TestCapacityBoardYear_MatchesPerFilterBoard: every factory × period slice
// of GET /capacity-board/year is exactly what GET /capacity-board returns
// for that filter, so the page can switch filters client-side.
func TestCapacityBoardYear_MatchesPerFilterBoard(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	ravn := seedFactory(t, "RAVN")
	idle := seedFactory(t, "Idle Mill") // no capacity, bookings or performance
	redTape := seedBuyer(t, "RedTape")
	blueSky := seedBuyer(t, "BlueSky")

	for _, y := range []int{2025, 2026} {
		for m := int16(1); m <= 12; m++ {
			seedCapacity(t, geal, y, m, 1000+float64(m)*10, 70)
			if m%2 == 0 {
				seedCapacity(t, ravn, y, m, 2000+float64(m), 60)
			}
		}
	}
	seedConfirmed(t, order{Factory: "GEAL", Buyer: redTape, Pcd: "2026-05-10", Qty: 10, Smv: 25, Fob: 4, Cm: 1, Category: "Tops"})
	seedConfirmed(t, order{Factory: "RAVN", Buyer: blueSky, Pcd: "2026-08-02", Qty: 40, Smv: 12, Fob: 3, Cm: 2, Category: "Bottoms"})
	seedConfirmed(t, order{Factory: "GEAL", Buyer: blueSky, Pcd: "2027-02-20", Qty: 7, Smv: 30, Fob: 5, Cm: 1.5})
	seedConfirmed(t, order{Factory: "GEAL", Buyer: redTape, Pcd: "2025-05-10", Qty: 8, Smv: 25, Fob: 4, Cm: 1, Category: "Tops"})
	seedProjection(t, order{Factory: "RAVN", Buyer: redTape, Pcd: "2026-11-15", Qty: 20, Smv: 10, Fob: 2, Cm: 1, McEarning: 0.4, Category: "Tops"})
	seedProjection(t, order{Factory: "GEAL", Buyer: blueSky, Pcd: "2026-04-01", Qty: 5, Smv: 8, McEarning: 0.2})
	seedProjection(t, order{Factory: "Nowhere", Buyer: blueSky, Pcd: "2026-06-01", Qty: 5, Smv: 8})
	for _, p := range []models.MonthlyPerformance{
		{FactoryID: geal, Year: 2026, Month: 5, SalesMusd: 3, CogsMusd: 1, UtilizationPct: 80, Smv: 20},
		{FactoryID: geal, Year: 2025, Month: 5, SalesMusd: 2, UtilizationPct: 60, Smv: 18},
		{FactoryID: ravn, Year: 2026, Month: 8, SalesMusd: 5, WorkingHours: 9, EpmUsd: 0.05},
		{FactoryID: ravn, Year: 2027, Month: 1, SalesMusd: 1, ExpenseMusd: 0.5},
	} {
		require.NoError(t, config.DB.Create(&p).Error)
	}

	year := getBoardYear(t, router, issuer, "?year=2026")
	require.Equal(t, 2026, year.Year)
	require.Equal(t, 1, year.UnmatchedBookings)
	require.Equal(t, []dto.CapacityBoardFactoryDTO{
		{ID: geal, Name: "GEAL"}, {ID: idle, Name: "Idle Mill"}, {ID: ravn, Name: "RAVN"},
	}, year.Factories)
	require.Len(t, year.Scopes, 4)
	require.Nil(t, year.Scopes[0].FactoryID)

	for _, scope := range year.Scopes {
		fq := "?year=2026"
		if scope.FactoryID != nil {
			fq += "&factoryId=" + itoa(*scope.FactoryID)
		}
		base := getBoard(t, router, issuer, fq)
		requireSameJSON(t, base.Months, scope.Months, fq+" months")
		requireSameJSON(t, base.Quarters, scope.Quarters, fq+" quarters")
		requireSameJSON(t, base.BuyerWise, scope.BuyerWise, fq+" buyerWise")
		requireSameJSON(t, base.CategoryWise, scope.CategoryWise, fq+" categoryWise")
		requireSameJSON(t, base.BuyerWiseConfirmed, scope.BuyerWiseConfirmed, fq+" buyerWiseConfirmed")
		requireSameJSON(t, base.BuyerWiseProjection, scope.BuyerWiseProjection, fq+" buyerWiseProjection")
		requireSameJSON(t, base.CategoryWiseConfirmed, scope.CategoryWiseConfirmed, fq+" categoryWiseConfirmed")
		requireSameJSON(t, base.CategoryWiseProjection, scope.CategoryWiseProjection, fq+" categoryWiseProjection")
		require.Equal(t, base.UnmatchedBookings, year.UnmatchedBookings)
		if scope.FactoryID == nil {
			requireSameJSON(t, base.Heatmap, year.Heatmap, fq+" heatmap")
		} else {
			for _, row := range year.Heatmap.Rows {
				if row.FactoryID == *scope.FactoryID {
					requireSameJSON(t, base.Heatmap.Rows, []dto.CapacityBoardHeatmapRowDTO{row}, fq+" heatmap row")
				}
			}
		}

		requireSameJSON(t, base.Kpis, scope.Kpis.Year, fq+" kpis")
		requireSameJSON(t, base.Performance, scope.Performance.Year, fq+" performance")
		for q := 1; q <= 4; q++ {
			b := getBoard(t, router, issuer, fq+"&quarter="+itoa(uint(q)))
			requireSameJSON(t, b.Kpis, scope.Kpis.Quarters[q-1], fq+" kpis Q"+itoa(uint(q)))
			requireSameJSON(t, b.Performance, scope.Performance.Quarters[q-1], fq+" performance Q"+itoa(uint(q)))
		}
		for i := 0; i < 12; i++ {
			month := (models.FiscalYearStartMonth-1+i)%12 + 1
			b := getBoard(t, router, issuer, fq+"&month="+itoa(uint(month)))
			requireSameJSON(t, b.Kpis, scope.Kpis.Months[i], fq+" kpis month "+itoa(uint(month)))
			requireSameJSON(t, b.Performance, scope.Performance.Months[i], fq+" performance month "+itoa(uint(month)))
		}
	}
}

func TestCapacityBoard_AggregatesCapacityAndBookings(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "Global Export Apparels")
	ravn := seedFactory(t, "Raven Knit")
	redTape := seedBuyer(t, "RedTape")
	blueSky := seedBuyer(t, "BlueSky")

	// FY2026 starts April 2026 (models.FiscalYearStartMonth = 4).
	seedCapacity(t, geal, 2026, 4, 1000, 70)
	seedCapacity(t, ravn, 2026, 4, 3000, 80)
	seedCapacity(t, geal, 2025, 4, 800, 60) // last year, for the comparisons

	// Apr 2026: GEAL 200 min confirmed + 100 min projection (avg SMV 20),
	// RAVN 300 min confirmed (avg SMV 10).
	seedConfirmed(t, order{Factory: "Global Export Apparels", Buyer: redTape, Pcd: "2026-04-10",
		Category: "Shirt", Qty: 10, Smv: 20, Fob: 5, Cm: 2})
	seedProjection(t, order{Factory: "Global Export Apparels", Buyer: blueSky, Pcd: "2026-04-10",
		Category: "Shirt", Qty: 5, Smv: 20, Fob: 5, Cm: 2})
	seedConfirmed(t, order{Factory: "Raven Knit", Buyer: redTape, Pcd: "2026-04-10", Qty: 30, Smv: 10})
	// Apr 2025 (last year): GEAL 400 min confirmed.
	seedConfirmed(t, order{Factory: "Global Export Apparels", Buyer: redTape, Pcd: "2025-04-10", Qty: 40, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")

	require.Len(t, board.Months, 12)
	require.Equal(t, dto.YearMonthDTO{Year: 2026, Month: 4}, board.Months[0].YearMonthDTO, "fiscal year starts in April")
	require.Equal(t, dto.YearMonthDTO{Year: 2027, Month: 3}, board.Months[11].YearMonthDTO, "… and ends in March")
	apr := board.Months[0]
	require.InDelta(t, 4000.0, apr.CapacityMinutes, 1e-6)
	require.Equal(t, 500.0, apr.Confirmed.Minutes)
	require.Equal(t, 40.0, apr.Confirmed.Qty)
	require.Equal(t, 50.0, apr.Confirmed.FobValue, "FOB value = qty × FOB per order line, summed")
	require.Equal(t, 75.0, apr.CapacityFob, "confirmed 50 + projection 5×5")
	require.Equal(t, 30.0, apr.CapacityCm, "confirmed 10×2 + projection 5×2")
	require.Equal(t, 0.0, apr.OpenFob, "Open FOB = Capacity FOB − (Confirmed + Projection FOB)")
	require.Equal(t, 0.0, apr.OpenCm)
	// Percentages per unit, each ÷ that unit's capacity: qty 40/350, 5/350, 305/350.
	require.InDelta(t, 40.0/350*100, apr.QtyShare.ConfirmedPct, 1e-9)
	require.InDelta(t, 5.0/350*100, apr.QtyShare.ProjectionPct, 1e-9)
	require.InDelta(t, 305.0/350*100, apr.QtyShare.OpenPct, 1e-9)
	require.InDelta(t, 50.0/75*100, apr.FobShare.ConfirmedPct, 1e-9)
	require.InDelta(t, 25.0/75*100, apr.FobShare.ProjectionPct, 1e-9)
	require.Zero(t, apr.FobShare.OpenPct)
	require.InDelta(t, 20.0/30*100, apr.CmShare.ConfirmedPct, 1e-9)
	require.Equal(t, 100.0, apr.Projection.Minutes)
	require.InDelta(t, 3400.0, apr.OpenMinutes, 1e-6)
	require.InDelta(t, 15.0, apr.UtilizationPct, 1e-6)
	require.Equal(t, 25, apr.WorkingDays)
	// Capacity qty is per factory, then summed: GEAL 1000÷20 + RAVN 3000÷10 = 350
	// (a blended 4000 ÷ (600÷45) would wrongly give 300).
	require.InDelta(t, 350.0, apr.CapacityQty, 1e-9)
	require.InDelta(t, 305.0, apr.OpenQty, 1e-9)

	require.InDelta(t, 4000.0, board.Kpis.CapacityMinutes, 1e-6)
	require.InDelta(t, 15.0, board.Kpis.UtilizationPct, 1e-6)
	require.InDelta(t, 75.0, board.Kpis.LineEfficiencyPct, 1e-9)

	require.Len(t, board.Quarters, 4)
	require.Equal(t, dto.YearMonthDTO{Year: 2026, Month: 4}, board.Quarters[0].From, "Q1 = Apr–Jun")
	require.Equal(t, dto.YearMonthDTO{Year: 2027, Month: 1}, board.Quarters[3].From, "Q4 = Jan–Mar")
	require.InDelta(t, 15.0, board.Quarters[0].UtilizationPct, 1e-6)
	require.InDelta(t, 50.0, board.Quarters[0].LastYearUtilizationPct, 1e-6)
	require.InDelta(t, -35.0, board.Quarters[0].VsLastYearPp, 1e-6)

	// Buyer wise: RedTape (40 qty) sorts ahead of BlueSky (5 qty).
	require.Len(t, board.BuyerWise.Rows, 2)
	require.Equal(t, "RedTape", board.BuyerWise.Rows[0].Label)
	require.Equal(t, redTape, board.BuyerWise.Rows[0].ID)
	require.Equal(t, 40.0, board.BuyerWise.Rows[0].Months[0].Qty)
	require.Equal(t, 45.0, board.BuyerWise.GrandTotal.Total.Qty)

	// Category wise: blank category is labelled, not dropped.
	labels := []string{}
	for _, r := range board.CategoryWise.Rows {
		labels = append(labels, r.Label)
	}
	require.ElementsMatch(t, []string{"Shirt", "Uncategorized"}, labels)

	// Heatmap covers Mar-Aug 2026 (from the pinned "today").
	require.Len(t, board.Heatmap.Months, 6)
	require.Equal(t, dto.YearMonthDTO{Year: 2026, Month: 3}, board.Heatmap.Months[0])
	require.Zero(t, board.UnmatchedBookings)
}

// TestCapacityBoard_CapacityQtyWithoutBookings: a factory-month with
// capacity but nothing booked still gets a Capacity / Open QTY, using the
// factory's fiscal-year Avg SMV (else all factories'), so the QTY chart and
// quarter donuts aren't blank there.
func TestCapacityBoard_CapacityQtyWithoutBookings(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	ravn := seedFactory(t, "RAVN")
	buyer := seedBuyer(t, "RedTape")

	seedCapacity(t, geal, 2026, 4, 1000, 70)
	seedCapacity(t, geal, 2026, 5, 2000, 70) // nothing booked in May
	seedCapacity(t, ravn, 2026, 5, 3000, 70) // RAVN has no bookings this FY
	// GEAL FY2026: 10 × 20 + 30 × 10 = 500 min ÷ 40 pcs → Avg SMV 12.5.
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10", Qty: 10, Smv: 20})
	seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-07-10", Qty: 30, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")
	require.InDelta(t, 1000.0/20, board.Months[0].CapacityQty, 1e-9, "Apr keeps its own Avg SMV")
	may := board.Months[1]
	// GEAL 2000 ÷ 12.5 + RAVN 3000 ÷ 12.5 (all factories' FY Avg SMV).
	require.InDelta(t, 400.0, may.CapacityQty, 1e-9)
	require.InDelta(t, 400.0, may.OpenQty, 1e-9)
	require.InDelta(t, 100.0, may.QtyShare.OpenPct, 1e-9)

	q1 := board.Quarters[0]
	require.InDelta(t, 450.0, q1.CapacityQty, 1e-9)
	require.Equal(t, 10.0, q1.ConfirmedQty)
	require.InDelta(t, 440.0, q1.OpenQty, 1e-9)
	require.InDelta(t, 10.0/450*100, q1.QtyShare.ConfirmedPct, 1e-9)

	// A factory filter gives RAVN the same figure (fallback from every factory).
	only := getBoard(t, router, issuer, "?year=2026&factoryId="+itoa(ravn))
	require.InDelta(t, 240.0, only.Months[1].CapacityQty, 1e-9)
}

func TestCapacityBoard_FactoryAndMonthFilters(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	ravn := seedFactory(t, "RAVN")
	buyer := seedBuyer(t, "RedTape")

	seedCapacity(t, geal, 2026, 4, 1000, 70)
	seedCapacity(t, geal, 2026, 5, 500, 70)
	seedCapacity(t, ravn, 2026, 4, 9000, 70)
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-05-10", Qty: 10, Smv: 25})
	seedConfirmed(t, order{Factory: "RAVN", Buyer: buyer, Pcd: "2026-05-10", Qty: 99, Smv: 25})
	require.NoError(t, config.DB.Create(&models.MonthlyPerformance{
		FactoryID: geal, Year: 2026, Month: 5, SalesMusd: 3, CogsMusd: 1}).Error)
	require.NoError(t, config.DB.Create(&models.MonthlyPerformance{
		FactoryID: geal, Year: 2026, Month: 6, SalesMusd: 100}).Error)

	board := getBoard(t, router, issuer, "?year=2026&factoryId="+itoa(geal)+"&month=5")
	require.Equal(t, dto.YearMonthDTO{Year: 2026, Month: 5}, board.Filters.PeriodFrom)
	require.InDelta(t, 500.0, board.Kpis.CapacityMinutes, 1e-6, "month filter narrows KPIs to May only")
	require.InDelta(t, 50.0, board.Kpis.UtilizationPct, 1e-6, "RAVN's order is filtered out")
	require.InDelta(t, 1000.0, board.Months[0].CapacityMinutes, 1e-6, "factory filter excludes RAVN")
	require.Equal(t, 10.0, board.BuyerWise.GrandTotal.Total.Qty)

	// Performance Overview follows the same period: May only (June's 100 excluded).
	perf := map[string]float64{}
	for _, m := range board.Performance.Metrics {
		perf[m.Key] = m.Value
	}
	require.Equal(t, 3.0, perf["sales"])
	require.Equal(t, 2.0, perf["pnl"], "P&L = Sales − COGS − Expense − Others")

	// Default (no quarter/month): the whole fiscal year.
	board = getBoard(t, router, issuer, "?year=2026&factoryId="+itoa(geal))
	require.Equal(t, dto.YearMonthDTO{Year: 2027, Month: 3}, board.Performance.PeriodTo)
	perf = map[string]float64{}
	for _, m := range board.Performance.Metrics {
		perf[m.Key] = m.Value
	}
	require.Equal(t, 103.0, perf["sales"])

	// month=2 means Feb of the fiscal year, i.e. Feb 2027.
	board = getBoard(t, router, issuer, "?year=2026&month=2")
	require.Equal(t, dto.YearMonthDTO{Year: 2027, Month: 2}, board.Filters.PeriodFrom)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board?factoryId=999", nil))
	require.Equal(t, http.StatusNotFound, w.Code)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board?quarter=5", nil))
	require.Equal(t, http.StatusBadRequest, w.Code)
}

// TestCapacityBoard_MatchesExcelExample reproduces "Capacity Calculation.xlsx
// › Texora Example for Capacity" end to end: 9 styles on the Order Book (one
// PO each) and 9 on Order Projection, all with a September PCD, against a
// 51 manpower × 30 lines × 10 h × 26 days × 55% factory month.
func TestCapacityBoard_MatchesExcelExample(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	require.NoError(t, config.DB.Create(&models.Factory{FullName: "Software Lighthouse", ShortName: "Softlh"}).Error)
	buyer := seedBuyer(t, "Bestseller")

	require.NoError(t, config.DB.Create(&models.MonthlyCapacity{
		FactoryID: 1, Year: 2026, Month: 9, WorkingDays: 26, SewingLines: 30,
		ManpowerPerLine: 51, WorkingHoursDay: 10, LineEfficiencyPct: 55,
	}).Error)

	smv := []float64{20, 29, 19, 20, 19.5, 18.5, 17.5, 16.5, 15.5}
	fob := []float64{5, 7, 4, 3, 5, 7, 4, 3, 2.5}
	projectionQty := []int{50, 5000, 400, 3000, 3000, 3000, 4000, 3000, 200}
	for i := range smv {
		// The order names the factory by short name, the projection by full name.
		seedConfirmed(t, order{Factory: "Softlh", Buyer: buyer, Pcd: "2026-09-24", Qty: 3000, Smv: smv[i], Fob: fob[i]})
		seedProjection(t, order{Factory: "Software Lighthouse", Buyer: buyer, Pcd: "2026-09-24",
			Qty: projectionQty[i], Smv: smv[i], Fob: fob[i]})
	}

	sep := getBoard(t, router, issuer, "?year=2026").Months[5]
	require.Equal(t, dto.YearMonthDTO{Year: 2026, Month: 9}, sep.YearMonthDTO)
	require.InDelta(t, 13127400, sep.CapacityMinutes, 1e-6, "Example!E35")
	require.InDelta(t, 526500, sep.Confirmed.Minutes, 1e-6, "Example!G16")
	require.InDelta(t, 450200, sep.Projection.Minutes, 1e-6, "Example!N16")
	require.InDelta(t, 27000, sep.Confirmed.Qty, 1e-6, "Example!E16")
	require.InDelta(t, 21650, sep.Projection.Qty, 1e-6, "Example!L16")
	require.InDelta(t, 121500, sep.Confirmed.FobValue, 1e-6, "Example!AA16")
	require.InDelta(t, 107350, sep.Projection.FobValue, 1e-6, "Example!AH16")
	require.InDelta(t, 228850, sep.CapacityFob, 1e-6, "Example!AL16: Σ (confirmed + projection qty) × style FOB")
	require.InDelta(t, 12150700, sep.OpenMinutes, 1e-6, "Example!I48")
	require.InDelta(t, 7.4401633225162619, sep.UtilizationPct, 1e-9, "Example!I50")
	require.InDelta(t, 653883.49544384156, sep.CapacityQty, 1e-6, "Example!E38")
	require.InDelta(t, 605233.49544384156, sep.OpenQty, 1e-6, "Example!E41")
}

// TestCapacityBoard_BookingSources pins which order lines count, and how.
func TestCapacityBoard_BookingSources(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	require.NoError(t, config.DB.Create(&models.Factory{FullName: "Software Lighthouse", ShortName: "Softlh"}).Error)
	buyer := seedBuyer(t, "Bestseller")
	seedCapacity(t, 1, 2026, 9, 100000, 50)

	// A PO's qty is the sum of its colour × size matrix; the factory name
	// matches case- and space-insensitively.
	seedConfirmed(t, order{Factory: "  SOFTLH ", Buyer: buyer, Pcd: "2026-09-01", Smv: 10},
		models.PoOrderBookMatrixEntry{Colour: "White", Size: "S", Qty: 250, OrderQty: 400},
		models.PoOrderBookMatrixEntry{Colour: "White", Size: "M", Qty: 150, OrderQty: 400})

	// A deleted Order Book takes its POs with it.
	gone := seedConfirmed(t, order{Factory: "Softlh", Buyer: buyer, Pcd: "2026-09-01", Qty: 999, Smv: 10})
	require.NoError(t, config.DB.Delete(&models.OrderBook{}, gone).Error)

	// Counted: one active projection.
	seedProjection(t, order{Factory: "software lighthouse", Buyer: buyer, Pcd: "2026-09-02", Qty: 100, Smv: 10})
	// Not counted: dropped, cancelled, already confirmed into an order,
	// and no PCD.
	seedProjection(t, order{Factory: "Softlh", Buyer: buyer, Pcd: "2026-09-02", Qty: 1, Smv: 10},
		func(p *models.OrderProjection) { p.OrderStatus = models.OrderProjectionStatusDropped })
	seedProjection(t, order{Factory: "Softlh", Buyer: buyer, Pcd: "2026-09-02", Qty: 1, Smv: 10},
		func(p *models.OrderProjection) { p.IsCancelled = true })
	seedProjection(t, order{Factory: "Softlh", Buyer: buyer, Pcd: "2026-09-02", Qty: 1, Smv: 10},
		func(p *models.OrderProjection) { p.ActionStatus = "27_order_projection_confirm" })
	seedProjection(t, order{Factory: "Softlh", Buyer: buyer, Qty: 1, Smv: 10})

	// An unknown factory can't be placed against any capacity: left out, but reported.
	seedConfirmed(t, order{Factory: "Nowhere Mills", Buyer: buyer, Pcd: "2026-09-01", Qty: 5, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")
	sep := board.Months[5]
	require.Equal(t, 400.0, sep.Confirmed.Qty, "250 + 150 from the PO matrix")
	require.Equal(t, 4000.0, sep.Confirmed.Minutes)
	require.Equal(t, 100.0, sep.Projection.Qty, "only the active projection")
	require.Equal(t, 1, board.UnmatchedBookings)
}

// TestCapacityBoard_BookingLandsInItsPcdMonth: an order counts in its PCD
// month, and a Jan–Mar PCD belongs to the fiscal year that started the
// previous April.
func TestCapacityBoard_BookingLandsInItsPcdMonth(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2027-02-28", Qty: 10, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")
	feb := board.Months[10]
	require.Equal(t, dto.YearMonthDTO{Year: 2027, Month: 2}, feb.YearMonthDTO)
	require.Equal(t, 100.0, feb.Confirmed.Minutes)
	require.Equal(t, 10.0, board.BuyerWise.Rows[0].Months[10].Qty)

	require.Zero(t, getBoard(t, router, issuer, "?year=2027").Kpis.Confirmed.Minutes,
		"Feb 2027 is FY2026, not FY2027")
}

// TestCapacityBoard_MachineEarningIsAveraged: machine earning is entered on
// projections and averaged (not summed) wherever order lines combine;
// Order Book lines have none and don't drag the average down.
func TestCapacityBoard_MachineEarningIsAveraged(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	for _, me := range []float64{30, 40} {
		seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10", Qty: 10, Smv: 10, McEarning: me})
	}
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10", Qty: 10, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")
	require.Equal(t, 35.0, board.BuyerWise.Rows[0].Months[0].McEarning)
	require.Equal(t, 35.0, board.BuyerWise.Rows[0].Total.McEarning)
	require.Equal(t, 35.0, board.BuyerWise.GrandTotal.Total.McEarning)
	require.Equal(t, 35.0, board.Months[0].Projection.McEarning)
	require.Zero(t, board.Months[0].Confirmed.McEarning)
}

// TestCapacityBoard_BreakdownByStatus: the Buyer Wise / Product Category
// tables' Confirmed and Projection variants hold only that status's
// bookings (MC Earning averaged within the status), and together make up
// the combined (All) tables.
func TestCapacityBoard_BreakdownByStatus(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10",
		Category: "Shirt", Qty: 10, Smv: 10, Fob: 5, Cm: 2})
	seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10",
		Category: "Pant", Qty: 20, Smv: 10, Fob: 3, Cm: 1, McEarning: 40})

	board := getBoard(t, router, issuer, "?year=2026")

	require.Equal(t, 30.0, board.BuyerWise.GrandTotal.Total.Qty, "All = confirmed + projection")

	conf := board.BuyerWiseConfirmed
	require.Len(t, conf.Rows, 1)
	require.Equal(t, "RedTape", conf.Rows[0].Label)
	require.Equal(t, 10.0, conf.Rows[0].Months[0].Qty)
	require.Equal(t, 50.0, conf.Rows[0].Months[0].FobValue)
	require.Equal(t, 20.0, conf.Rows[0].Months[0].CmValue)
	require.Zero(t, conf.GrandTotal.Total.McEarning, "Order Book lines carry no machine earning")

	proj := board.BuyerWiseProjection
	require.Len(t, proj.Rows, 1)
	require.Equal(t, 20.0, proj.Rows[0].Months[0].Qty)
	require.Equal(t, 60.0, proj.Rows[0].Months[0].FobValue)
	require.Equal(t, 20.0, proj.Rows[0].Months[0].CmValue)
	require.Equal(t, 40.0, proj.GrandTotal.Total.McEarning)

	labels := func(b dto.CapacityBoardBreakdownDTO) []string {
		out := []string{}
		for _, r := range b.Rows {
			out = append(out, r.Label)
		}
		return out
	}
	require.Equal(t, []string{"Shirt"}, labels(board.CategoryWiseConfirmed))
	require.Equal(t, []string{"Pant"}, labels(board.CategoryWiseProjection))
	require.ElementsMatch(t, []string{"Shirt", "Pant"}, labels(board.CategoryWise))
}

// TestCapacityBoard_BreakdownQuarterTotals: each buyer/category row (and
// the grand total) carries per-quarter totals — sums of its months, with
// MC Earning averaged over the quarter's bookings, not over its months.
func TestCapacityBoard_BreakdownQuarterTotals(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	for _, me := range []float64{10, 20, 30} { // July: avg 20
		seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-07-10", Qty: 10, Smv: 10, McEarning: me})
	}
	seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-08-10", Qty: 10, Smv: 10, McEarning: 60})
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-12-01", Qty: 5, Smv: 10})

	board := getBoard(t, router, issuer, "?year=2026")
	row := board.BuyerWise.Rows[0]
	require.Len(t, row.QuarterTotals, 4)
	q2 := row.QuarterTotals[1] // Jul–Sep
	require.Equal(t, row.Months[3].Qty+row.Months[4].Qty+row.Months[5].Qty, q2.Qty)
	require.Equal(t, 40.0, q2.Qty)
	require.Equal(t, 30.0, q2.McEarning, "(10+20+30+60)/4, not (20+60)/2")
	require.Equal(t, 5.0, row.QuarterTotals[2].Qty) // December
	require.Zero(t, row.QuarterTotals[0].Qty)
	require.Equal(t, q2, board.BuyerWise.GrandTotal.QuarterTotals[1])
	require.Equal(t, q2, board.CategoryWise.GrandTotal.QuarterTotals[1])
}

// TestCapacityBoard_VsLastYearPerUnit: the monthly "vs last FY" for the
// QTY / FOB / CM views is that unit's utilization, (Confirmed + Projection)
// ÷ Capacity × 100, minus the same month last FY — not the minutes figure.
func TestCapacityBoard_VsLastYearPerUnit(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	for _, y := range []int{2025, 2026} {
		seedCapacity(t, geal, y, 9, 1000, 70)
		seedCapacity(t, geal, y, 10, 1000, 70)
	}
	// Sep: booked both years. SMV 10 → Capacity QTY = 1000 ÷ 10 = 100 pcs.
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2025-09-10", Qty: 10, Smv: 10, Fob: 5, Cm: 2})
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-09-10", Qty: 30, Smv: 10, Fob: 5, Cm: 2})
	// Oct: booked this year only.
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-10-10", Qty: 20, Smv: 10, Fob: 5, Cm: 2})

	board := getBoard(t, router, issuer, "?year=2026")
	sep, oct := board.Months[5], board.Months[6]

	require.InDelta(t, 30.0, sep.QtyShare.UtilizationPct, 1e-9) // 30 of 100 pcs
	require.InDelta(t, 10.0, sep.QtyShare.LastYearUtilizationPct, 1e-9)
	require.InDelta(t, 20.0, sep.QtyShare.VsLastYearPp, 1e-9)
	// FOB / CM capacity = what's booked, so both years are 100%.
	require.InDelta(t, 100.0, sep.FobShare.UtilizationPct, 1e-9)
	require.InDelta(t, 0.0, sep.FobShare.VsLastYearPp, 1e-9)
	require.InDelta(t, 0.0, sep.CmShare.VsLastYearPp, 1e-9)

	require.InDelta(t, 100.0, oct.FobShare.VsLastYearPp, 1e-9, "nothing booked last Oct")
	require.InDelta(t, 100.0, oct.CmShare.VsLastYearPp, 1e-9)
	require.InDelta(t, 20.0, oct.QtyShare.VsLastYearPp, 1e-9)
}

// TestCapacityBoard_CapacityQtyKeepsDecimals: Capacity QTY uses the exact
// average SMV — no rounding or truncation anywhere between the stored SMVs
// and the result. User-supplied September: 17,280,000 available minutes,
// 3 Order Book POs and 3 projections; Avg SMV = 3,056,360 ÷ 147,520 =
// 20.71828…, so Capacity QTY = 834,046.25 (truncating the SMV to 20 would
// give 864,000).
func TestCapacityBoard_CapacityQtyKeepsDecimals(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	seedCapacity(t, geal, 2026, 9, 17_280_000, 70)

	for _, o := range []struct {
		qty int
		smv float64
	}{{3000, 24}, {5120, 18}, {1400, 23}} {
		seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-09-15", Qty: o.qty, Smv: o.smv})
	}
	for _, o := range []struct {
		qty int
		smv float64
	}{{48000, 20}, {50000, 18}, {40000, 25}} {
		seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-09-15", Qty: o.qty, Smv: o.smv})
	}

	sep := getBoard(t, router, issuer, "?year=2026").Months[5]
	require.Equal(t, int16(9), sep.Month)
	require.InDelta(t, 17_280_000.0, sep.CapacityMinutes, 1e-6)
	require.Equal(t, 9520.0, sep.Confirmed.Qty)
	require.Equal(t, 196_360.0, sep.Confirmed.Minutes)
	require.Equal(t, 138_000.0, sep.Projection.Qty)
	require.Equal(t, 2_860_000.0, sep.Projection.Minutes)

	avgSmv := 3_056_360.0 / 147_520.0 // 20.71828…
	require.InDelta(t, 17_280_000/avgSmv, sep.CapacityQty, 1e-6)
	require.InDelta(t, 834_046.25, sep.CapacityQty, 0.01)
	require.InDelta(t, 834_046.25-147_520, sep.OpenQty, 0.01)
}

// TestCapacityBoard_BlockCapacityCountsAsProjection: a Block Capacity entry
// (type "capacity": factory, PCD month, qty, SMV, EPM — no buyer, no
// status) reserves qty × SMV minutes as Projection but contributes no
// FOB/CM (its EPM is stored, not priced), and shows under a "Block
// Capacity" buyer/category row. A cancelled one doesn't count.
func TestCapacityBoard_BlockCapacityCountsAsProjection(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	seedFactory(t, "GEAL")
	buyer := seedBuyer(t, "RedTape")
	seedCapacity(t, 1, 2026, 9, 100000, 50)

	seedProjection(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-09-02", Qty: 100, Smv: 10})
	block := func(p *models.OrderProjection) {
		p.Type = models.OrderCapacityType
		p.BuyerID, p.Style, p.OrderType, p.OrderStatus = 0, "", "", ""
		p.Epm = 0.5
	}
	seedProjection(t, order{Factory: "GEAL", Pcd: "2026-09-10", Qty: 200, Smv: 20}, block)
	seedProjection(t, order{Factory: "GEAL", Pcd: "2026-09-10", Qty: 999, Smv: 20}, block,
		func(p *models.OrderProjection) { p.IsCancelled = true })

	board := getBoard(t, router, issuer, "?year=2026")
	sep := board.Months[5]
	require.Equal(t, 300.0, sep.Projection.Qty, "100 projected + 200 block capacity")
	require.Equal(t, 5000.0, sep.Projection.Minutes, "100×10 + 200×20")
	require.Zero(t, sep.Projection.CmValue, "block capacity has no FOB/CM, only minutes/qty")
	require.InDelta(t, 95000.0, sep.OpenMinutes, 1e-6)

	var labels []string
	for _, r := range board.BuyerWise.Rows {
		labels = append(labels, r.Label)
	}
	require.ElementsMatch(t, []string{"RedTape", "Block Capacity"}, labels)
}

// TestCapacityBoard_MultiSelectFilters: factoryIds / buyerIds / quarters /
// months take several values. Several factories add up; a buyer filter
// narrows only the bookings (capacity stays the factories', Block Capacity
// drops out); months win over quarters, and need not be contiguous.
func TestCapacityBoard_MultiSelectFilters(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	geal := seedFactory(t, "GEAL")
	ravn := seedFactory(t, "RAVN")
	idle := seedFactory(t, "Idle Mill")
	redTape := seedBuyer(t, "RedTape")
	blueSky := seedBuyer(t, "BlueSky")

	for _, m := range []int16{4, 5, 6, 7, 11} {
		seedCapacity(t, geal, 2026, m, 1000, 70)
		seedCapacity(t, ravn, 2026, m, 2000, 70)
		seedCapacity(t, idle, 2026, m, 4000, 70)
	}
	seedConfirmed(t, order{Factory: "GEAL", Buyer: redTape, Pcd: "2026-04-10", Qty: 10, Smv: 10})
	seedConfirmed(t, order{Factory: "RAVN", Buyer: blueSky, Pcd: "2026-05-10", Qty: 20, Smv: 10})
	seedProjection(t, order{Factory: "GEAL", Buyer: redTape, Pcd: "2026-11-10", Qty: 10, Smv: 10, McEarning: 30})
	seedProjection(t, order{Factory: "RAVN", Buyer: redTape, Pcd: "2026-07-10", Qty: 10, Smv: 10, McEarning: 90})
	seedProjection(t, order{Factory: "GEAL", Pcd: "2026-04-20", Qty: 5, Smv: 10}, func(p *models.OrderProjection) {
		p.Type = models.OrderCapacityType
		p.BuyerID, p.Style, p.OrderType, p.OrderStatus = 0, "", "", ""
	})

	// Two factories: their capacity and bookings add up; Idle Mill is out.
	both := "?year=2026&factoryIds=" + itoa(geal) + "," + itoa(ravn)
	board := getBoard(t, router, issuer, both)
	require.Equal(t, []uint{geal, ravn}, board.Filters.FactoryIDs)
	require.Nil(t, board.Filters.FactoryID, "single-value form only for one factory")
	require.InDelta(t, 5*3000.0, board.Kpis.CapacityMinutes, 1e-6)
	require.Equal(t, 100.0+200, board.Kpis.Confirmed.Minutes, "GEAL Apr + RAVN May")
	require.Equal(t, 100.0+100+50, board.Kpis.Projection.Minutes, "GEAL Nov + RAVN Jul + GEAL block capacity")
	require.Len(t, board.Heatmap.Rows, 2)
	require.Len(t, board.Factories, 3, "options list every factory")
	require.Equal(t, []dto.CapacityBoardBuyerDTO{{ID: blueSky, Name: "BlueSky"}, {ID: redTape, Name: "RedTape"}}, board.Buyers)

	// Repeated keys work the same as a comma list.
	repeated := getBoard(t, router, issuer, "?year=2026&factoryIds="+itoa(geal)+"&factoryIds="+itoa(ravn))
	requireSameJSON(t, board.Kpis, repeated.Kpis, "repeated factoryIds")

	// Buyer filter: capacity unchanged, only RedTape's bookings, no Block Capacity.
	board = getBoard(t, router, issuer, both+"&buyerIds="+itoa(redTape))
	require.InDelta(t, 5*3000.0, board.Kpis.CapacityMinutes, 1e-6, "capacity is the factories', not the buyer's")
	require.Equal(t, 100.0, board.Kpis.Confirmed.Minutes)
	require.Equal(t, 200.0, board.Kpis.Projection.Minutes, "Block Capacity dropped")
	require.Len(t, board.BuyerWise.Rows, 1)
	require.Equal(t, "RedTape", board.BuyerWise.Rows[0].Label)
	require.Len(t, board.Buyers, 2, "options don't shrink with the filter")

	// Quarters: Q1 + Q3 = Apr–Jun + Oct–Dec.
	board = getBoard(t, router, issuer, both+"&quarters=1,3")
	require.Len(t, board.Filters.PeriodMonths, 6)
	require.Zero(t, board.Filters.Quarter, "single-value form only for one quarter")
	require.InDelta(t, 4*3000.0, board.Kpis.CapacityMinutes, 1e-6, "Apr, May, Jun, Nov")

	// Months win over quarters; Apr + Nov, not contiguous.
	board = getBoard(t, router, issuer, both+"&quarters=2&months=4,11")
	require.Equal(t, []dto.YearMonthDTO{{Year: 2026, Month: 4}, {Year: 2026, Month: 11}}, board.Filters.PeriodMonths)
	require.InDelta(t, 2*3000.0, board.Kpis.CapacityMinutes, 1e-6)
	require.Equal(t, 100.0, board.Kpis.Confirmed.Minutes)
	require.Equal(t, 150.0, board.Kpis.Projection.Minutes, "Nov projection + Apr block capacity, not July")
	var red dto.CapacityBoardBreakdownRowDTO
	for _, r := range board.BuyerWise.Rows {
		if r.ID == redTape {
			red = r
		}
	}
	require.Equal(t, 20.0, red.PeriodTotal.Qty, "Apr confirmed + Nov projection")
	require.Equal(t, 30.0, red.PeriodTotal.McEarning, "average over the period's bookings only")
	require.Equal(t, 30.0, red.Total.Qty, "Total is still the whole year")

	// Legacy single-value params still work.
	legacy := getBoard(t, router, issuer, "?year=2026&factoryId="+itoa(geal)+"&month=4")
	require.Equal(t, &geal, legacy.Filters.FactoryID)
	require.Equal(t, int16(4), legacy.Filters.Month)
	require.InDelta(t, 1000.0, legacy.Kpis.CapacityMinutes, 1e-6)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet,
		"/api/capacity-board?factoryIds="+itoa(geal)+",999", nil))
	require.Equal(t, http.StatusNotFound, w.Code)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board?months=4,13", nil))
	require.Equal(t, http.StatusBadRequest, w.Code)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/capacity-board?buyerIds=x", nil))
	require.Equal(t, http.StatusBadRequest, w.Code)
}
