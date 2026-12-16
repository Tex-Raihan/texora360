package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"sort"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/listquery"
	"backend2/models"
)

func seedSupplierList(t *testing.T) {
	t.Helper()
	rows := []models.Supplier{
		{SupplierName: "Acme Mills", Email: "a@acme.test", Country: "Bangladesh", FactoryType: "Woven", EmployeeCount: 1031, Status: models.SupplierStatusAdd, SupplierType: models.SupplierTypeInternal},
		{SupplierName: "Beta Knits", Email: "b@beta.test", Country: "Bangladesh", FactoryType: "Knit", EmployeeCount: 12, Status: models.SupplierStatusDraft, SupplierType: models.SupplierTypeInternal},
		{SupplierName: "Gamma Denim", Email: "g@gamma.test", Country: "India", FactoryType: "Woven", EmployeeCount: 1200, Status: models.SupplierStatusAdd, SupplierType: models.SupplierTypeInternal},
		{SupplierName: "Delta Trims", Email: "d@delta.test", Country: "", FactoryType: "Woven", EmployeeCount: 130, Status: models.SupplierStatusAdd, SupplierType: models.SupplierTypeInternal},
		{SupplierName: "External Pending", Email: "e@external.test", Country: "Vietnam", FactoryType: "Knit", EmployeeCount: 25, Status: models.SupplierStatusAdd, SupplierType: models.SupplierTypeExternal},
	}
	for i := range rows {
		rows[i].OUId = 7
	}
	// Bare rows: skip the model's submit-time validation hooks.
	require.NoError(t, config.DB.Session(&gorm.Session{SkipHooks: true}).Create(&rows).Error)
}

func getSupplierList(t *testing.T, path string, params url.Values) *httptest.ResponseRecorder {
	t.Helper()
	router, issuer := setupSupplierRouter(t)
	router.GET("/suppliers/list", controllers.GetSupplierList)
	router.GET("/suppliers/list/values", controllers.GetSupplierListValues)
	router.GET("/suppliers/list/export", controllers.ExportSupplierList)
	seedSupplierList(t)
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, path+"?"+params.Encode(), nil))
	return w
}

func supplierNames(p listquery.Page[dto.SupplierSummaryDTO]) []string {
	out := []string{}
	for _, s := range p.Items {
		out = append(out, s.SupplierName)
	}
	return out
}

