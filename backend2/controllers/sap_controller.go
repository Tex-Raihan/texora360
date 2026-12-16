package controllers

import (
	"errors"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/xuri/excelize/v2"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/sap"
	"backend2/models"
)

// sap_controller.go is the SAP team's part of the app, brought over from
// the old backend's texora_accsap app (backend/controllers/sap_controller.go
// and the generic /material_request routes): importing SAP's Bill of
// Materials and Material Master Excel exports, browsing and deleting that
// data, and approving material requests into the Material Master.
//
// SAP data is company-wide reference data: any staff token reads all of it
// (no group scoping, unlike Buyer/Supplier); writes need the sap:* keys
// (routes.go).

var (
	sapBomResource          = dbmodel.ResourceName[models.SapBom]()
	sapMaterialResource     = dbmodel.ResourceName[models.SapMaterial]()
	materialRequestResource = dbmodel.ResourceName[models.MaterialRequest]()
)

const (
	sapDefaultPageSize = 50
	sapMaxPageSize     = 100
)

func sapActor(claims *authn.Claims, c *gin.Context) sap.Actor {
	return sap.Actor{UserID: claims.UserID, Name: claims.Name, Role: claims.Role, GroupID: buyerOwnerGroup(c, claims)}
}

// sapPaging reads ?page (from 1) and ?pageSize (default 50, at most 100).
func sapPaging(c *gin.Context) (page, pageSize int, ok bool) {
	page, pageSize = 1, sapDefaultPageSize
	if raw := c.Query("page"); raw != "" {
		v, err := strconv.Atoi(raw)
		if err != nil || v < 1 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_page", "page must be a positive integer")
			return 0, 0, false
		}
		page = v
	}
	if raw := c.Query("pageSize"); raw != "" {
		v, err := strconv.Atoi(raw)
		if err != nil || v < 1 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_page_size", "pageSize must be a positive integer")
			return 0, 0, false
		}
		pageSize = min(v, sapMaxPageSize)
	}
	return page, pageSize, true
}

// likeAny narrows query to rows where any of columns contains search,
// ignoring case (LOWER on both sides works on Postgres and SQLite alike).
func likeAny(query *gorm.DB, search string, columns ...string) *gorm.DB {
	search = strings.ToLower(strings.TrimSpace(search))
	if search == "" {
		return query
	}
	pattern := "%" + search + "%"
	clauses := make([]string, len(columns))
	args := make([]any, len(columns))
	for i, col := range columns {
		clauses[i] = "LOWER(" + col + ") LIKE ?"
		args[i] = pattern
	}
	return query.Where("("+strings.Join(clauses, " OR ")+")", args...)
}

// listSap answers one page of model's rows, newest first, searched across
// searchColumns.
func listSap[T any](c *gin.Context, searchColumns ...string) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	query := likeAny(config.DB.Model(new(T)), c.Query("search"), searchColumns...)
	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	items := []T{}
	if err := query.Order("id DESC").Offset((page - 1) * pageSize).Limit(pageSize).Find(&items).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[T]{Items: items, Page: page, PageSize: pageSize, TotalCount: total})
}

// GetSapBom handles GET /api/v0.1/sap/bom?page=&pageSize=&search= — the
// Bill of Materials, searched by material, plant and component.
func GetSapBom(c *gin.Context) {
	listSap[models.SapBom](c, "fg_sfg_material", "plant", "component")
}

// GetSapMaterials handles GET /api/v0.1/sap/materials?page=&pageSize=&search=
// — the Material Master, searched by code, description and plant.
func GetSapMaterials(c *gin.Context) {
	listSap[models.SapMaterial](c, "material", "material_description", "plant")
}

// GetSapMaterialByCode handles GET /api/v0.1/sap/materials/by-code/:material.
func GetSapMaterialByCode(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	var material models.SapMaterial
	if err := config.DB.Where("material = ?", strings.TrimSpace(c.Param("material"))).
		Order("id ASC").First(&material).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, material)
}

