package merchantdashboard

import (
	"encoding/json"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// CostSheetRow is one row of the Cost Sheet Data section.
type CostSheetRow struct {
	ID          uint   `json:"id"`
	OrderBookID *uint  `json:"orderBookId"`
	OrderNo     string `json:"orderNo"`
	Buyer       string `json:"buyer"`
	Style       string `json:"style"`
	StyleImage  string `json:"styleImage"`
	Factory     string `json:"factory"`
	Qty         int    `json:"qty"`
	// Fob and Cm are per piece, as saved on the sheet (financials).
	Fob         float64 `json:"fob"`
	Cm          float64 `json:"cm"`
	FobCurrency string  `json:"fobCurrency"`
	Smv         float64 `json:"smv"`

	Status     string `json:"status"`
	Stage      string `json:"stage"`
	StageLabel string `json:"stageLabel"`
	// SentBackBy is the role ("ie", "audit", "ceo") that sent the sheet
	// back, and SentBackComment its comment; empty unless Stage is
	// sent_back.
	SentBackBy      string `json:"sentBackBy,omitempty"`
	SentBackComment string `json:"sentBackComment,omitempty"`

	Submitdate     string    `json:"submitdate"`
	CeoSubmittedAt string    `json:"ceoSubmittedAt"`
	ApprovedDate   string    `json:"approvedDate"`
	CreatedAt      time.Time `json:"createdAt"`
	UpdatedAt      time.Time `json:"updatedAt"`
	// DaysSinceUpdate is the whole days since the sheet last changed: how
	// long it has sat where it is.
	DaysSinceUpdate int `json:"daysSinceUpdate"`
}

// CostSheetSection is the Cost Sheet Data section: every scoped sheet
// counted per stage, and the most recently changed ones.
type CostSheetSection struct {
	Counts map[string]int64 `json:"counts"`
	Total  int64            `json:"total"`
	Items  []CostSheetRow   `json:"items"`
}

// costSheets is the scoped, live cost sheets AS cs (with their order AS
// ob), narrowed by f.
func costSheets(db *gorm.DB, s Scope, f Filter) *gorm.DB {
	q := db.Table("cost_sheets AS cs").
		Joins("LEFT JOIN orderbook AS ob ON ob.id = cs.order_book_id AND ob.deleted_at IS NULL").
		Where("cs.deleted_at IS NULL").
		Where("cs.id IN (?)", s.Sheets)
	q = byBuyer(q, "cs.buyer_id", "cs.buyer", f)
	return eq(q, "ob.factory", f.Factory)
}

// costSheetSection counts the scoped sheets per stage and lists the limit
// most recently changed.
func costSheetSection(db *gorm.DB, s Scope, f Filter, limit int, now time.Time) (CostSheetSection, error) {
	out := CostSheetSection{Counts: map[string]int64{}, Items: []CostSheetRow{}}
	for _, stage := range CostSheetStages {
		out.Counts[stage] = 0
	}
	var counts []struct {
		Status string
		N      int64
	}
	if err := costSheets(db, s, f).Select("COALESCE(cs.status, '') AS status, COUNT(*) AS n").
		Group("COALESCE(cs.status, '')").Scan(&counts).Error; err != nil {
		return out, err
	}
	for _, c := range counts {
		stage, _ := CostSheetStage(c.Status)
		out.Counts[stage] += c.N
		out.Total += c.N
	}

	var rows []struct {
		ID                   uint
		OrderBookID          *uint
		OrderNo              string
		Buyer                string
		Style                string
		Factory              *string
		FobCurrency          *string
		Qty                  int
		Smv                  float64
		Financials           []byte
		Status               *string
		IeSendbackCmnt       string
		AuditSendbackCmnt    string
		CeoSendbackCmnt      string
		Submitdate           string
		CeoSubmittedAt       string
		ApprovedDate         string
		CreatedAt            time.Time
		UpdatedAt            time.Time
		StyleImages          []byte
		StyleImageThumbnails []byte
	}
	if err := costSheets(db, s, f).Select(`cs.id, cs.order_book_id, cs.order_no, cs.buyer, cs.style, ob.factory, ob.fob_currency,
			cs.qty, cs.smv, cs.financials, cs.status, cs.ie_sendback_cmnt, cs.audit_sendback_cmnt, cs.ceo_sendback_cmnt,
			cs.submitdate, cs.ceo_submitted_at, cs.approved_date, cs.created_at, cs.updated_at,
			ob.style_images, ob.style_image_thumbnails`).
		Order("cs.updated_at DESC, cs.id DESC").Limit(limit).
		Scan(&rows).Error; err != nil {
		return out, err
	}
	for _, r := range rows {
		var fin models.Financials
		if len(r.Financials) > 0 {
			_ = json.Unmarshal(r.Financials, &fin) // validated on save
		}
		status := deref(r.Status)
		st, by := CostSheetStage(status)
		row := CostSheetRow{
			ID: r.ID, OrderBookID: r.OrderBookID, OrderNo: r.OrderNo, Buyer: r.Buyer, Style: r.Style,
			StyleImage: firstStyleImage(r.StyleImageThumbnails, r.StyleImages),
			Factory:    deref(r.Factory), FobCurrency: deref(r.FobCurrency), Qty: r.Qty, Smv: r.Smv,
			Fob: fin.Fob, Cm: fin.Cm,
			Status: status, Stage: st, StageLabel: StageLabel(st), SentBackBy: by,
			Submitdate: r.Submitdate, CeoSubmittedAt: r.CeoSubmittedAt, ApprovedDate: r.ApprovedDate,
			CreatedAt: r.CreatedAt, UpdatedAt: r.UpdatedAt,
			DaysSinceUpdate: daysBetween(r.UpdatedAt, now),
		}
		switch by {
		case "ie":
			row.SentBackComment = r.IeSendbackCmnt
		case "audit":
			row.SentBackComment = r.AuditSendbackCmnt
		case "ceo":
			row.SentBackComment = r.CeoSendbackCmnt
		}
		out.Items = append(out.Items, row)
	}
	return out, nil
}

func daysBetween(from, to time.Time) int {
	if from.IsZero() || to.Before(from) {
		return 0
	}
	return int(to.Sub(from).Hours() / 24)
}
