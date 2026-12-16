package services

import (
	models "crud-api/model"
	"fmt"
	"log"
	"strings"
	"time"

	"github.com/google/uuid"
)

// DashboardAudit provides detailed breakdown of dashboard calculations
// CalculationFormulas documents all formulas used
type CalculationFormulas struct {
	Financial       FinancialFormulas       `json:"financial"`
	TaskStatus      TaskStatusFormulas      `json:"task_status"`
	CategoryPending CategoryPendingFormulas `json:"category_pending"`
	PCDStatus       PCDStatusFormulas       `json:"pcd_status"`
	Charts          ChartFormulas           `json:"charts"`
}

type FinancialFormulas struct {
	TotalQty        string `json:"total_qty"`
	TotalFOB        string `json:"total_fob"`
	TotalCM         string `json:"total_cm"`
	AvgFOB          string `json:"avg_fob"`
	AvgCM           string `json:"avg_cm"`
	AvgCMPercent    string `json:"avg_cm_percent"`
	TotalOrders     string `json:"total_orders"`
	OrdersApproved  string `json:"orders_approved"`
	OrdersPending   string `json:"orders_pending"`
	OrdersCompleted string `json:"orders_completed"`
}

type TaskStatusFormulas struct {
	Overview        string   `json:"overview"`
	PendingDaysCalc string   `json:"pending_days_calc"`
	Categories      []string `json:"categories"`
	PriorityRules   []string `json:"priority_rules"`
}

type CategoryPendingFormulas struct {
	Overview             string   `json:"overview"`
	PriceApprovalPending string   `json:"price_approval_pending"`
	PISubmissionPending  string   `json:"pi_submission_pending"`
	PIApprovalPending    string   `json:"pi_approval_pending"`
	Categories           []string `json:"categories"`
}

type PCDStatusFormulas struct {
	Overview       string   `json:"overview"`
	PassCondition  string   `json:"pass_condition"`
	FailCondition  string   `json:"fail_condition"`
	SkipCondition  string   `json:"skip_condition"`
	ItemsChecked   []string `json:"items_checked"`
	PercentageCalc string   `json:"percentage_calc"`
}

type ChartFormulas struct {
	CMBand         CMBandFormula         `json:"cm_band"`
	MachineEarning MachineEarningFormula `json:"machine_earning"`
	EPMCost        EPMCostFormula        `json:"epm_cost"`
	TopProducts    string                `json:"top_products"`
}

type CMBandFormula struct {
	Description string   `json:"description"`
	Bands       []string `json:"bands"`
	Calculation string   `json:"calculation"`
}

type MachineEarningFormula struct {
	Description string   `json:"description"`
	Source      string   `json:"source"`
	Bands       []string `json:"bands"`
	Calculation string   `json:"calculation"`
}

type EPMCostFormula struct {
	Description string   `json:"description"`
	Source      string   `json:"source"`
	Bands       []string `json:"bands"`
	Calculation string   `json:"calculation"`
}

type CalculationSummary struct {
	Step        int    `json:"step"`
	Description string `json:"description"`
	Formula     string `json:"formula"`
	Example     string `json:"example"`
	Result      string `json:"result"`
}

type ValidationSummary struct {
	TaskStatusMatch      bool     `json:"task_status_match"`
	CategoryPendingMatch bool     `json:"category_pending_match"`
	Discrepancies        []string `json:"discrepancies"`
}

type DashboardAudit struct {
	// Calculation Formulas (NEW)
	Formulas CalculationFormulas `json:"formulas"`

	// Filter Information
	Filters FilterInfo `json:"filters"`

	// Raw Data
	TotalProductsFound int              `json:"total_products_found"`
	ProductList        []ProductSummary `json:"product_list"`

	// Financial Calculations
	FinancialBreakdown FinancialAudit `json:"financial_breakdown"`

	// Task Status Breakdown
	TaskStatusBreakdown TaskStatusAudit `json:"task_status_breakdown"`

	// Category Pending Breakdown
	CategoryPendingBreakdown CategoryPendingAudit `json:"category_pending_breakdown"`

	// PCD Status Breakdown
	PCDStatusBreakdown PCDStatusAudit `json:"pcd_status_breakdown"`

	// Chart Data Breakdown
	ChartDataBreakdown ChartDataAudit `json:"chart_data_breakdown"`

	// Final Dashboard Result
	FinalResult models.MerchantDashboard `json:"final_result"`

	// Step-by-step calculation walkthrough
	CalculationWalkthrough []CalculationSummary `json:"calculation_walkthrough"`

	// Validation summary
	ValidationSummary ValidationSummary `json:"validation_summary"`
}

type FilterInfo struct {
	UserIDs  []string `json:"user_ids"`
	Buyer    string   `json:"buyer"`
	Style    string   `json:"style"`
	OrderNo  string   `json:"order_no"`
	Date     string   `json:"date"`
	FromDate string   `json:"from_date"`
	ToDate   string   `json:"to_date"`
	Year     int      `json:"year"`
	Month    int      `json:"month"`
}

type ProductSummary struct {
	ID       uint    `json:"id"`
	OrderNo  string  `json:"order_no"`
	Buyer    string  `json:"buyer"`
	Style    string  `json:"style"`
	Qty      int     `json:"qty"`
	FOB      float64 `json:"fob"`
	CM       float64 `json:"cm_percent"`
	MCCost   float64 `json:"mc_cost"`
	EPM      float64 `json:"epm"`
	Status   string  `json:"status"`
	PCDDate  string  `json:"pcd_date"`
	Shipment string  `json:"shipment"`

	// Item counts
	FabricCount  int `json:"fabric_count"`
	TrimCount    int `json:"trim_count"`
	PackingCount int `json:"packing_count"`
	MisCount     int `json:"mis_count"`
	OtherCount   int `json:"other_count"`
}

type FinancialAudit struct {
	TotalQty        int64   `json:"total_qty"`
	TotalQtyCalc    string  `json:"total_qty_calc"`
	TotalFOB        float64 `json:"total_fob"`
	TotalFOBCalc    string  `json:"total_fob_calc"`
	TotalCM         float64 `json:"total_cm"`
	TotalCMCalc     string  `json:"total_cm_calc"`
	TotalOrders     int     `json:"total_orders"`
	OrdersApproved  int     `json:"orders_approved"`
	OrdersPending   int     `json:"orders_pending"`
	OrdersCompleted int     `json:"orders_completed"`
}

type TaskStatusAudit struct {
	CriticalPending     int                   `json:"critical_pending"`
	LatePending         int                   `json:"late_pending"`
	WithinTime          int                   `json:"within_time"`
	ItemBreakdown       []ItemStatusBreakdown `json:"item_breakdown"`
	CalculationExamples []string              `json:"calculation_examples"`
}

