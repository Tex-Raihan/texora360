package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/rbac"
	"backend2/models"
)

type fabricDocument struct {
	ID             uint       `json:"id"`
	DocumentName   string     `json:"documentName"`
	FileURL        string     `json:"fileUrl"`
	FileName       string     `json:"fileName"`
	FileSize       int64      `json:"fileSize"`
	UploadedAt     *time.Time `json:"uploadedAt"`
	UploadedByID   uint       `json:"uploadedById"`
	UploadedByName string     `json:"uploadedByName"`
}

type fabricDocuments struct {
	Items    []fabricDocument `json:"items"`
	Editable bool             `json:"editable"`
}

func (env *fabricReviewEnv) docCall(t *testing.T, userID uint, role, method, path string, body any) (int, []byte) {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, method, path, body))
	return w.Code, w.Body.Bytes()
}

func TestFabricReviewDocuments_AddUploadSubmitLock(t *testing.T) {
	env := setupFabricReview(t)
	jersey := env.itemID(t, "F1")
	base := "/fabric-reviews/" + strconv.FormatUint(uint64(jersey), 10) + "/documents"

	// + adds a blank row, then a named one with its file.
	code, body := env.docCall(t, env.admin, "ADMIN", http.MethodPost, base, nil)
	require.Equal(t, http.StatusCreated, code, string(body))
	var blank fabricDocument
	require.NoError(t, json.Unmarshal(body, &blank))
	require.Nil(t, blank.UploadedAt)

	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodPost, base, map[string]any{"documentName": "Marker"})
	require.Equal(t, http.StatusCreated, code, string(body))
	var marker fabricDocument
	require.NoError(t, json.Unmarshal(body, &marker))
	require.Equal(t, "Marker", marker.DocumentName)
	require.Empty(t, marker.FileURL)

	// Upload its file: the date and uploader are stamped.
	docPath := base + "/" + strconv.FormatUint(uint64(marker.ID), 10)
	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodPatch, docPath, map[string]any{
		"fileUrl":  "https://firebasestorage.googleapis.com/v0/b/x/o/uploads%2Fab12.pdf?alt=media",
		"fileName": "ZR2290_V3.pdf", "fileSize": 2 << 20,
	})
	require.Equal(t, http.StatusOK, code, string(body))
	require.NoError(t, json.Unmarshal(body, &marker))
	require.Equal(t, "ZR2290_V3.pdf", marker.FileName)
	require.Equal(t, int64(2<<20), marker.FileSize)
	require.NotNil(t, marker.UploadedAt)
	require.Equal(t, env.admin, marker.UploadedByID)
	require.Equal(t, "Admin", marker.UploadedByName)

	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodPatch, docPath, map[string]any{"fileUrl": "ftp://nope"})
	require.Equal(t, http.StatusBadRequest, code, string(body))

	// A third row, then removed.
	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodPost, base, map[string]any{"documentName": "Thread"})
	require.Equal(t, http.StatusCreated, code, string(body))
	var thread fabricDocument
	require.NoError(t, json.Unmarshal(body, &thread))
	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodDelete, base+"/"+strconv.FormatUint(uint64(thread.ID), 10), nil)
	require.Equal(t, http.StatusNoContent, code, string(body))

	// The details page carries the same card.
	_, d := env.details(t, env.admin, "ADMIN", jersey)
	require.NotNil(t, d)
	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodGet, base, nil)
	require.Equal(t, http.StatusOK, code, string(body))
	var list fabricDocuments
	require.NoError(t, json.Unmarshal(body, &list))
	require.True(t, list.Editable)
	require.Len(t, list.Items, 2)
	require.Equal(t, marker.ID, list.Items[1].ID)

	// Submit: blank rows are dropped and the rest are locked.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ?, approved_date = ?, ceo_approved_at = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, time.Now().Format("2006-01-02"), time.Now().Add(-time.Hour).Format(time.RFC3339), env.hmSheet).Error)
	code, _, sbody := env.submit(t, env.admin, "ADMIN", jersey)
	require.Equal(t, http.StatusOK, code, sbody)

	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodGet, base, nil)
	require.Equal(t, http.StatusOK, code, string(body))
	list = fabricDocuments{}
	require.NoError(t, json.Unmarshal(body, &list))
	require.False(t, list.Editable)
	require.Len(t, list.Items, 1)
	require.Equal(t, "Marker", list.Items[0].DocumentName)

	code, body = env.docCall(t, env.admin, "ADMIN", http.MethodPost, base, map[string]any{"documentName": "Late"})
	require.Equal(t, http.StatusConflict, code, string(body))
	require.Contains(t, string(body), "fabric_review_submitted")
	code, _ = env.docCall(t, env.admin, "ADMIN", http.MethodPatch, docPath, map[string]any{"documentName": "x"})
	require.Equal(t, http.StatusConflict, code)
	code, _ = env.docCall(t, env.admin, "ADMIN", http.MethodDelete, docPath, nil)
	require.Equal(t, http.StatusConflict, code)
}

func TestFabricReviewDocuments_AccessRules(t *testing.T) {
	env := setupFabricReview(t)
	twill := env.itemID(t, "F3") // Zara: not assigned to the CAD user
	base := "/fabric-reviews/" + strconv.FormatUint(uint64(twill), 10) + "/documents"
	code, _ := env.docCall(t, env.cad, rbac.RoleCAD, http.MethodPost, base, map[string]any{"documentName": "Fabric"})
	require.Contains(t, []int{http.StatusNotFound, http.StatusForbidden}, code)

	code, _ = env.docCall(t, env.admin, "ADMIN", http.MethodPatch, base+"/999", map[string]any{"documentName": "x"})
	require.Equal(t, http.StatusNotFound, code)
}
