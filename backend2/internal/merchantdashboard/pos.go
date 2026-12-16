package merchantdashboard

import (
	"encoding/json"
	"errors"
	"fmt"

	"gorm.io/gorm"

	"backend2/models"
)

// POStats is one order's POs rolled up.
type POStats struct {
	// PoNumbers are the PO numbers in PO id order, blanks left out.
	PoNumbers []string
	// Count is how many POs were rolled up.
	Count int
	// Qty is each colour's OrderQty once per PO, the Order Book's order qty
	// (see dto.PoOrderBookOrderSummaryDTO.OrderQty).
	Qty int
	// FobValue is Σ each PO's Qty × its own PO FOB, or the order's FOB when
	// the PO has none; it is filled only when RollupPOs is given order FOBs.
	FobValue float64
	// EarliestPcd and EarliestShip are the earliest non-blank PCD and ship
	// dates (ISO dates, so they compare as strings).
	EarliestPcd  string
	EarliestShip string
	SalesContractNumber string
	// ByStatus counts the POs per PO status code ("" for a PO saved before
	// POs had statuses).
	ByStatus map[string]int
}

// POSet picks which POs RollupPOs reads.
type POSet int

const (
	// POsListed is what the Order Book lists: every PO but superseded,
	// cancelled and rejected ones.
	POsListed POSet = iota
	// POsCounted is only the POs whose qty counts towards the order
	// (models.PoCountsSQL): the Capacity Board's confirmed bookings.
	POsCounted
)

// ErrBadMatrix wraps a PO whose matrix is not valid JSON.
var ErrBadMatrix = errors.New("failed to read a PO's matrix")

// RollupPOs rolls up the POs of orders, which is either a []uint of order
// ids or a subquery selecting them. orderFob (optional) is each order's
// FOB, used for a PO without its own.
func RollupPOs(db *gorm.DB, orders any, set POSet, orderFob map[uint]float64) (map[uint]*POStats, error) {
	q := db.Table("po_orderbook").
		Select("id, order_book_id, po_number, pcd, ship_date, sales_contract_number, status, po_fob, matrix").
		Where("deleted_at IS NULL AND order_book_id IN (?)", orders)
	switch set {
	case POsCounted:
		q = q.Where(models.PoCountsSQL("po_orderbook"))
	default:
		q = q.Where(models.PoVisibleSQL("po_orderbook")).
			// A rejected PO's pieces are not part of the order.
			Where("COALESCE(status, '') <> ?", models.PoStatusRejected)
	}
	var pos []struct {
		ID          uint
		OrderBookID uint
		PoNumber    string
		Pcd         string
		ShipDate    string
		SalesContractNumber string
		Status      *string
		PoFob       float64
		Matrix      []byte
	}
	if err := q.Order("id").Find(&pos).Error; err != nil {
		return nil, err
	}
	out := map[uint]*POStats{}
	for _, p := range pos {
		a, ok := out[p.OrderBookID]
		if !ok {
			a = &POStats{PoNumbers: []string{}, ByStatus: map[string]int{}}
			out[p.OrderBookID] = a
		}
		a.Count++
		status := ""
		if p.Status != nil {
			status = *p.Status
		}
		a.ByStatus[status]++
		if p.PoNumber != "" {
			a.PoNumbers = append(a.PoNumbers, p.PoNumber)
		}
		if p.Pcd != "" && (a.EarliestPcd == "" || p.Pcd < a.EarliestPcd) {
			a.EarliestPcd = p.Pcd
		}
		if p.ShipDate != "" && (a.EarliestShip == "" || p.ShipDate < a.EarliestShip) {
			a.EarliestShip = p.ShipDate
		}
		if a.SalesContractNumber == "" && p.SalesContractNumber != "" {
			a.SalesContractNumber = p.SalesContractNumber
		}
		if len(p.Matrix) == 0 {
			continue
		}
		var matrix []models.PoOrderBookMatrixEntry
		if err := json.Unmarshal(p.Matrix, &matrix); err != nil {
			return nil, fmt.Errorf("%w (po %d): %v", ErrBadMatrix, p.ID, err)
		}
		// Each colour's OrderQty once per PO.
		qty := 0
		seenColours := map[string]bool{}
		for _, e := range matrix {
			if !seenColours[e.RowKey()] {
				seenColours[e.RowKey()] = true
				qty += e.OrderQty
			}
		}
		a.Qty += qty
		fob := p.PoFob
		if fob <= 0 {
			fob = orderFob[p.OrderBookID]
		}
		a.FobValue += models.BookingFobValue(qty, fob)
	}
	return out, nil
}