// importSap reads the multipart "file" upload and runs importer on it.
func importSap(c *gin.Context, kind string, importer func(*gorm.DB, [][]string, sap.Actor) (sap.Result, error)) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, sap.MaxUploadBytes+1<<20)
	header, err := c.FormFile("file")
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "attach the Excel file as form field \"file\" (at most 10 MB)")
		return
	}
	if header.Size > sap.MaxUploadBytes {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "the file is larger than 10 MB")
		return
	}
	if !strings.HasSuffix(strings.ToLower(header.Filename), ".xlsx") {
		httpx.Fail(c, http.StatusBadRequest, "invalid_file_type", "upload an .xlsx file (save older .xls files as .xlsx first)")
		return
	}
	file, err := header.Open()
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_file", "could not read the uploaded file")
		return
	}
	defer file.Close()

	rows, err := sap.ReadRows(file)
	if err == nil {
		var result sap.Result
		result, err = importer(config.DB.WithContext(c.Request.Context()), rows, sapActor(claims, c))
		if err == nil {
			if c.Query("preview") != "true" {
				publishResourceChange("sap", 0, 0, "import", gin.H{"kind": kind, "result": result})
			}
			c.JSON(http.StatusOK, result)
			return
		}
	}
	if fe, ok := sap.AsFileError(err); ok {
		httpx.Fail(c, http.StatusBadRequest, "invalid_sheet", fe.Message)
		return
	}
	writeServiceError(c, err)
}

// UploadSapBom handles POST /api/v0.1/sap/bom/upload (multipart "file").
func UploadSapBom(c *gin.Context) { importSap(c, "bom", sap.ImportBom) }

// UploadSapMaterials handles POST /api/v0.1/sap/materials/upload
// (multipart "file").
func UploadSapMaterials(c *gin.Context) { importSap(c, "materials", sap.ImportMaterials) }

// deleteSapRow soft-deletes one row of T and logs it.
func deleteSapRow[T any](c *gin.Context, resource string) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	row := new(T)
	if err := config.DB.First(row, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	before := activity.Snapshot(row)
	if err := config.DB.Delete(new(T), id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("sap", id, 0, "delete", gin.H{"resource": resource})
	logRequestActivity(c, activityEntry{
		EntityType: resource, EntityID: id, Action: activity.ActionDelete, BeforeJSON: before,
	})
	c.Status(http.StatusNoContent)
}

// DeleteSapBom handles DELETE /api/v0.1/sap/bom/:id.
func DeleteSapBom(c *gin.Context) { deleteSapRow[models.SapBom](c, sapBomResource) }

// DeleteSapMaterial handles DELETE /api/v0.1/sap/materials/:id.
func DeleteSapMaterial(c *gin.Context) { deleteSapRow[models.SapMaterial](c, sapMaterialResource) }

// ── Material master list (SAP Data's "Material List" tab) ────────────────

var materialMasterListResource = dbmodel.ResourceName[models.MaterialMasterList]()

// materialMasterListFilters are the MM List's column filters: query
// parameter → column. Each may repeat (?category=Button&category=Zipper)
// and keeps the rows whose column is one of the given values. "section"
// takes the stored codes ("trim", "packing", "mis").
var materialMasterListFilters = []struct{ param, column string }{
	{"materialCode", "material_code"},
	{"section", "section"},
	{"group", "group_name"},
	{"category", "category"},
	{"type", "type"},
	{"uom", "uom"},
}

// materialMasterListQuery is the MM List's rows as the page shows them:
// ?search= across code, group, category, type and construction, narrowed
// by the column filters, in the sheet's order (by material code). The list
// and its Excel export both read it, so the export holds what the page
// shows across all its pages.
func materialMasterListQuery(c *gin.Context) *gorm.DB {
	query := likeAny(config.DB.Model(&models.MaterialMasterList{}), c.Query("search"),
		"material_code", "group_name", "category", "type", "construction")
	for _, f := range materialMasterListFilters {
		values := make([]string, 0)
		for _, v := range c.QueryArray(f.param) {
			if v = strings.TrimSpace(v); v != "" {
				values = append(values, v)
			}
		}
		if len(values) > 0 {
			query = query.Where(f.column+" IN ?", values)
		}
	}
	return query
}

// materialMasterListOrder is the MM List's row order: ?sort= one of the
// filter parameters (materialMasterListFilters), ?order=desc to reverse,
// then by material code; the sheet's order (by material code) without one.
func materialMasterListOrder(c *gin.Context) string {
	dir := "ASC"
	if strings.EqualFold(c.Query("order"), "desc") {
		dir = "DESC"
	}
	for _, f := range materialMasterListFilters {
		if f.param == c.Query("sort") {
			return f.column + " " + dir + ", material_code ASC, id ASC"
		}
	}
	return "material_code ASC, id ASC"
}

// GetSapMaterialMasterList handles
// GET /api/v0.1/sap/material-master-list?page=&pageSize=&search= plus the
// column filters (materialMasterListFilters) — the MM List page's material
// master list, paged, in the sheet's order (by material code).
func GetSapMaterialMasterList(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if len(c.QueryArray("supplierCount")) > 0 || c.Query("sort") == "supplierCount" {
		rows, err := filteredMaterialSupplierRows(c)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		total := len(rows)
		start := min((page-1)*pageSize, total)
		end := min(start+pageSize, total)
		c.JSON(http.StatusOK, dbmodel.Page[sapMaterialSupplierRow]{Items: rows[start:end], Page: page, PageSize: pageSize, TotalCount: int64(total)})
		return
	}
	query := materialMasterListQuery(c)
	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	items := []models.MaterialMasterList{}
	if err := query.Order(materialMasterListOrder(c)).Offset((page - 1) * pageSize).Limit(pageSize).
		Find(&items).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	rows, err := materialRowsWithSupplierCounts(c, items)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[sapMaterialSupplierRow]{Items: rows, Page: page, PageSize: pageSize, TotalCount: total})
}

