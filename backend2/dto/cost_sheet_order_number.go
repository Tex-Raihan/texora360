package dto

// CostSheetOrderNumberDTO is one order-book row's OAN, and the cost sheet
// that carries it.
//
// The number belongs to the ORDER: it's G<yy>-<order book id> (see
// controllers.OrderBookOAN), so an order has it from the moment it's
// booked, and the cost sheet row — which isn't created until someone
// saves one — is stamped with that same number when it appears. CostSheetID
// is 0 while no sheet exists yet.
//
// Kept separate from CostSheetListRowDTO/CostSheetSummaryDTO: the former
// is the Cost sheet list page's much wider row, the latter's json tags
// double as the patch.less field allowlist (see PatchCostSheet).
type CostSheetOrderNumberDTO struct {
	OrderBookID uint   `json:"orderBookId"`
	CostSheetID uint   `json:"costSheetId"`
	OrderNo     string `json:"orderNo"`
	// CostSheetStatus is the sheet's status ("" until it's saved) — the
	// Order Book uses it to tell whether its POs can be submitted yet (a PO
	// needs its cost sheet approved).
	CostSheetStatus string `json:"costSheetStatus"`
}
