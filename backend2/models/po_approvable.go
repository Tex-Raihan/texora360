package models

import (
	"fmt"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// PoApprovalProblem reports why a PO with this FOB and matrix may not
// become Approved, or "" when it may. An approved PO is what the cost
// sheet, the Capacity Board and the PO value are costed on, so it must
// carry:
//
//   - a PO FOB above 0 (so its PO value is above 0 too);
//   - a total qty above 0;
//   - for every colour row with a size breakdown, one that adds up to
//     that row's Order Qty. A row with no breakdown yet — booked with "Add
//     size later" (one size-less entry, Size ""), or given only its Order
//     Qty with every size cell left at 0 — has nothing to check yet and is
//     approved on its Order Qty; a partly filled breakdown that doesn't
//     add up still blocks approval.
//
// Every route to Approved checks it: approval with the order
// (settlePoOnSave), the Audit / CEO decision, and an approved edit request.
func PoApprovalProblem(fob float64, matrix datatypes.JSON) string {
	if fob <= 0 {
		return "PO FOB must be greater than 0"
	}
	entries, ok := decodePoMatrix(matrix)
	if !ok || PoMatrixOrderQty(matrix) <= 0 {
		return "PO qty must be greater than 0"
	}
	type row struct {
		label    string
		orderQty int
		sized    bool
		sizeSum  int
	}
	rows := map[string]*row{}
	var keys []string
	for _, e := range entries {
		r, seen := rows[e.RowKey()]
		if !seen {
			label := e.Colour
			if e.Item != "" {
				label += " (" + e.Item + ")"
			}
			r = &row{label: label, orderQty: e.OrderQty}
			rows[e.RowKey()] = r
			keys = append(keys, e.RowKey())
		}
		if strings.TrimSpace(e.Size) != "" {
			r.sized = true
			r.sizeSum += e.Qty
		}
	}
	for _, k := range keys {
		r := rows[k]
		if r.sized && r.sizeSum > 0 && r.sizeSum != r.orderQty {
			return fmt.Sprintf("size breakdown for %s must total its Order Qty %d (currently %d)",
				r.label, r.orderQty, r.sizeSum)
		}
	}
	return ""
}

// ApproveStuckDraftPos approves every Draft PO of a submitted (non-draft)
// order that now passes PoApprovalProblem. Until #1881, a PO given only
// its Order Qty (every size cell left at 0) failed that check, so it stayed
// Draft when its order was saved. Once the order's cost sheet was
// CEO-approved such a PO stopped counting (PoCountsSQL), and the sheet was
// costed on 0 pcs. A Draft PO on a submitted order is always one that
// failed the check at its last save (settlePoOnSave), so approving the ones
// that pass now finishes what that save would do today. Run it before
// costing.RefreshAll so the sheets' quantities pick the POs up. Idempotent.
func ApproveStuckDraftPos(db *gorm.DB) (int, error) {
	type draftPo struct {
		ID          uint
		PoFob       float64
		Matrix      datatypes.JSON
		OrderStatus string
		OrderNo     string
	}
	var drafts []draftPo
	if err := db.Table("po_orderbook").
		Joins("JOIN orderbook ob ON ob.id = po_orderbook.order_book_id").
		Where("po_orderbook.status = ?", PoStatusDraft).
		Select("po_orderbook.id, po_orderbook.po_fob, po_orderbook.matrix, " +
			"ob.status AS order_status, ob.order_no").
		Scan(&drafts).Error; err != nil {
		return 0, err
	}
	approved := 0
	now := time.Now()
	for _, po := range drafts {
		if IsOrderBookDraftStatus(po.OrderStatus) || PoApprovalProblem(po.PoFob, po.Matrix) != "" {
			continue
		}
		res := db.Model(&PoOrderBook{}).
			Where("id = ? AND status = ?", po.ID, PoStatusDraft).
			UpdateColumns(map[string]any{
				"status":           PoStatusApproved,
				"approved_by_name": "System",
				"approved_at":      now,
				"decision_comment": "Approved with order " + po.OrderNo,
			})
		if res.Error != nil {
			return approved, res.Error
		}
		approved += int(res.RowsAffected)
	}
	return approved, nil
}
