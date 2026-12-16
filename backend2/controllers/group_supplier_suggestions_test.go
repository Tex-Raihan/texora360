package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/models"
)

// Launch Bidding opened from one Item's Groups group has no bid yet, so its
// "System Suggest Suppliers" popup reads GET /item-groups/:id/supplier-suggestions:
// the same lists as a bid's, worked out from the group's USNs, nobody ticked.
func TestItemGroupSupplierSuggestions(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 5, 2, true)
	// A line of an earlier bid for the same item, offered on by supplier 1.
	earlierLine := seedLine(t, 1, "fabric", "F1-CCCC", " 100%  COTTON ", 5, 2, true)

	seedSupplierWith(t, 1, "Repeat Mill", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	seedSupplierWith(t, 2, "Cotton Match", models.SupplierStatusActive, [2]string{"Fabric", "100% cotton"})
	seedSupplierWith(t, 3, "Alpha Nothing", models.SupplierStatusActive)
	seedSupplierWith(t, 4, "Draft Mill", models.SupplierStatusDraft)

	body := map[string]any{"source": "uns_pool", "itemIds": []uint{earlierLine}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusCreated)
	earlier := fmt.Sprintf("/bidding-events/%d", decodeEvent(t, w.Body.Bytes()).ID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, earlier+"/offers",
		map[string]any{"offers": []map[string]any{{"itemId": earlierLine, "supplierId": 1, "offerPrice": 2.5}}}), http.StatusCreated)

	add := func(id uint) groupedResultJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
		var res groupedResultJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
		return res
	}
	group := add(a).Group
	add(b)
	path := fmt.Sprintf("/item-groups/%d/supplier-suggestions", group.ID)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	s := decodeSuggestions(t, w.Body.Bytes())

	// Repeat: the supplier who offered on the same item before.
	require.Equal(t, []uint{1}, suggestedIDs(s.Repeat))
	// All: the approved external suppliers whose configuration covers the
	// group's category (whatever item name), by name; none is invited, there
	// is no bid to invite to. Alpha Nothing deals in nothing: not listed.
	require.EqualValues(t, 2, s.All.TotalCount)
	require.Equal(t, []uint{2, 1}, suggestedIDs(s.All.Items))
	for _, r := range s.All.Items {
		require.True(t, r.MatchesItems, "supplier %d", r.SupplierID)
	}
	for _, r := range append(s.Repeat, s.All.Items...) {
		require.False(t, r.Invited, "supplier %d", r.SupplierID)
	}

	// Search narrows, an unknown group is a 404, bad paging a 400.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?search=repeat", nil), http.StatusOK)
	require.Equal(t, []uint{1}, suggestedIDs(decodeSuggestions(t, w.Body.Bytes()).All.Items))
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?search=alpha", nil), http.StatusOK)
	require.Empty(t, decodeSuggestions(t, w.Body.Bytes()).All.Items)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups/999/supplier-suggestions", nil), http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?page=0", nil), http.StatusBadRequest)
}

// The same popup for one USN picked in the USN Pool (no group, no bid yet):
// GET /uns-pool/:id/supplier-suggestions.
func TestUnsSupplierSuggestions(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	usn := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)

	seedSupplierWith(t, 1, "Cotton Match", models.SupplierStatusActive, [2]string{"Fabric", "100% cotton"})
	seedSupplierWith(t, 2, "Alpha Nothing", models.SupplierStatusActive)
	seedSupplierWith(t, 3, "Draft Mill", models.SupplierStatusDraft)

	path := fmt.Sprintf("/uns-pool/%d/supplier-suggestions", usn)
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	s := decodeSuggestions(t, w.Body.Bytes())

	// The approved external supplier whose configuration covers the USN's
	// category; none is invited, there is no bid to invite to.
	require.EqualValues(t, 1, s.All.TotalCount)
	require.Equal(t, []uint{1}, suggestedIDs(s.All.Items))
	require.True(t, s.All.Items[0].MatchesItems)
	for _, r := range s.All.Items {
		require.False(t, r.Invited, "supplier %d", r.SupplierID)
	}

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?search=cotton", nil), http.StatusOK)
	require.Equal(t, []uint{1}, suggestedIDs(decodeSuggestions(t, w.Body.Bytes()).All.Items))
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?search=alpha", nil), http.StatusOK)
	require.Empty(t, decodeSuggestions(t, w.Body.Bytes()).All.Items)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/uns-pool/999/supplier-suggestions", nil), http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?page=0", nil), http.StatusBadRequest)
}

