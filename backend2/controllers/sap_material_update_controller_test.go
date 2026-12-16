package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"backend2/config"
	"backend2/models"
	"github.com/stretchr/testify/require"
)

func TestSapMaterialUpdate(t *testing.T) {
	router, issuer := setupSapRouter(t)
	row := models.MaterialMasterList{MaterialCode: "OLD", Section: "trim", Category: "Button", Type: "Metal", MergedCodes: "OTHER"}
	require.NoError(t, config.DB.Create(&row).Error)
	path := fmt.Sprintf("/sap/material-master-list/%d", row.ID)
	raw := `{"materialCode":" NEW ","section":"packing","category":" Label ","type":"","mergedCodes":"","id":999}`
	var body map[string]any
	require.NoError(t, json.Unmarshal([]byte(raw), &body))
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPut, path, body), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodPut, path, body), http.StatusOK)
	var saved models.MaterialMasterList
	require.NoError(t, config.DB.First(&saved, row.ID).Error)
	require.Equal(t, "NEW", saved.MaterialCode)
	require.Equal(t, "Label", saved.Category)
	require.Equal(t, "packing", saved.Section)
	require.Empty(t, saved.Type)
	require.Empty(t, saved.MergedCodes)
	sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodPut, path, map[string]any{"category": ""}), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodPut, "/sap/material-master-list/999999", body), http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 9, "ACC_SAP", http.MethodPut, "/sap/material-master-list/bad", body), http.StatusBadRequest)
}
