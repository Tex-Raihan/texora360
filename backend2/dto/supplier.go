package dto

import (
	"sort"
	"strings"
	"time"

	"backend2/models"
)

// SupplierSummaryDTO is the lightweight row for the Suppliers List page —
// the fields of the frontend's SupplierListItem (lib/models/
// supplier_list_item.dart), never the nested grids or bank/document blocks.
// Status is the raw models.SupplierStatus* value: 31_supplier_add shows as
// "In Review", 32_supplier_active as "Active" and 33_supplier_rejected as
// "Rejected". SupplierType tells staff-added (internal) suppliers apart from
// self-registered (external) ones.
type SupplierSummaryDTO struct {
	ItemCategories    []string   `json:"itemCategories"`
	ItemSubCategories []string   `json:"itemSubCategories"`
	ID                uint       `json:"id"`
	Version           int        `json:"version"`
	SupplierName      string     `json:"supplierName"`
	Email             string     `json:"email"`
	PhoneNumber       string     `json:"phoneNumber"`
	EmployeeCount     int        `json:"employeeCount"`
	Country           string     `json:"country"`
	FactoryType       string     `json:"factoryType"`
	Status            string     `json:"status"`
	SupplierType      string     `json:"supplierType"`
	RejectionReason   string     `json:"rejectionReason"`
	SubmittedAt       *time.Time `json:"submittedAt"`
}

func ToSupplierSummaryDTO(s models.Supplier) SupplierSummaryDTO {
	categories, subs := supplierBusinessLabels(s.BusinessConfigs)
	return SupplierSummaryDTO{
		ItemCategories: categories, ItemSubCategories: subs,
		ID:              s.ID,
		Version:         s.Version,
		SupplierName:    s.SupplierName,
		Email:           s.Email,
		PhoneNumber:     s.PhoneNumber,
		EmployeeCount:   s.EmployeeCount,
		Country:         s.Country,
		FactoryType:     s.FactoryType,
		Status:          s.Status,
		SupplierType:    s.SupplierType,
		RejectionReason: s.RejectionReason,
		SubmittedAt:     s.SubmittedAt,
	}
}

func ToSupplierSummaryDTOs(suppliers []models.Supplier) []SupplierSummaryDTO {
	out := make([]SupplierSummaryDTO, 0, len(suppliers))
	for _, s := range suppliers {
		out = append(out, ToSupplierSummaryDTO(s))
	}
	return out
}

func supplierBusinessLabels(rows []models.SupplierBusinessConfig) ([]string, []string) {
	if rows == nil {
		return nil, nil
	}
	categories, subs := map[string]bool{}, map[string]bool{}
	labels := map[string]string{"fabric": "Fabric", "trim": "Stitching Trims", "packing": "Finishing & Packing Trims", "mis": "Value Addition", "other": "Other Charge"}
	for _, row := range rows {
		category := strings.TrimSpace(row.ItemCategory)
		if label, ok := labels[category]; ok {
			category = label
		}
		if category != "" {
			categories[category] = true
		}
		if sub := strings.TrimSpace(row.ItemSubCategory); sub != "" {
			subs[sub] = true
		}
	}
	a, b := []string{}, []string{}
	for value := range categories {
		a = append(a, value)
	}
	for value := range subs {
		b = append(b, value)
	}
	sort.Strings(a)
	sort.Strings(b)
	return a, b
}