// #1853e: a nominated line's buyer nominates suppliers for it, so the popup
// lists them first ("nominated") and tags them wherever they appear. A
// nomination only suggests: the others are still listed, to invite as well.
func TestSupplierSuggestions_NominatedFirst(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	multi := seedLine(t, 1, "trim", "T1-AAAA", "Button", 100, 0.1, true)
	legacy := seedLine(t, 1, "trim", "T1-BBBB", "Zipper", 100, 0.1, true)
	open := seedLine(t, 1, "trim", "T1-CCCC", "Label", 100, 0.1, true)
	// A multiple nomination keeps its candidates; a line saved before they
	// were kept names its supplier only as the Develop Supplier.
	require.NoError(t, config.DB.Exec(`UPDATE items SET source = 'Nominated', extra = ? WHERE id = ?`,
		`{"nominationType":"multiple","nominatedSupplierIds":[1,3,4,5]}`, multi).Error)
	require.NoError(t, config.DB.Exec(`UPDATE items SET source = 'Nominated', develop_supplier = ' zip CO ' WHERE id = ?`, legacy).Error)
	require.NoError(t, config.DB.Exec(`UPDATE items SET source = 'Nominated', develop_supplier = 'Zip Co' WHERE id = ?`, open).Error)

	seedSupplierWith(t, 1, "Zed Buttons", models.SupplierStatusActive, [2]string{"trim", "Button"})
	seedSupplierWith(t, 2, "Alpha Trims", models.SupplierStatusActive, [2]string{"trim", "Label"})
	seedSupplierWith(t, 3, "Button Co", models.SupplierStatusActive, [2]string{"trim", "Snap"})
	// Nominated but not approved, or dealing in nothing of the lines': not listed.
	seedSupplierWith(t, 4, "Draft Buttons", models.SupplierStatusDraft, [2]string{"trim", "Button"})
	seedSupplierWith(t, 5, "Fabric Only", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	seedSupplierWith(t, 6, "Zip Co", models.SupplierStatusActive, [2]string{"trim", "Zipper"})

	path := fmt.Sprintf("/uns-pool/%d/supplier-suggestions", multi)
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	s := decodeSuggestions(t, w.Body.Bytes())
	require.Equal(t, []uint{3, 1}, suggestedIDs(s.Nominated))
	for _, r := range s.Nominated {
		require.True(t, r.Nominated, "supplier %d", r.SupplierID)
	}
	// All still lists every supplier in the category, the nominated ones tagged.
	require.Equal(t, []uint{2, 3, 1, 6}, suggestedIDs(s.All.Items))
	for _, r := range s.All.Items {
		require.Equal(t, r.SupplierID == 1 || r.SupplierID == 3, r.Nominated, "supplier %d", r.SupplierID)
	}
	// Search narrows the nominated too.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?search=zed", nil), http.StatusOK)
	require.Equal(t, []uint{1}, suggestedIDs(decodeSuggestions(t, w.Body.Bytes()).Nominated))

	// The older line: its Develop Supplier, matched by name.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/uns-pool/%d/supplier-suggestions", legacy), nil), http.StatusOK)
	require.Equal(t, []uint{6}, suggestedIDs(decodeSuggestions(t, w.Body.Bytes()).Nominated))

	// A non-nominated line: nobody nominated, an empty list (not null).
	require.NoError(t, config.DB.Exec(`UPDATE items SET source = 'Non-Nominated' WHERE id = ?`, open).Error)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/uns-pool/%d/supplier-suggestions", open), nil), http.StatusOK)
	require.Contains(t, w.Body.String(), `"nominated":[]`)
}
