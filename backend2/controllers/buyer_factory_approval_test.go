package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/controllers"
	"backend2/models"
)

// #1854: GET /buyers/:id/factory-approval tells an order form whether the
// buyer approves the factory picked; it only warns.
func TestBuyer_FactoryApproval(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	r.GET("/buyers/:id/factory-approval", controllers.GetBuyerFactoryApproval)

	body := identityBody("Nordic", "G", "")
	body["approvedFactories"] = []map[string]any{
		{"factory": "Partner Mill"},
		{"factory": "Kids Mill", "brand": "Nordic Kids"},
	}
	buyer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))

	check := func(query string) models.FactoryApproval {
		var out models.FactoryApproval
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
			fmt.Sprintf("/buyers/%d/factory-approval%s", buyer.ID, query), 0, nil), http.StatusOK).Body.Bytes(), &out))
		return out
	}
	require.Equal(t, models.FactoryApprovalApproved, check("?factory=partner%20mill&brand=Nordic%20Men").Status)
	got := check("?factory=Kids%20Mill&brand=Nordic%20Men")
	require.Equal(t, models.FactoryApprovalNotApproved, got.Status)
	require.Equal(t, "Kids Mill is not on the buyer's approved factories for Nordic Men. Approved: Partner Mill.", got.Warning)
	require.Equal(t, models.FactoryApprovalApproved, check("?factory=Kids%20Mill&brand=Nordic%20Kids").Status)
	require.Equal(t, models.FactoryApprovalNone, check("").Status)
	do(t, r, asMerchant(issuer, http.MethodGet, "/buyers/999/factory-approval?factory=F1", 0, nil), http.StatusNotFound)
}
