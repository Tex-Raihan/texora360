package routes_test

import (
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
	"backend2/routes"
)

// Gin reports conflicting routes (a static segment clashing with a
// :param, a duplicate path) only when they are registered, as a panic at
// start-up. This registers every route so such a clash fails here.
func TestRegisterRoutesHasNoConflicts(t *testing.T) {
	gin.SetMode(gin.TestMode)
	router := gin.New()
	require.NotPanics(t, func() { routes.RegisterRoutes(router, testutil.SetupDB(t)) })

	paths := map[string]bool{}
	for _, r := range router.Routes() {
		paths[r.Method+" "+r.Path] = true
	}
	for _, p := range []string{
		"/api/v0.1/suppliers/list", "/api/v0.1/uns-pool/list", "/api/v0.1/item-groups/list",
		"/api/v0.1/bidding-events/list", "/api/v0.1/bid-quotations/complete/list",
		"/api/v0.1/bid-quotations/approved/list", "/api/v0.1/awarded-bids/list", "/api/v0.1/cost-sheets/filtered", "/api/v0.1/bid-quotations/price-approvals/list",
		"/api/v0.1/supplier-portal/bids/waiting/list", "/api/v0.1/supplier-portal/bids/opted-out/list",
		"/api/v0.1/supplier-portal/bids/active/list",
	} {
		for _, suffix := range []string{"", "/values", "/export"} {
			require.True(t, paths["GET "+p+suffix], "GET %s%s is registered", p, suffix)
		}
	}
}
