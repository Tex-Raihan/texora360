package controllers_test

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/models"
)

// orderBookImportWorkbook builds an .xlsx shaped like the Order Book
// template: a totals row, then the header row, then rows.
func orderBookImportWorkbook(t *testing.T, headers []any, rows ...[]any) []byte {
	t.Helper()
	f := excelize.NewFile()
	defer f.Close()
	sheet := f.GetSheetName(0)
	require.NoError(t, f.SetSheetRow(sheet, "J1", &[]any{12345}))
	require.NoError(t, f.SetSheetRow(sheet, "A2", &headers))
	for i, row := range rows {
		cell, _ := excelize.CoordinatesToCellName(1, i+3)
		require.NoError(t, f.SetSheetRow(sheet, cell, &row))
	}
	buf, err := f.WriteToBuffer()
	require.NoError(t, err)
	return buf.Bytes()
}

var orderBookTemplateHeaders = []any{
	"Texora- Costing Number/\nProjection", "Factory", "BUYER", "Brand ", "DEPT", "STYLE NO", "PO", "DESCRIPTION/\nITEM", "Planned Line",
	"ORDER QTY", "Ship Date", "PCD", "Style Image ", "SMV", "CM", "FOB",
}

func postOrderBookImport(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, name string, data []byte) *httptest.ResponseRecorder {
	t.Helper()
	return postOrderBookImportAs(t, router, issuer, authn.IssueClaims{UserID: 7, Name: "Asha", Role: "Merchandiser"}, name, data)
}

