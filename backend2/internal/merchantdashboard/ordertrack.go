package merchantdashboard

import (
	"gorm.io/gorm"

	"backend2/internal/sourcing"
)

// CostingStep is the Order Track "Costing Submitted" step: where the
// order's cost sheet is in its approval chain.
type CostingStep struct {
	State       string `json:"state"`
	Stage       string `json:"stage"`
	StageLabel  string `json:"stageLabel"`
	Status      string `json:"status"`
	SentBackBy  string `json:"sentBackBy,omitempty"`
	SubmittedAt string `json:"submittedAt"`
	ApprovedAt  string `json:"approvedAt"`
}

// PriceStep is the Order Track "Price Approval" step: the price status of
// every USN of the order's (CEO-approved) cost sheet.
type PriceStep struct {
	State          string `json:"state"`
	TotalUsn       int    `json:"totalUsn"`
	Approved       int    `json:"approved"`
	WaitingCeo     int    `json:"waitingCeo"`
	WaitingAudit   int    `json:"waitingAudit"`
	WaitingBidding int    `json:"waitingBidding"`
}

// TrackRow is one order of the Order Track List. Only the Costing and
// Price Approval steps are tracked here; the list's later steps (PI,
// Supplier PO, ...) have no backend yet.
type TrackRow struct {
	OrderBookID   uint        `json:"orderBookId"`
	OrderNo       string      `json:"orderNo"`
	StyleNum      string      `json:"styleNum"`
	BuyerName     string      `json:"buyerName"`
	CostSheetID   *uint       `json:"costSheetId"`
	Costing       CostingStep `json:"costing"`
	PriceApproval PriceStep   `json:"priceApproval"`
}

// TrackSection is the Order Track List: the booked orders counted, and the
// newest of them.
type TrackSection struct {
	Total int64      `json:"total"`
	Items []TrackRow `json:"items"`
}

// priceCountsBySheet counts the USN lines of sheets per price status.
func priceCountsBySheet(db *gorm.DB, sheets []uint) (map[uint]map[string]int, error) {
	out := map[uint]map[string]int{}
	if len(sheets) == 0 {
		return out, nil
	}
	expr := priceStatusSQL("i.sourcing_status")
	var rows []struct {
		CostSheetID uint
		Status      string
		N           int
	}
	if err := sourcing.USNLines(db).Where("cs.id IN ?", sheets).
		Select("i.cost_sheet_id, " + expr + " AS status, COUNT(*) AS n").
		Group("i.cost_sheet_id, " + expr).
		Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		if out[r.CostSheetID] == nil {
			out[r.CostSheetID] = map[string]int{}
		}
		out[r.CostSheetID][r.Status] += r.N
	}
	return out, nil
}

// priceStep is the Price Approval step of a sheet at stage with counts.
func priceStep(stage string, counts map[string]int) PriceStep {
	p := PriceStep{
		Approved:       counts[PriceApproved],
		WaitingCeo:     counts[PriceWaitingCeo],
		WaitingAudit:   counts[PriceWaitingAudit],
		WaitingBidding: counts[PriceWaitingBidding],
	}
	p.TotalUsn = p.Approved + p.WaitingCeo + p.WaitingAudit + p.WaitingBidding
	p.State = PriceTrackState(stage == StageApproved, p.TotalUsn, p.Approved)
	return p
}

// trackRows is heads' Costing and Price Approval steps.
func trackRows(db *gorm.DB, heads []orderHead) ([]TrackRow, error) {
	out := make([]TrackRow, 0, len(heads))
	sheets := []uint{}
	for _, o := range heads {
		if o.CsID != nil {
			sheets = append(sheets, *o.CsID)
		}
	}
	counts, err := priceCountsBySheet(db, sheets)
	if err != nil {
		return nil, err
	}
	for _, o := range heads {
		row := TrackRow{
			OrderBookID: o.ID, OrderNo: o.orderNumber(), StyleNum: o.StyleNum,
			BuyerName: deref(o.BuyerName), CostSheetID: o.CsID,
		}
		stage := ""
		var sheetCounts map[string]int
		if o.CsID != nil {
			var by string
			status := deref(o.CsStatus)
			stage, by = CostSheetStage(status)
			row.Costing = CostingStep{
				Stage: stage, StageLabel: StageLabel(stage), Status: status, SentBackBy: by,
				SubmittedAt: deref(o.CsSubmitdate), ApprovedAt: deref(o.CsApprovedDate),
			}
			sheetCounts = counts[*o.CsID]
		}
		row.Costing.State = CostingTrackState(stage, o.CsID != nil)
		row.PriceApproval = priceStep(stage, sheetCounts)
		out = append(out, row)
	}
	return out, nil
}
