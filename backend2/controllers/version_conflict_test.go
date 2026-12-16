package controllers_test

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/models"
)

// versionedRequest is authedCostSheetRequest plus the writer's display name
// (the "who changed it" in a conflict) and the If-Match version the client
// loaded (0 = header omitted, like an older client).
func versionedRequest(issuer *authn.TokenIssuer, userID uint, name, role, method, path string, version int, body any) *http.Request {
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Name: name, Role: role})
	b, _ := json.Marshal(body)
	req := httptest.NewRequest(method, path, bytes.NewReader(b))
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	if version > 0 {
		req.Header.Set("If-Match", fmt.Sprint(version))
	}
	return req
}

type conflictBody struct {
	Error struct {
		Code    string `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
	Details struct {
		CurrentVersion int      `json:"currentVersion"`
		YourVersion    int      `json:"yourVersion"`
		Fields         []string `json:"fields"`
		UpdatedBy      string   `json:"updatedBy"`
		Row            *struct {
			Resource string `json:"resource"`
			ID       uint   `json:"id"`
		} `json:"row"`
		Record map[string]any `json:"record"`
	} `json:"details"`
}

func decodeConflict(t *testing.T, w *httptest.ResponseRecorder) conflictBody {
	t.Helper()
	var out conflictBody
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	return out
}

func seedCostSheetRow(t *testing.T) {
	t.Helper()
	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Season = "SS25"
	seed.Order.Status = models.CostSheetStatusDraft
	require.NoError(t, config.DB.Create(&seed).Error)
	require.Equal(t, 1, seed.Version, "a new row must start at version 1")
}

// The two-people scenario from the requirement, end to end over HTTP.
func TestCostSheetPatch_StaleDisjointWriteMerges(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	seedCostSheetRow(t)

	// Alice (loaded v1) changes the buyer -> v2.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 1, map[string]any{"buyer": "Globex"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Empty(t, w.Header().Get("X-Merged-From"))

	// Bob still has v1 and changes the style: no overlap -> merged, v3.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 2, "Bob", "ADMIN", http.MethodPatch, "/cost-sheets/1", 1, map[string]any{"style": "Style-2"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, "1", w.Header().Get("X-Merged-From"))

	var merged struct {
		Buyer   string `json:"buyer"`
		Style   string `json:"style"`
		Version int    `json:"version"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &merged))
	require.Equal(t, "Globex", merged.Buyer, "Alice's change must survive Bob's merge")
	require.Equal(t, "Style-2", merged.Style)
	require.Equal(t, 3, merged.Version)
}