func postOrderBookImportAs(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, user authn.IssueClaims, name string, data []byte) *httptest.ResponseRecorder {
	t.Helper()
	var body bytes.Buffer
	mw := multipart.NewWriter(&body)
	part, err := mw.CreateFormFile("file", name)
	require.NoError(t, err)
	_, _ = part.Write(data)
	require.NoError(t, mw.Close())

	req := httptest.NewRequest(http.MethodPost, "/api/orderbook/import", nil)
	token, err := issuer.IssueAccessToken(user)
	require.NoError(t, err)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Body = io.NopCloser(bytes.NewReader(body.Bytes()))
	req.ContentLength = int64(body.Len())
	req.Header.Set("Content-Type", mw.FormDataContentType())
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func TestImportOrderBookExcel(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	router.Group("/api", authz.AuthMiddleware(issuer)).POST("/orderbook/import", controllers.ImportOrderBookExcel)
	buyerID := poBuyer(t, "PRIMARK-SA")

	// 46341 is 2026-11-15 as an Excel date serial.
	data := orderBookImportWorkbook(t, orderBookTemplateHeaders,
		[]any{"", "PABL", "PRIMARK-SA ", "PRIMARK-SA", "Kidwear", "STY-1", "PO-1", "SWIM SHORT", 1, 570, 46341, 46321, "keep blank", 14.5, 0.85, 2.19},
		[]any{"", "PABL", "primark-sa", "PRIMARK-SA", "Kidwear", "STY-1", "PO-2", "SWIM SHORT", 1, 3990, 46341, nil, "keep blank", 14.5, 0.85, 2.19},
		[]any{"", "PABL", "PRIMARK-SA", "PRIMARK-SA", "Kidwear", "STY-1", "PO-2", "SWIM SHORT", 1, 3990, 46341, nil, "keep blank", 14.5, 0.85, 2.19},
		[]any{"", "GEAL", "New  Buyer ", "", "Mens", "STY-2", "PO-3", "", 2, 100, 46341, 46321, "", 10, 1, 3},
		[]any{"", "GEAL", "new buyer", "", "Mens", "STY-2", "PO-4", "", 2, 200, 46341, 46321, "", 10, 1, 3},
		[]any{"", "GEAL", "PRIMARK-SA", "", "Mens", "STY-3", "", "", 2, 100, 46341, 46321, "", 10, 1, 3},
		[]any{nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, "keep blank"},
	)

	w := postOrderBookImport(t, router, issuer, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var res controllers.OrderBookImportResult
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, 6, res.TotalRows)
	require.Equal(t, 2, res.OrdersCreated) // STY-1, and STY-3 with no PO
	require.Equal(t, 2, res.PosCreated)    // PO-2 is in the sheet twice: booked once
	require.Equal(t, 0, res.SkippedExisting)
	require.Equal(t, 1, res.SkippedDuplicate) // the second PO-2 (duplicate PO)
	require.Len(t, res.Skipped, 1)
	require.Contains(t, res.Skipped[0].Reason, `PO "PO-2" already exists for buyer PRIMARK-SA`)
	require.Equal(t, []string{"New Buyer"}, res.BuyersCreated)
	require.Equal(t, []string{"PABL", "GEAL"}, res.FactoriesCreated)

	// The unknown buyer is added once, name only, as a draft. No order can be
	// booked for a Draft buyer, so both of its rows fail until the merchant
	// finishes and activates it.
	require.Len(t, res.Failed, 2)
	for i, f := range res.Failed {
		require.Equal(t, 6+i, f.Row)
		require.Contains(t, f.Reason, `Buyer "New Buyer" is Draft`)
	}
	var newBuyer models.Buyer
	require.NoError(t, config.DB.Where("buyer_name = ?", "New Buyer").First(&newBuyer).Error)
	require.Equal(t, models.BuyerStatusDraft, newBuyer.Status)
	require.Empty(t, newBuyer.ClientLegalName)
	require.Empty(t, newBuyer.Country)
	require.Regexp(t, `^BY-\d{4}$`, newBuyer.BuyerCode, "every buyer gets a Buyer ID, imported ones too")
	var newBuyerOrders int64
	require.NoError(t, config.DB.Model(&models.OrderBook{}).Where("buyer_id = ?", newBuyer.ID).Count(&newBuyerOrders).Error)
	require.Zero(t, newBuyerOrders)

	var order models.OrderBook
	require.NoError(t, config.DB.Where("style_num = ?", "STY-1").First(&order).Error)
	require.Equal(t, buyerID, order.BuyerID)
	require.Equal(t, "PABL", order.Factory)
	require.Equal(t, "PRIMARK-SA", order.Brand)
	require.Equal(t, "Kidwear", order.Department)
	require.Equal(t, 1, order.PlanedLine)
	// No number in the sheet: the order gets its own G<yy>-<id>.
	require.Equal(t, models.OrderBookNoFor(order.ID, order.CreatedAt), order.OrderNo)
	require.InDelta(t, 2.19, order.Fob, 1e-9)
	require.InDelta(t, 14.5, order.Smv, 1e-9)
	require.InDelta(t, 0.85, order.Cm, 1e-9)
	require.Equal(t, "21_order_create", order.Status)
	require.True(t, order.SizeLater)

	var pos []models.PoOrderBook
	require.NoError(t, config.DB.Where("order_book_id = ?", order.ID).Order("id").Find(&pos).Error)
	require.Len(t, pos, 2)
	require.Equal(t, "PO-1", pos[0].PoNumber)
	require.Equal(t, models.PoStatusApproved, pos[0].Status, "an imported order is live, so its POs are approved with it")
	require.Equal(t, "2026-11-15", pos[0].ShipDate)
	require.Equal(t, "2026-10-26", pos[0].Pcd)
	require.Equal(t, "", pos[1].Pcd)
	var matrix []models.PoOrderBookMatrixEntry
	require.NoError(t, json.Unmarshal(pos[0].Matrix, &matrix))
	require.Equal(t, []models.PoOrderBookMatrixEntry{{Colour: "Assorted", Qty: 570, OrderQty: 570}}, matrix)

	// Only the Costing Number makes a row "already existing": this sheet
	// has none, so uploading it again books its orders again (with fresh
	// numbers), but the buyers and factories are reused — and none of its
	// POs, whose numbers those buyers already hold.
	w = postOrderBookImport(t, router, issuer, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	res = controllers.OrderBookImportResult{}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, 2, res.OrdersCreated)
	require.Zero(t, res.PosCreated)
	require.Equal(t, 3, res.SkippedDuplicate)
	require.Zero(t, res.SkippedExisting)
	require.Len(t, res.Failed, 2) // New Buyer is still a Draft
	require.Empty(t, res.BuyersCreated)
	require.Empty(t, res.FactoriesCreated)
	var buyerCount int64
	require.NoError(t, config.DB.Model(&models.Buyer{}).Count(&buyerCount).Error)
	require.EqualValues(t, 2, buyerCount)
}

// TestImportOrderBookExcel_InactiveBuyerRowsFail: an existing buyer that is
// no longer selectable has its rows reported, and the other rows still go in.
func TestImportOrderBookExcel_InactiveBuyerRowsFail(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	router.Group("/api", authz.AuthMiddleware(issuer)).POST("/orderbook/import", controllers.ImportOrderBookExcel)
	poBuyer(t, "PRIMARK-SA")
	setBuyerStatus(t, poBuyer(t, "OLD CO"), models.BuyerStatusInactive)

	data := orderBookImportWorkbook(t, orderBookTemplateHeaders,
		[]any{"", "PABL", "OLD CO", "", "Mens", "STY-1", "PO-1", "", 1, 10, nil, nil, "", 10, 1, 3},
		[]any{"", "PABL", "PRIMARK-SA", "", "Mens", "STY-2", "PO-2", "", 1, 10, nil, nil, "", 10, 1, 3},
		[]any{"", "PABL", "old co", "", "Mens", "STY-3", "PO-3", "", 1, 10, nil, nil, "", 10, 1, 3},
	)
	w := postOrderBookImport(t, router, issuer, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var res controllers.OrderBookImportResult
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, 1, res.OrdersCreated)
	require.Equal(t, 1, res.PosCreated)
	require.Len(t, res.Failed, 2)
	require.Equal(t, 3, res.Failed[0].Row)
	require.Contains(t, res.Failed[0].Reason, `Buyer "OLD CO" is Inactive`)
	require.Equal(t, 5, res.Failed[1].Row)
	require.Empty(t, res.BuyersCreated)
}

func TestImportOrderBookExcel_RejectsOtherTemplates(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	router.Group("/api", authz.AuthMiddleware(issuer)).POST("/orderbook/import", controllers.ImportOrderBookExcel)

	other := orderBookImportWorkbook(t, []any{"Buyer", "Style", "PO", "Qty"},
		[]any{"PRIMARK-SA", "STY-1", "PO-1", 10})
	w := postOrderBookImport(t, router, issuer, "other.xlsx", other)
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "invalid_template")

	w = postOrderBookImport(t, router, issuer, "orders.csv", []byte("a,b,c"))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "invalid_file_type")
}

