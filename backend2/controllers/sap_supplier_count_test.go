package controllers_test

import (
	"backend2/config"
	"backend2/models"
	"bytes"
	"encoding/json"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"
	"net/http"
	"testing"
)

func TestSap_MaterialSupplierCounts(t *testing.T) {
	router, issuer := setupSapRouter(t)
	db := config.DB
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "B1", Section: "trim", Category: "Button", Type: "Metal"}).Error)
	require.NoError(t, db.Create(&models.MaterialMasterList{MaterialCode: "Z1", Section: "trim", Category: "Zipper"}).Error)
	supplier := models.Supplier{SupplierName: "Button Supplier"}
	require.NoError(t, db.Create(&supplier).Error)
	for _, cfg := range []models.SupplierBusinessConfig{
		{SupplierID: supplier.ID, ItemCategory: "trim", ItemSubCategory: "Button", ItemType: "Any", ItemName: "Button"},
		{SupplierID: supplier.ID, ItemCategory: "trim", ItemSubCategory: "Button", ItemType: "Metal", ItemName: "Metal Button"},
		{SupplierID: supplier.ID, ItemCategory: "packing", ItemSubCategory: "Zipper", ItemName: "Zipper"},
	} {
		require.NoError(t, db.Create(&cfg).Error)
	}
	other := models.Supplier{SupplierName: "Plastic Supplier"}
	require.NoError(t, db.Create(&other).Error)
	require.NoError(t, db.Create(&models.SupplierBusinessConfig{SupplierID: other.ID, ItemCategory: "trim", ItemSubCategory: "Button", ItemType: "Plastic", ItemName: "Button"}).Error)
	counts := func() []int {
		w := sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodGet, "/sap/material-master-list", nil), http.StatusOK)
		var page struct {
			Items []struct {
				SupplierCount int `json:"supplierCount"`
			} `json:"items"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		require.Len(t, page.Items, 2)
		return []int{page.Items[0].SupplierCount, page.Items[1].SupplierCount}
	}
	require.Equal(t, []int{1, 0}, counts(), "count unique suppliers with matching section/category/type")
	t.Run("built-in filter choices include zero", func(t *testing.T) {
		w := sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodGet, "/sap/material-master-list/filter-values", nil), http.StatusOK)
		var choices map[string][]string
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &choices))
		require.Equal(t, []string{"0", "1"}, choices["supplierCount"])
	})
	for _, tc := range []struct {
		query, code string
		total       int
	}{
		{"supplierCount=0&pageSize=1", "Z1", 1},
		{"supplierCount=0&supplierCount=1&pageSize=1&page=2", "Z1", 2},
		{"sort=supplierCount&order=asc&pageSize=1", "Z1", 2},
		{"sort=supplierCount&order=desc&pageSize=1", "B1", 2},
		{"supplierCount=0&category=Button", "", 0},
		{"supplierCount=999", "", 0},
	} {
		t.Run(tc.query, func(t *testing.T) {
			w := sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodGet, "/sap/material-master-list?"+tc.query, nil), http.StatusOK)
			var page struct {
				Items []struct {
					MaterialCode string `json:"materialCode"`
				} `json:"items"`
				TotalCount int `json:"totalCount"`
			}
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
			require.Equal(t, tc.total, page.TotalCount)
			if tc.code == "" {
				require.Empty(t, page.Items)
			} else {
				require.Len(t, page.Items, 1)
				require.Equal(t, tc.code, page.Items[0].MaterialCode)
			}
		})
	}
	t.Run("export respects count filter", func(t *testing.T) {
		w := sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodGet, "/sap/material-master-list/export?supplierCount=0", nil), http.StatusOK)
		book, err := excelize.OpenReader(bytes.NewReader(w.Body.Bytes()))
		require.NoError(t, err)
		defer book.Close()
		rows, err := book.GetRows("MM List")
		require.NoError(t, err)
		require.Len(t, rows, 2)
		require.Equal(t, "Z1", rows[1][0])
	})
	require.NoError(t, db.Delete(&supplier).Error)
	require.Equal(t, []int{0, 0}, counts(), "deleted suppliers no longer count")
}
