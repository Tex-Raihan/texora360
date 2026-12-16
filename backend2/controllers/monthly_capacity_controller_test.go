package controllers_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/models"
)

// setupMonthlyRouter wires the Monthly Capacity/Performance/Overview
// routes exactly as routes/routes.go does (minus version prefix/rbac —
// these endpoints only require a valid token, same as the rest of
// routes.go's non-buyerWrite protected routes).
func setupMonthlyRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, &models.Factory{}, &models.MonthlyCapacity{}, &models.MonthlyPerformance{})
	config.DB = gdb

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)

	router = gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.GET("/factories/:id/capacity/:year", controllers.GetMonthlyCapacity)
	router.PUT("/factories/:id/capacity/:year", controllers.PutMonthlyCapacity)
	router.GET("/factories/:id/performance/:year", controllers.GetMonthlyPerformance)
	router.PUT("/factories/:id/performance/:year", controllers.PutMonthlyPerformance)
	router.GET("/factories/:id/overview/:year", controllers.GetMonthlyOverview)
	router.GET("/factory-configurations", controllers.GetMonthlyCapacityConfigurations)

	return router, issuer
}

func authedMonthlyRequest(issuer *authn.TokenIssuer, userID uint, method, path string, body any) *http.Request {
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Role: "Merchandiser"})
	var reader *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		reader = bytes.NewReader(b)
	} else {
		reader = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, path, reader)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	return req
}

func seedFactory(t *testing.T, name string) uint {
	t.Helper()
	f := models.Factory{FullName: name}
	require.NoError(t, config.DB.Create(&f).Error)
	return f.ID
}

// TestPutMonthlyCapacity_UpsertsNotDuplicates is the core requirement:
// PUTting the same (factory, year, month) twice must UPDATE the existing
// row, not create a second one — the ON CONFLICT (factory_id, year,
// month) DO UPDATE path in PutMonthlyCapacity.
func TestPutMonthlyCapacity_UpsertsNotDuplicates(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	factoryID := seedFactory(t, "Acme Garments")

	body := map[string]any{
		"months": []map[string]any{
			{"month": 3, "workingDays": 26, "sewingLines": 10, "machinesPerLine": 20,
				"manpowerPerLine": 25, "workingHoursDay": 8.5, "lineEfficiencyPct": 65.0},
		},
	}

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Second PUT for the same factory+year+month, different values.
	body["months"].([]map[string]any)[0]["workingDays"] = 20
	body["months"].([]map[string]any)[0]["lineEfficiencyPct"] = 70.0
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var count int64
	require.NoError(t, config.DB.Model(&models.MonthlyCapacity{}).
		Where("factory_id = ? AND year = ? AND month = ?", factoryID, 2026, 3).
		Count(&count).Error)
	require.Equal(t, int64(1), count, "upsert must update the existing row, not insert a second one")

	var row models.MonthlyCapacity
	require.NoError(t, config.DB.Where("factory_id = ? AND year = ? AND month = ?", factoryID, 2026, 3).First(&row).Error)
	require.Equal(t, 20, row.WorkingDays, "second PUT's values must have overwritten the first")
	require.Equal(t, 70.0, row.LineEfficiencyPct)
}

// TestGetMonthlyCapacity_FillsMissingMonths verifies the gap-filling GET:
// only one month was ever saved, but the response still has 12 entries,
// the other 11 zero-valued.
func TestGetMonthlyCapacity_FillsMissingMonths(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	factoryID := seedFactory(t, "Acme Garments")

	body := map[string]any{
		"months": []map[string]any{
			{"month": 6, "workingDays": 24, "sewingLines": 8, "machinesPerLine": 16,
				"manpowerPerLine": 20, "workingHoursDay": 9.0, "lineEfficiencyPct": 55.0},
		},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodGet, "/factories/"+itoa(factoryID)+"/capacity/2026", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var months []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &months))
	require.Len(t, months, 12)
	require.EqualValues(t, 24, months[5]["workingDays"])
	require.EqualValues(t, 0, months[0]["workingDays"], "unsaved months must default to zero, not error")
}

// TestPutMonthlyCapacity_RejectsInvalidMonth checks the 400 validation
// path for an out-of-range month.
func TestPutMonthlyCapacity_RejectsInvalidMonth(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	factoryID := seedFactory(t, "Acme Garments")

	body := map[string]any{
		"months": []map[string]any{{"month": 13, "workingDays": 1}},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", body))
	require.Equal(t, http.StatusBadRequest, w.Code)
}

// TestPutMonthlyCapacity_RejectsUnknownFactory checks the 404 path.
func TestPutMonthlyCapacity_RejectsUnknownFactory(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)

	body := map[string]any{"months": []map[string]any{{"month": 1, "workingDays": 1}}}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/999/capacity/2026", body))
	require.Equal(t, http.StatusNotFound, w.Code)
}

