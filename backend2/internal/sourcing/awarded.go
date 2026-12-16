package sourcing

import (
	"fmt"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// awarded.go is the Awarded List: the bids whose quotation the CEO approved
// (models.BidQuotationStatusApproved, set only by the CEO's approve step), one
// row per bid. It reads the Approved Quotation List and reshapes it.

// AwardedRow is one row of the Awarded List.
type AwardedRow struct {
	EventID     uint   `json:"eventId"`
	QuotationID *uint  `json:"quotationId"`
	BidID       string `json:"bidId"`
	// Type is the lines' category ("Mixed" when they differ), SourceType
	// "Nominated" / "Non-Nominated" / "Mixed".
	Type       string `json:"type"`
	SourceType string `json:"sourceType"`
	ItemName   string `json:"itemName"`
	// ApprovedSuppliers are the awarded suppliers. ApprovedSupplier is what
	// the list's "Total Approved Supplier/Name" column shows: the supplier's
	// name when one supplier bid, how many when several did.
	ApprovedSuppliers []string `json:"approvedSuppliers"`
	ApprovedSupplier  string   `json:"approvedSupplier"`
	// SupplierCount is how many suppliers bid on it (made an offer); the
	// list's "Total Approved Supplier" column shows it.
	SupplierCount int `json:"supplierCount"`
	// TotalCsValue is the lines' budget value, TotalBidValue what the CEO
	// approved, TotalSavedValue the difference.
	TotalCsValue    float64    `json:"totalCsValue"`
	TotalBidValue   float64    `json:"totalBidValue"`
	TotalSavedValue float64    `json:"totalSavedValue"`
	ApprovedBy      string     `json:"approvedBy"`
	ApprovedDate    *time.Time `json:"approvedDate"`
	Currency        string     `json:"currency"`
}

// AwardedList is one page of the Awarded List.
type AwardedList struct {
	Items      []AwardedRow `json:"items"`
	Page       int          `json:"page"`
	PageSize   int          `json:"pageSize"`
	TotalCount int64        `json:"totalCount"`
}

// ListAwarded answers one page of the Awarded List, latest approved first.
// f.Search narrows it.
func ListAwarded(db *gorm.DB, f QuotationFilter, page, pageSize int) (AwardedList, error) {
	out := AwardedList{Items: []AwardedRow{}, Page: page, PageSize: pageSize}
	list, err := ListQuotations(db, ApprovedQuotations, f, page, pageSize)
	if err != nil {
		return out, err
	}
	out.TotalCount = list.TotalCount
	// A bid with one supplier shows its name, so look those names up.
	var single []uint
	for _, r := range list.Items {
		if r.EventAttend == 1 {
			single = append(single, r.EventID)
		}
	}
	singleName := map[uint]string{}
	if len(single) > 0 {
		var rows []struct {
			BiddingEventID uint
			SupplierName   string
		}
		if err := db.Model(&models.BiddingOffer{}).
			Select("DISTINCT bidding_event_id, supplier_name").
			Where("bidding_event_id IN ?", single).Scan(&rows).Error; err != nil {
			return out, err
		}
		for _, r := range rows {
			singleName[r.BiddingEventID] = r.SupplierName
		}
	}
	for _, r := range list.Items {
		// One supplier: its name. Several: how many. None: empty.
		supplier := ""
		switch {
		case r.EventAttend == 1:
			supplier = singleName[r.EventID]
		case r.EventAttend > 1:
			supplier = fmt.Sprintf("%d", r.EventAttend)
		}
		out.Items = append(out.Items, AwardedRow{
			EventID: r.EventID, QuotationID: r.QuotationID, BidID: r.EventCode,
			Type: r.Category, SourceType: r.Source, ItemName: r.Item,
			ApprovedSuppliers: r.ApprovedSuppliers, ApprovedSupplier: supplier, SupplierCount: r.EventAttend,
			TotalCsValue: r.CsValue, TotalBidValue: r.ApprovedValue, TotalSavedValue: r.CsValue - r.ApprovedValue,
			ApprovedBy: r.ApprovedByName, ApprovedDate: r.ApprovedDate, Currency: r.Currency,
		})
	}
	return out, nil
}
