package services

import (
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"sort"
	"time"

	"github.com/google/uuid"
	"gorm.io/gorm"
)

type DashboardService struct {
	db *gorm.DB
}

func NewDashboardService(db *gorm.DB) *DashboardService {
	return &DashboardService{db: db}
}

// checkProductApproveStatus checks if product passed or failed based on PI approve dates
// Only checks Fabrics and Trims (Stitching Trims)
func checkProductApproveStatus(product models.Product) (passed bool, failed bool, shouldCheck bool) {
	if product.Pcddate == "" {
		return false, false, false // No PCD date, don't count
	}

	pcdDate, err := time.Parse("02/01/2006", product.Pcddate)
	if err != nil {
		// Try other format
		pcdDate, err = time.Parse("2006-01-02", product.Pcddate)
		if err != nil {
			return false, false, false // Can't parse, don't count
		}
	}

	hasApprovedPI := false // Track if we found any PI with approve date
	hasFailed := false

	// Check Fabrics
	for _, fabric := range product.Fabrics {
		// Check PI approve dates for this fabric
		for _, pi := range fabric.PIData {
			if pi.ApproveDate != "" { // Only process if approve date exists
				hasApprovedPI = true // Mark that we found at least one approved PI

				approveDate, err := parseFlexibleDate(pi.ApproveDate)
				if err != nil {
					continue
				}

				// If PI approve date is AFTER PCD date, product failed
				if approveDate.After(pcdDate) {
					hasFailed = true
					break
				}
			}
		}

		if hasFailed {
			break
		}
	}

	// Check Trims (Stitching Trims) - only if not already failed
	if !hasFailed {
		for _, trim := range product.Trims {
			// Check PI approve dates for this trim
			for _, pi := range trim.PIData {
				if pi.ApproveDate != "" { // Only process if approve date exists
					hasApprovedPI = true // Mark that we found at least one approved PI

					approveDate, err := parseFlexibleDate(pi.ApproveDate)
					if err != nil {
						continue
					}

					// If PI approve date is AFTER PCD date, product failed
					if approveDate.After(pcdDate) {
						hasFailed = true
						break
					}
				}
			}

			if hasFailed {
				break
			}
		}
	}

	// Only count this product if it has at least one PI with approve date
	if !hasApprovedPI {
		return false, false, false // Skip - no approved PIs to check
	}

	if hasFailed {
		return false, true, true // Failed
	}

	return true, false, true // Passed (all PI dates are on or before PCD date)
}

// CalculateAndUpdateDashboard calculates dashboard data for a user
func (s *DashboardService) CalculateAndUpdateDashboard(dashboardOwnerID uuid.UUID,
	targetUserIDs []uuid.UUID,
	buyer *string,
	style *string,
	orderNo *string,
	date *string,
	fromDate *string,
	toDate *string,
	year *int,
	month *int,
) (*models.MerchantDashboard, bool, error) {
	now := time.Now()

	// Get all data (with filters if provided)
	dashboardData, hasData, err := s.calculateDashboardData(targetUserIDs, buyer, style, orderNo, date, fromDate, toDate, year, month)
	if err != nil {
		return nil, false, fmt.Errorf("failed to calculate dashboard data: %w", err)
	}

	// Fetch latest 10 products with filters if provided
	allProducts, _ := s.fetchLatest10Products(targetUserIDs, buyer, style, orderNo, date, fromDate, toDate, year, month)

	// Calculate averages
	dashboardData.CalculateAverages()

	// Set date
	dashboardData.Date = now.Format("02/01/2006")
	dashboardData.AllProducts = allProducts

	// Find or create dashboard
	// dashboard := &models.MerchantDashboard{
	// 	BaseModel: models.BaseModel{
	// 		UserId:     dashboardOwnerID,
	// 		Visibility: true,
	// 	},
	// }

	// // Upsert dashboard data
	// err = s.db.Where("user_id = ?", dashboardOwnerID.String()).
	// 	Assign(*dashboardData).
	// 	FirstOrCreate(dashboard).Error

	// if err != nil {
	// 	return nil, false, fmt.Errorf("failed to save dashboard: %w", err)
	// }

	// return dashboard, hasData, nil
	// Find or create dashboard
	dashboard := &models.MerchantDashboard{}
	result := s.db.Where("user_id = ?", dashboardOwnerID.String()).First(dashboard)

	// Preserve existing record's base fields
	dashboardData.BaseModel = dashboard.BaseModel

	if result.Error != nil {
		// Record doesn't exist, create new
		dashboardData.BaseModel.UserId = dashboardOwnerID
		dashboardData.BaseModel.Visibility = true
		err = s.db.Create(dashboardData).Error
	} else {
		// Record exists - update ALL fields including zero values
		err = s.db.Model(dashboard).Select("*").Updates(dashboardData).Error
	}

	if err != nil {
		return nil, false, fmt.Errorf("failed to save dashboard: %w", err)
	}

	return dashboardData, hasData, nil
}