// GetSapMaterialMasterListFilterValues handles
// GET /api/v0.1/sap/material-master-list/filter-values — every distinct,
// non-blank value of each filterable column, sorted, keyed by its filter's
// query parameter: the choices the MM List's column filters offer.
func GetSapMaterialMasterListFilterValues(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	out := make(map[string][]string, len(materialMasterListFilters))
	for _, f := range materialMasterListFilters {
		values := []string{}
		if err := config.DB.Model(&models.MaterialMasterList{}).
			Where(f.column+" IS NOT NULL AND TRIM("+f.column+") <> ''").
			Distinct(f.column).Order(f.column+" ASC").Pluck(f.column, &values).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		out[f.param] = values
	}
	items := []models.MaterialMasterList{}
	if err := config.DB.Find(&items).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	rows, err := materialRowsWithSupplierCounts(c, items)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	counts := map[int]bool{}
	for _, row := range rows {
		counts[row.SupplierCount] = true
	}
	values := make([]int, 0, len(counts))
	for count := range counts {
		values = append(values, count)
	}
	sort.Ints(values)
	out["supplierCount"] = []string{}
	for _, count := range values {
		out["supplierCount"] = append(out["supplierCount"], strconv.Itoa(count))
	}
	c.JSON(http.StatusOK, out)
}

// materialMasterListExportHeaders are the import's column headers
// (sap.ImportMaterialMasterList), so an exported file can be edited and
// uploaded again.
var materialMasterListExportHeaders = []any{
	"Material Code", "Section", "Group", "Category", "Type", "Construction", "UoM", "Merged Codes",
}

// materialMasterListSectionLabel is a stored section as the sheet names it.
func materialMasterListSectionLabel(section string) string {
	switch section {
	case string(models.ItemCategoryTrim):
		return "Stitching Trims"
	case string(models.ItemCategoryPacking):
		return "Finishing & Packing Trims"
	case string(models.ItemCategoryMis):
		return "Value Addition"
	}
	return section
}

