package controllers

// Order Book Excel export: GET /orderbook/export — the Order Book page's
// Template button. Writes the caller's orders in the same layout the import
// (orderbook_import_controller.go) reads, so the downloaded file can be
// edited and uploaded again: rows already stored are skipped on import.

import (
	"encoding/json"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/xuri/excelize/v2"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// orderBookExportHiddenStatuses are the draft codes the Order Book list
// page leaves out (statusMap 24/25/26 in texora360's order_book_page.dart),
// so the export holds the same orders the page shows.
var orderBookExportHiddenStatuses = []string{"24_new_order", "25_repeat_order", "26_convert_order"}

// orderBookExportBatch is how many order ids go into one PO query.
const orderBookExportBatch = 1000

// ExportOrderBookExcel handles GET /api/v0.1/orderbook/export — an .xlsx of
// the caller's orders in the Order Book template layout, one row per PO
// (an order with no PO gets one row with the PO columns blank). Scoped like
// the Order Book list: own orders by default, ?scope=all with
// costsheet:view.all.
//
// The first column, Texora- Costing Number/ Projection, is the order's
// stored number (orderbook.order_no — the OAN its cost sheet is stamped
// with), or the derived OrderBookOAN for a row that has none. The import
// matches on that number, so re-uploading the file adds nothing.
//
// ORDER QTY is the PO's Order Qty summed once per colour, the same rule as
// GetPoOrderBookOrderSummaries. DESCRIPTION/ITEM, Style Image and Machine
// Earning have no stored value on an Order Book row, so they're left blank.
func ExportOrderBookExcel(c *gin.Context) {
	q := config.DB.Table("orderbook").
		Select("id, created_at, order_no, factory, buyer_name, brand, department, style_num, planed_line, smv, cm, fob").
		Where("deleted_at IS NULL AND status NOT IN ?", orderBookExportHiddenStatuses).
		Order("id")
	q, ok := applyListScope(c, orderBookController.Service.Policy, q, "orderbook", "orders")
	if !ok {
		return
	}
	q = applyFactoryListScope(c, orderBookController.Service.Policy, q, "orderbook.factory")
	var orders []struct {
		ID         uint
		CreatedAt  time.Time
		OrderNo    string
		Factory    string
		BuyerName  string
		Brand      string
		Department string
		StyleNum   string
		PlanedLine int
		Smv        float64
		Cm         float64
		Fob        float64
	}
	if err := q.Find(&orders).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	type poRow struct {
		OrderBookID uint
		PoNumber    string
		ShipDate    string
		Pcd         string
		Matrix      []byte
	}
	posByOrder := make(map[uint][]poRow, len(orders))
	for start := 0; start < len(orders); start += orderBookExportBatch {
		end := min(start+orderBookExportBatch, len(orders))
		ids := make([]uint, 0, end-start)
		for _, o := range orders[start:end] {
			ids = append(ids, o.ID)
		}
		var pos []poRow
		if err := config.DB.Table("po_orderbook").
			Select("order_book_id, po_number, ship_date, pcd, matrix").
			Where("deleted_at IS NULL AND order_book_id IN ?", ids).
			Where(models.PoVisibleSQL("po_orderbook")).
			Order("id").
			Find(&pos).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, p := range pos {
			posByOrder[p.OrderBookID] = append(posByOrder[p.OrderBookID], p)
		}
	}

	f := excelize.NewFile()
	defer f.Close()
	sheet := "Order Book"
	if err := f.SetSheetName(f.GetSheetName(0), sheet); err != nil {
		writeServiceError(c, err)
		return
	}
	headers := make([]any, len(orderBookExportHeaders))
	for i, h := range orderBookExportHeaders {
		headers[i] = h
	}
	if err := f.SetSheetRow(sheet, "A1", &headers); err != nil {
		writeServiceError(c, err)
		return
	}

	// Ship Date/PCD are written as real Excel dates (the import reads them
	// back as date serials); a blank or unparseable stored date stays blank.
	date := func(s string) any {
		if t, err := time.Parse("2006-01-02", s); err == nil {
			return t
		}
		return nil
	}
	rowNum := 1
	writeRow := func(values []any) error {
		rowNum++
		cell, _ := excelize.CoordinatesToCellName(1, rowNum)
		return f.SetSheetRow(sheet, cell, &values)
	}
	for _, o := range orders {
		oan := o.OrderNo
		if oan == "" {
			oan = OrderBookOAN(o.ID, o.CreatedAt)
		}
		base := func(po, qty, ship, pcd any) []any {
			return []any{oan, o.Factory, o.BuyerName, o.Brand, o.Department, o.StyleNum, po, nil,
				o.PlanedLine, qty, ship, pcd, nil, o.Smv, o.Cm, o.Fob, nil}
		}
		pos := posByOrder[o.ID]
		if len(pos) == 0 {
			if err := writeRow(base(nil, nil, nil, nil)); err != nil {
				writeServiceError(c, err)
				return
			}
			continue
		}
		for _, p := range pos {
			qty := 0
			if len(p.Matrix) > 0 {
				var matrix []models.PoOrderBookMatrixEntry
				if err := json.Unmarshal(p.Matrix, &matrix); err != nil {
					httpx.Fail(c, http.StatusInternalServerError, "internal_error", "failed to read a PO's matrix")
					return
				}
				seenColours := map[string]bool{}
				for _, e := range matrix {
					if !seenColours[e.RowKey()] {
						seenColours[e.RowKey()] = true
						qty += e.OrderQty
					}
				}
			}
			if err := writeRow(base(p.PoNumber, qty, date(p.ShipDate), date(p.Pcd))); err != nil {
				writeServiceError(c, err)
				return
			}
		}
	}

	headerStyle, _ := f.NewStyle(&excelize.Style{
		Font:      &excelize.Font{Bold: true},
		Fill:      excelize.Fill{Type: "pattern", Pattern: 1, Color: []string{"FFC000"}},
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center", WrapText: true},
	})
	dateFormat := "dd-mmm-yy"
	dateStyle, _ := f.NewStyle(&excelize.Style{CustomNumFmt: &dateFormat})
	_ = f.SetCellStyle(sheet, "A1", "Q1", headerStyle)
	if rowNum > 1 {
		lastPcd, _ := excelize.CoordinatesToCellName(obImpPcd+1, rowNum)
		_ = f.SetCellStyle(sheet, "K2", lastPcd, dateStyle)
	}
	_ = f.SetColWidth(sheet, "A", "Q", 16)
	_ = f.SetColWidth(sheet, "A", "A", 22)
	_ = f.SetColWidth(sheet, "F", "H", 24)
	_ = f.SetPanes(sheet, &excelize.Panes{Freeze: true, YSplit: 1, TopLeftCell: "A2", ActivePane: "bottomLeft"})

	buf, err := f.WriteToBuffer()
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.Header("Content-Disposition", `attachment; filename="Order_books.xlsx"`)
	c.Data(http.StatusOK, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", buf.Bytes())
}