type ItemStatusBreakdown struct {
	ProductID   uint    `json:"product_id"`
	OrderNo     string  `json:"order_no"`
	ItemType    string  `json:"item_type"` // "Fabric", "Trim", etc.
	ItemIndex   int     `json:"item_index"`
	Status      string  `json:"status"`
	PendingType string  `json:"pending_type"` // "Price", "PI Submission", "PI Approval"
	Days        float64 `json:"days"`
	Category    string  `json:"category"` // "Critical", "Late", "Within Time"
	Reason      string  `json:"reason"`
	SubmitDate  string  `json:"submit_date"`
	CurrentDate string  `json:"current_date"`
}

type CategoryPendingAudit struct {
	Fabric         CategoryBreakdown `json:"fabric"`
	Trim           CategoryBreakdown `json:"trim"`
	Packing        CategoryBreakdown `json:"packing"`
	OtherCharge    CategoryBreakdown `json:"other_charge"`
	Subcontracting CategoryBreakdown `json:"subcontracting"`
	GrandTotal     CategoryBreakdown `json:"grand_total"`
}

type CategoryBreakdown struct {
	PriceApprovalPending int      `json:"price_approval_pending"`
	PISubmissionPending  int      `json:"pi_submission_pending"`
	PIApprovalPending    int      `json:"pi_approval_pending"`
	Examples             []string `json:"examples"`
}

type PCDStatusAudit struct {
	PassCount     int                `json:"pass_count"`
	FailedCount   int                `json:"failed_count"`
	SkippedCount  int                `json:"skipped_count"`
	PassPercent   float64            `json:"pass_percent"`
	FailedPercent float64            `json:"failed_percent"`
	Breakdown     []PCDItemBreakdown `json:"breakdown"`
	Examples      []string           `json:"examples"`
}

type PCDItemBreakdown struct {
	ProductID   uint               `json:"product_id"`
	OrderNo     string             `json:"order_no"`
	PCDDate     string             `json:"pcd_date"`
	Result      string             `json:"result"` // "Pass", "Failed", "Skipped"
	Reason      string             `json:"reason"`
	PIApprovals []PIApprovalDetail `json:"pi_approvals"`
}

type PIApprovalDetail struct {
	ItemType    string `json:"item_type"`
	ItemIndex   int    `json:"item_index"`
	ApproveDate string `json:"approve_date"`
	Comparison  string `json:"comparison"`
}

type ChartDataAudit struct {
	CMBand             string `json:"cm_band_calc"`
	MachineEarning     string `json:"machine_earning_calc"`
	EPMCost            string `json:"epm_cost_calc"`
	TopProducts        string `json:"top_products_calc"`
	OrderShipmentChart string `json:"order_shipment_chart_calc"`
}

// AuditDashboardCalculation performs a detailed audit of dashboard calculations
func (s *DashboardService) AuditDashboardCalculation(
	targetUserIDs []uuid.UUID,
	buyer *string,
	style *string,
	orderNo *string,
	date *string,
	fromDate *string,
	toDate *string,
	year *int,
	month *int,
) (*DashboardAudit, error) {

	audit := &DashboardAudit{}

	// Generate formulas first
	audit.Formulas = s.generateCalculationFormulas()

	// Record filters
	audit.Filters = FilterInfo{
		UserIDs: make([]string, len(targetUserIDs)),
	}
	for i, uid := range targetUserIDs {
		audit.Filters.UserIDs[i] = uid.String()
	}
	if buyer != nil {
		audit.Filters.Buyer = *buyer
	}
	if style != nil {
		audit.Filters.Style = *style
	}
	if orderNo != nil {
		audit.Filters.OrderNo = *orderNo
	}
	if date != nil {
		audit.Filters.Date = *date
	}
	if fromDate != nil {
		audit.Filters.FromDate = *fromDate
	}
	if toDate != nil {
		audit.Filters.ToDate = *toDate
	}
	if year != nil {
		audit.Filters.Year = *year
	}
	if month != nil {
		audit.Filters.Month = *month
	}

	// Build query (same as calculateDashboardData)
	query := s.db.
		Preload("Fabrics.PIData").
		Preload("Trims.PIData").
		Preload("Packing.PIData").
		Preload("Mis.PIData").
		Preload("Other.PIData").
		Where("products.user_id IN ?", targetUserIDs).
		Where("products.status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"})

	// Apply filters
	if buyer != nil && *buyer != "" {
		query = query.Where("products.buyer = ?", *buyer)
	}
	if style != nil && *style != "" {
		query = query.Where("products.style = ?", *style)
	}
	if orderNo != nil && *orderNo != "" {
		query = query.Where("products.order_no = ?", *orderNo)
	}
	if date != nil && *date != "" {
		parsedDate, err := time.Parse("2006-01-02", *date)
		if err == nil {
			query = query.Where("DATE(products.created_at) = ?", parsedDate.Format("2006-01-02"))
		}
	} else if fromDate != nil && toDate != nil && *fromDate != "" && *toDate != "" {
		parsedFrom, err1 := time.Parse("2006-01-02", *fromDate)
		parsedTo, err2 := time.Parse("2006-01-02", *toDate)
		if err1 == nil && err2 == nil {
			query = query.Where("products.created_at BETWEEN ? AND ?", parsedFrom, parsedTo.Add(23*time.Hour+59*time.Minute+59*time.Second))
		}
	}
	if year != nil && *year > 0 {
		query = query.Where("EXTRACT(YEAR FROM products.created_at) = ?", *year)
	}
	if month != nil && *month > 0 && *month <= 12 {
		query = query.Where("EXTRACT(MONTH FROM products.created_at) = ?", *month)
	}

	var products []models.Product
	err := query.Find(&products).Error
	if err != nil {
		return nil, err
	}

	audit.TotalProductsFound = len(products)

	// Build product summaries
	for _, p := range products {
		audit.ProductList = append(audit.ProductList, ProductSummary{
			ID:           p.ID,
			OrderNo:      p.OrderNo,
			Buyer:        p.Buyer,
			Style:        p.Style,
			Qty:          p.Qty,
			FOB:          p.Fob,
			CM:           p.CmPercent,
			MCCost:       p.McCost,
			EPM:          p.EPM,
			Status:       p.Status,
			PCDDate:      p.Pcddate,
			Shipment:     p.Shipment,
			FabricCount:  len(p.Fabrics),
			TrimCount:    len(p.Trims),
			PackingCount: len(p.Packing),
			MisCount:     len(p.Mis),
			OtherCount:   len(p.Other),
		})
	}

	// Financial Breakdown
	audit.FinancialBreakdown = s.auditFinancialCalc(products)

	// Task Status Breakdown
	audit.TaskStatusBreakdown = s.auditTaskStatus(products)

	// Category Pending Breakdown
	audit.CategoryPendingBreakdown = s.auditCategoryPending(products)

	// PCD Status Breakdown
	audit.PCDStatusBreakdown = s.auditPCDStatus(products)

	// Chart Data Breakdown
	audit.ChartDataBreakdown = s.auditChartData(products)

	// Calculate actual dashboard result
	dashboardData, _, err := s.calculateDashboardData(targetUserIDs, buyer, style, orderNo, date, fromDate, toDate, year, month)
	if err != nil {
		return nil, err
	}
	audit.FinalResult = *dashboardData

	//Generate calculation walkthrough
	audit.CalculationWalkthrough = s.generateCalculationWalkthrough(products, audit)

	// Validate consistency
	audit.ValidationSummary = s.validateAudit(audit, dashboardData)

	return audit, nil
}