// ExportSapMaterialMasterList handles
// GET /api/v0.1/sap/material-master-list/export?search= plus the column
// filters — the MM List page's "Export Current List": every row the page
// shows (all its pages) as an .xlsx in the upload's layout.
func ExportSapMaterialMasterList(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	items, err := filteredMaterialSupplierRows(c)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	f := excelize.NewFile()
	defer f.Close()
	sheet := "MM List"
	if err := f.SetSheetName(f.GetSheetName(0), sheet); err != nil {
		writeServiceError(c, err)
		return
	}
	headers := materialMasterListExportHeaders
	if err := f.SetSheetRow(sheet, "A1", &headers); err != nil {
		writeServiceError(c, err)
		return
	}
	for i, m := range items {
		row := []any{
			m.MaterialCode, materialMasterListSectionLabel(m.Section), m.GroupName, m.Category,
			m.Type, m.Construction, m.Uom, m.MergedCodes,
		}
		cell, _ := excelize.CoordinatesToCellName(1, i+2)
		if err := f.SetSheetRow(sheet, cell, &row); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	_ = f.SetPanes(sheet, &excelize.Panes{Freeze: true, YSplit: 1, TopLeftCell: "A2", ActivePane: "bottomLeft"})

	buf, err := f.WriteToBuffer()
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.Header("Content-Disposition", `attachment; filename="MM_List.xlsx"`)
	c.Data(http.StatusOK, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", buf.Bytes())
}

// UploadSapMaterialMasterList previews or imports new material codes only.
func UploadSapMaterialMasterList(c *gin.Context) {
	if c.Query("preview") == "true" {
		importSap(c, "material_master_list", sap.PreviewMaterialMasterList)
		return
	}
	importSap(c, "material_master_list", sap.ImportMaterialMasterList)
}

// DeleteSapMaterialMasterList handles DELETE /api/v0.1/sap/material-master-list/:id.
func DeleteSapMaterialMasterList(c *gin.Context) {
	deleteSapRow[models.MaterialMasterList](c, materialMasterListResource)
}

// clearSap soft-deletes every row of T. ?confirm=true is required, so a
// stray request can't empty the table.
func clearSap[T any](c *gin.Context, kind string) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	if c.Query("confirm") != "true" {
		httpx.Fail(c, http.StatusBadRequest, "confirm_required", "add ?confirm=true to delete all rows")
		return
	}
	res := config.DB.Where("1 = 1").Delete(new(T))
	if res.Error != nil {
		writeServiceError(c, res.Error)
		return
	}
	publishResourceChange("sap", 0, 0, "clear", gin.H{"kind": kind})
	c.JSON(http.StatusOK, gin.H{"deleted": res.RowsAffected})
}

// ClearSapBom handles DELETE /api/v0.1/sap/bom?confirm=true.
func ClearSapBom(c *gin.Context) { clearSap[models.SapBom](c, "bom") }

// ClearSapMaterials handles DELETE /api/v0.1/sap/materials?confirm=true.
func ClearSapMaterials(c *gin.Context) { clearSap[models.SapMaterial](c, "materials") }

// ── Material requests ────────────────────────────────────────────────────

// GetMaterialRequests handles GET /api/v0.1/material-requests?status=&kind=&search=
// — newest first.
func GetMaterialRequests(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	query := config.DB.Model(&models.MaterialRequest{})
	if status := strings.TrimSpace(c.Query("status")); status != "" {
		query = query.Where("status = ?", status)
	}
	if kind := strings.TrimSpace(c.Query("kind")); kind != "" {
		query = query.Where("kind = ?", kind)
	}
	query = likeAny(query, c.Query("search"), "material", "material_description", "requested_by")
	requests := []models.MaterialRequest{}
	if err := query.Order("id DESC").Find(&requests).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, requests)
}

type materialRequestInput struct {
	Material            string `json:"material"`
	MaterialDescription string `json:"materialDescription"`
	Quantity            int    `json:"quantity"`
	RequestedBy         string `json:"requestedBy"`
	RequestDate         string `json:"requestDate"`
}

// CreateMaterialRequest handles POST /api/v0.1/material-requests — the SAP
// team adds a pending request.
func CreateMaterialRequest(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var in materialRequestInput
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req := models.MaterialRequest{
		Kind:                models.MaterialRequestKindSapMaterial,
		Material:            strings.TrimSpace(in.Material),
		MaterialDescription: strings.TrimSpace(in.MaterialDescription),
		Quantity:            in.Quantity,
		RequestedBy:         strings.TrimSpace(in.RequestedBy),
		RequestDate:         strings.TrimSpace(in.RequestDate),
	}
	createMaterialRequest(c, claims, &req)
}

// createMaterialRequest adds req as a pending request — requested by the
// caller today unless req says otherwise — and answers 201 with it.
func createMaterialRequest(c *gin.Context, claims *authn.Claims, req *models.MaterialRequest) {
	req.Status = models.MaterialRequestPending
	if req.RequestedBy == "" {
		req.RequestedBy = claims.Name
	}
	if req.RequestDate == "" {
		req.RequestDate = time.Now().Format(time.DateOnly)
	}
	req.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	req.Visibility = true
	req.CreatedByName, req.CreatedByRole = claims.Name, claims.Role
	req.UpdatedByName, req.UpdatedByRole = claims.Name, claims.Role
	if err := config.DB.Create(req).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("material_request", req.ID, 0, "create", req)
	logRequestActivity(c, activityEntry{
		EntityType: materialRequestResource, EntityID: req.ID, Action: activity.ActionCreate,
		After: req, OwnerID: req.OUId, OwnerGroupID: req.OUGid, RecordVersion: req.Version,
	})
	c.JSON(http.StatusCreated, req)
}