func TestSupplierList_FiltersAreANDedOverEverySupplier(t *testing.T) {
	w := getSupplierList(t, "/suppliers/list", url.Values{
		"filters":  {`[{"col":"factoryType","values":["Woven"]},{"col":"employeeCount","op":"gt","value":100}]`},
		"sort":     {"employeeCount"},
		"pageSize": {"2"},
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var page listquery.Page[dto.SupplierSummaryDTO]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	assert.Equal(t, []string{"Delta Trims", "Acme Mills"}, supplierNames(page)) // 130 < 1031, numeric sort
	assert.EqualValues(t, 3, page.TotalCount)
	assert.EqualValues(t, 5, page.UnfilteredCount)
	assert.True(t, page.Filtered)
}

func TestSupplierList_StatusFilterUsesDisplayLabels(t *testing.T) {
	w := getSupplierList(t, "/suppliers/list", url.Values{
		"filters": {`[{"col":"status","values":["Pending Source"]}]`},
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var page listquery.Page[dto.SupplierSummaryDTO]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	assert.Equal(t, []string{"External Pending"}, supplierNames(page))
	assert.EqualValues(t, 5, page.UnfilteredCount)
}

// The list must apply exactly the visibility rule /suppliers/summary does
// (scopeVisibleSuppliers).
func TestSupplierList_SeesTheSameSuppliersAsSummary(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	router.GET("/suppliers/list", controllers.GetSupplierList)
	seedSupplierList(t)

	names := func(path string, decode func([]byte) []string) []string {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, path, nil))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		out := decode(w.Body.Bytes())
		sort.Strings(out)
		return out
	}
	summary := names("/suppliers/summary", func(b []byte) []string {
		var rows []dto.SupplierSummaryDTO
		require.NoError(t, json.Unmarshal(b, &rows))
		out := []string{}
		for _, r := range rows {
			out = append(out, r.SupplierName)
		}
		return out
	})
	list := names("/suppliers/list?pageSize=100", func(b []byte) []string {
		var page listquery.Page[dto.SupplierSummaryDTO]
		require.NoError(t, json.Unmarshal(b, &page))
		return supplierNames(page)
	})
	assert.Equal(t, summary, list)
}

func TestSupplierList_ValuesCascadeWithBlanks(t *testing.T) {
	w := getSupplierList(t, "/suppliers/list/values", url.Values{
		"column":  {"country"},
		"filters": {`[{"col":"factoryType","values":["Woven"]},{"col":"country","values":["India"]}]`},
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var vals listquery.Values
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &vals))
	assert.Equal(t, []listquery.ValueCount{
		{Value: "Bangladesh", Count: 1},
		{Value: "India", Count: 1},
		{Value: "", Count: 1, Blank: true},
	}, vals.Values)
}

func TestSupplierList_RejectsUnknownColumns(t *testing.T) {
	w := getSupplierList(t, "/suppliers/list", url.Values{"filters": {`[{"col":"ou_id","values":["99"]}]`}})
	assert.Equal(t, http.StatusBadRequest, w.Code)
	w = getSupplierList(t, "/suppliers/list", url.Values{"type": {"partner"}})
	assert.Equal(t, http.StatusBadRequest, w.Code)
}

func TestSupplierList_ExportsTheFilteredRows(t *testing.T) {
	w := getSupplierList(t, "/suppliers/list/export", url.Values{
		"filters": {`[{"col":"country","values":["Bangladesh"]}]`},
		"columns": {"supplierName,employeeCount"},
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	f, err := excelize.OpenReader(w.Body)
	require.NoError(t, err)
	rows, err := f.GetRows("Supplier List")
	require.NoError(t, err)
	assert.Equal(t, [][]string{
		{"Supplier Name", "Number of Employees"},
		{"Acme Mills", "1031"},
		{"Beta Knits", "12"},
	}, rows)
}

func TestSupplierList_BusinessCategoryFilters(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	router.GET("/suppliers/list", controllers.GetSupplierList)
	router.GET("/suppliers/list/values", controllers.GetSupplierListValues)
	seedSupplierList(t)
	var supplier models.Supplier
	require.NoError(t, config.DB.Where("supplier_name = ?", "Acme Mills").First(&supplier).Error)
	rows := []models.SupplierBusinessConfig{
		{SupplierID: supplier.ID, ItemCategory: "fabric", ItemSubCategory: "Knit Fabric", ItemName: "Knit Fabric"},
		{SupplierID: supplier.ID, ItemCategory: "trim", ItemSubCategory: "Zipper", ItemName: "Zipper"},
		{SupplierID: supplier.ID, ItemCategory: "fabric", ItemSubCategory: "Woven Fabric", ItemName: "Woven Fabric"},
	}
	require.NoError(t, config.DB.Session(&gorm.Session{SkipHooks: true}).Create(&rows).Error)
	params := url.Values{"filters": {`[{"col":"itemCategories","values":["Fabric"]},{"col":"itemSubCategories","values":["Zipper"]}]`}}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/suppliers/list?"+params.Encode(), nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var page listquery.Page[dto.SupplierSummaryDTO]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 1)
	assert.Equal(t, []string{"Fabric", "Stitching Trims"}, page.Items[0].ItemCategories)
	assert.Equal(t, []string{"Knit Fabric", "Woven Fabric", "Zipper"}, page.Items[0].ItemSubCategories)
	params.Set("column", "itemSubCategories")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/suppliers/list/values?"+params.Encode(), nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	assert.Contains(t, w.Body.String(), "Woven Fabric")
}
