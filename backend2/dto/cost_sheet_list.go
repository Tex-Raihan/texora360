package dto

import (
	"time"

	"backend2/models"
)

// CostSheetListRowDTO is one row of the Cost sheet list page
// (GET /cost-sheets/list). Kept separate from CostSheetSummaryDTO, whose
// json tags double as the patch.less field allowlist (see PatchCostSheet).
type CostSheetListRowDTO struct {
	ID          uint    `json:"id"`
	OrderNo     string  `json:"orderNo"`
	OrderBookID *uint   `json:"orderBookId"`
	BuyerID     *uint   `json:"buyerId"`
	Buyer       string  `json:"buyer"`
	Brand       string  `json:"brand"`
	Department  string  `json:"department"`
	Factory     string  `json:"factory"`
	Smv         float64 `json:"smv"`
	Epm         float64 `json:"epm"`
	Style       string  `json:"style"`
	StyleImage  string  `json:"styleImage"`
	Qty         int     `json:"qty"`
	Cm          float64 `json:"cm"`
	Fob         float64 `json:"fob"`
	// FobCurrency/CmCurrency come from the order (attached by the list
	// controller), so the page can show the right symbol.
	FobCurrency     string    `json:"fobCurrency"`
	CmCurrency      string    `json:"cmCurrency"`
	McEarningPerDay float64   `json:"mcEarningPerDay"`
	CreatedAt       time.Time `json:"createdAt"`
	Shipment        string    `json:"shipment"`
	Submitdate      string    `json:"submitdate"`
	CeoSubmittedAt  string    `json:"ceoSubmittedAt"`
	ApprovedDate    string    `json:"approvedDate"`
	Status          string    `json:"status"`
	// Phases: which Phase-wise Costing phases (1-4) have data — see
	// models.CostSheet.PhasesWithData. Drives the list's phase filter.
	Phases []int `json:"phases"`
	// RevisionsWithAudit is how many of this sheet's Revision Log rows are
	// waiting on Audit (models.RevisionStatusSubmitted). An approved sheet
	// sits on nobody's review list, so this is what puts it back on
	// Audit's — attached by the list controller, not read off the sheet.
	RevisionsWithAudit int `json:"revisionsWithAudit"`
	// RevisionsWithCeo is the same count for the Revision Log's
	// "Update Order Information" rows that have reached the CEO's check
	// (models.RevisionOrderWithCeo). Those rows are checked twice, so an
	// approved sheet can be back on the CEO's list as well as Audit's —
	// the Audit count above includes them while they are at that stage.
	RevisionsWithCeo int `json:"revisionsWithCeo"`
	// RevisionCeoSince is when the longest-waiting of those CEO revisions
	// reached the CEO (RFC3339, "" when none): Due Since for a sheet that is
	// listed only because of a revision.
	RevisionCeoSince string `json:"revisionCeoSince"`
}

func ToCostSheetListRowDTO(p models.CostSheet) CostSheetListRowDTO {
	f := p.Financials.Data()
	return CostSheetListRowDTO{
		ID:              p.ID,
		OrderNo:         p.OrderNo,
		OrderBookID:     p.OrderBookID,
		BuyerID:         p.BuyerID,
		Buyer:           p.Buyer,
		Smv:             p.SMV,
		Style:           p.Style,
		Qty:             p.Qty,
		Cm:              f.Cm,
		Fob:             f.Fob,
		McEarningPerDay: f.McEarningPerDay,
		CreatedAt:       p.CreatedAt,
		Shipment:        p.Shipment,
		Submitdate:      p.Submitdate,
		CeoSubmittedAt:  p.CeoSubmittedAt,
		ApprovedDate:    p.ApprovedDate,
		Status:          p.Status,
		Phases:          p.PhasesWithData(),
	}
}

func ToCostSheetListRowDTOs(costSheets []models.CostSheet) []CostSheetListRowDTO {
	out := make([]CostSheetListRowDTO, 0, len(costSheets))
	for _, p := range costSheets {
		out = append(out, ToCostSheetListRowDTO(p))
	}
	return out
}
