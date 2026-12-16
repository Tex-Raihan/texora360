package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupSapRouter wires the SAP routes the way routes.go does, permission
// gates and the Supplier-role block included.
func setupSapRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, append(rbac.AccessModels(),
		&models.SapBom{}, &models.SapMaterial{}, &models.MaterialRequest{}, &models.MaterialMasterList{}, &models.Supplier{}, &models.SupplierBusinessConfig{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/sap/bom", controllers.GetSapBom)
	staff.GET("/sap/materials", controllers.GetSapMaterials)
	staff.GET("/sap/materials/by-code/:material", controllers.GetSapMaterialByCode)
	staff.GET("/material-requests", controllers.GetMaterialRequests)
	staff.POST("/material-requests/trim-category", controllers.RequestTrimCategory)
	staff.GET("/material-master-list", controllers.GetMaterialMasterList)
	staff.GET("/sap/material-master-list", controllers.GetSapMaterialMasterList)
	staff.GET("/sap/material-master-list/filter-values", controllers.GetSapMaterialMasterListFilterValues)
	staff.GET("/sap/material-master-list/export", controllers.ExportSapMaterialMasterList)
	write := staff.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapWrite))
	write.POST("/sap/bom/upload", controllers.UploadSapBom)
	write.POST("/sap/materials/upload", controllers.UploadSapMaterials)
	write.POST("/sap/material-master-list/upload", controllers.UploadSapMaterialMasterList)
	write.PUT("/sap/material-master-list/:id", controllers.UpdateSapMaterialMasterList)
	write.POST("/material-requests", controllers.CreateMaterialRequest)
	del := staff.Group("")
	del.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapDelete))
	del.DELETE("/sap/bom/:id", controllers.DeleteSapBom)
	del.DELETE("/sap/bom", controllers.ClearSapBom)
	del.DELETE("/sap/materials/:id", controllers.DeleteSapMaterial)
	del.DELETE("/sap/materials", controllers.ClearSapMaterials)
	del.DELETE("/sap/material-master-list/:id", controllers.DeleteSapMaterialMasterList)
	decide := staff.Group("")
	decide.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapDecideRequest))
	decide.POST("/material-requests/:id/approve", controllers.ApproveMaterialRequest)
	decide.POST("/material-requests/:id/reject", controllers.RejectMaterialRequest)
	return router, issuer
}

func sapDo(t *testing.T, router *gin.Engine, req *http.Request, want int) *httptest.ResponseRecorder {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, want, w.Code, w.Body.String())
	return w
}

// uploadRequest posts an .xlsx built from rows as multipart field "file".
func uploadRequest(t *testing.T, issuer *authn.TokenIssuer, role, path, fileName string, rows [][]any) *http.Request {
	t.Helper()
	f := excelize.NewFile()
	for i, row := range rows {
		cell, err := excelize.CoordinatesToCellName(1, i+1)
		require.NoError(t, err)
		require.NoError(t, f.SetSheetRow("Sheet1", cell, &row))
	}
	var sheet bytes.Buffer
	require.NoError(t, f.Write(&sheet))
	require.NoError(t, f.Close())

	var body bytes.Buffer
	mw := multipart.NewWriter(&body)
	part, err := mw.CreateFormFile("file", fileName)
	require.NoError(t, err)
	_, err = part.Write(sheet.Bytes())
	require.NoError(t, err)
	require.NoError(t, mw.Close())

	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: 7, Name: "Sap User", Role: role})
	req := httptest.NewRequest(http.MethodPost, path, &body)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	return req
}

var sapBomSheet = [][]any{
	{"FG/SFG MATERIAL", "PLANT", "BOM USAGE", "VALID FROM", "COMPONENT", "CONSUMPTION QTY", "Wsatage %"},
	{"FG-1", "P100", "1", "2026-01-01", "C-1", "1.5", "3"},
	{"FG-1", "P100", "1", "2026-01-01", "C-2", "2", ""},
	{"FG-2", "P200", "1", "2026-01-01", "C-9", "4", "1"},
}