func (s *DashboardService) auditFinancialCalc(products []models.Product) FinancialAudit {
	fa := FinancialAudit{}

	var qtyCalc, fobCalc, cmCalc []string

	for _, p := range products {
		fa.TotalQty += int64(p.Qty)
		qtyCalc = append(qtyCalc, fmt.Sprintf("%d", p.Qty))

		fa.TotalFOB += p.Fob
		fobCalc = append(fobCalc, fmt.Sprintf("%.2f", p.Fob))

		fa.TotalCM += p.Cm
		cmCalc = append(cmCalc, fmt.Sprintf("%.2f", p.Cm))

		fa.TotalOrders++

		switch p.Status {
		case "400_cs_ceo_approved":
			fa.OrdersApproved++
		case "100_cs_draft":
			fa.OrdersPending++
		case "505_pi_approved":
			fa.OrdersCompleted++
		}
	}

	fa.TotalQtyCalc = strings.Join(qtyCalc, " + ")
	fa.TotalFOBCalc = strings.Join(fobCalc, " + ")
	fa.TotalCMCalc = strings.Join(cmCalc, " + ")

	return fa
}

func (s *DashboardService) auditTaskStatus(products []models.Product) TaskStatusAudit {
	tsa := TaskStatusAudit{}

	log.Printf("🔍 AUDIT: Starting Task Status Audit for %d products", len(products))
	currentDate := time.Now().Format("2006-01-02 15:04:05")

	for _, p := range products {
		log.Printf("🔍 AUDIT: Product %s (ID: %d)", p.OrderNo, p.ID)

		// Check Fabrics
		for i, fabric := range p.Fabrics {
			days := checkItemPendingDays(fabric.PIData, fabric.Status, p.Submitdate, fabric.Itemsubmitdate)
			log.Printf("🔍 AUDIT: Fabric[%d] Status=%s, Days=%.2f", i, fabric.Status, days)

			if days != -1 {
				if days < 0 {
					days = 0
				}

				var category string
				if days > 10 {
					tsa.CriticalPending++
					category = "Critical"
					log.Printf("✅ AUDIT: Fabric[%d] -> CRITICAL (%.2f days)", i, days)
				} else if days > 5 {
					tsa.LatePending++
					category = "Late"
					log.Printf("✅ AUDIT: Fabric[%d] -> LATE (%.2f days)", i, days)
				} else {
					tsa.WithinTime++
					category = "Within Time"
					log.Printf("✅ AUDIT: Fabric[%d] -> WITHIN TIME (%.2f days)", i, days)
				}

				pendingType := s.getPendingType(fabric.Status)

				// Determine which date was actually used
				submitDate := ""
				if fabric.Status == "pending" ||
					fabric.Status == "700_cad_approved" ||
					fabric.Status == "750_cad_sendback" ||
					fabric.Status == "6300_pq_sp_audit_rv" ||
					fabric.Status == "6400_pq_ceo_set_target" ||
					fabric.Status == "6500_pq_sp2_posted" ||
					fabric.Status == "6600_pq_sp2_audit_rv" {
					// Priority 1: Price pending → uses product submit date
					submitDate = p.Submitdate

				} else if fabric.Status == "600_pq_fixing" {
					// Priority 2: PI Submission pending → uses item submit date
					submitDate = fabric.Itemsubmitdate

				} else if fabric.Status == "500_pi_send" || fabric.Status == "501_pi_rv_audit" {
					// Priority 3: PI Approval pending → uses FIRST valid PI submit date
					for _, pi := range fabric.PIData {
						if pi.SubmitDate != "" {
							submitDate = pi.SubmitDate
							break
						}
					}
				}

				tsa.ItemBreakdown = append(tsa.ItemBreakdown, ItemStatusBreakdown{
					ProductID:   p.ID,
					OrderNo:     p.OrderNo,
					ItemType:    "Fabric",
					ItemIndex:   i,
					Status:      fabric.Status,
					PendingType: pendingType,
					Days:        days,
					Category:    category,
					Reason:      fmt.Sprintf("%.2f days pending", days),
					SubmitDate:  submitDate,
					CurrentDate: currentDate,
				})
			}
		}

		// Check Trims
		for i, trim := range p.Trims {
			days := checkItemPendingDays(trim.PIData, trim.Status, p.Submitdate, trim.Itemsubmitdate)
			log.Printf("🔍 AUDIT: Trim[%d] Status=%s, Days=%.2f", i, trim.Status, days)

			if days != -1 {
				if days < 0 {
					days = 0
				}

				var category string
				if days > 10 {
					tsa.CriticalPending++
					category = "Critical"
					log.Printf("✅ AUDIT: Trim[%d] -> CRITICAL (%.2f days)", i, days)
				} else if days > 5 {
					tsa.LatePending++
					category = "Late"
					log.Printf("✅ AUDIT: Trim[%d] -> LATE (%.2f days)", i, days)
				} else {
					tsa.WithinTime++
					category = "Within Time"
					log.Printf("✅ AUDIT: Trim[%d] -> WITHIN TIME (%.2f days)", i, days)
				}

				pendingType := s.getPendingType(trim.Status)

				// Determine which date was actually used
				submitDate := ""
				if trim.Status == "pending" ||
					trim.Status == "700_cad_approved" ||
					trim.Status == "750_cad_sendback" ||
					trim.Status == "6300_pq_sp_audit_rv" ||
					trim.Status == "6400_pq_ceo_set_target" ||
					trim.Status == "6500_pq_sp2_posted" ||
					trim.Status == "6600_pq_sp2_audit_rv" {
					// Priority 1: Price pending → uses product submit date
					submitDate = p.Submitdate

				} else if trim.Status == "600_pq_fixing" {
					// Priority 2: PI Submission pending → uses item submit date
					submitDate = trim.Itemsubmitdate

				} else if trim.Status == "500_pi_send" || trim.Status == "501_pi_rv_audit" {
					// Priority 3: PI Approval pending → uses FIRST valid PI submit date
					for _, pi := range trim.PIData {
						if pi.SubmitDate != "" {
							submitDate = pi.SubmitDate
							break
						}
					}
				}

				tsa.ItemBreakdown = append(tsa.ItemBreakdown, ItemStatusBreakdown{
					ProductID:   p.ID,
					OrderNo:     p.OrderNo,
					ItemType:    "Trim",
					ItemIndex:   i,
					Status:      trim.Status,
					PendingType: pendingType,
					Days:        days,
					Category:    category,
					Reason:      fmt.Sprintf("%.2f days pending", days),
					SubmitDate:  submitDate,
					CurrentDate: currentDate,
				})
			}
		}

		// Check Packing
		for i, packing := range p.Packing {
			days := checkItemPendingDays(packing.PIData, packing.Status, p.Submitdate, packing.Itemsubmitdate)
			log.Printf("🔍 AUDIT: Packing[%d] Status=%s, Days=%.2f", i, packing.Status, days)

			if days != -1 {
				if days < 0 {
					days = 0
				}

				var category string
				if days > 10 {
					tsa.CriticalPending++
					category = "Critical"
					log.Printf("✅ AUDIT: Packing[%d] -> CRITICAL (%.2f days)", i, days)
				} else if days > 5 {
					tsa.LatePending++
					category = "Late"
					log.Printf("✅ AUDIT: Packing[%d] -> LATE (%.2f days)", i, days)
				} else {
					tsa.WithinTime++
					category = "Within Time"
					log.Printf("✅ AUDIT: Packing[%d] -> WITHIN TIME (%.2f days)", i, days)
				}

				pendingType := s.getPendingType(packing.Status)

				// Determine which date was actually used
				submitDate := ""
				if packing.Status == "pending" ||
					packing.Status == "700_cad_approved" ||
					packing.Status == "750_cad_sendback" ||
					packing.Status == "6300_pq_sp_audit_rv" ||
					packing.Status == "6400_pq_ceo_set_target" ||
					packing.Status == "6500_pq_sp2_posted" ||
					packing.Status == "6600_pq_sp2_audit_rv" {
					// Priority 1: Price pending → uses product submit date
					submitDate = p.Submitdate

				} else if packing.Status == "600_pq_fixing" {
					// Priority 2: PI Submission pending → uses item submit date
					submitDate = packing.Itemsubmitdate

				} else if packing.Status == "500_pi_send" || packing.Status == "501_pi_rv_audit" {
					// Priority 3: PI Approval pending → uses FIRST valid PI submit date
					for _, pi := range packing.PIData {
						if pi.SubmitDate != "" {
							submitDate = pi.SubmitDate
							break
						}
					}
				}

				tsa.ItemBreakdown = append(tsa.ItemBreakdown, ItemStatusBreakdown{
					ProductID:   p.ID,
					OrderNo:     p.OrderNo,
					ItemType:    "Packing",
					ItemIndex:   i,
					Status:      packing.Status,
					PendingType: pendingType,
					Days:        days,
					Category:    category,
					Reason:      fmt.Sprintf("%.2f days pending", days),
					SubmitDate:  submitDate,
					CurrentDate: currentDate,
				})
			}
		}

		// Check Mis
		for i, mis := range p.Mis {
			days := checkItemPendingDays(mis.PIData, mis.Status, p.Submitdate, mis.Itemsubmitdate)
			log.Printf("🔍 AUDIT: Mis[%d] Status=%s, Days=%.2f", i, mis.Status, days)

			if days != -1 {
				if days < 0 {
					days = 0
				}

				var category string
				if days > 10 {
					tsa.CriticalPending++
					category = "Critical"
					log.Printf("✅ AUDIT: Mis[%d] -> CRITICAL (%.2f days)", i, days)
				} else if days > 5 {
					tsa.LatePending++
					category = "Late"
					log.Printf("✅ AUDIT: Mis[%d] -> LATE (%.2f days)", i, days)
				} else {
					tsa.WithinTime++
					category = "Within Time"
					log.Printf("✅ AUDIT: Mis[%d] -> WITHIN TIME (%.2f days)", i, days)
				}

				pendingType := s.getPendingType(mis.Status)

				// Determine which date was actually used
				submitDate := ""
				if mis.Status == "pending" ||
					mis.Status == "700_cad_approved" ||
					mis.Status == "750_cad_sendback" ||
					mis.Status == "6300_pq_sp_audit_rv" ||
					mis.Status == "6400_pq_ceo_set_target" ||
					mis.Status == "6500_pq_sp2_posted" ||
					mis.Status == "6600_pq_sp2_audit_rv" {
					// Priority 1: Price pending → uses product submit date
					submitDate = p.Submitdate

				} else if mis.Status == "600_pq_fixing" {
					// Priority 2: PI Submission pending → uses item submit date
					submitDate = mis.Itemsubmitdate

				} else if mis.Status == "500_pi_send" || mis.Status == "501_pi_rv_audit" {
					// Priority 3: PI Approval pending → uses FIRST valid PI submit date
					for _, pi := range mis.PIData {
						if pi.SubmitDate != "" {
							submitDate = pi.SubmitDate
							break
						}
					}
				}

				tsa.ItemBreakdown = append(tsa.ItemBreakdown, ItemStatusBreakdown{
					ProductID:   p.ID,
					OrderNo:     p.OrderNo,
					ItemType:    "Mis",
					ItemIndex:   i,
					Status:      mis.Status,
					PendingType: pendingType,
					Days:        days,
					Category:    category,
					Reason:      fmt.Sprintf("%.2f days pending", days),
					SubmitDate:  submitDate,
					CurrentDate: currentDate,
				})
			}
		}

		// Check Other
		for i, other := range p.Other {
			days := checkItemPendingDays(other.PIData, other.Status, p.Submitdate, other.Itemsubmitdate)
			log.Printf("🔍 AUDIT: Other[%d] Status=%s, Days=%.2f", i, other.Status, days)

			if days != -1 {
				if days < 0 {
					days = 0
				}

				var category string
				if days > 10 {
					tsa.CriticalPending++
					category = "Critical"
					log.Printf("✅ AUDIT: Other[%d] -> CRITICAL (%.2f days)", i, days)
				} else if days > 5 {
					tsa.LatePending++
					category = "Late"
					log.Printf("✅ AUDIT: Other[%d] -> LATE (%.2f days)", i, days)
				} else {
					tsa.WithinTime++
					category = "Within Time"
					log.Printf("✅ AUDIT: Other[%d] -> WITHIN TIME (%.2f days)", i, days)
				}

				pendingType := s.getPendingType(other.Status)

				// Determine which date was actually used
				submitDate := ""
				if other.Status == "pending" ||
					other.Status == "700_cad_approved" ||
					other.Status == "750_cad_sendback" ||
					other.Status == "6300_pq_sp_audit_rv" ||
					other.Status == "6400_pq_ceo_set_target" ||
					other.Status == "6500_pq_sp2_posted" ||
					other.Status == "6600_pq_sp2_audit_rv" {
					// Priority 1: Price pending → uses product submit date
					submitDate = p.Submitdate

				} else if other.Status == "600_pq_fixing" {
					// Priority 2: PI Submission pending → uses item submit date
					submitDate = other.Itemsubmitdate

				} else if other.Status == "500_pi_send" || other.Status == "501_pi_rv_audit" {
					// Priority 3: PI Approval pending → uses FIRST valid PI submit date
					for _, pi := range other.PIData {
						if pi.SubmitDate != "" {
							submitDate = pi.SubmitDate
							break
						}
					}
				}

				tsa.ItemBreakdown = append(tsa.ItemBreakdown, ItemStatusBreakdown{
					ProductID:   p.ID,
					OrderNo:     p.OrderNo,
					ItemType:    "Other",
					ItemIndex:   i,
					Status:      other.Status,
					PendingType: pendingType,
					Days:        days,
					Category:    category,
					Reason:      fmt.Sprintf("%.2f days pending", days),
					SubmitDate:  submitDate,
					CurrentDate: currentDate,
				})
			}
		}
	}

	log.Printf("🎯 AUDIT FINAL: Critical=%d, Late=%d, WithinTime=%d",
		tsa.CriticalPending, tsa.LatePending, tsa.WithinTime)

	// Add calculation examples
	tsa.CalculationExamples = []string{
		fmt.Sprintf("Critical (>10 days): %d items", tsa.CriticalPending),
		fmt.Sprintf("Late (5-10 days): %d items", tsa.LatePending),
		fmt.Sprintf("Within Time (≤5 days): %d items", tsa.WithinTime),
	}

	return tsa
}