// calculatedashboardData aggregates product data for a specific year
func (s *DashboardService) calculateDashboardData(targetUserIDs []uuid.UUID,
	buyer *string,
	style *string,
	orderNo *string,
	date *string,
	fromDate *string,
	toDate *string,
	year *int,
	month *int,
) (*models.MerchantDashboard, bool, error) {
	dashboardData := &models.MerchantDashboard{}

	// //WITH THIS (properly dereferencing)
	// log.Printf("🔍 calculatedashboardData - Filters: buyer=%s, style=%s, date=%s, fromDate=%s, toDate=%s",
	// 	stringPtrToString(buyer),
	// 	stringPtrToString(style),
	// 	stringPtrToString(orderNo),
	// 	stringPtrToString(date),
	// 	stringPtrToString(fromDate),
	// 	stringPtrToString(toDate))

	query := s.db.
		Preload("Fabrics.PIData").
		Preload("Trims.PIData").
		Preload("Packing.PIData").
		Preload("Mis.PIData").
		Preload("Other.PIData").
		Where("products.user_id IN ?", targetUserIDs).
		Where("products.status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"})

	// Apply buyer filter (AND operator)
	if buyer != nil && *buyer != "" {
		query = query.Where("products.buyer = ?", *buyer)
	}

	// Apply style filter (AND operator)
	if style != nil && *style != "" {
		query = query.Where("products.style = ?", *style)
	}

	// Apply orderNo filter (AND operator)
	if orderNo != nil && *orderNo != "" {
		query = query.Where("products.order_no = ?", *orderNo)
	}

	// Apply date filters (AND operator)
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

	// Apply year filter
	if year != nil && *year > 0 {
		query = query.Where("EXTRACT(YEAR FROM products.created_at) = ?", *year)
		log.Printf("✅ Filtering by year: %d", *year)
	}

	// Apply month filter
	if month != nil && *month > 0 && *month <= 12 {
		query = query.Where("EXTRACT(MONTH FROM products.created_at) = ?", *month)
		log.Printf("✅ Filtering by month: %d", *month)
	}

	var products []models.Product
	err := query.Find(&products).Error

	if err != nil {
		return nil, false, err
	}

	//Check if data was found
	hasData := len(products) > 0

	if !hasData {
		log.Printf("⚠️ No products found for filters")
		return dashboardData, false, nil //Return empty dashboardData with hasData=false
	}

	// Aggregate data
	var (
		totalSMV, totalEPM float64
		countSMV, countEPM int

		// CM Band counters
		cmAbove40, cm35_40, cm30_35, cmBelow30 int

		// Machine Earning counters
		meAbove42, me40_42, me35_40, me30_35 int
		totalMachineEarning                  float64

		// EPM Cost counters
		epmBelow006, epm006_007, epm007_008, epm008_009, epmAbove009 int

		// Monthly data maps
		pcdMonthlyData      = make(map[string]float64)
		shipmentMonthlyData = make(map[string]float64)
		shipmentFOBData     = make(map[string]float64)

		pcdPass   int
		pcdFailed int
	)

	for _, p := range products {
		// Quantities and financial
		dashboardData.TotalQty += int64(p.Qty)
		dashboardData.TotalFOB += p.MasterLc
		dashboardData.TotalCM += p.TotalCm
		dashboardData.TotalMC += p.TotalMC
		dashboardData.TotalRawMat += p.TotalRawMat
		dashboardData.TotalEarnedCM += p.TotalCmEarn
		dashboardData.TotalTargetCM += p.TotalTargetCM
		dashboardData.TotalBookedCM += p.BookedCM
		dashboardData.TotalProfitLoss += p.Pl
		dashboardData.AvgMCEarning += p.McCost

		// fmt.Printf("product mc cost ---------------->>>>>>>>.. %f", p.McCost)

		// Order counts
		dashboardData.TotalOrders++

		switch p.Status {
		case "400_cs_ceo_approved":
			dashboardData.OrdersApproved++
		case "100_cs_draft":
			dashboardData.OrdersPending++
		case "505_pi_approved":
			dashboardData.OrdersCompleted++
		}

		// SMV and EPM averages
		if p.SMV > 0 {
			totalSMV += p.SMV
			countSMV++
		}
		if p.EPM > 0 {
			totalEPM += p.EPM
			countEPM++
		}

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

		// Machine Earning Analysis (based on McCost or calculate from totalMC/qty)
		machineEarningPerPcs := p.McCost // or p.TotalMC / float64(p.Qty) if needed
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

		// EPM Cost Distribution (based on EPM)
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

		if p.Pcddate != "" {
			pcdMonth := getMonthName(p.Pcddate)
			if pcdMonth != "" {
				pcdMonthlyData[pcdMonth] += p.TotalCmEarn // or p.Cm * float64(p.Qty)
			}
		}

		// Aggregate by Shipment Month
		if p.Shipment != "" {
			shipmentMonth := getMonthName(p.Shipment)
			if shipmentMonth != "" {
				shipmentMonthlyData[shipmentMonth] += p.TotalCmEarn
				shipmentFOBData[shipmentMonth] += p.Fob * float64(p.Qty) // Add this line
			}
		}

		passed, failed, shouldCheck := checkProductApproveStatus(p)
		if shouldCheck {
			if passed {
				pcdPass++
			} else if failed {
				pcdFailed++
			}
		}

	}

	totalPCDItems := pcdPass + pcdFailed
	if totalPCDItems > 0 {
		dashboardData.PCDStatus = models.PCDStatusData{
			PassPercent:   (float64(pcdPass) / float64(totalPCDItems)) * 100,
			FailedPercent: (float64(pcdFailed) / float64(totalPCDItems)) * 100,
		}
	} else {
		dashboardData.PCDStatus = models.PCDStatusData{
			PassPercent:   0,
			FailedPercent: 0,
		}
	}

	// Task Status Calculation
	var criticalPending, latePending, withinTime int
	log.Printf("🔵 Starting Task Status Calculation for %d products", len(products))

	for _, p := range products {
		log.Printf("📦 Processing Product ID: %d", p.ID)
		// Check Fabrics
		log.Printf("  🧵 Checking %d Fabrics", len(p.Fabrics))
		for i, fabric := range p.Fabrics {
			log.Printf("    Fabric[%d] - Status: %s", i, fabric.Status)
			days := checkItemPendingDays(fabric.PIData, fabric.Status, p.Submitdate, fabric.Itemsubmitdate)
			log.Printf("    Fabric[%d] - Returned days: %.2f", i, days)
			if days != -1 { // Only skip if explicitly returned -1 (no pending status)
				// Handle negative days as 0 (item just submitted)
				if days < 0 {
					days = 0
				}

				if days > 10 {
					criticalPending++
				} else if days > 5 {
					latePending++
				} else {
					withinTime++
				}
			}

		}

		// Check Trims
		log.Printf("  ✂️ Checking %d Trims", len(p.Trims))
		for i, trim := range p.Trims {
			log.Printf("    Trim[%d] - Status: %s", i, trim.Status)
			days := checkItemPendingDays(trim.PIData, trim.Status, p.Submitdate, trim.Itemsubmitdate)
			log.Printf("    Trim[%d] - Returned days: %.2f", i, days)
			if days != -1 { // Only skip if explicitly returned -1 (no pending status)
				// Handle negative days as 0 (item just submitted)
				if days < 0 {
					days = 0
				}

				if days > 10 {
					criticalPending++
				} else if days > 5 {
					latePending++
				} else {
					withinTime++
				}
			}
		}

		// Check Packing
		log.Printf("  ✂️ Checking %d Packing", len(p.Packing))
		for i, packing := range p.Packing {
			log.Printf("    Packing[%d] - Status: %s", i, packing.Status)
			days := checkItemPendingDays(packing.PIData, packing.Status, p.Submitdate, packing.Itemsubmitdate)
			log.Printf("    Packing[%d] - Returned days: %.2f", i, days)
			if days != -1 { // Only skip if explicitly returned -1 (no pending status)
				// Handle negative days as 0 (item just submitted)
				if days < 0 {
					days = 0
				}

				if days > 10 {
					criticalPending++
				} else if days > 5 {
					latePending++
				} else {
					withinTime++
				}
			}
		}

		// Check Mis
		log.Printf("  ✂️ Checking %d Mis", len(p.Mis))
		for i, mis := range p.Mis {
			log.Printf("    Mis[%d] - Status: %s", i, mis.Status)
			days := checkItemPendingDays(mis.PIData, mis.Status, p.Submitdate, mis.Itemsubmitdate)
			log.Printf("    Mis[%d] - Returned days: %.2f", i, days)
			if days != -1 { // Only skip if explicitly returned -1 (no pending status)
				// Handle negative days as 0 (item just submitted)
				if days < 0 {
					days = 0
				}

				if days > 10 {
					criticalPending++
				} else if days > 5 {
					latePending++
				} else {
					withinTime++
				}
			}
		}

		// Check Other
		log.Printf("  ✂️ Checking %d Other", len(p.Other))
		for i, other := range p.Other {
			log.Printf("    Other[%d] - Status: %s", i, other.Status)
			days := checkItemPendingDays(other.PIData, other.Status, p.Submitdate, other.Itemsubmitdate)
			log.Printf("    Other[%d] - Returned days: %.2f", i, days)
			if days != -1 { // Only skip if explicitly returned -1 (no pending status)
				// Handle negative days as 0 (item just submitted)
				if days < 0 {
					days = 0
				}

				if days > 10 {
					criticalPending++
				} else if days > 5 {
					latePending++
				} else {
					withinTime++
				}
			}
		}
	}
	log.Printf("🎯 FINAL Task Status: Critical=%d, Late=%d, WithinTime=%d",
		criticalPending, latePending, withinTime)
	// Assign to dashboardData
	dashboardData.TaskStatus = models.TaskStatusData{
		CriticalPending: criticalPending,
		LatePending:     latePending,
		WithinTime:      withinTime,
	}

	categoryPending := models.CategoryPendingData{}

	for _, p := range products {
		// Process Fabrics
		fabricCounts := calculateCategoryCount(p.Fabrics)
		categoryPending.Fabric.PriceApprovalPending += fabricCounts.PriceApprovalPending
		categoryPending.Fabric.PISubmissionPending += fabricCounts.PISubmissionPending
		categoryPending.Fabric.PIApprovalPending += fabricCounts.PIApprovalPending

		// Process Trims
		trimCounts := calculateCategoryCount(p.Trims)
		categoryPending.Trim.PriceApprovalPending += trimCounts.PriceApprovalPending
		categoryPending.Trim.PISubmissionPending += trimCounts.PISubmissionPending
		categoryPending.Trim.PIApprovalPending += trimCounts.PIApprovalPending

		// Process Packing
		packingCounts := calculateCategoryCount(p.Packing)
		categoryPending.Packing.PriceApprovalPending += packingCounts.PriceApprovalPending
		categoryPending.Packing.PISubmissionPending += packingCounts.PISubmissionPending
		categoryPending.Packing.PIApprovalPending += packingCounts.PIApprovalPending

		// Process Other (as Other Charge)
		otherCounts := calculateCategoryCount(p.Other)
		categoryPending.OtherCharge.PriceApprovalPending += otherCounts.PriceApprovalPending
		categoryPending.OtherCharge.PISubmissionPending += otherCounts.PISubmissionPending
		categoryPending.OtherCharge.PIApprovalPending += otherCounts.PIApprovalPending

		// Process Mis (as Subcontracting)
		misCounts := calculateCategoryCount(p.Mis)
		categoryPending.Subcontracting.PriceApprovalPending += misCounts.PriceApprovalPending
		categoryPending.Subcontracting.PISubmissionPending += misCounts.PISubmissionPending
		categoryPending.Subcontracting.PIApprovalPending += misCounts.PIApprovalPending
	}
	// Calculate Grand Total
	categoryPending.GrandTotal.PriceApprovalPending = categoryPending.Fabric.PriceApprovalPending +
		categoryPending.Trim.PriceApprovalPending +
		categoryPending.Packing.PriceApprovalPending +
		categoryPending.OtherCharge.PriceApprovalPending +
		categoryPending.Subcontracting.PriceApprovalPending

	categoryPending.GrandTotal.PISubmissionPending = categoryPending.Fabric.PISubmissionPending +
		categoryPending.Trim.PISubmissionPending +
		categoryPending.Packing.PISubmissionPending +
		categoryPending.OtherCharge.PISubmissionPending +
		categoryPending.Subcontracting.PISubmissionPending

	categoryPending.GrandTotal.PIApprovalPending = categoryPending.Fabric.PIApprovalPending +
		categoryPending.Trim.PIApprovalPending +
		categoryPending.Packing.PIApprovalPending +
		categoryPending.OtherCharge.PIApprovalPending +
		categoryPending.Subcontracting.PIApprovalPending

	// Assign to dashboardData
	dashboardData.CategoryPending = categoryPending

	// Create a copy for sorting
	sortedProducts := make([]models.Product, len(products))
	copy(sortedProducts, products)

	// Sort by quantity descending
	sort.Slice(sortedProducts, func(i, j int) bool {
		return sortedProducts[i].Qty > sortedProducts[j].Qty
	})

	// Get top 7 products
	var topProducts []models.TopProduct
	limit := 7
	if len(sortedProducts) < 7 {
		limit = len(sortedProducts)
	}

	for i := 0; i < limit; i++ {
		var imageURL string
		var imagePaths []string
		if err := json.Unmarshal(sortedProducts[i].ImagePath1, &imagePaths); err == nil && len(imagePaths) > 0 {
			imageURL = imagePaths[0]
		}
		topProducts = append(topProducts, models.TopProduct{
			ImageURL: imageURL,
			Qty:      sortedProducts[i].Qty,
		})
	}

	dashboardData.TopProducts = topProducts

	orderShipmentChart, hasData, err := s.calculateOrderShipmentChart(targetUserIDs, buyer, style, orderNo, date, fromDate, toDate, year, month)
	if err != nil {
		return nil, false, fmt.Errorf("failed to calculate order shipment chart: %w", err)
	}
	dashboardData.OrderShipmentChart = orderShipmentChart

	totalProducts := float64(len(products))

	fmt.Printf("total avg machine earning ---------------->>>>>>>>.. %f", dashboardData.AvgMCEarning)
	if totalProducts > 0 {
		// CM Band percentages
		dashboardData.CMBand = models.CMBandAnalysis{
			Above40:    (float64(cmAbove40) / totalProducts) * 100,
			Range35_40: (float64(cm35_40) / totalProducts) * 100,
			Range30_35: (float64(cm30_35) / totalProducts) * 100,
			Below30:    (float64(cmBelow30) / totalProducts) * 100,
		}

		// Machine Earning percentages
		avgMachineEarning := totalMachineEarning / totalProducts
		dashboardData.MachineEarn = models.MachineEarning{
			Above42:    (float64(meAbove42) / totalProducts) * 100,
			Range40_42: (float64(me40_42) / totalProducts) * 100,
			Range35_40: (float64(me35_40) / totalProducts) * 100,
			Range30_35: (float64(me30_35) / totalProducts) * 100,
			AvgEarning: avgMachineEarning,
		}

		// EPM Cost percentages
		dashboardData.EPMCost = models.EPMCostDistribution{
			Below006:     (float64(epmBelow006) / totalProducts) * 100,
			Range006_007: (float64(epm006_007) / totalProducts) * 100,
			Range007_008: (float64(epm007_008) / totalProducts) * 100,
			Range008_009: (float64(epm008_009) / totalProducts) * 100,
			Above009:     (float64(epmAbove009) / totalProducts) * 100,
		}
	}

	// Convert monthly maps to sorted arrays
	monthOrder := []string{"Jan", "Feb", "Mar", "Apr", "May", "Jun",
		"Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}

	var pcdMonths, shipmentMonths, shipmentFOBMonths []models.MonthlyData

	for _, month := range monthOrder {
		pcdMonths = append(pcdMonths, models.MonthlyData{
			Month: month,
			Value: pcdMonthlyData[month], // Will be 0 if month doesn't exist
		})

		shipmentMonths = append(shipmentMonths, models.MonthlyData{
			Month: month,
			Value: shipmentMonthlyData[month],
		})

		shipmentFOBMonths = append(shipmentFOBMonths, models.MonthlyData{
			Month: month,
			Value: shipmentFOBData[month],
		})
	}

	// Assign to dashboardData
	dashboardData.MonthlyCharts = models.MonthlyChartData{
		PCDMonths:         pcdMonths,
		ShipmentMonths:    shipmentMonths,
		ShipmentFOBMonths: shipmentFOBMonths,
	}

	// Calculate SMV and EPM averages
	if countSMV > 0 {
		dashboardData.AvgSMV = totalSMV
	}
	if countEPM > 0 {
		dashboardData.AvgEPM = totalEPM
	}

	return dashboardData, true, nil

}

