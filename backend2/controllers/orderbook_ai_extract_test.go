package controllers_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/authn"
	"backend2/models"
)

// TestOrderBook_AiExtractedStamp covers the New Order form's Auto Extract
// marker (models.OrderBook.AiExtracted): who ran it is stamped from the
// logged-in caller, never the request body; a save without Auto Extract
// leaves the order unmarked; and once marked it can't be cleared.
func TestOrderBook_AiExtractedStamp(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)

	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	send := func(userID uint, name, method, path string, body map[string]any, want int) models.OrderBook {
		t.Helper()
		token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Name: name, Role: "Merchandiser"})
		b, _ := json.Marshal(body)
		req := httptest.NewRequest(method, path, bytes.NewReader(b))
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		require.Equal(t, want, w.Code, w.Body.String())
		var out models.OrderBook
		if want < 300 {
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		}
		return out
	}
	pathOf := func(o models.OrderBook) string {
		return "/api/orderbook/" + strconv.FormatUint(uint64(o.ID), 10)
	}

	// Created from Auto Extract: the creator is stamped, whatever the body
	// claims about who ran it, and the upload time the form sent is kept.
	uploadedAt := time.Now().Add(-10 * time.Minute).UTC().Truncate(time.Second)
	extracted := send(7, "Rahim", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-AI-1", "smv": 18.0, "fob": 10.0, "cm": 2.0,
		"aiExtracted":       true,
		"aiExtractedAt":     uploadedAt,
		"aiExtractedById":   999,
		"aiExtractedByName": "Someone Else",
	}, http.StatusCreated)
	require.True(t, extracted.AiExtracted)
	require.Equal(t, uint(7), extracted.AiExtractedByID)
	require.Equal(t, "Rahim", extracted.AiExtractedByName)
	require.NotNil(t, extracted.AiExtractedAt)
	require.True(t, uploadedAt.Equal(*extracted.AiExtractedAt), "upload time must be kept")

	// The upload time can't be rewritten once stamped.
	rewritten := send(7, "Rahim", http.MethodPatch, pathOf(extracted), map[string]any{
		"aiExtracted": true, "aiExtractedAt": time.Now().UTC(),
	}, http.StatusOK)
	require.True(t, uploadedAt.Equal(*rewritten.AiExtractedAt))

	// An implausible upload time (in the future) falls back to the save time.
	before := time.Now()
	future := send(7, "Rahim", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-AI-2", "smv": 18.0, "fob": 10.0, "cm": 2.0,
		"aiExtracted": true, "aiExtractedAt": time.Now().Add(48 * time.Hour).UTC(),
	}, http.StatusCreated)
	require.NotNil(t, future.AiExtractedAt)
	require.WithinDuration(t, before, *future.AiExtractedAt, time.Minute)

	// A later save (the caller's name has changed since), even one sending aiExtracted false,
	// keeps the original marker and user.
	edited := send(7, "Rahim Uddin", http.MethodPatch, pathOf(extracted), map[string]any{
		"factory": "Factory B", "aiExtracted": false,
	}, http.StatusOK)
	require.True(t, edited.AiExtracted)
	require.Equal(t, uint(7), edited.AiExtractedByID)
	require.Equal(t, "Rahim", edited.AiExtractedByName)
	require.True(t, uploadedAt.Equal(*edited.AiExtractedAt))

	// Who ran it is read-only.
	send(7, "Rahim", http.MethodPatch, pathOf(extracted), map[string]any{
		"aiExtractedByName": "Someone Else",
	}, http.StatusBadRequest)

	// An order entered by hand stays unmarked.
	manual := send(7, "Rahim", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-MANUAL", "smv": 18.0, "fob": 10.0, "cm": 2.0,
	}, http.StatusCreated)
	require.False(t, manual.AiExtracted)
	require.Zero(t, manual.AiExtractedByID)
	require.Empty(t, manual.AiExtractedByName)
	require.Nil(t, manual.AiExtractedAt)

	// A draft saved by hand and later filled by Auto Extract is stamped
	// with the caller of that save (shown by the changed name).
	later := send(7, "Rahim Uddin", http.MethodPatch, pathOf(manual), map[string]any{
		"aiExtracted": true,
	}, http.StatusOK)
	require.True(t, later.AiExtracted)
	require.Equal(t, uint(7), later.AiExtractedByID)
	require.Equal(t, "Rahim Uddin", later.AiExtractedByName)

	var stored models.OrderBook
	require.NoError(t, db.First(&stored, manual.ID).Error)
	require.True(t, stored.AiExtracted)
	require.Equal(t, "Rahim Uddin", stored.AiExtractedByName)
}
