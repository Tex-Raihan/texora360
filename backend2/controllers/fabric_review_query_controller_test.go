package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/rbac"
)

type fabricQuery struct {
	ID             uint   `json:"id"`
	ItemID         uint   `json:"itemId"`
	Title          string `json:"title"`
	Description    string `json:"description"`
	AskedByName    string `json:"askedByName"`
	Answer         string `json:"answer"`
	AnsweredByName string `json:"answeredByName"`
	Answered       bool   `json:"answered"`
	HasUnread      bool   `json:"hasUnread"`
	Confirmed      bool   `json:"confirmed"`
}

type fabricQueryCounts struct {
	QueryTitles         []string `json:"queryTitles"`
	QueryCount          int      `json:"queryCount"`
	OpenQueryCount      int      `json:"openQueryCount"`
	UnreadResponseCount int      `json:"unreadResponseCount"`
}

// do sends one request and decodes a 2xx body into out when given.
func (env *fabricReviewEnv) do(t *testing.T, userID uint, role, method, path string, body, out any) int {
	t.Helper()
	w := httptest.NewRecorder()
	env.router.ServeHTTP(w, authedCostSheetRequest(env.issuer, userID, role, method, path, body))
	if out != nil && w.Code >= 200 && w.Code < 300 {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), out), w.Body.String())
	}
	return w.Code
}

func TestFabricReview_QueryThread(t *testing.T) {
	env := setupFabricReview(t)
	line := env.itemID(t, "F1")
	queries := fmt.Sprintf("/fabric-reviews/%d/queries", line)
	details := fmt.Sprintf("/fabric-reviews/%d", line)

	var counts fabricQueryCounts
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, details, nil, &counts))
	require.Contains(t, counts.QueryTitles, "Cuttable Width (Inch)", "the dropdown lists every field of the fabric popup")
	require.Contains(t, counts.QueryTitles, "GSM BW")
	require.Zero(t, counts.QueryCount)

	// Validation and access.
	require.Equal(t, http.StatusBadRequest, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "", "description": "x"}, nil))
	require.Equal(t, http.StatusBadRequest, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "GSM", "description": "  "}, nil))
	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "GSM", "description": "x"}, nil), "buyer not assigned")
	require.Equal(t, http.StatusNotFound, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost,
		fmt.Sprintf("/fabric-reviews/%d/queries", env.itemID(t, "T1")),
		map[string]any{"title": "GSM", "description": "x"}, nil), "a trim is not a fabric line")

	// CAD raises a query on a field of the card.
	var q fabricQuery
	require.Equal(t, http.StatusCreated, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "Cuttable Width (Inch)", "description": "Width is blank — 58 or 60?"}, &q))
	require.Equal(t, line, q.ItemID)
	require.Equal(t, "Cuttable Width (Inch)", q.Title)
	require.False(t, q.Answered)

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, details, nil, &counts))
	require.Equal(t, 1, counts.QueryCount)
	require.Equal(t, 1, counts.OpenQueryCount)

	// The cost sheet's merchandiser sees and answers it.
	var list struct {
		Items []fabricQuery `json:"items"`
	}
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodGet, queries, nil, &list))
	require.Len(t, list.Items, 1)
	require.Equal(t, http.StatusOK, env.do(t, env.merch, "Merchandiser", http.MethodPost,
		fmt.Sprintf("/item-queries/%d/answer", q.ID), map[string]any{"answer": "60 inch"}, &q))
	require.True(t, q.Answered)
	require.True(t, q.HasUnread)
	require.Equal(t, "60 inch", q.Answer)

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, details, nil, &counts))
	require.Zero(t, counts.OpenQueryCount)
	require.Equal(t, 1, counts.UnreadResponseCount, "the blue dot")

	// The asker reads it, then raises another query with a title of their own.
	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost,
		fmt.Sprintf("/item-queries/%d/read", q.ID), nil, &q))
	require.False(t, q.HasUnread)
	var q2 fabricQuery
	require.Equal(t, http.StatusCreated, env.do(t, env.cad, rbac.RoleCAD, http.MethodPost, queries,
		map[string]any{"title": "Material Type", "description": "Is this 100% polyester?"}, &q2))

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, queries, nil, &list))
	require.Len(t, list.Items, 2)
	require.Equal(t, q.ID, list.Items[0].ID, "oldest first")
	require.Equal(t, "Material Type", list.Items[1].Title)

	require.Equal(t, http.StatusOK, env.do(t, env.cad, rbac.RoleCAD, http.MethodGet, details, nil, &counts))
	require.Equal(t, 2, counts.QueryCount)
	require.Equal(t, 1, counts.OpenQueryCount)
	require.Zero(t, counts.UnreadResponseCount)

	require.Equal(t, http.StatusForbidden, env.do(t, env.cad2, rbac.RoleCAD, http.MethodGet, queries, nil, nil))
}