func (s *DashboardService) calculateOrderShipmentChart(targetUserIDs []uuid.UUID, buyer *string, style *string, orderNo *string, date *string, fromDate *string, toDate *string, year *int,
	month *int) ([]models.OrderShipmentChart, bool, error) {
	now := time.Now()
	fmt.Printf("[DEBUG] calculateOrderShipmentChart called - userID: %s, current time: %v\n", targetUserIDs, now)

	orderMonthlyData := make(map[string]float64)

	query := s.db.
		Where("products.user_id IN ?", targetUserIDs).
		Where("products.status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"})

	// // Apply year filter only if no date filters
	// if date == nil && fromDate == nil && toDate == nil {
	// 	query = query.Where("EXTRACT(YEAR FROM products.created_at) = ?", year)
	// }

	// Apply buyer filter
	if buyer != nil && *buyer != "" {
		query = query.Where("products.buyer = ?", *buyer)
	}

	// Apply style filter
	if style != nil && *style != "" {
		query = query.Where("products.style = ?", *style)
	}

	// Apply orderNo filter'
	if orderNo != nil && *orderNo != "" {
		query = query.Where("products.order_no = ?", *orderNo)
	}

	// Apply date filters (single date OR range, not both)
	if date != nil && *date != "" {
		// Single date filter
		parsedDate, err := time.Parse("2006-01-02", *date)
		if err == nil {
			query = query.Where("DATE(products.created_at) = ?", parsedDate.Format("2006-01-02"))
		}
	} else if fromDate != nil && toDate != nil && *fromDate != "" && *toDate != "" {
		// Date range filter
		parsedFrom, err1 := time.Parse("2006-01-02", *fromDate)
		parsedTo, err2 := time.Parse("2006-01-02", *toDate)
		if err1 == nil && err2 == nil {
			query = query.Where("products.created_at BETWEEN ? AND ?", parsedFrom, parsedTo)
		}
	}

	// Apply year filter
	if year != nil && *year > 0 {
		query = query.Where("EXTRACT(YEAR FROM products.created_at) = ?", *year)
		log.Printf("✅ Filtering by year: %d", *year)
	}

	// Apply month filter
	if month != nil && *month > 0 && *month <= 12 {
		query = query.Where("EXTRACT(MONTH FROM products.created_at) = ?", *month)
		log.Printf("✅ Filtering by month: %d", *month)
	}

	var products []models.Product
	err := query.Find(&products).Error

	hasData := len(products) > 0

	if err != nil {
		fmt.Printf("[DEBUG] Database query error: %v\n", err)
		return nil, hasData, err
	}

	fmt.Printf("[DEBUG] Found %d products\n", len(products))

	// Aggregate by submit date
	for _, p := range products {
		fmt.Printf("[DEBUG] Product ID: %v, Submitdate: %s, Qty: %d\n", p.ID, p.Submitdate, p.Qty)
		if p.Submitdate != "" {
			submitDate, err := time.Parse("2006-01-02 15:04:05.999999999", p.Submitdate)
			if err == nil {
				monthKey := fmt.Sprintf("%s-%d", submitDate.Month().String()[:3], submitDate.Year())
				orderMonthlyData[monthKey] += float64(p.Qty)
				fmt.Printf("[DEBUG] Added %d to %s, new total: %.0f\n", p.Qty, monthKey, orderMonthlyData[monthKey])
			} else {
				fmt.Printf("[DEBUG] Could not parse month from submitdate: %s\n", p.Submitdate)
			}
		} else {
			fmt.Printf("[DEBUG] Product has empty submitdate\n")
		}
	}

	fmt.Printf("[DEBUG] Monthly aggregated data: %+v\n", orderMonthlyData)

	// monthOrder := []string{"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	// 	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}

	currentMonthIndex := int(now.Month()) - 1
	fmt.Printf("[DEBUG] Current month: %s (index: %d)\n", now.Month(), currentMonthIndex)

	var result []models.OrderShipmentChart

	// Last 6 months
	for i := 5; i >= 0; i-- {
		targetDate := now.AddDate(0, -i, 0)
		month := targetDate.Month().String()[:3] // "Jan", "Feb", etc.

		// Create a key with year-month for accurate lookup
		monthKey := fmt.Sprintf("%s-%d", month, targetDate.Year())

		orderQty := orderMonthlyData[monthKey]
		shipQty := 0.0

		fmt.Printf("[DEBUG] Month %s %d (i=%d): orderQty=%.0f, shipQty=%.0f\n",
			month, targetDate.Year(), i, orderQty, shipQty)

		// Format label like "Order: 12k, Ship: 13k (61k)"
		orderLabel := fmt.Sprintf("Order: %dk, Ship: %dk",
			int(orderQty/1000), int(shipQty/1000))

		result = append(result, models.OrderShipmentChart{
			Month:      month,
			OrderQty:   orderQty,
			ShipQty:    shipQty,
			OrderLabel: orderLabel,
			ShipLabel:  "",
		})
	}

	fmt.Printf("[DEBUG] Final result: %+v\n", result)
	return result, hasData, nil
}

