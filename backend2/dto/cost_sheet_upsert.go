package dto

import (
	"encoding/json"

	"backend2/models"

	"gorm.io/datatypes"
)

// CostSheetUpsertRequest is the flat JSON shape the Add Development Costing
// form (and presumably its edit form) actually sends — matching
// CostProductModel's constructor field names on the Flutter side, e.g.
// {"buyer": "...", "commercial": 5.0, "moq": 100, "imagePath": [...]}.
//
// This does NOT match models.CostSheet's on-disk shape 1:1: Commercial,
// Buying, McCost, AdditionalEff, and DnSupportingManpower live under a
// nested "financials" object there, and Moq lives under "public" — both a
// deliberate change made when Order was restructured (see cost_sheet.go).
// ToCostSheet()/ApplyTo() are the translation layer so the API keeps
// accepting the flat shape the frontend already sends without the
// frontend needing to change.
// OrderNo is deliberately not a field here — it's server-generated
// (G<yy>-<id>, right after insert — see AfterCreateCostSheet in
// controllers/cost_sheet_controller.go) and read-only for clients, so
// neither Create nor Update can set or blank it (see
// models.CostSheet.ReadOnlyFields).
type CostSheetUpsertRequest struct {
	// BuyerID is the buyer master row. Required on create (a selectable
	// buyer, see models.CostSheet.applyBuyer); left out on update, the
	// sheet keeps its buyer. The buyer name is taken from the master, so
	// Buyer below only matters for sheets from before buyer ids.
	BuyerID              *uint    `json:"buyerId"`
	Buyer                string   `json:"buyer"`
	Style                string   `json:"style"`
	Qty                  int      `json:"qty"`
	Season               string   `json:"season"`
	Pcddate              string   `json:"pcddate"`
	Item                 string   `json:"item"`
	Pack                 int      `json:"pack"`
	PackQty              int      `json:"packQty"`
	Plannedline          int      `json:"plannedline"`
	Commercial           float64  `json:"commercial"`
	Podate               string   `json:"podate"`
	AdditionalEff        float64  `json:"additionalEff"`
	DnSupportingManpower *float64 `json:"dnSupportingManpower"`
	McCost               float64  `json:"mcCost"`
	Shipment             string   `json:"shipment"`
	Buying               float64  `json:"buying"`
	SalesContract        string   `json:"salesContract"`
	PayTeam              string   `json:"payTeam"`
	Status               string   `json:"status"`
	ImagePath            []string `json:"imagePath"`
	ThumbnailPath        string   `json:"thumbnailPath"`
	ThumbnailName        string   `json:"thumbnailName"`
	ImageTach            string   `json:"imageTach"`
	Moq                  float64  `json:"moq"` // frontend sends double.tryParse; PublicView.MOQ is int, so this truncates — flagged in ApplyTo
	NoOfColor            string   `json:"noOfColor"`
	SampleQty            float64  `json:"sampleQty"`
	DevType              string   `json:"devType"`
	OrderLeadTime        string   `json:"orderLeadTime"`
	WashType             string   `json:"washType"`
}

// ToCostSheet builds a brand-new CostSheet from the request. Use for creates.
func (r CostSheetUpsertRequest) ToCostSheet() models.CostSheet {
	var p models.CostSheet
	r.ApplyTo(&p)
	return p
}

// ApplyTo writes the request's fields onto an existing CostSheet — use for
// updates, after loading the current row, so fields this DTO doesn't cover
// (Items, ItemSets, PublicID, ChildID, etc.) are left untouched.
func (r CostSheetUpsertRequest) ApplyTo(p *models.CostSheet) {
	p.Buyer = r.Buyer
	if r.BuyerID != nil {
		p.BuyerID = r.BuyerID
	}
	p.Style = r.Style
	p.Qty = r.Qty
	p.Season = r.Season
	p.Pcddate = r.Pcddate
	p.Item = r.Item
	p.Pack = r.Pack
	p.PackQty = r.PackQty
	p.Plannedline = r.Plannedline
	p.Podate = r.Podate
	p.Shipment = r.Shipment
	p.SalesContract = r.SalesContract
	p.Status = r.Status

	p.Images.ThumbnailPath = r.ThumbnailPath
	p.Images.ThumbnailName = r.ThumbnailName
	p.Images.TachPath = r.ImageTach
	if paths, err := json.Marshal(r.ImagePath); err == nil {
		p.Images.Paths = datatypes.JSON(paths)
	}

	financials := p.Financials.Data() // keep any fields this DTO doesn't set (e.g. Fob, Cm) as-is
	financials.Commercial = r.Commercial
	financials.AdditionalEff = r.AdditionalEff
	financials.DnSupportingManpower = r.DnSupportingManpower
	financials.McCost = r.McCost
	financials.Buying = r.Buying
	p.Financials = datatypes.NewJSONType(financials)

	p.PayTeam = r.PayTeam
	p.NoOfColor = r.NoOfColor
	p.SampleQty = r.SampleQty
	p.DevType = r.DevType
	p.OrderLeadTime = r.OrderLeadTime
	p.WashType = r.WashType
	p.Public.MOQ = int(r.Moq) // truncates fractional MOQ — frontend sends a double, model stores int
}
