package controllers

import (
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/listquery"
	"backend2/models"
)

// supplierListSpec is the Suppliers List's server-side filtering (see
// internal/platform/listquery): Excel-style column filters, sort, search,
// paging and export over every supplier the caller may see. Keys match
// dto.SupplierSummaryDTO's JSON fields.
var supplierListSpec = listquery.Spec{
	Columns: []listquery.Column{
		{Key: "supplierName", Expr: "supplier_name", Label: "Supplier Name"},
		{Key: "email", Expr: "email", Label: "Email"},
		{Key: "phoneNumber", Expr: "phone_number", Label: "Phone Number"},
		{Key: "employeeCount", Expr: "employee_count", Type: listquery.Number, Label: "Number of Employees"},
		{Key: "country", Expr: "country", Label: "Country"},
		{Key: "factoryType", Expr: "factory_type", Label: "Factory Type"},
		{Key: "status", Expr: `CASE
			WHEN status = '32_supplier_active' THEN 'Approved'
			WHEN status = '30_supplier_draft' THEN 'Draft'
			WHEN status = '33_supplier_rejected' THEN 'Rejected'
			WHEN status = '34_supplier_sent_for_approval' THEN 'Pending CEO'
			WHEN status = '35_supplier_source_verified' THEN 'Pending Audit'
			WHEN status = '31_supplier_add' AND supplier_type = 'external' THEN 'Pending Source'
			WHEN status = '31_supplier_add' THEN 'Pending Audit'
			ELSE 'Pending'
		END`, Label: "Status"},
		{Key: "supplierType", Expr: "supplier_type", Label: "Supplier Type"},
		{Key: "submittedAt", Expr: "submitted_at", Type: listquery.Date, Label: "Submitted"},
	},
	SearchColumns: []string{"supplier_name", "email", "phone_number", "country", "factory_type", "status"},
	Select: "id, version, supplier_name, email, phone_number, employee_count, country, factory_type, status, " +
		"supplier_type, rejection_reason, submitted_at",
	DefaultOrder: "id ASC",
}

// supplierListBase is every supplier the caller may see
// (scopeVisibleSuppliers), narrowed to ?type=internal|external when given.
// ok is false once it has answered 400/401 itself.
func supplierListBase(c *gin.Context) (base listquery.Base, ok bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	supplierType := c.Query("type")
	if supplierType != "" && supplierType != models.SupplierTypeInternal && supplierType != models.SupplierTypeExternal {
		httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "type must be internal or external")
		return nil, false
	}
	return func() *gorm.DB {
		query := scopeVisibleSuppliers(c, claims, config.DB.Model(&models.Supplier{}))
		if supplierType != "" {
			query = query.Where("supplier_type = ?", supplierType)
		}
		return query
	}, true
}

// GetSupplierList handles GET /api/v0.1/suppliers/list — one page of the
// Suppliers List, filtered on the server over every supplier (listquery
// parameters: page, pageSize, search, sort, order, filters; plus ?type=).
// Answers listquery.Page of dto.SupplierSummaryDTO.
func supplierListRows(c *gin.Context, _ bool) ([]dto.SupplierSummaryDTO, bool) {
	base, ok := supplierListBase(c)
	if !ok {
		return nil, false
	}
	var suppliers []models.Supplier
	if err := base().Preload("BusinessConfigs").Order("id ASC").Find(&suppliers).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "database_error", "Failed to load suppliers")
		return nil, false
	}
	return dto.ToSupplierSummaryDTOs(suppliers), true
}

var supplierRowsSpec = makeSupplierRowsSpec()

func makeSupplierRowsSpec() listquery.RowSpec[dto.SupplierSummaryDTO] {
	getters := map[string]func(dto.SupplierSummaryDTO) any{
		"supplierName":  func(s dto.SupplierSummaryDTO) any { return s.SupplierName },
		"email":         func(s dto.SupplierSummaryDTO) any { return s.Email },
		"phoneNumber":   func(s dto.SupplierSummaryDTO) any { return s.PhoneNumber },
		"employeeCount": func(s dto.SupplierSummaryDTO) any { return s.EmployeeCount },
		"country":       func(s dto.SupplierSummaryDTO) any { return s.Country },
		"factoryType":   func(s dto.SupplierSummaryDTO) any { return s.FactoryType },
		"supplierType":  func(s dto.SupplierSummaryDTO) any { return s.SupplierType },
		"submittedAt":   func(s dto.SupplierSummaryDTO) any { return s.SubmittedAt },
		"status": func(s dto.SupplierSummaryDTO) any {
			switch s.Status {
			case "32_supplier_active":
				return "Approved"
			case "30_supplier_draft":
				return "Draft"
			case "33_supplier_rejected":
				return "Rejected"
			case "34_supplier_sent_for_approval":
				return "Pending CEO"
			case "35_supplier_source_verified":
				return "Pending Audit"
			case models.SupplierStatusAdd:
				if s.SupplierType == models.SupplierTypeExternal {
					return "Pending Source"
				}
				return "Pending Audit"
			}
			return "Pending"
		},
	}
	spec := listquery.RowSpec[dto.SupplierSummaryDTO]{SearchKeys: []string{"supplierName", "email", "phoneNumber", "country", "factoryType", "status", "itemCategories", "itemSubCategories"}}
	for _, col := range supplierListSpec.Columns {
		spec.Columns = append(spec.Columns, listquery.RowColumn[dto.SupplierSummaryDTO]{Key: col.Key, Label: col.Label, Type: col.Type, Get: getters[col.Key]})
	}
	values := func(items []string) []any {
		out := make([]any, len(items))
		for i, item := range items {
			out[i] = item
		}
		return out
	}
	spec.Columns = append(spec.Columns,
		listquery.RowColumn[dto.SupplierSummaryDTO]{Key: "itemCategories", Label: "Item Category", GetValues: func(s dto.SupplierSummaryDTO) []any { return values(s.ItemCategories) }},
		listquery.RowColumn[dto.SupplierSummaryDTO]{Key: "itemSubCategories", Label: "Sub Category", GetValues: func(s dto.SupplierSummaryDTO) []any { return values(s.ItemSubCategories) }},
	)
	return spec
}

var supplierListHandler, supplierValuesHandler, supplierExportHandler = listquery.RowHandlers(supplierRowsSpec, "Supplier List", supplierListRows)

func GetSupplierList(c *gin.Context)       { supplierListHandler(c) }
func GetSupplierListValues(c *gin.Context) { supplierValuesHandler(c) }
func ExportSupplierList(c *gin.Context)    { supplierExportHandler(c) }