// /// fetchLatest10Products gets the latest 10 products across all years for a user
func (s *DashboardService) fetchLatest10Products(targetUserIDs []uuid.UUID, buyer *string, style *string, orderNo *string, date *string, fromDate *string, toDate *string, year *int, month *int) ([]models.AllProduct, error) {

	// Fetch latest 10 products across all years
	query := s.db.
		Where("products.user_id IN ?", targetUserIDs).
		Where("products.status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"}).
		Limit(10).
		Order("products.created_at DESC")

	//Apply buyer filter
	if buyer != nil && *buyer != "" {
		query = query.Where("products.buyer = ?", *buyer)
	}

	//Apply style filter
	if style != nil && *style != "" {
		query = query.Where("products.style = ?", *style)
	}

	//Apply orderNo filter
	if orderNo != nil && *orderNo != "" {
		query = query.Where("products.order_no = ?", *orderNo)
	}

	//Apply date filters (single date OR range, not both)
	if date != nil && *date != "" {
		// Single date filter
		parsedDate, err := time.Parse("2006-01-02", *date)
		if err == nil {
			query = query.Where("DATE(products.created_at) = ?", parsedDate.Format("2006-01-02"))
		}
	} else if fromDate != nil && toDate != nil && *fromDate != "" && *toDate != "" {
		// Date range filter
		parsedFrom, err1 := time.Parse("2006-01-02", *fromDate)
		parsedTo, err2 := time.Parse("2006-01-02", *toDate)
		if err1 == nil && err2 == nil {
			query = query.Where("products.created_at BETWEEN ? AND ?", parsedFrom, parsedTo)
		}
	}

	// Apply year filter
	if year != nil && *year > 0 {
		query = query.Where("EXTRACT(YEAR FROM products.created_at) = ?", *year)
		log.Printf("✅ Filtering by year: %d", *year)
	}

	// Apply month filter
	if month != nil && *month > 0 && *month <= 12 {
		query = query.Where("EXTRACT(MONTH FROM products.created_at) = ?", *month)
		log.Printf("✅ Filtering by month: %d", *month)
	}

	var products []models.Product
	err := query.Find(&products).Error

	if err != nil {
		return nil, err
	}

	var allProducts []models.AllProduct
	for _, p := range products {
		// Count unique POs and Colors from OrderBreak
		uniquePOs := make(map[string]bool)
		uniqueColors := make(map[string]bool)

		for _, ob := range p.OrderBreak {
			if ob.Po != "" {
				uniquePOs[ob.Po] = true
			}
			if ob.Color != "" {
				uniqueColors[ob.Color] = true
			}
		}

		allProducts = append(allProducts, models.AllProduct{
			ID:             p.ID,
			OrderNo:        p.OrderNo,
			Pcddate:        p.Pcddate,
			Qty:            p.Qty,
			Style:          p.Style,
			Buyer:          p.Buyer,
			Item:           p.Item,
			Fob:            p.Fob,
			Cm:             p.Cm,
			SMV:            p.SMV,
			Shipment:       p.Shipment,
			NumberOfPO:     fmt.Sprintf("%d", len(uniquePOs)),
			NumberOforders: fmt.Sprintf("%d", len(uniqueColors)),
		})
	}

	return allProducts, nil
}