func (s *DashboardService) getPendingType(status string) string {
	if status == "pending" || status == "700_cad_approved" || status == "750_cad_sendback" {
		return "Price Approval"
	} else if status == "600_pq_fixing" {
		return "PI Submission"
	} else if status == "500_pi_send" || status == "501_pi_rv_audit" {
		return "PI Approval"
	}
	return "Unknown"
}

func (s *DashboardService) auditCategoryPending(products []models.Product) CategoryPendingAudit {
	cpa := CategoryPendingAudit{}

	for _, p := range products {
		// Process Fabrics
		fabricCounts := calculateCategoryCount(p.Fabrics)
		cpa.Fabric.PriceApprovalPending += fabricCounts.PriceApprovalPending
		cpa.Fabric.PISubmissionPending += fabricCounts.PISubmissionPending
		cpa.Fabric.PIApprovalPending += fabricCounts.PIApprovalPending

		// Add examples for first 3 products
		if len(cpa.Fabric.Examples) < 3 && (fabricCounts.PriceApprovalPending > 0 || fabricCounts.PISubmissionPending > 0 || fabricCounts.PIApprovalPending > 0) {
			cpa.Fabric.Examples = append(cpa.Fabric.Examples,
				fmt.Sprintf("Product %s: Price=%d, PISubmit=%d, PIApprove=%d",
					p.OrderNo, fabricCounts.PriceApprovalPending, fabricCounts.PISubmissionPending, fabricCounts.PIApprovalPending))
		}

		// Process Trims
		trimCounts := calculateCategoryCount(p.Trims)
		cpa.Trim.PriceApprovalPending += trimCounts.PriceApprovalPending
		cpa.Trim.PISubmissionPending += trimCounts.PISubmissionPending
		cpa.Trim.PIApprovalPending += trimCounts.PIApprovalPending

		if len(cpa.Trim.Examples) < 3 && (trimCounts.PriceApprovalPending > 0 || trimCounts.PISubmissionPending > 0 || trimCounts.PIApprovalPending > 0) {
			cpa.Trim.Examples = append(cpa.Trim.Examples,
				fmt.Sprintf("Product %s: Price=%d, PISubmit=%d, PIApprove=%d",
					p.OrderNo, trimCounts.PriceApprovalPending, trimCounts.PISubmissionPending, trimCounts.PIApprovalPending))
		}

		// Process Packing
		packingCounts := calculateCategoryCount(p.Packing)
		cpa.Packing.PriceApprovalPending += packingCounts.PriceApprovalPending
		cpa.Packing.PISubmissionPending += packingCounts.PISubmissionPending
		cpa.Packing.PIApprovalPending += packingCounts.PIApprovalPending

		if len(cpa.Packing.Examples) < 3 && (packingCounts.PriceApprovalPending > 0 || packingCounts.PISubmissionPending > 0 || packingCounts.PIApprovalPending > 0) {
			cpa.Packing.Examples = append(cpa.Packing.Examples,
				fmt.Sprintf("Product %s: Price=%d, PISubmit=%d, PIApprove=%d",
					p.OrderNo, packingCounts.PriceApprovalPending, packingCounts.PISubmissionPending, packingCounts.PIApprovalPending))
		}

		// Process Other (as Other Charge)
		otherCounts := calculateCategoryCount(p.Other)
		cpa.OtherCharge.PriceApprovalPending += otherCounts.PriceApprovalPending
		cpa.OtherCharge.PISubmissionPending += otherCounts.PISubmissionPending
		cpa.OtherCharge.PIApprovalPending += otherCounts.PIApprovalPending

		if len(cpa.OtherCharge.Examples) < 3 && (otherCounts.PriceApprovalPending > 0 || otherCounts.PISubmissionPending > 0 || otherCounts.PIApprovalPending > 0) {
			cpa.OtherCharge.Examples = append(cpa.OtherCharge.Examples,
				fmt.Sprintf("Product %s: Price=%d, PISubmit=%d, PIApprove=%d",
					p.OrderNo, otherCounts.PriceApprovalPending, otherCounts.PISubmissionPending, otherCounts.PIApprovalPending))
		}

		// Process Mis (as Subcontracting)
		misCounts := calculateCategoryCount(p.Mis)
		cpa.Subcontracting.PriceApprovalPending += misCounts.PriceApprovalPending
		cpa.Subcontracting.PISubmissionPending += misCounts.PISubmissionPending
		cpa.Subcontracting.PIApprovalPending += misCounts.PIApprovalPending

		if len(cpa.Subcontracting.Examples) < 3 && (misCounts.PriceApprovalPending > 0 || misCounts.PISubmissionPending > 0 || misCounts.PIApprovalPending > 0) {
			cpa.Subcontracting.Examples = append(cpa.Subcontracting.Examples,
				fmt.Sprintf("Product %s: Price=%d, PISubmit=%d, PIApprove=%d",
					p.OrderNo, misCounts.PriceApprovalPending, misCounts.PISubmissionPending, misCounts.PIApprovalPending))
		}
	}

	// Calculate Grand Total
	cpa.GrandTotal.PriceApprovalPending = cpa.Fabric.PriceApprovalPending +
		cpa.Trim.PriceApprovalPending +
		cpa.Packing.PriceApprovalPending +
		cpa.OtherCharge.PriceApprovalPending +
		cpa.Subcontracting.PriceApprovalPending

	cpa.GrandTotal.PISubmissionPending = cpa.Fabric.PISubmissionPending +
		cpa.Trim.PISubmissionPending +
		cpa.Packing.PISubmissionPending +
		cpa.OtherCharge.PISubmissionPending +
		cpa.Subcontracting.PISubmissionPending

	cpa.GrandTotal.PIApprovalPending = cpa.Fabric.PIApprovalPending +
		cpa.Trim.PIApprovalPending +
		cpa.Packing.PIApprovalPending +
		cpa.OtherCharge.PIApprovalPending +
		cpa.Subcontracting.PIApprovalPending

	return cpa
}
func (s *DashboardService) auditPCDStatus(products []models.Product) PCDStatusAudit {
	psa := PCDStatusAudit{}

	for _, p := range products {
		passed, failed, shouldCheck := checkProductApproveStatus(p)

		breakdown := PCDItemBreakdown{
			ProductID: p.ID,
			OrderNo:   p.OrderNo,
			PCDDate:   p.Pcddate,
		}

		if shouldCheck {
			if passed {
				psa.PassCount++
				breakdown.Result = "Pass"
				breakdown.Reason = "All PI approve dates ≤ PCD date"
			} else if failed {
				psa.FailedCount++
				breakdown.Result = "Failed"
				breakdown.Reason = "At least one PI approve date > PCD date"
			}

			// Collect PI approval details
			for _, fabric := range p.Fabrics {
				for _, pi := range fabric.PIData {
					if pi.ApproveDate != "" {
						breakdown.PIApprovals = append(breakdown.PIApprovals, PIApprovalDetail{
							ItemType:    "Fabric",
							ApproveDate: pi.ApproveDate,
							Comparison:  fmt.Sprintf("%s vs %s", pi.ApproveDate, p.Pcddate),
						})
					}
				}
			}
		} else {
			psa.SkippedCount++
			breakdown.Result = "Skipped"
			breakdown.Reason = "No PCD date or no approved PIs"
		}

		psa.Breakdown = append(psa.Breakdown, breakdown)
	}

	total := psa.PassCount + psa.FailedCount
	if total > 0 {
		psa.PassPercent = (float64(psa.PassCount) / float64(total)) * 100
		psa.FailedPercent = (float64(psa.FailedCount) / float64(total)) * 100
	}

	psa.Examples = []string{
		fmt.Sprintf("Pass: %d products (%.2f%%)", psa.PassCount, psa.PassPercent),
		fmt.Sprintf("Failed: %d products (%.2f%%)", psa.FailedCount, psa.FailedPercent),
		fmt.Sprintf("Skipped: %d products", psa.SkippedCount),
	}

	return psa
}

