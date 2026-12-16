package dto

import (
	"time"

	"backend2/models"

	"gorm.io/datatypes"
)

// PoOrderBookSummaryDTO is the list-row shape for PoOrderBook.
type PoOrderBookSummaryDTO struct {
	ID                  uint           `json:"id"`
	Version             int            `json:"version"`
	OrderBookID         uint           `json:"orderBookId"`
	BuyerID             uint           `json:"buyerId"`
	BuyerName           string         `json:"buyerName"`
	PoNumber            string         `json:"poNumber"`
	Destination         string         `json:"destination"`
	Pcd                 string         `json:"pcd"`
	ShipDate            string         `json:"shipDate"`
	PoSheet             string         `json:"poSheet"`
	SalesContractNumber string         `json:"salesContractNumber"`
	SalesContract       string         `json:"salesContract"`
	Matrix              datatypes.JSON `json:"matrix"`

	// PO-level price and the approval flow (models/po_status.go). PoFob,
	// SourceFileName/SourceFileUrl and AiFields are client-writable — they
	// are listed here so a "patch less" caller (a merchant) may PATCH them
	// (dbmodel.AllowedJSONFields); the rest are read-only.
	PoFob               float64        `json:"poFob"`
	PoQty               int            `json:"poQty"`
	PoValue             float64        `json:"poValue"`
	Status              string         `json:"status"`
	SubmittedByName     string         `json:"submittedByName"`
	SubmittedAt         *time.Time     `json:"submittedAt"`
	AuditApprovedByName string         `json:"auditApprovedByName"`
	AuditApprovedAt     *time.Time     `json:"auditApprovedAt"`
	ApprovedByName      string         `json:"approvedByName"`
	ApprovedAt          *time.Time     `json:"approvedAt"`
	RejectedByName      string         `json:"rejectedByName"`
	RejectedAt          *time.Time     `json:"rejectedAt"`
	DecisionComment     string         `json:"decisionComment"`
	SupersedesPoID      *uint          `json:"supersedesPoId"`
	SupersededByPoID    *uint          `json:"supersededByPoId"`
	SourceFileName      string         `json:"sourceFileName"`
	SourceFileURL       string         `json:"sourceFileUrl"`
	AiFields            datatypes.JSON `json:"aiFields"`
	UploadedByName      string         `json:"uploadedByName"`
	UploadedAt          *time.Time     `json:"uploadedAt"`
	AttachmentHistory   datatypes.JSON `json:"attachmentHistory"`
	CreatedByName       string         `json:"createdByName"`
	UpdatedByName       string         `json:"updatedByName"`
	CreatedAt           time.Time      `json:"created_at"`
	UpdatedAt           time.Time      `json:"updated_at"`
}

// PoOrderBookOrderSummaryDTO is one Order Book row's own POs, rolled up —
// what the Order Book list page shows per order (Order Qty, PO numbers,
// PCD, ship date) without the client having to fetch every raw PO row and
// correlate them itself. See GetPoOrderBookOrderSummaries.
type PoOrderBookOrderSummaryDTO struct {
	OrderBookID uint     `json:"orderBookId"`
	PoNumbers   []string `json:"poNumbers"`
	// OrderQty: Σ each PO's colour rows' OrderQty, counting each colour
	// once per PO — PoOrderBookMatrixEntry.OrderQty is entered once per
	// colour and repeated on every size row of that colour, so summing it
	// across every matrix entry would double/triple-count a colour with
	// several sizes.
	// Rejected POs are left out of it (and of TotalPoValue).
	OrderQty int `json:"orderQty"`
	// CostedQty: the part of OrderQty the cost sheet is costed on — the POs
	// models.PoCountsSQL counts (approved, or booked with the order before
	// costing). OrderQty − CostedQty is still waiting for PO approval.
	CostedQty int `json:"costedQty"`
	// Pcd/ShipDate: the earliest of the order's POs (ISO YYYY-MM-DD, or ""
	// if the order has no POs yet).
	Pcd      string `json:"pcd"`
	ShipDate string `json:"shipDate"`
	// TotalPoValue: Σ the order's PO values (PO qty × PO FOB).
	TotalPoValue float64 `json:"totalPoValue"`
	// StatusCounts: how many of the order's POs sit in each PO status.
	StatusCounts map[string]int `json:"statusCounts"`
}

func ToPoOrderBookSummaryDTO(o *models.PoOrderBook) PoOrderBookSummaryDTO {
	return PoOrderBookSummaryDTO{
		ID:                  o.ID,
		Version:             o.Version,
		OrderBookID:         o.OrderBookID,
		BuyerID:             o.BuyerID,
		BuyerName:           o.BuyerName,
		PoNumber:            o.PoNumber,
		Destination:         o.Destination,
		Pcd:                 o.Pcd,
		ShipDate:            o.ShipDate,
		PoSheet:             o.PoSheet,
		SalesContractNumber: o.SalesContractNumber,
		SalesContract:       o.SalesContract,
		Matrix:              o.Matrix,
		PoFob:               o.PoFob,
		PoQty:               o.PoQty,
		PoValue:             o.PoValue,
		Status:              models.NormalizePoStatus(o.Status),
		SubmittedByName:     o.SubmittedByName,
		SubmittedAt:         o.SubmittedAt,
		AuditApprovedByName: o.AuditApprovedByName,
		AuditApprovedAt:     o.AuditApprovedAt,
		ApprovedByName:      o.ApprovedByName,
		ApprovedAt:          o.ApprovedAt,
		RejectedByName:      o.RejectedByName,
		RejectedAt:          o.RejectedAt,
		DecisionComment:     o.DecisionComment,
		SupersedesPoID:      o.SupersedesPoID,
		SupersededByPoID:    o.SupersededByPoID,
		SourceFileName:      o.SourceFileName,
		SourceFileURL:       o.SourceFileURL,
		AiFields:            o.AiFields,
		UploadedByName:      o.UploadedByName,
		UploadedAt:          o.UploadedAt,
		AttachmentHistory:   o.AttachmentHistory,
		CreatedByName:       o.CreatedByName,
		UpdatedByName:       o.UpdatedByName,
		CreatedAt:           o.CreatedAt,
		UpdatedAt:           o.UpdatedAt,
	}
}