// trimCategoryInput is a requested Trims Material Master row.
type trimCategoryInput struct {
	Category     string `json:"category"`
	Type         string `json:"type"`
	Construction string `json:"construction"`
}

func (in *trimCategoryInput) trim() {
	in.Category = strings.TrimSpace(in.Category)
	in.Type = strings.TrimSpace(in.Type)
	in.Construction = strings.TrimSpace(in.Construction)
}

// sameTrimRow narrows query (of material_master_list or material_requests)
// to rows with in's Category, Type and Construction, ignoring case.
func sameTrimRow(query *gorm.DB, in trimCategoryInput) *gorm.DB {
	return query.
		Where("LOWER(TRIM(category)) = ?", strings.ToLower(in.Category)).
		Where("LOWER(TRIM(COALESCE(type, ''))) = ?", strings.ToLower(in.Type)).
		Where("LOWER(TRIM(COALESCE(construction, ''))) = ?", strings.ToLower(in.Construction))
}

// trimRequestSections are the material master list sections a category
// can be requested for, with how the messages name them.
var trimRequestSections = map[string]string{
	"trim":    "trims",
	"packing": "finishing & packing trims",
	"mis":     "value addition",
}

// RequestTrimCategory handles POST /api/v0.1/material-requests/trim-category
// {category, type, construction, note, section} — anyone adding a
// Stitching Trim (section "trim", the default) or a Finishing & Packing
// Trim (section "packing") asks the SAP team to add a Category (with Type
// and Construction) to that section of the material master list. 409 when
// the section already has it, or the same request is still pending.
func RequestTrimCategory(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var body struct {
		trimCategoryInput
		Note    string `json:"note"`
		Section string `json:"section"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	in := body.trimCategoryInput
	in.trim()
	if in.Category == "" {
		httpx.Fail(c, http.StatusBadRequest, "category_required", "a category is required")
		return
	}
	section := strings.ToLower(strings.TrimSpace(body.Section))
	if section == "" {
		section = "trim"
	}
	sectionName, ok := trimRequestSections[section]
	if !ok {
		httpx.Fail(c, http.StatusBadRequest, "invalid_section", `section must be "trim", "packing" or "mis"`)
		return
	}
	var existing int64
	if err := sameTrimRow(config.DB.Model(&models.MaterialMasterList{}).Where("section = ?", section), in).
		Count(&existing).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if existing > 0 {
		httpx.Fail(c, http.StatusConflict, "already_in_master_list", "this category is already in the "+sectionName+" master list")
		return
	}
	// Requests made before sections were asked for are trim ones.
	if err := sameTrimRow(config.DB.Model(&models.MaterialRequest{}).
		Where("kind = ? AND status = ?", models.MaterialRequestKindTrimCategory, models.MaterialRequestPending).
		Where("COALESCE(NULLIF(section, ''), 'trim') = ?", section), in).
		Count(&existing).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if existing > 0 {
		httpx.Fail(c, http.StatusConflict, "already_requested", "this category has already been requested and is waiting for the SAP team")
		return
	}
	req := models.MaterialRequest{
		Kind:                models.MaterialRequestKindTrimCategory,
		Section:             section,
		Category:            in.Category,
		Type:                in.Type,
		Construction:        in.Construction,
		Material:            truncate(in.Category, 100),
		MaterialDescription: strings.TrimSpace(body.Note),
	}
	createMaterialRequest(c, claims, &req)
}

// errRequestNotPending: the request was already approved or rejected.
var errRequestNotPending = errors.New("only a pending request can be approved or rejected")

// decideMaterialRequest moves a pending request to status inside a
// transaction (with whatever else apply does there), stamping who decided
// and when. A request that is no longer pending answers 409.
func decideMaterialRequest(c *gin.Context, status string, apply func(tx *gorm.DB, req *models.MaterialRequest) error) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req models.MaterialRequest
	var beforeJSON []byte
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&req, id).Error; err != nil {
			return err
		}
		if req.Status != models.MaterialRequestPending {
			return errRequestNotPending
		}
		beforeJSON = activity.Snapshot(&req)
		if err := apply(tx, &req); err != nil {
			return err
		}
		now := time.Now()
		req.Status = status
		req.DecidedByName = claims.Name
		req.DecidedAt = &now
		req.UpdatedByName, req.UpdatedByRole = claims.Name, claims.Role
		current := req.Version
		req.Version++
		res := tx.Model(&req).Where("version = ? AND status = ?", current, models.MaterialRequestPending).
			Select("status", "decided_by_name", "decided_at", "decision_note", "sap_material_id",
				"category", "type", "construction", "master_list_id",
				"updated_by_name", "updated_by_role", "version", "updated_at").
			Updates(&req)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return errRequestNotPending
		}
		return nil
	})
	if errors.Is(err, errRequestNotPending) {
		httpx.Fail(c, http.StatusConflict, "not_pending", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("material_request", req.ID, 0, "patch", req)
	logRequestActivity(c, activityEntry{
		EntityType: materialRequestResource, EntityID: req.ID, Action: activity.ActionPatch,
		BeforeJSON: beforeJSON, After: &req, ChangedKeys: []string{"status", "decidedAt", "decisionNote"},
		OwnerID: req.OUId, OwnerGroupID: req.OUGid, RecordVersion: req.Version,
	})
	c.JSON(http.StatusOK, req)
}

// ApproveMaterialRequest handles POST /api/v0.1/material-requests/:id/approve.
// In one transaction it adds what the request asks for and marks it
// approved, linked to it:
//
//   - a sap_material request: the body is the Material Master fields for
//     the new material (code defaulting to the request's);
//   - a trim_category request: the body may correct {category, type,
//     construction} (blank keeps the request's), and the row is added to
//     the Trims Material Master, so Add Stitching Trim offers it.
func ApproveMaterialRequest(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var body struct {
		models.SapMaterial
		trimCategoryInput
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	material := body.SapMaterial
	trimRow := body.trimCategoryInput
	trimRow.trim()
	material.BaseModel = models.BaseModel{}
	material.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	material.Visibility = true
	material.CreatedByName, material.CreatedByRole = claims.Name, claims.Role
	material.UpdatedByName, material.UpdatedByRole = claims.Name, claims.Role

	decideMaterialRequest(c, models.MaterialRequestApproved, func(tx *gorm.DB, req *models.MaterialRequest) error {
		if req.Kind == models.MaterialRequestKindTrimCategory {
			return addRequestedTrimRow(tx, c, claims, req, trimRow)
		}
		material.Material = strings.TrimSpace(material.Material)
		if material.Material == "" {
			material.Material = req.Material
		}
		if material.MaterialDescription == "" {
			material.MaterialDescription = req.MaterialDescription
		}
		if material.SapCreatedBy == "" {
			material.SapCreatedBy = claims.Name
		}
		if err := tx.Create(&material).Error; err != nil {
			return err
		}
		req.SapMaterialID = &material.ID
		return nil
	})
}

// addRequestedTrimRow adds a trim_category request's row to the Trims
// Material Master — with the approver's corrections in edit, where given —
// and links the request to it.
func addRequestedTrimRow(tx *gorm.DB, c *gin.Context, claims *authn.Claims, req *models.MaterialRequest, edit trimCategoryInput) error {
	if edit.Category != "" {
		req.Category = edit.Category
	}
	if edit.Type != "" {
		req.Type = edit.Type
	}
	if edit.Construction != "" {
		req.Construction = edit.Construction
	}
	section := req.Section
	if section == "" {
		section = "trim"
	}
	row := models.MaterialMasterList{
		Section:      section,
		Category:     req.Category,
		Type:         req.Type,
		Construction: req.Construction,
	}
	row.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	row.Visibility = true
	row.CreatedByName, row.CreatedByRole = claims.Name, claims.Role
	row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
	if err := tx.Create(&row).Error; err != nil {
		return err
	}
	req.MasterListID = &row.ID
	return nil
}

// RejectMaterialRequest handles POST /api/v0.1/material-requests/:id/reject
// {reason} — the reason is required.
func RejectMaterialRequest(c *gin.Context) {
	var body struct {
		Reason string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&body); err != nil || strings.TrimSpace(body.Reason) == "" {
		httpx.Fail(c, http.StatusBadRequest, "reason_required", "a rejection reason is required")
		return
	}
	decideMaterialRequest(c, models.MaterialRequestRejected, func(_ *gorm.DB, req *models.MaterialRequest) error {
		req.DecisionNote = strings.TrimSpace(body.Reason)
		return nil
	})
}