func (s *DashboardService) auditChartData(products []models.Product) ChartDataAudit {
	cda := ChartDataAudit{}

	var (
		// CM Band counters
		cmAbove40, cm35_40, cm30_35, cmBelow30 int

		// Machine Earning counters
		meAbove42, me40_42, me35_40, me30_35 int
		totalMachineEarning                  float64

		// EPM Cost counters
		epmBelow006, epm006_007, epm007_008, epm008_009, epmAbove009 int
	)

	for _, p := range products {
		// CM Band (matches calculateDashboardData exactly)
		switch {
		case p.CmPercent > 40:
			cmAbove40++
		case p.CmPercent >= 35 && p.CmPercent <= 39.99:
			cm35_40++
		case p.CmPercent >= 30 && p.CmPercent <= 34.99:
			cm30_35++
		case p.CmPercent < 30:
			cmBelow30++
		}

		// Machine Earning
		machineEarningPerPcs := p.McCost
		totalMachineEarning += machineEarningPerPcs
		switch {
		case machineEarningPerPcs > 42:
			meAbove42++
		case machineEarningPerPcs >= 40 && machineEarningPerPcs <= 42:
			me40_42++
		case machineEarningPerPcs >= 35 && machineEarningPerPcs < 40:
			me35_40++
		case machineEarningPerPcs >= 30 && machineEarningPerPcs < 35:
			me30_35++
		}

		// EPM Cost Distribution
		switch {
		case p.EPM < 0.06:
			epmBelow006++
		case p.EPM >= 0.06 && p.EPM < 0.07:
			epm006_007++
		case p.EPM >= 0.07 && p.EPM < 0.08:
			epm007_008++
		case p.EPM >= 0.08 && p.EPM < 0.09:
			epm008_009++
		case p.EPM >= 0.09:
			epmAbove009++
		}
	}

	total := float64(len(products))
	avgMachineEarning := totalMachineEarning / total

	cda.CMBand = fmt.Sprintf(
		">40%%: %.1f%%, 35-40%%: %.1f%%, 30-35%%: %.1f%%, <30%%: %.1f%%",
		float64(cmAbove40)/total*100,
		float64(cm35_40)/total*100,
		float64(cm30_35)/total*100,
		float64(cmBelow30)/total*100,
	)

	cda.MachineEarning = fmt.Sprintf(
		">42: %.1f%%, 40-42: %.1f%%, 35-40: %.1f%%, 30-35: %.1f%%, Avg: %.2f",
		float64(meAbove42)/total*100,
		float64(me40_42)/total*100,
		float64(me35_40)/total*100,
		float64(me30_35)/total*100,
		avgMachineEarning,
	)

	cda.EPMCost = fmt.Sprintf(
		"<0.06: %.1f%%, 0.06-0.07: %.1f%%, 0.07-0.08: %.1f%%, 0.08-0.09: %.1f%%, >0.09: %.1f%%",
		float64(epmBelow006)/total*100,
		float64(epm006_007)/total*100,
		float64(epm007_008)/total*100,
		float64(epm008_009)/total*100,
		float64(epmAbove009)/total*100,
	)

	cda.TopProducts = "Top 7 products by quantity (sorted descending)"

	return cda
}