func TestCostSheetPatch_StaleSameFieldConflicts(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	seedCostSheetRow(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 1, map[string]any{"buyer": "Globex"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Bob (v1) also changes the buyer (plus another field): rejected whole.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 2, "Bob", "ADMIN", http.MethodPatch, "/cost-sheets/1", 1,
		map[string]any{"buyer": "Initech", "style": "Style-2"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	c := decodeConflict(t, w)
	require.Equal(t, "version_conflict", c.Error.Code)
	require.Contains(t, c.Error.Message, "Alice already updated")
	require.Equal(t, []string{"buyer"}, c.Details.Fields)
	require.Equal(t, "Alice", c.Details.UpdatedBy)
	require.Equal(t, 2, c.Details.CurrentVersion)
	require.Equal(t, 1, c.Details.YourVersion)
	require.Equal(t, "Globex", c.Details.Record["buyer"], "the 409 carries the latest record for the client to refresh from")
	require.EqualValues(t, 2, c.Details.Record["version"])

	var stored models.CostSheet
	require.NoError(t, config.DB.First(&stored, 1).Error)
	require.Equal(t, "Globex", stored.Buyer)
	require.Equal(t, "Style-1", stored.Style, "a conflicting write must not apply any of its fields")
	require.Equal(t, 2, stored.Version)
}

func TestCostSheetPut_StaleWriteConflictsAndDeleteToo(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	seedCostSheetRow(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 1, map[string]any{"season": "AW25"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 2, "Bob", "ADMIN", http.MethodPut, "/cost-sheets/1", 1,
		map[string]any{"buyer": "Initech", "style": "Style-2", "season": "SS26"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 2, "Bob", "ADMIN", http.MethodDelete, "/cost-sheets/1", 1, nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	var stored models.CostSheet
	require.NoError(t, config.DB.First(&stored, 1).Error, "a stale delete must leave the row in place")

	// With the fresh version the same delete goes through.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 2, "Bob", "ADMIN", http.MethodDelete, "/cost-sheets/1", 2, nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())
}

func TestCostSheetPatch_MalformedIfMatchIs400AndMissingIsLastWriteWins(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	seedCostSheetRow(t)

	req := versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 0, map[string]any{"buyer": "Globex"})
	req.Header.Set("If-Match", "banana")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())

	// A version from the future is a client bug, not a merge.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 9, map[string]any{"buyer": "Globex"}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	// No If-Match: still accepted (older clients), version still advances.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPatch, "/cost-sheets/1", 0, map[string]any{"buyer": "Globex"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var stored models.CostSheet
	require.NoError(t, config.DB.First(&stored, 1).Error)
	require.Equal(t, 2, stored.Version)
}

// Rows of one sheet are versioned on their own: two people editing
// different line items merge, the same line item conflicts.
func TestOrderCostSheetRows_PerRowVersioning(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", map[string]any{
		"items": []map[string]any{
			{"category": "fabric", "itemName": "Twill", "price": 2.5},
			{"category": "trim", "itemName": "Button", "price": 0.01},
		},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var added struct {
		Items []models.Item `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	require.Len(t, added.Items, 2)
	fabric, trim := added.Items[0], added.Items[1]
	require.Equal(t, 1, fabric.Version)

	update := func(name string, item models.Item, version int, price float64) *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, versionedRequest(issuer, 1, name, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7/rows", 0, map[string]any{
			"items": []map[string]any{{"id": item.ID, "version": version, "category": item.Category, "itemName": item.ItemName, "price": price}},
		}))
		return rec
	}

	// Alice edits the fabric (v1 -> v2).
	require.Equal(t, http.StatusOK, update("Alice", fabric, 1, 3.0).Code)
	// Bob (loaded v1 of both) edits the trim: a different row, no conflict.
	require.Equal(t, http.StatusOK, update("Bob", trim, 1, 0.02).Code)

	// Bob also still holds fabric v1: that row changed -> conflict on it.
	w = update("Bob", fabric, 1, 9.9)
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	c := decodeConflict(t, w)
	require.Equal(t, "version_conflict", c.Error.Code)
	require.NotNil(t, c.Details.Row)
	require.Equal(t, "item", c.Details.Row.Resource)
	require.Equal(t, fabric.ID, c.Details.Row.ID)
	require.Equal(t, "Alice", c.Details.UpdatedBy)
	require.NotEmpty(t, c.Details.Record, "the whole sheet comes back so the page can reload")

	var stored models.Item
	require.NoError(t, config.DB.First(&stored, fabric.ID).Error)
	require.Equal(t, 3.0, stored.Price, "the losing write must not have landed")
	require.Equal(t, 2, stored.Version)
}

func TestOrderBookPatch_GenericConflictOverHTTP(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)
	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Alice", "ADMIN", http.MethodPost, "/api/orderbook", 0, map[string]any{
		"buyerId": buyer.ID, "brand": "Denim Co", "styleNum": "STY-001", "factory": "Factory A",
		"planedLine": 4, "fob": 12.5, "smv": 18.2, "cm": 3.1, "department": "Knits",
		"size": []string{"M"}, "colour": []string{"Navy"},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Equal(t, 1, created.Version)
	path := fmt.Sprintf("/api/orderbook/%d", created.ID)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Alice", "ADMIN", http.MethodPatch, path, 1, map[string]any{"factory": "Factory B"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Different field from a stale client: merged.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 8, "Bob", "ADMIN", http.MethodPatch, path, 1, map[string]any{"brand": "Other Co"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, "1", w.Header().Get("X-Merged-From"))

	// Same field from a stale client: conflict.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 8, "Bob", "ADMIN", http.MethodPatch, path, 1, map[string]any{"factory": "Factory C"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	c := decodeConflict(t, w)
	require.Equal(t, []string{"factory"}, c.Details.Fields)
	require.Equal(t, "Alice", c.Details.UpdatedBy)
	require.Equal(t, "Factory B", c.Details.Record["factory"])
}
