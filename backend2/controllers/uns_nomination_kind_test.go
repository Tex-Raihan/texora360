package controllers_test

import (
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/models"
)

// seedBuyerRow adds an Active buyer master row, for the rows that point
// at it (cost_sheets.buyer_id, the buyer's grids).
func seedBuyerRow(t *testing.T, id uint, name string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO buyers (id, buyer_name, buyer_code, status, version) VALUES (?, ?, ?, ?, 1)`,
		id, name, models.BuyerCodeFor(id), models.BuyerStatusActive).Error)
}

// The USN Pool's Verified / Non-Verified: a nominated line is verified when
// the buyer profile nominates its supplier for its item too, and only a
// non-verified one goes through Verify Request.
func TestUnsPool_NominationKind(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET buyer_id = 1 WHERE id = 1`).Error)
	seedBuyerRow(t, 1, "Acme")
	for id, name := range map[uint]string{11: "Zip Co", 13: "Other Zip"} {
		require.NoError(t, config.DB.Exec(
			`INSERT INTO suppliers (id, supplier_name, status, version) VALUES (?, ?, ?, 1)`,
			id, name, models.SupplierStatusActive).Error)
	}
	require.NoError(t, config.DB.Exec(
		`INSERT INTO buyer_nominated_items (buyer_id, item_category, nominated_supplier_id, supplier_name, version)
		 VALUES (1, 'Woven Fabric', 11, 'Zip Co', 1)`).Error)

	backed := seedSourcedLine(t, 1, "F-1", "Woven Fabric", "Nominated", "Zip Co", false)
	require.NoError(t, config.DB.Exec(`UPDATE items SET extra = '{"fabricCategory":"Woven Fabric"}' WHERE id = ?`, backed).Error)
	typed := seedSourcedLine(t, 1, "F-2", "Woven Fabric", "Nominated", "Other Zip", false)
	require.NoError(t, config.DB.Exec(`UPDATE items SET extra = '{"fabricCategory":"Woven Fabric"}' WHERE id = ?`, typed).Error)
	open := seedSourcedLine(t, 1, "F-3", "Woven Fabric", "Non-Nominated", "", false)

	byID := map[uint]struct {
		Kind, Type string
		IDs        []uint
	}{}
	for _, l := range poolPage(t, router, issuer, "").Items {
		byID[l.ItemID] = struct {
			Kind, Type string
			IDs        []uint
		}{l.NominationKind, l.NominationType, l.NominatedSupplierIDs}
	}
	require.Equal(t, "verified", byID[backed].Kind)
	require.Equal(t, models.NominationSingle, byID[backed].Type)
	require.Equal(t, []uint{11}, byID[backed].IDs)
	require.Equal(t, "non_verified", byID[typed].Kind, "the buyer nominates Zip Co, not Other Zip")
	require.Empty(t, byID[typed].Type)
	require.Equal(t, "non_nominated", byID[open].Kind)

	// A second buyer supplier makes the item multiple, and backs the other line.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO buyer_nominated_items (buyer_id, item_category, nominated_supplier_id, supplier_name, version)
		 VALUES (1, 'Woven Fabric', 13, 'Other Zip', 1)`).Error)
	for _, l := range poolPage(t, router, issuer, "").Items {
		if l.ItemID == typed {
			require.Equal(t, "verified", l.NominationKind)
			require.Equal(t, models.NominationMultiple, l.NominationType)
			require.Equal(t, []uint{11, 13}, l.NominatedSupplierIDs)
		}
	}
	require.NoError(t, config.DB.Exec(`DELETE FROM buyer_nominated_items WHERE nominated_supplier_id = 13`).Error)

	// Verify Request: refused for the verified line, sent for the other.
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/verify-request", backed), nil), http.StatusConflict)
	require.Contains(t, w.Body.String(), "nomination_verified")
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/verify-request", typed), nil), http.StatusOK)
}
