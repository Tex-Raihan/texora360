package controllers

import (
	"net/http"
	"sort"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/models"
)

// supplierInsights is the database-backed operational data shown below a
// supplier's master-data card on the staff Supplier Details page.
type supplierInsights struct {
	AverageApprovedPrice float64                    `json:"averageApprovedPrice"`
	PriceTrend           []supplierPriceTrendSeries `json:"priceTrend"`
	Engagement           supplierEngagement         `json:"engagement"`
	ActiveEngagements    []supplierActiveEngagement `json:"activeEngagements"`
	OrderHistory         []portalApprovedPrice      `json:"orderHistory"`
}

type supplierPriceTrendPoint struct {
	Month string  `json:"month"`
	Value float64 `json:"value"`
}

type supplierPriceTrendSeries struct {
	ItemName string                    `json:"itemName"`
	Points   []supplierPriceTrendPoint `json:"points"`
}

type supplierEngagement struct {
	EventsAttended       int64 `json:"eventsAttended"`
	QuotationsSubmitted int64 `json:"quotationsSubmitted"`
	LeadsWon             int64 `json:"leadsWon"`
	LiveBids             int64 `json:"liveBids"`
}

type supplierActiveEngagement struct {
	ID       string     `json:"id"`
	Type     string     `json:"type"`
	ItemName string     `json:"itemName"`
	Stage    string     `json:"stage"`
	Date     *time.Time `json:"date"`
	Status   string     `json:"status"`
	sortAt   time.Time
}

type supplierTrendRow struct {
	ItemName     string
	ApprovedPrice float64
	ApprovedAt   *time.Time
}

// GetSupplierInsights handles GET /api/v0.1/suppliers/:id/insights.
// Access follows GetSupplier; all figures are derived from persisted bidding
// invitations/offers and approved quotation awards for this supplier ID.
func GetSupplierInsights(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}

	approved, err := myApprovedPrices(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	out := supplierInsights{
		PriceTrend:        []supplierPriceTrendSeries{},
		ActiveEngagements: []supplierActiveEngagement{},
		OrderHistory:      approved,
	}

	if len(approved) > 0 {
		var total float64
		for _, row := range approved {
			total += row.UnitPrice
		}
		out.AverageApprovedPrice = total / float64(len(approved))
	}

	var attended, submitted, won, live int64
	if err := config.DB.Model(&models.BiddingOffer{}).Where("supplier_id = ?", id).
		Distinct("bidding_event_id").Count(&attended).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if err := config.DB.Model(&models.BiddingOffer{}).Where("supplier_id = ?", id).
		Distinct("bidding_event_id").Count(&submitted).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if err := config.DB.Model(&models.BidQuotationAward{}).Where("supplier_id = ?", id).
		Distinct("bid_quotation_id").Count(&won).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if err := config.DB.Table("bidding_offers AS o").
		Joins("JOIN bidding_events AS e ON e.id = o.bidding_event_id AND e.deleted_at IS NULL").
		Where("o.deleted_at IS NULL AND o.supplier_id = ? AND e.status = ?", id, models.BiddingStatusLive).
		Distinct("o.bidding_event_id").Count(&live).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out.Engagement = supplierEngagement{attended, submitted, won, live}

	var trendRows []supplierTrendRow
	if err := config.DB.Table("bid_quotation_awards AS a").
		Joins("JOIN bid_quotations AS q ON q.id = a.bid_quotation_id AND q.deleted_at IS NULL").
		Joins("JOIN items AS i ON i.id = a.item_id AND i.deleted_at IS NULL").
		Where("a.deleted_at IS NULL AND a.supplier_id = ? AND q.status = ? AND q.approved_at IS NOT NULL", id, models.BidQuotationStatusApproved).
		Select("i.item_name AS item_name, a.approved_price AS approved_price, q.approved_at AS approved_at").
		Order("q.approved_at ASC, a.id ASC").Scan(&trendRows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	series := map[string][]supplierPriceTrendPoint{}
	order := []string{}
	for _, row := range trendRows {
		if row.ApprovedAt == nil {
			continue
		}
		if _, exists := series[row.ItemName]; !exists {
			order = append(order, row.ItemName)
		}
		series[row.ItemName] = append(series[row.ItemName], supplierPriceTrendPoint{
			Month: row.ApprovedAt.Format("2006-01"), Value: row.ApprovedPrice,
		})
	}
	if len(order) > 3 {
		order = order[len(order)-3:]
	}
	for _, item := range order {
		out.PriceTrend = append(out.PriceTrend, supplierPriceTrendSeries{ItemName: item, Points: series[item]})
	}

	waiting, err := myBidRows(config.DB, id, waitingStatuses, waitingPick)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	active, err := myBidRows(config.DB, id, []string{models.BiddingStatusLive},
		func(event models.BiddingEvent, invites map[uint]models.BiddingInvite, bids map[uint]bool) bool {
			inv, invited := invites[event.ID]
			return bids[event.ID] && (!invited || inv.OptedOutAt == nil)
		})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	for _, row := range waiting {
		out.ActiveEngagements = append(out.ActiveEngagements, supplierActiveEngagement{
			ID: row.BidID, Type: "Bidding", ItemName: row.ItemName, Stage: "Invitation",
			Date: row.Deadline, Status: "Waiting", sortAt: insightTime(row.Deadline),
		})
	}
	for _, row := range active {
		out.ActiveEngagements = append(out.ActiveEngagements, supplierActiveEngagement{
			ID: row.BidID, Type: "Bidding", ItemName: row.ItemName, Stage: "Live bid",
			Date: row.Deadline, Status: "Bidding", sortAt: insightTime(row.Deadline),
		})
	}
	for _, row := range approved {
		out.ActiveEngagements = append(out.ActiveEngagements, supplierActiveEngagement{
			ID: row.QuotationID, Type: "Quotation", ItemName: row.ItemName, Stage: "Price approved",
			Date: row.ApprovedAt, Status: row.StatusLabel, sortAt: insightTime(row.ApprovedAt),
		})
	}
	sort.SliceStable(out.ActiveEngagements, func(i, j int) bool {
		return out.ActiveEngagements[i].sortAt.After(out.ActiveEngagements[j].sortAt)
	})
	if len(out.ActiveEngagements) > 5 {
		out.ActiveEngagements = out.ActiveEngagements[:5]
	}

	c.JSON(http.StatusOK, out)
}

func insightTime(value *time.Time) time.Time {
	if value == nil {
		return time.Time{}
	}
	return *value
}