func stringPtrToString(ptr *string) string {
	if ptr == nil {
		return "<nil>"
	}
	return *ptr
}

func checkItemPendingDays(piDataList []models.PIData, itemStatus string, productSubmitdate string, itemSubmitdate string) float64 {
	log.Printf("🔍 checkItemPendingDays called - Status: %s, ProductSubmit: %s, ItemSubmit: %s",
		itemStatus, productSubmitdate, itemSubmitdate)

	// Priority 1: Check Price Approval Pending (earliest stage)
	isPricePending := itemStatus == "pending" || itemStatus == "700_cad_approved" || itemStatus == "750_cad_sendback" || itemStatus == "6300_pq_sp_audit_rv" || itemStatus == "6400_pq_ceo_set_target" || itemStatus == "6500_pq_sp2_posted" || itemStatus == "6600_pq_sp2_audit_rv"
	if isPricePending {
		log.Printf("✅ Price Pending detected")
		if productSubmitdate != "" {
			log.Printf("🔍 Trying to parse productSubmitdate: %s", productSubmitdate)
			submitDate, err := parseFlexibleDate(productSubmitdate)
			if err == nil {
				days := time.Since(submitDate).Hours() / 24
				log.Printf("✅ Price Pending Days calculated: %.2f", days)
				return days
			} else {
				log.Printf("❌ Failed to parse productSubmitdate: %v", err)
			}
		} else {
			log.Printf("⚠️ ProductSubmitdate is EMPTY")
		}
		return -1
	}

	// Priority 2: Check PI Submission Pending (middle stage)
	if itemStatus == "600_pq_fixing" {
		log.Printf("✅ PI Submission Pending detected")
		if itemSubmitdate != "" {
			log.Printf("🔍 Trying to parse itemSubmitdate: %s", itemSubmitdate)
			submitDate, err := parseFlexibleDate(itemSubmitdate)
			if err == nil {
				days := time.Since(submitDate).Hours() / 24
				log.Printf("✅ PI Submission Pending Days calculated: %.2f", days)
				return days
			} else {
				log.Printf("❌ Failed to parse itemSubmitdate: %v", err)
			}
		} else {
			log.Printf("⚠️ ItemSubmitdate is EMPTY")
		}
		return -1
	}

	// Priority 3: Check PI Approval Pending (last stage)
	isPiPending := itemStatus == "500_pi_send" || itemStatus == "501_pi_rv_audit"
	if isPiPending {
		log.Printf("✅ PI Approval Pending detected, checking %d PIs", len(piDataList))
		for i, pi := range piDataList {
			if pi.SubmitDate != "" {
				log.Printf("🔍 Trying to parse PI[%d] SubmitDate: %s", i, pi.SubmitDate)
				submitDate, err := parseFlexibleDate(pi.SubmitDate)
				if err == nil {
					days := time.Since(submitDate).Hours() / 24
					log.Printf("✅ PI Approval Pending Days calculated: %.2f", days)
					return days
				} else {
					log.Printf("❌ Failed to parse PI SubmitDate: %v", err)
				}
			} else {
				log.Printf("⚠️ PI[%d] SubmitDate is EMPTY", i)
			}
		}
	}

	// No pending status or couldn't calculate days
	log.Printf("❌ Returning -1 (no pending status matched or no valid dates)")
	return -1
}

