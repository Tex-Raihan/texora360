package dto

import (
	"time"

	"backend2/models"

	"gorm.io/datatypes"
)

// OrderBookSummaryDTO is the list-row shape for OrderBook.
//
// It doubles as the patchable-field allowlist for a "patch.less"-tier
// caller (dbmodel.AllowedJSONFields, see internal/platform/dbmodel/
// fields.go), so every client-writable field the New Order form sends has
// to be named here — a PATCH body naming anything outside this set is
// rejected whole with 422 field_not_allowed, which fails the entire save
// and not just the stray field.
type OrderBookSummaryDTO struct {
	ID        uint   `json:"id"`
	Version   int    `json:"version"`
	BuyerID   uint   `json:"buyerId"`
	BuyerName string `json:"buyerName"`
	// PayerBuyerID/BillToBuyerID: read-only, taken from the buyer when the
	// order is booked (see models.OrderBook).
	PayerBuyerID  *uint  `json:"payerBuyerId"`
	BillToBuyerID *uint  `json:"billToBuyerId"`
	Brand         string `json:"brand"`
	// BrandID: the buyer's brand row. A client may send it in place of, or
	// with, brand (see models.OrderBook.BrandID).
	BrandID     *uint   `json:"brandId"`
	StyleNum    string  `json:"styleNum"`
	Factory     string  `json:"factory"`
	PlanedLine  int     `json:"planedLine"`
	Fob         float64 `json:"fob"`
	Smv         float64 `json:"smv"`
	Cm          float64 `json:"cm"`
	FobCurrency string  `json:"fobCurrency"`
	CmCurrency  string  `json:"cmCurrency"`
	Department  string  `json:"department"`
	// ProductCategory is picked from the buyer's Size List rows for
	// Department, and the New Order form saves the two together — see
	// models.OrderBook.ProductCategory.
	ProductCategory string         `json:"productCategory"`
	Status          string         `json:"status"`
	Size            datatypes.JSON `json:"size"`
	Colour          datatypes.JSON `json:"colour"`
	// SizeLater: booked without sizes, breakdown still pending — see
	// models.OrderBook.SizeLater. Client-writable (the form sends it on
	// every save), so it belongs in this set.
	SizeLater bool `json:"sizeLater"`

	// StyleImages/StyleImageThumbnails: the order's style image URLs and
	// their thumbnails, same length and index order — see
	// models.OrderBook.StyleImages. Client-writable (the form uploads them
	// and sends both arrays on every save), so they belong in this set.
	StyleImages          datatypes.JSON `json:"styleImages"`
	StyleImageThumbnails datatypes.JSON `json:"styleImageThumbnails"`

	// FobHistory: every FOB this order has been booked at, oldest first,
	// with Fob above as the latest entry — see models.OrderBook.FobHistory.
	// Read-only on the model, so naming it in a patch body is rejected
	// before this DTO's field allowlist is ever consulted.
	FobHistory datatypes.JSONSlice[float64] `json:"fobHistory"`

	// AiExtracted: filled from a PO sheet by the New Order form's Auto
	// Extract — see models.OrderBook.AiExtracted. Client-writable (the
	// form sends it when Auto Extract was used), so it belongs in this set.
	// AiExtractedByID/AiExtractedByName are who ran it — read-only on the
	// model, so naming them in a patch body is rejected before this
	// allowlist is consulted. AiExtractedAt is when the PO sheet was
	// uploaded: the form sends it with aiExtracted (so it's in this set),
	// and the model only takes it on the first stamp.
	AiExtracted       bool       `json:"aiExtracted"`
	AiExtractedByID   uint       `json:"aiExtractedById"`
	AiExtractedByName string     `json:"aiExtractedByName"`
	AiExtractedAt     *time.Time `json:"aiExtractedAt,omitempty"`
}

// OrderBookPendingBreakdownDTO is one Merchandising Dashboard "Order
// Breakdown" task: an order booked with "Add size later" whose size
// breakdown is still to come, with its POs rolled up. See
// GetOrderBookPendingBreakdown.
type OrderBookPendingBreakdownDTO struct {
	OrderBookID uint     `json:"orderBookId"`
	CSNumber    string   `json:"csNumber"`
	StyleNum    string   `json:"styleNum"`
	BuyerID     uint     `json:"buyerId"`
	BuyerName   string   `json:"buyerName"`
	Brand       string   `json:"brand"`
	Factory     string   `json:"factory"`
	Status      string   `json:"status"`
	Colour      []string `json:"colour"`
	PoNumbers   []string `json:"poNumbers"`
	// OrderQty: Σ the POs' colour-wise Order Qty, same rule as
	// PoOrderBookOrderSummaryDTO.OrderQty. Pcd: earliest PO PCD, or "".
	OrderQty            int       `json:"orderQty"`
	Pcd                 string    `json:"pcd"`
	ShipDate            string    `json:"shipDate"`
	SalesContractNumber string    `json:"salesContractNumber"`
	CreatedAt           time.Time `json:"createdAt"`
	CreatedByName       string    `json:"createdByName"`
	// DaysPending: whole days since the order was created — the task's age.
	DaysPending int `json:"daysPending"`
}

func ToOrderBookSummaryDTO(o *models.OrderBook) OrderBookSummaryDTO {
	return OrderBookSummaryDTO{
		ID:                   o.ID,
		Version:              o.Version,
		BuyerID:              o.BuyerID,
		BuyerName:            o.BuyerName,
		PayerBuyerID:         o.PayerBuyerID,
		BillToBuyerID:        o.BillToBuyerID,
		Brand:                o.Brand,
		BrandID:              o.BrandID,
		StyleNum:             o.StyleNum,
		Factory:              o.Factory,
		PlanedLine:           o.PlanedLine,
		Fob:                  o.Fob,
		Smv:                  o.Smv,
		Cm:                   o.Cm,
		FobCurrency:          o.FobCurrency,
		CmCurrency:           o.CmCurrency,
		Department:           o.Department,
		ProductCategory:      o.ProductCategory,
		Status:               o.Status,
		Size:                 o.Size,
		Colour:               o.Colour,
		SizeLater:            o.SizeLater,
		StyleImages:          o.StyleImages,
		StyleImageThumbnails: o.StyleImageThumbnails,
		FobHistory:           o.FobHistory,
		AiExtracted:          o.AiExtracted,
		AiExtractedByID:      o.AiExtractedByID,
		AiExtractedByName:    o.AiExtractedByName,
		AiExtractedAt:        o.AiExtractedAt,
	}
}