// TestGetMonthlyOverview_JoinsCapacityAndPerformance is the join-endpoint
// coverage: capacity and performance rows saved for the same month must
// come back merged in one row, with fields from both tables.
func TestGetMonthlyOverview_JoinsCapacityAndPerformance(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	factoryID := seedFactory(t, "Acme Garments")

	capBody := map[string]any{
		"months": []map[string]any{
			{"month": 4, "workingDays": 25, "sewingLines": 12, "machinesPerLine": 22,
				"manpowerPerLine": 30, "workingHoursDay": 8.0, "lineEfficiencyPct": 60.0},
		},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", capBody))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	perfBody := map[string]any{
		"months": []map[string]any{
			{"month": 4, "utilizationPct": 80.0, "workingHours": 200.0, "epmUsd": 1.5, "smv": 12.5,
				"machineEarningUsd": 500.0, "salesMusd": 2.5, "cogsMusd": 1.2, "expenseMusd": 0.3, "othersMusd": 0.1},
		},
	}
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/performance/2026", perfBody))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodGet, "/factories/"+itoa(factoryID)+"/overview/2026", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var months []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &months))
	require.Len(t, months, 12)

	april := months[3]
	require.EqualValues(t, 25, april["workingDays"], "capacity fields must be present")
	require.EqualValues(t, 80.0, april["utilizationPct"], "performance fields must be present")
	require.NotContains(t, april, "totalCapacityMin", "join response must not include any derived field")
	require.NotContains(t, april, "pnlMusd", "join response must not include any derived field")
}

func itoa(id uint) string {
	return strconv.FormatUint(uint64(id), 10)
}

// TestGetMonthlyCapacityConfigurations_ListsEveryFactoryYearPair covers
// the Factory Configuration list page's data source: two factories, each
// with data for a different year, must both show up as separate rows —
// with the right factory name and the saved month's values, and every
// other month zero-filled.
func TestGetMonthlyCapacityConfigurations_ListsEveryFactoryYearPair(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)

	factoryA := models.Factory{FullName: "Acme Garments", ShortName: "ACG"}
	require.NoError(t, config.DB.Create(&factoryA).Error)
	factoryB := models.Factory{FullName: "Beta Textiles"}
	require.NoError(t, config.DB.Create(&factoryB).Error)

	putBody := func(month int, workingDays int) map[string]any {
		return map[string]any{
			"months": []map[string]any{
				{"month": month, "workingDays": workingDays},
			},
		}
	}

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut,
		"/factories/"+itoa(factoryA.ID)+"/capacity/2026", putBody(5, 26)))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut,
		"/factories/"+itoa(factoryB.ID)+"/capacity/2027", putBody(1, 20)))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodGet, "/factory-configurations", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var configs []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &configs))
	require.Len(t, configs, 2, "one row per (factory, year) pair")

	byYear := map[float64]map[string]any{}
	for _, c := range configs {
		byYear[c["year"].(float64)] = c
	}

	rowA := byYear[2026]
	require.NotNil(t, rowA)
	require.Equal(t, "ACG", rowA["factoryName"], "short name preferred when set")
	monthsA := rowA["months"].([]any)
	require.Len(t, monthsA, 12)
	require.EqualValues(t, 26, monthsA[4].(map[string]any)["workingDays"])
	require.EqualValues(t, 0, monthsA[0].(map[string]any)["workingDays"], "unsaved months zero-filled")

	rowB := byYear[2027]
	require.NotNil(t, rowB)
	require.Equal(t, "Beta Textiles", rowB["factoryName"], "falls back to full name when no short name")
	require.NotContains(t, rowB, "totalCapacityMin", "no derived fields from the backend")
}

// TestPutMonthlyCapacity_TotalIsComputedServerSide: totalMonthlyCapacity is
// computed by the backend (manpower × lines × hours × 60 × days × eff%,
// Capacity Calculation.xlsx › CapacitySummary!D8-D9) — a client-sent value
// is ignored.
func TestPutMonthlyCapacity_TotalIsComputedServerSide(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	factoryID := seedFactory(t, "Acme Garments")

	body := map[string]any{
		"months": []map[string]any{
			{"month": 9, "workingDays": 26, "sewingLines": 30, "machinesPerLine": 40,
				"manpowerPerLine": 51, "workingHoursDay": 10, "lineEfficiencyPct": 55,
				"totalMonthlyCapacity": 999},
		},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 7, http.MethodPut, "/factories/"+itoa(factoryID)+"/capacity/2026", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var months []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &months))
	require.InDelta(t, 13127400.0, months[8]["totalMonthlyCapacity"].(float64), 1e-6)
}