// ItemWithStatus interface - any item type that has Status and PIData
type ItemWithStatus interface {
	models.Fabric | models.Trim | models.Packing | models.Mis | models.Other
}

// Helper to get status and PIData from items
type ItemStatusGetter struct {
	Status string
}

// calculateCategoryCount calculates pending counts for a category
func calculateCategoryCount[T ItemWithStatus](items []T) models.CategoryCount {
	counts := models.CategoryCount{}

	for _, item := range items {
		var itemData ItemStatusGetter

		// Type assertion to extract Status and PIData
		switch v := any(item).(type) {
		case models.Fabric:
			itemData = ItemStatusGetter{Status: v.Status}
		case models.Trim:
			itemData = ItemStatusGetter{Status: v.Status}
		case models.Packing:
			itemData = ItemStatusGetter{Status: v.Status}
		case models.Mis:
			itemData = ItemStatusGetter{Status: v.Status}
		case models.Other:
			itemData = ItemStatusGetter{Status: v.Status}
		}

		// Check PI Submission Pending
		if itemData.Status == "600_pq_fixing" {
			counts.PISubmissionPending++
		}

		// Check Price Approval Pending
		isPricePending := itemData.Status == "pending" || itemData.Status == "700_cad_approved" || itemData.Status == "750_cad_sendback" || itemData.Status == "6300_pq_sp_audit_rv" || itemData.Status == "6400_pq_ceo_set_target" || itemData.Status == "6500_pq_sp2_posted" || itemData.Status == "6600_pq_sp2_audit_rv"
		if isPricePending {
			counts.PriceApprovalPending++
		}

		// Check PI Approval Pending
		if itemData.Status == "500_pi_send" || itemData.Status == "501_pi_rv_audit" {
			counts.PIApprovalPending++
		}

	}

	return counts
}

func parseFlexibleDate(dateStr string) (time.Time, error) {
	formats := []string{
		time.RFC3339Nano,                // 2006-01-02T15:04:05.999999999Z
		time.RFC3339,                    // 2006-01-02T15:04:05Z
		"2006-01-02T15:04:05.999999999", // Without timezone
		"2006-01-02T15:04:05.999999",    // 6 digits
		"2006-01-02T15:04:05.999",       // 3 digits (your format)
		"2006-01-02T15:04:05",           // No milliseconds
		"2006-01-02 15:04:05.999999999", // space separator with nanos
		"2006-01-02 15:04:05.999999",    // space separator with micros
		"2006-01-02 15:04:05.999",       // space separator with millis (your DB format)
		"2006-01-02 15:04:05",           // space separator no millis
		"2006-01-02",                    // Date only
		"02/01/2006",                    // MM/DD/YYYY
	}

	for _, format := range formats {
		if t, err := time.Parse(format, dateStr); err == nil {
			return t, nil
		}
	}

	return time.Time{}, fmt.Errorf("unable to parse date: %s", dateStr)
}
