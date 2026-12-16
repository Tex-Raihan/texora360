package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/models"
)

// Deleting a factory soft-deletes every configuration under it (all years,
// capacity and performance), so none is left on the configuration list.
func TestDeleteFactory_DeletesItsConfigurations(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	router.DELETE("/factories/:id", controllers.DeleteFactory)
	router.POST("/factories/:id/configuration/:year", controllers.CreateFactoryConfiguration)

	deleted := seedFactory(t, "Acme Garments")
	kept := seedFactory(t, "Other Garments")
	for _, path := range []string{
		"/factories/" + itoa(deleted) + "/configuration/2025",
		"/factories/" + itoa(deleted) + "/configuration/2026",
		"/factories/" + itoa(kept) + "/configuration/2026",
	} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodPost, path, nil))
		require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	}

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodDelete, "/factories/"+itoa(deleted), nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	var capacity, performance int64
	require.NoError(t, config.DB.Model(&models.MonthlyCapacity{}).Where("factory_id = ?", deleted).Count(&capacity).Error)
	require.NoError(t, config.DB.Model(&models.MonthlyPerformance{}).Where("factory_id = ?", deleted).Count(&performance).Error)
	require.Zero(t, capacity)
	require.Zero(t, performance)

	require.NoError(t, config.DB.Model(&models.MonthlyCapacity{}).Where("factory_id = ?", kept).Count(&capacity).Error)
	require.EqualValues(t, 12, capacity)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodGet, "/factory-configurations", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var list []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 1)
	require.EqualValues(t, kept, list[0]["factoryId"])
}

// A configuration left behind by an already-deleted factory is hidden from
// the list and can still be deleted (no "factory not found").
func TestDeleteFactoryConfiguration_WorksForDeletedFactory(t *testing.T) {
	router, issuer := setupMonthlyRouter(t)
	router.POST("/factories/:id/configuration/:year", controllers.CreateFactoryConfiguration)
	router.DELETE("/factories/:id/configuration/:year", controllers.DeleteFactoryConfiguration)

	factoryID := seedFactory(t, "Acme Garments")
	path := "/factories/" + itoa(factoryID) + "/configuration/2026"
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodPost, path, nil))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	// Old-style factory delete: the factory row only.
	require.NoError(t, config.DB.Delete(&models.Factory{}, factoryID).Error)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodGet, "/factory-configurations", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var list []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Empty(t, list)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedMonthlyRequest(issuer, 1, http.MethodDelete, path, nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	var remaining int64
	require.NoError(t, config.DB.Model(&models.MonthlyCapacity{}).Where("factory_id = ?", factoryID).Count(&remaining).Error)
	require.Zero(t, remaining)
}
