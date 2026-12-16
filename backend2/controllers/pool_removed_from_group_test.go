package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/models"
)

type poolLineJSON struct {
	Usn            string `json:"usn"`
	DueSince       *int   `json:"dueSince"`
	SuggestedGroup *struct {
		Code string `json:"code"`
	} `json:"suggestedGroup"`
}

func poolLines(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) []poolLineJSON {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/uns-pool"+query, nil), http.StatusOK)
	var page struct {
		Items []poolLineJSON `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	return page.Items
}

// Item's Groups' top table asks for removedFromGroup=true: only lines that
// were taken out of a group, each still suggesting the group it left while
// that group exists; and Due Since counts from the cost sheet's approved date.
func TestUnsPool_RemovedFromGroupOnly(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	approved := time.Now().AddDate(0, 0, -5).Format(time.DateOnly)
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET approved_date = ? WHERE id = 1`, approved).Error)

	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 5, 2, true)
	seedLine(t, 1, "fabric", "F1-CCCC", "Denim", 5, 2, true) // never grouped

	add := func(id uint) groupedResultJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
		var res groupedResultJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
		return res
	}
	group := add(a).Group
	add(b)

	// Nothing has been taken out yet: the filtered list is empty, the full
	// pool still has the line that was never grouped.
	require.Empty(t, poolLines(t, router, issuer, "?removedFromGroup=true"))
	require.Len(t, poolLines(t, router, issuer, ""), 1)

	// Taking F1-BBBB out puts it in the filtered list, suggesting its group.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("/item-groups/%d/items/%d", group.ID, b), nil), http.StatusOK)
	removed := poolLines(t, router, issuer, "?removedFromGroup=true")
	require.Len(t, removed, 1)
	require.Equal(t, "F1-BBBB", removed[0].Usn)
	require.NotNil(t, removed[0].SuggestedGroup)
	require.Equal(t, models.ItemGroupCode("fabric", group.ID), removed[0].SuggestedGroup.Code)
	require.NotNil(t, removed[0].DueSince)
	require.Equal(t, 5, *removed[0].DueSince)

	// The never-grouped line is still only in the full pool.
	require.Len(t, poolLines(t, router, issuer, ""), 2)
}