func TestExportOrderBookExcel_RoundTrip(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	api := router.Group("/api", authz.AuthMiddleware(issuer))
	api.POST("/orderbook/import", controllers.ImportOrderBookExcel)
	api.GET("/orderbook/export", controllers.ExportOrderBookExcel)
	poBuyer(t, "PRIMARK-SA")

	data := orderBookImportWorkbook(t, orderBookTemplateHeaders,
		[]any{"", "PABL", "PRIMARK-SA", "PRIMARK-SA", "Kidwear", "STY-1", "PO-1", "", 1, 570, 46341, 46321, "", 14.5, 0.85, 2.19},
		[]any{"", "PABL", "PRIMARK-SA", "PRIMARK-SA", "Kidwear", "STY-1", "PO-2", "", 1, 3990, 46341, nil, "", 14.5, 0.85, 2.19},
		[]any{"", "GEAL", "PRIMARK-SA", "", "Mens", "STY-3", "", "", 2, 100, 46341, 46321, "", 10, 1, 3},
	)
	w := postOrderBookImport(t, router, issuer, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// STY-3 carries a number of its own (as an order imported with one
	// does): that stored number is what's exported.
	require.NoError(t, config.DB.Model(&models.OrderBook{}).Where("style_num = ?", "STY-3").UpdateColumn("order_no", "G25-99").Error)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/api/orderbook/export", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Contains(t, w.Header().Get("Content-Disposition"), "Order_books.xlsx")

	book, err := excelize.OpenReader(bytes.NewReader(w.Body.Bytes()))
	require.NoError(t, err)
	defer book.Close()
	rows, err := book.GetRows(book.GetSheetName(0), excelize.Options{RawCellValue: true})
	require.NoError(t, err)
	require.Len(t, rows, 4) // header + PO-1 + PO-2 + STY-3 with no PO
	require.Equal(t, "Texora- Costing Number/ Projection", rows[0][0])
	require.Equal(t, "STYLE NO", rows[0][5])
	var sty1 models.OrderBook
	require.NoError(t, config.DB.Where("style_num = ?", "STY-1").First(&sty1).Error)
	require.Equal(t, models.OrderBookNoFor(sty1.ID, sty1.CreatedAt), sty1.OrderNo)
	require.Equal(t, []string{sty1.OrderNo, "PABL", "PRIMARK-SA", "PRIMARK-SA", "Kidwear", "STY-1", "PO-1", "", "1", "570", "46341", "46321", "", "14.5", "0.85", "2.19"}, rows[1])
	require.Equal(t, "G25-99", rows[3][0])
	require.Equal(t, "STY-3", rows[3][5])
	require.Equal(t, "", rows[3][6])

	// The exported file is a valid template: importing it adds nothing new.
	w = postOrderBookImport(t, router, issuer, "Order_books.xlsx", w.Body.Bytes())
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var res controllers.OrderBookImportResult
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, 3, res.TotalRows)
	require.Equal(t, 3, res.SkippedExisting)
	require.Zero(t, res.OrdersCreated)
	require.Zero(t, res.PosCreated)
	require.Empty(t, res.Failed)
}