func TestSap_UploadListSearchAndDelete(t *testing.T) {
	router, issuer := setupSapRouter(t)

	// Merchandiser holds no sap:write.
	sapDo(t, router, uploadRequest(t, issuer, "Merchandiser", "/sap/bom/upload", "bom.xlsx", sapBomSheet), http.StatusForbidden)
	// Only .xlsx is accepted.
	sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/bom/upload", "bom.xls", sapBomSheet), http.StatusBadRequest)
	// Missing columns are the file's fault: 400 naming them.
	w := sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/bom/upload", "bom.xlsx",
		[][]any{{"PLANT"}, {"P100"}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "COMPONENT")

	w = sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/bom/upload", "bom.xlsx", sapBomSheet), http.StatusOK)
	var result struct {
		Inserted int `json:"inserted"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &result))
	require.Equal(t, 3, result.Inserted)

	// Any staff token reads; search ignores case; paging works.
	var page dbmodel.Page[models.SapBom]
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/bom?search=fg-1&pageSize=1", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(2), page.TotalCount)
	require.Len(t, page.Items, 1)
	require.Equal(t, 1, page.PageSize)

	// A supplier login is kept off SAP data.
	sapDo(t, router, authedRequest(issuer, 9, rbac.RoleSupplier, http.MethodGet, "/sap/bom", nil), http.StatusForbidden)

	// Deleting needs sap:delete; clearing needs ?confirm=true.
	id := page.Items[0].ID
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodDelete, fmt.Sprintf("/sap/bom/%d", id), nil), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodDelete, fmt.Sprintf("/sap/bom/%d", id), nil), http.StatusNoContent)
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodDelete, "/sap/bom", nil), http.StatusBadRequest)
	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodDelete, "/sap/bom?confirm=true", nil), http.StatusOK)
	require.Contains(t, w.Body.String(), `"deleted":2`)

	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodGet, "/sap/bom", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Zero(t, page.TotalCount)
}

// SAP Data's Material List tab: the material master list, replaced by an
// upload, paged in code order, searched, narrowed by section, and the same
// rows the cost sheet's /material-master-list reads.
func TestSap_MaterialMasterListUploadListAndDelete(t *testing.T) {
	router, issuer := setupSapRouter(t)
	sheet := [][]any{
		{"Material Code", "Section", "Group", "Category", "Type", "Construction", "UoM"},
		{"BT-01-003", "Stitching Trims", "Buttons & Metal Trims", "Button", "", "2 Hole", "PCS"},
		{"BT-01-002", "Stitching Trims", "Buttons & Metal Trims", "Button", "", "Shank", "PCS"},
		{"PK-01-001", "Finishing & Packing Trims", "Packing", "Poly Bag", "LDPE", "", "PCS"},
	}

	// Uploading needs sap:write.
	sapDo(t, router, uploadRequest(t, issuer, "Merchandiser", "/sap/material-master-list/upload", "list.xlsx", sheet), http.StatusForbidden)
	w := sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/material-master-list/upload", "list.xlsx", sheet), http.StatusOK)
	require.Contains(t, w.Body.String(), "Imported 3 new rows")
	// A sheet with no valid row is the file's fault and changes nothing.
	w = sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/material-master-list/upload", "list.xlsx",
		[][]any{{"Material Code", "Section", "Category"}, {"X-1", "Fabric", "Twill"}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "was not changed")

	// Any staff token reads, in code order, paged.
	var page dbmodel.Page[models.MaterialMasterList]
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list?pageSize=2", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(3), page.TotalCount)
	require.Len(t, page.Items, 2)
	require.Equal(t, "BT-01-002", page.Items[0].MaterialCode)
	require.Equal(t, "BT-01-003", page.Items[1].MaterialCode)

	// Search and section.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list?search=poly", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(1), page.TotalCount)
	require.Equal(t, "packing", page.Items[0].Section)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list?section=trim", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(2), page.TotalCount)

	// The cost sheet's whole-list read sees the uploaded rows.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list?section=trim", nil), http.StatusOK)
	require.Contains(t, w.Body.String(), "BT-01-002")

	// Deleting a row needs sap:delete.
	id := page.Items[0].ID
	path := fmt.Sprintf("/sap/material-master-list/%d", id)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodDelete, path, nil), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodDelete, path, nil), http.StatusNoContent)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(2), page.TotalCount)
}

// The MM List's column filters, their choices, and Export Current List:
// the export holds every filtered row in the upload's layout, so it
// uploads back to the same list.
func TestSap_MaterialMasterListFiltersAndExport(t *testing.T) {
	router, issuer := setupSapRouter(t)
	sheet := [][]any{
		{"Material Code", "Section", "Group", "Category", "Type", "Construction", "UoM", "Merged Codes"},
		{"BT-01-001", "Stitching Trims", "Buttons", "Button", "Metal", "Shank", "PCS", "BT-01-009"},
		{"BT-01-002", "Stitching Trims", "Buttons", "Button", "Plastic", "2 Hole", "PCS", ""},
		{"ZP-01-001", "Stitching Trims", "Zippers", "Zipper", "Metal", "#5", "PCS", ""},
		{"PK-01-001", "Finishing & Packing Trims", "Packing", "Poly Bag", "LDPE", "", "PCS", ""},
		{"VA-01-001", "Value Addition", "Embellishment", "Embroidery", "", "", "PCS", ""},
	}
	sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/material-master-list/upload", "list.xlsx", sheet), http.StatusOK)

	list := func(query string) dbmodel.Page[models.MaterialMasterList] {
		t.Helper()
		var page dbmodel.Page[models.MaterialMasterList]
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list"+query, nil), http.StatusOK)
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		return page
	}
	require.Equal(t, int64(5), list("").TotalCount)
	require.Equal(t, int64(2), list("?category=Button").TotalCount)
	require.Equal(t, int64(3), list("?category=Button&category=Zipper").TotalCount)
	require.Equal(t, int64(2), list("?type=Metal").TotalCount)
	require.Equal(t, int64(1), list("?type=Metal&category=Zipper").TotalCount)
	require.Equal(t, int64(1), list("?materialCode=PK-01-001").TotalCount)
	require.Equal(t, int64(1), list("?section=mis").TotalCount)
	require.Equal(t, int64(4), list("?section=trim&section=packing").TotalCount)
	require.Equal(t, int64(1), list("?category=Button&search=plastic").TotalCount)
	// Sorted by a filter column (then code); an unknown sort keeps code order.
	byCategory := list("?sort=category&order=desc").Items
	require.Equal(t, "ZP-01-001", byCategory[0].MaterialCode)
	require.Equal(t, "BT-01-001", byCategory[3].MaterialCode)
	require.Equal(t, "BT-01-001", list("?sort=bogus;drop").Items[0].MaterialCode)

	// The filters' choices: distinct, sorted, blanks left out.
	var values map[string][]string
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list/filter-values", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &values))
	require.Equal(t, []string{"Button", "Embroidery", "Poly Bag", "Zipper"}, values["category"])
	require.Equal(t, []string{"LDPE", "Metal", "Plastic"}, values["type"])
	require.Equal(t, []string{"mis", "packing", "trim"}, values["section"])
	require.Equal(t, []string{"PCS"}, values["uom"])
	require.Len(t, values["materialCode"], 5)

	// The export holds the filtered rows, all of them, in the upload layout.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		"/sap/material-master-list/export?type=Metal&section=trim&pageSize=1", nil), http.StatusOK)
	require.Contains(t, w.Header().Get("Content-Type"), "spreadsheetml")
	f, err := excelize.OpenReader(bytes.NewReader(w.Body.Bytes()))
	require.NoError(t, err)
	rows, err := f.GetRows(f.GetSheetName(0))
	require.NoError(t, err)
	require.NoError(t, f.Close())
	require.Len(t, rows, 3)
	require.Equal(t, []string{"Material Code", "Section", "Group", "Category", "Type", "Construction", "UoM", "Merged Codes"}, rows[0])
	require.Equal(t, []string{"BT-01-001", "Stitching Trims", "Buttons", "Button", "Metal", "Shank", "PCS", "BT-01-009"}, rows[1])
	require.Equal(t, "ZP-01-001", rows[2][0])

	// The unfiltered export uploads back to the same list.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/sap/material-master-list/export", nil), http.StatusOK)
	f, err = excelize.OpenReader(bytes.NewReader(w.Body.Bytes()))
	require.NoError(t, err)
	rows, err = f.GetRows(f.GetSheetName(0))
	require.NoError(t, err)
	require.NoError(t, f.Close())
	reupload := make([][]any, len(rows))
	for i, r := range rows {
		for _, v := range r {
			reupload[i] = append(reupload[i], v)
		}
	}
	w = sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", "/sap/material-master-list/upload", "MM_List.xlsx", reupload), http.StatusOK)
	require.Contains(t, w.Body.String(), "5 duplicate rows skipped")
	require.Equal(t, int64(1), list("?section=mis&category=Embroidery").TotalCount)
}

func TestSap_MaterialRequestApproveAndReject(t *testing.T) {
	router, issuer := setupSapRouter(t)

	create := func(material string) models.MaterialRequest {
		w := sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, "/material-requests",
			map[string]any{"material": material, "materialDescription": "Cotton twill", "quantity": 500}), http.StatusCreated)
		var req models.MaterialRequest
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &req))
		return req
	}
	// Adding a request needs sap:write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, "/material-requests",
		map[string]any{"material": "M-1"}), http.StatusForbidden)

	first := create("M-1")
	require.Equal(t, models.MaterialRequestPending, first.Status)
	require.NotEmpty(t, first.RequestDate)
	second := create("M-2")

	// Approving adds the material (code and description from the request)
	// and links it.
	approvePath := fmt.Sprintf("/material-requests/%d/approve", first.ID)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, approvePath,
		map[string]any{"plant": "P100"}), http.StatusForbidden)
	w := sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, approvePath,
		map[string]any{"plant": "P100", "price": 2.5, "currency": "USD", "baseUnitOfMeasure": "M"}), http.StatusOK)
	var approved models.MaterialRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &approved))
	require.Equal(t, models.MaterialRequestApproved, approved.Status)
	require.NotNil(t, approved.DecidedAt)
	require.NotNil(t, approved.SapMaterialID)
	require.Equal(t, 2, approved.Version)

	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodGet, "/sap/materials/by-code/M-1", nil), http.StatusOK)
	var material models.SapMaterial
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &material))
	require.Equal(t, *approved.SapMaterialID, material.ID)
	require.Equal(t, "Cotton twill", material.MaterialDescription)
	require.Equal(t, 2.5, *material.Price)

	// A decided request can't be decided again.
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, approvePath, map[string]any{}), http.StatusConflict)

	// Rejecting needs a reason.
	rejectPath := fmt.Sprintf("/material-requests/%d/reject", second.ID)
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, rejectPath, map[string]any{"reason": " "}), http.StatusBadRequest)
	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, rejectPath,
		map[string]any{"reason": "Already in SAP as M-9"}), http.StatusOK)
	var rejected models.MaterialRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rejected))
	require.Equal(t, models.MaterialRequestRejected, rejected.Status)
	require.Equal(t, "Already in SAP as M-9", rejected.DecisionNote)
	require.Nil(t, rejected.SapMaterialID)

	// The list filters by status and searches.
	var list []models.MaterialRequest
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		"/material-requests?status="+models.MaterialRequestRejected, nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 1)
	require.Equal(t, second.ID, list[0].ID)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-requests?search=m-1", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 1)
}

func TestSap_TrimCategoryRequestAddsToMasterList(t *testing.T) {
	router, issuer := setupSapRouter(t)
	require.NoError(t, config.DB.Create(&models.MaterialMasterList{
		Section: "trim", Category: "Button", Type: "Wood", Construction: "4 Hole",
	}).Error)

	const path = "/material-requests/trim-category"
	request := func(role string, body map[string]any, want int) *httptest.ResponseRecorder {
		return sapDo(t, router, authedRequest(issuer, 9, role, http.MethodPost, path, body), want)
	}
	// Any staff user may ask — a Merchandiser holds no sap:write — but not
	// a supplier, and a category is required.
	request(rbac.RoleSupplier, map[string]any{"category": "Zipper"}, http.StatusForbidden)
	request("Merchandiser", map[string]any{"category": " "}, http.StatusBadRequest)
	// Already in the master list (ignoring case and spaces).
	w := request("Merchandiser", map[string]any{"category": "button ", "type": "WOOD", "construction": "4 hole"}, http.StatusConflict)
	require.Contains(t, w.Body.String(), "already_in_master_list")

	w = request("Merchandiser", map[string]any{
		"category": "Zipper", "type": "Nylon", "construction": "#5 Coil", "note": "For jacket fly",
	}, http.StatusCreated)
	var req models.MaterialRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &req))
	require.Equal(t, models.MaterialRequestKindTrimCategory, req.Kind)
	require.Equal(t, models.MaterialRequestPending, req.Status)
	require.Equal(t, "Zipper", req.Material)
	require.Equal(t, "For jacket fly", req.MaterialDescription)
	// The same request again, while pending.
	w = request("Merchandiser", map[string]any{"category": "zipper", "type": "nylon", "construction": "#5 coil"}, http.StatusConflict)
	require.Contains(t, w.Body.String(), "already_requested")

	// It is on the SAP team's list, filterable by kind.
	var list []models.MaterialRequest
	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodGet,
		"/material-requests?kind="+models.MaterialRequestKindTrimCategory, nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 1)

	// Approving needs sap:request.decide, and may correct the spelling.
	approvePath := fmt.Sprintf("/material-requests/%d/approve", req.ID)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, approvePath, map[string]any{}), http.StatusForbidden)
	w = sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost, approvePath,
		map[string]any{"construction": "#5 Coil Zipper"}), http.StatusOK)
	var approved models.MaterialRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &approved))
	require.Equal(t, models.MaterialRequestApproved, approved.Status)
	require.NotNil(t, approved.MasterListID)
	require.Nil(t, approved.SapMaterialID, "no SAP Material Master row")
	require.Equal(t, "#5 Coil Zipper", approved.Construction)

	// Add Stitching Trim now gets it from the master list.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list?section=trim", nil), http.StatusOK)
	var rows []models.MaterialMasterList
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 2)
	var found bool
	for _, r := range rows {
		if r.Category == "Zipper" {
			found = true
			require.Equal(t, "Nylon", r.Type)
			require.Equal(t, "#5 Coil Zipper", r.Construction)
		}
	}
	require.True(t, found)

	var count int64
	require.NoError(t, config.DB.Model(&models.SapMaterial{}).Count(&count).Error)
	require.Zero(t, count)

	// Value Addition asks for its own section; other sections are refused.
	request("Merchandiser", map[string]any{"category": "Applique", "section": "fabric"}, http.StatusBadRequest)
	w = request("Merchandiser", map[string]any{"category": "Applique", "type": "Felt", "section": "mis"}, http.StatusCreated)
	var vaReq models.MaterialRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &vaReq))
	require.Equal(t, "mis", vaReq.Section)
	sapDo(t, router, authedRequest(issuer, 7, "ACC_SAP", http.MethodPost,
		fmt.Sprintf("/material-requests/%d/approve", vaReq.ID), map[string]any{}), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list?section=mis", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, "Applique", rows[0].Category)
	require.Equal(t, "Felt", rows[0].Type)
}

func TestSap_MaterialListPreviewDoesNotWrite(t *testing.T) {
	router, issuer := setupSapRouter(t)
	sheet := [][]any{{"Material Code", "Section", "Category"}, {"NEW", "trim", "Button"}, {"new", "trim", "Button"}}
	path := "/sap/material-master-list/upload?preview=true"
	sapDo(t, router, uploadRequest(t, issuer, "Merchandiser", path, "list.xlsx", sheet), http.StatusForbidden)
	w := sapDo(t, router, uploadRequest(t, issuer, "ACC_SAP", path, "list.xlsx", sheet), http.StatusOK)
	require.Contains(t, w.Body.String(), `"eligible":1`)
	require.Contains(t, w.Body.String(), `"duplicateCount":1`)
	var count int64
	require.NoError(t, config.DB.Model(&models.MaterialMasterList{}).Count(&count).Error)
	require.Zero(t, count)
}