func (s *DashboardService) generateCalculationFormulas() CalculationFormulas {
	return CalculationFormulas{
		Financial: FinancialFormulas{
			TotalQty:        "Sum of all product quantities: SUM(product.qty)",
			TotalFOB:        "Sum of all product FOB values: SUM(product.fob)",
			TotalCM:         "Sum of all product CM values: SUM(product.cm)",
			AvgFOB:          "Total FOB / Total Orders",
			AvgCM:           "Total CM / Total Orders",
			AvgCMPercent:    "(Total CM / Total FOB) × 100",
			TotalOrders:     "Count of all products matching filters",
			OrdersApproved:  "Count where product.status = '400_cs_ceo_approved'",
			OrdersPending:   "Count where product.status = '100_cs_draft'",
			OrdersCompleted: "Count where product.status = '505_pi_approved'",
		},
		TaskStatus: TaskStatusFormulas{
			Overview:        "Counts items (not products) by pending days. Each item in Fabrics, Trims, Packing, Mis, Other is checked individually.",
			PendingDaysCalc: "Days = (Current Date - Submit Date). Uses absolute value to handle dates.",
			Categories: []string{
				"Critical Pending: days > 10",
				"Late Pending: days > 5 AND days ≤ 10",
				"Within Time: days ≤ 5",
			},
			PriorityRules: []string{
				"Priority 1 - Price Approval Pending: item.status = 'pending' OR '700_cad_approved' OR '750_cad_sendback' OR '6300_pq_sp_audit_rv' OR '6400_pq_ceo_set_target' OR '6500_pq_sp2_posted' OR '6600_pq_sp2_audit_rv'",
				"  → Days = Current Date - product.submitdate",
				"Priority 2 - PI Submission Pending: item.status = '600_pq_fixing'",
				"  → Days = Current Date - item.itemsubmitdate",
				"Priority 3 - PI Approval Pending: item.status = '500_pi_send' OR '501_pi_rv_audit'",
				"  → Days = Current Date - pi.submitdate",
				"Note: Only ONE priority applies per item. If price is pending, other statuses are ignored.",
			},
		},
		CategoryPending: CategoryPendingFormulas{
			Overview:             "Counts items by category (Fabric, Trim, Packing, Other, Mis) and pending type. Each item can be in only ONE pending state.",
			PriceApprovalPending: "Count where item.status = 'pending' OR '700_cad_approved' OR '750_cad_sendback' OR '6300_pq_sp_audit_rv' OR '6400_pq_ceo_set_target' OR '6500_pq_sp2_posted' OR '6600_pq_sp2_audit_rv'",
			PISubmissionPending:  "Count where item.status = '600_pq_fixing'",
			PIApprovalPending:    "Count where item.status = '500_pi_send' OR '501_pi_rv_audit'",
			Categories: []string{
				"Fabric: All items from product.fabrics[]",
				"Trim (Stitching Trims): All items from product.trims[]",
				"Packing: All items from product.packing[]",
				"Other Charge: All items from product.other[]",
				"Subcontracting: All items from product.mis[]",
				"Grand Total: Sum of all categories",
			},
		},
		PCDStatus: PCDStatusFormulas{
			Overview:      "Checks if products met their PCD (Planned Cut Date) deadline. Only checks Fabrics and Trims items.",
			PassCondition: "ALL PI approve dates ≤ PCD date",
			FailCondition: "ANY PI approve date > PCD date",
			SkipCondition: "Product has no PCD date OR no PI approve dates",
			ItemsChecked: []string{
				"Fabrics: All items in product.fabrics[]",
				"Trims: All items in product.trims[]",
				"Other items (Packing, Mis, Other): NOT checked",
			},
			PercentageCalc: "Pass% = (Pass Count / Total Checked) × 100, Failed% = (Failed Count / Total Checked) × 100",
		},
		Charts: ChartFormulas{
			CMBand: CMBandFormula{
				Description: "Distribution of products by CM percentage",
				Bands: []string{
					"Above 40%: product.cm_percent > 40",
					"35-40%: product.cm_percent >= 35 AND <= 39.99",
					"30-35%: product.cm_percent >= 30 AND <= 34.99",
					"Below 30%: product.cm_percent < 30",
				},
				Calculation: "Each band = (Count in band / Total Products) × 100",
			},
			MachineEarning: MachineEarningFormula{
				Description: "Distribution of products by machine cost per piece",
				Source:      "Uses product.mc_cost (machine cost per piece)",
				Bands: []string{
					"Above 42: product.mc_cost > 42",
					"40-42: product.mc_cost >= 40 AND <= 42",
					"35-40: product.mc_cost >= 35 AND < 40",
					"30-35: product.mc_cost >= 30 AND < 35",
				},
				Calculation: "Each band = (Count in band / Total Products) × 100, Avg = SUM(mc_cost) / Total Products",
			},
			EPMCost: EPMCostFormula{
				Description: "Distribution of products by EPM (Earnings Per Minute)",
				Source:      "Uses product.epm",
				Bands: []string{
					"Below 0.06: product.epm < 0.06",
					"0.06-0.07: product.epm >= 0.06 AND < 0.07",
					"0.07-0.08: product.epm >= 0.07 AND < 0.08",
					"0.08-0.09: product.epm >= 0.08 AND < 0.09",
					"Above 0.09: product.epm >= 0.09",
				},
				Calculation: "Each band = (Count in band / Total Products) × 100",
			},
			TopProducts: "Top 7 products sorted by quantity (descending): Sort products by qty DESC, take first 7",
		},
	}
}