func TestImportOrderBookExcel_TexoraNumbersAndFactories(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	router.Group("/api", authz.AuthMiddleware(issuer)).POST("/orderbook/import", controllers.ImportOrderBookExcel)
	poBuyer(t, "PRIMARK-SA")
	require.NoError(t, config.DB.Create(&models.Factory{FullName: "Pacific Apparels Ltd", ShortName: "PABL"}).Error)

	yy := fmt.Sprintf("G%02d-", time.Now().UTC().Year()%100)
	data := orderBookImportWorkbook(t, orderBookTemplateHeaders,
		// Unnumbered rows come first in the sheet but are booked after the
		// numbered ones, so a fresh number can't take one the sheet assigns.
		[]any{"Projection", "GEAL", "PRIMARK-SA", "", "Mens", "STY-B", "PO-4", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"", "pacific apparels ltd", "PRIMARK-SA", "", "Mens", "STY-A", "PO-5", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G26-144", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-1", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{" g26 - 144 ", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-2", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G25-7", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-3", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{yy + "4", "X", "PRIMARK-SA", "", "Mens", "STY-C", "PO-6", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G26-144", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-1", "", 1, 10, nil, nil, "", 1, 1, 2},
	)
	w := postOrderBookImport(t, router, issuer, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var res controllers.OrderBookImportResult
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Empty(t, res.Failed)
	require.Equal(t, 4, res.OrdersCreated)    // G26-144, G25-7, <yy>-4, STY-B
	require.Equal(t, 6, res.PosCreated)       // G26-144 / PO-1 is in the sheet twice: booked once
	require.Equal(t, 1, res.SkippedDuplicate) // the second PO-1 (duplicate PO)
	require.Zero(t, res.SkippedExisting)
	require.Len(t, res.Skipped, 1)
	// "PABL" and "pacific apparels ltd" are the existing factory; "X" is
	// too short to add.
	require.Equal(t, []string{"GEAL"}, res.FactoriesCreated)

	orderNos := func(style string) []string {
		var nos []string
		require.NoError(t, config.DB.Model(&models.OrderBook{}).Where("style_num = ?", style).Order("id").Pluck("order_no", &nos).Error)
		return nos
	}
	require.Equal(t, []string{"G26-144", "G25-7"}, orderNos("STY-A"))
	require.Equal(t, []string{yy + "4"}, orderNos("STY-C"))
	// STY-B is order id 4, whose default number <yy>-4 the sheet already
	// gave STY-C: it gets the next free number after the highest one.
	if yy == "G26-" {
		require.Equal(t, []string{"G26-145"}, orderNos("STY-B"))
	} else {
		require.Equal(t, []string{yy + "5"}, orderNos("STY-B"))
	}

	var g26 models.OrderBook
	require.NoError(t, config.DB.Where("order_no = ?", "G26-144").First(&g26).Error)
	require.Equal(t, "PABL", g26.Factory)
	// Everything the upload adds is owned by and stamped with the uploader.
	require.EqualValues(t, 7, g26.OUId)
	require.Equal(t, "Asha", g26.CreatedByName)
	require.Equal(t, "Merchandiser", g26.CreatedByRole)
	require.Equal(t, "Asha", g26.UpdatedByName)
	var newFactory models.Factory
	require.NoError(t, config.DB.Where("short_name = ?", "GEAL").First(&newFactory).Error)
	require.EqualValues(t, 7, newFactory.OUId)
	require.Equal(t, "Asha", newFactory.CreatedByName)
	var poNos []string
	require.NoError(t, config.DB.Model(&models.PoOrderBook{}).Where("order_book_id = ?", g26.ID).Order("id").Pluck("po_number", &poNos).Error)
	// PO-5 has no number, so it joins the first STY-A order.
	require.Equal(t, []string{"PO-1", "PO-2", "PO-5"}, poNos)

	var factories int64
	require.NoError(t, config.DB.Model(&models.Factory{}).Count(&factories).Error)
	require.EqualValues(t, 2, factories)

	// An updated sheet: every row whose Costing Number is already stored
	// is skipped as existing — whatever its PO, buyer or style. A blank
	// style is still explained.
	poBuyer(t, "NEXT")
	data = orderBookImportWorkbook(t, orderBookTemplateHeaders,
		[]any{"G26-144", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-1", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G26-144", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G26-144", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-9", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"G25-7", "PABL", "NEXT", "", "Mens", "STY-Z", "PO-1", "", 1, 10, nil, nil, "", 1, 1, 2},
		[]any{"", "PABL", "NEXT", "", "Mens", "", "PO-1", "", 1, 10, nil, nil, "", 1, 1, 2},
		// A new Costing Number for a style that's already stored: uploaded.
		[]any{"G26-200", "PABL", "PRIMARK-SA", "", "Mens", "STY-A", "PO-10", "", 1, 10, nil, nil, "", 1, 1, 2},
	)
	w = postOrderBookImportAs(t, router, issuer, authn.IssueClaims{UserID: 9, Name: "Ravi", Role: "Merchandiser"}, "Order_books.xlsx", data)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	res = controllers.OrderBookImportResult{}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, 1, res.OrdersCreated) // G26-200
	require.Equal(t, 1, res.PosCreated)    // PO-10
	require.Equal(t, 4, res.SkippedExisting)
	require.Equal(t, []controllers.OrderBookImportSkip{
		{Row: 3, Reason: "Already exists: Costing Number G26-144 is already in the Order Book."},
		{Row: 4, Reason: "Already exists: Costing Number G26-144 is already in the Order Book."},
		{Row: 5, Reason: "Already exists: Costing Number G26-144 is already in the Order Book."},
		{Row: 6, Reason: "Already exists: Costing Number G25-7 is already in the Order Book."},
	}, res.Skipped)
	require.Equal(t, []controllers.OrderBookImportSkip{
		{Row: 7, Reason: "STYLE NO is blank — every order needs a buyer and a style number. Fill in STYLE NO in the sheet and upload it again."},
	}, res.Failed)
	require.Equal(t, []string{"G26-144", "G25-7", "G26-200"}, orderNos("STY-A"))

	// The existing orders weren't touched.
	var po9Count int64
	require.NoError(t, config.DB.Model(&models.PoOrderBook{}).Where("po_number = ?", "PO-9").Count(&po9Count).Error)
	require.Zero(t, po9Count)
	require.NoError(t, config.DB.First(&g26, g26.ID).Error)
	require.Equal(t, "Asha", g26.UpdatedByName)
	var g25 models.OrderBook
	require.NoError(t, config.DB.Where("order_no = ?", "G25-7").First(&g25).Error)
	require.Equal(t, "Asha", g25.UpdatedByName)
}