func (s *DashboardService) generateCalculationWalkthrough(products []models.Product, audit *DashboardAudit) []CalculationSummary {
	walkthrough := []CalculationSummary{}

	// Step 1: Data Collection
	walkthrough = append(walkthrough, CalculationSummary{
		Step:        1,
		Description: "Fetch Products from Database",
		Formula:     "SELECT * FROM products WHERE user_id IN (?) AND status IN ('400_cs_ceo_approved', '520_pi_add_cs') AND [filters]",
		Example:     fmt.Sprintf("Found %d products matching filters", len(products)),
		Result:      fmt.Sprintf("%d products", len(products)),
	})

	// Step 2: Financial Aggregation
	totalQty := int64(0)
	totalFOB := 0.0
	totalCM := 0.0
	for _, p := range products {
		totalQty += int64(p.Qty)
		totalFOB += p.Fob
		totalCM += p.Cm
	}

	walkthrough = append(walkthrough, CalculationSummary{
		Step:        2,
		Description: "Calculate Total Quantity",
		Formula:     "SUM(product.qty) for all products",
		Example:     fmt.Sprintf("%d + %d + ... = %d", products[0].Qty, products[len(products)-1].Qty, totalQty),
		Result:      fmt.Sprintf("%d units", totalQty),
	})

	walkthrough = append(walkthrough, CalculationSummary{
		Step:        3,
		Description: "Calculate Total FOB",
		Formula:     "SUM(product.fob) for all products",
		Example:     fmt.Sprintf("%.2f + %.2f + ... = %.2f", products[0].Fob, products[len(products)-1].Fob, totalFOB),
		Result:      fmt.Sprintf("$%.2f", totalFOB),
	})

	walkthrough = append(walkthrough, CalculationSummary{
		Step:        4,
		Description: "Calculate Average FOB",
		Formula:     "Total FOB / Total Orders",
		Example:     fmt.Sprintf("%.2f / %d = %.2f", totalFOB, len(products), totalFOB/float64(len(products))),
		Result:      fmt.Sprintf("$%.2f", totalFOB/float64(len(products))),
	})

	// Step 5: Task Status
	walkthrough = append(walkthrough, CalculationSummary{
		Step:        5,
		Description: "Calculate Task Status - Count pending items",
		Formula:     "For each item in all products: Calculate pending days → Categorize (>10=Critical, >5=Late, ≤5=WithinTime)",
		Example:     fmt.Sprintf("Critical=%d, Late=%d, WithinTime=%d", audit.TaskStatusBreakdown.CriticalPending, audit.TaskStatusBreakdown.LatePending, audit.TaskStatusBreakdown.WithinTime),
		Result:      fmt.Sprintf("Total: %d items checked", audit.TaskStatusBreakdown.CriticalPending+audit.TaskStatusBreakdown.LatePending+audit.TaskStatusBreakdown.WithinTime),
	})

	// Step 6: Category Pending
	grandTotal := audit.CategoryPendingBreakdown.GrandTotal
	walkthrough = append(walkthrough, CalculationSummary{
		Step:        6,
		Description: "Calculate Category Pending - Count by type",
		Formula:     "For each item: Check status → Count if Price/PI Submission/PI Approval pending",
		Example:     fmt.Sprintf("Price=%d, PISubmit=%d, PIApprove=%d", grandTotal.PriceApprovalPending, grandTotal.PISubmissionPending, grandTotal.PIApprovalPending),
		Result:      fmt.Sprintf("Total: %d pending items", grandTotal.PriceApprovalPending+grandTotal.PISubmissionPending+grandTotal.PIApprovalPending),
	})

	// Step 7: PCD Status
	walkthrough = append(walkthrough, CalculationSummary{
		Step:        7,
		Description: "Calculate PCD Status - Check deadline compliance",
		Formula:     "For each product with PCD date: Compare all PI approve dates with PCD date",
		Example:     fmt.Sprintf("Pass=%d, Failed=%d (%.1f%% pass rate)", audit.PCDStatusBreakdown.PassCount, audit.PCDStatusBreakdown.FailedCount, audit.PCDStatusBreakdown.PassPercent),
		Result:      fmt.Sprintf("Pass: %.1f%%, Failed: %.1f%%", audit.PCDStatusBreakdown.PassPercent, audit.PCDStatusBreakdown.FailedPercent),
	})

	// Step 8: CM Band
	walkthrough = append(walkthrough, CalculationSummary{
		Step:        8,
		Description: "Calculate CM Band Distribution",
		Formula:     "Count products in each CM% range → Calculate percentage",
		Example:     "Products grouped by: >40%, 35-40%, 30-35%, <30%",
		Result:      fmt.Sprintf("Distribution: %s", audit.ChartDataBreakdown.CMBand),
	})

	// Step 9: Averages
	avgFOB := totalFOB / float64(len(products))
	avgCM := totalCM / float64(len(products))
	avgCMPercent := (totalCM / totalFOB) * 100

	walkthrough = append(walkthrough, CalculationSummary{
		Step:        9,
		Description: "Calculate Averages",
		Formula:     "Avg FOB = Total FOB / Orders, Avg CM = Total CM / Orders, Avg CM% = (Total CM / Total FOB) × 100",
		Example:     fmt.Sprintf("AvgFOB: %.2f/%d=%.2f, AvgCM: %.2f/%d=%.2f, AvgCM%%: (%.2f/%.2f)×100=%.2f%%", totalFOB, len(products), avgFOB, totalCM, len(products), avgCM, totalCM, totalFOB, avgCMPercent),
		Result:      fmt.Sprintf("Avg FOB: $%.2f, Avg CM: $%.2f, Avg CM%%: %.2f%%", avgFOB, avgCM, avgCMPercent),
	})

	return walkthrough
}

func (s *DashboardService) validateAudit(audit *DashboardAudit, dashboardData *models.MerchantDashboard) ValidationSummary {
	vs := ValidationSummary{
		Discrepancies: []string{},
	}

	// Check Task Status
	auditTotal := audit.TaskStatusBreakdown.CriticalPending + audit.TaskStatusBreakdown.LatePending + audit.TaskStatusBreakdown.WithinTime
	dashTotal := dashboardData.TaskStatus.CriticalPending + dashboardData.TaskStatus.LatePending + dashboardData.TaskStatus.WithinTime

	if audit.TaskStatusBreakdown.CriticalPending != dashboardData.TaskStatus.CriticalPending {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Task Status Critical Mismatch: Audit=%d, Dashboard=%d",
				audit.TaskStatusBreakdown.CriticalPending, dashboardData.TaskStatus.CriticalPending))
	}

	if audit.TaskStatusBreakdown.LatePending != dashboardData.TaskStatus.LatePending {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Task Status Late Mismatch: Audit=%d, Dashboard=%d",
				audit.TaskStatusBreakdown.LatePending, dashboardData.TaskStatus.LatePending))
	}

	if audit.TaskStatusBreakdown.WithinTime != dashboardData.TaskStatus.WithinTime {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Task Status Within Time Mismatch: Audit=%d, Dashboard=%d",
				audit.TaskStatusBreakdown.WithinTime, dashboardData.TaskStatus.WithinTime))
	}

	if auditTotal != dashTotal {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Task Status Total Mismatch: Audit=%d, Dashboard=%d",
				auditTotal, dashTotal))
	}

	vs.TaskStatusMatch = audit.TaskStatusBreakdown.CriticalPending == dashboardData.TaskStatus.CriticalPending &&
		audit.TaskStatusBreakdown.LatePending == dashboardData.TaskStatus.LatePending &&
		audit.TaskStatusBreakdown.WithinTime == dashboardData.TaskStatus.WithinTime

	// Check Category Pending
	auditGrandTotal := audit.CategoryPendingBreakdown.GrandTotal.PriceApprovalPending +
		audit.CategoryPendingBreakdown.GrandTotal.PISubmissionPending +
		audit.CategoryPendingBreakdown.GrandTotal.PIApprovalPending

	dashGrandTotal := dashboardData.CategoryPending.GrandTotal.PriceApprovalPending +
		dashboardData.CategoryPending.GrandTotal.PISubmissionPending +
		dashboardData.CategoryPending.GrandTotal.PIApprovalPending

	if audit.CategoryPendingBreakdown.GrandTotal.PriceApprovalPending != dashboardData.CategoryPending.GrandTotal.PriceApprovalPending {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Category Price Approval Mismatch: Audit=%d, Dashboard=%d",
				audit.CategoryPendingBreakdown.GrandTotal.PriceApprovalPending,
				dashboardData.CategoryPending.GrandTotal.PriceApprovalPending))
	}

	if audit.CategoryPendingBreakdown.GrandTotal.PISubmissionPending != dashboardData.CategoryPending.GrandTotal.PISubmissionPending {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Category PI Submission Mismatch: Audit=%d, Dashboard=%d",
				audit.CategoryPendingBreakdown.GrandTotal.PISubmissionPending,
				dashboardData.CategoryPending.GrandTotal.PISubmissionPending))
	}

	if audit.CategoryPendingBreakdown.GrandTotal.PIApprovalPending != dashboardData.CategoryPending.GrandTotal.PIApprovalPending {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Category PI Approval Mismatch: Audit=%d, Dashboard=%d",
				audit.CategoryPendingBreakdown.GrandTotal.PIApprovalPending,
				dashboardData.CategoryPending.GrandTotal.PIApprovalPending))
	}

	if auditGrandTotal != dashGrandTotal {
		vs.Discrepancies = append(vs.Discrepancies,
			fmt.Sprintf("Category Total Mismatch: Audit=%d, Dashboard=%d",
				auditGrandTotal, dashGrandTotal))
	}

	vs.CategoryPendingMatch = auditGrandTotal == dashGrandTotal

	if len(vs.Discrepancies) == 0 {
		vs.Discrepancies = append(vs.Discrepancies, "All calculations match perfectly! ✅")
	}

	return vs
}
