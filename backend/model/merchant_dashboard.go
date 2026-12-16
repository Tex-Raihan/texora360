package models

// MerchantDashboard represents the main dashboard model
// type MerchantDashboard struct {
// 	CurrentYear YearData `json:"current_year" gorm:"embedded;embeddedPrefix:cy_"`
// 	LastYear    YearData `json:"last_year" gorm:"embedded;embeddedPrefix:ly_"`

// }

type MerchantDashboard struct {
	BaseModel
	Date              string  `json:"date"`
	TotalQty          int64   `json:"total_qty"`
	TotalFOB          float64 `json:"total_fob"`
	AvgFOB           float64  `json:"avg_fob"`
	TotalCM           float64 `json:"total_cm"`
	AvgCM             float64 `json:"avg_cm"`
	AvgCMPercent      float64 `json:"avg_cm_percent"`
	TotalOrders       int     `json:"total_orders"`
	TotalMC           float64 `json:"total_mc"`
	AvgMC             float64 `json:"avg_mc"`
	TotalEarnedCM     float64 `json:"total_earned_cm"`
	TotalTargetCM     float64 `json:"total_target_cm"`
	TotalBookedCM     float64 `json:"total_booked_cm"`
	TotalNominated    float64 `json:"total_nominated"`
	TotalNonNominated float64 `json:"total_non_nominated"`
	AvgMCEarning      float64 `json:"avg_mc_earning"`
	AvgSMV            float64 `json:"avg_smv"`
	AvgEPM            float64 `json:"avg_epm"`
	TotalProfitLoss   float64 `json:"total_profit_loss"`
	TotalRawMat       float64 `json:"total_raw_mat"`
	OrdersApproved    int     `json:"orders_approved"`
	OrdersPending     int     `json:"orders_pending"`
	OrdersCompleted   int     `json:"orders_completed"`

	// Graph data
	CMBand             CMBandAnalysis       `json:"cm_band" gorm:"embedded;embeddedPrefix:cmband_"`
	MachineEarn        MachineEarning       `json:"machine_earning" gorm:"embedded;embeddedPrefix:machine_"`
	EPMCost            EPMCostDistribution  `json:"epm_cost" gorm:"embedded;embeddedPrefix:epm_"`
	MonthlyCharts      MonthlyChartData     `json:"monthly_charts" gorm:"embedded;embeddedPrefix:monthly_"`
	TopProducts        []TopProduct         `json:"top_products" gorm:"type:jsonb;serializer:json"`
	OrderShipmentChart []OrderShipmentChart `json:"order_shipment_chart" gorm:"type:jsonb;serializer:json"`
	AllProducts        []AllProduct         `json:"all_products" gorm:"type:jsonb;serializer:json"`
	TaskStatus         TaskStatusData       `json:"task_status" gorm:"embedded;embeddedPrefix:task_"`
	CategoryPending    CategoryPendingData  `json:"category_pending" gorm:"type:jsonb;serializer:json"`
	PCDStatus          PCDStatusData        `json:"pcd_status" gorm:"embedded;embeddedPrefix:pcd_"`
}

func (yd *MerchantDashboard) CalculateAverages() {
	if yd.TotalOrders > 0 {
		yd.AvgCM = yd.TotalCM / float64(yd.TotalQty)
		yd.AvgFOB = yd.TotalFOB / float64(yd.TotalQty)
		yd.AvgMC = yd.TotalMC / float64(yd.TotalQty)
	}
	if yd.TotalOrders > 0 {
		yd.AvgSMV = yd.AvgSMV / float64(yd.TotalOrders)
		yd.AvgEPM = yd.AvgEPM / float64(yd.TotalOrders)
		if yd.TotalFOB > 0 {
			yd.AvgCMPercent = (yd.TotalCM / yd.TotalFOB) * 100
		}
	}

	if yd.TotalOrders > 0 {
		yd.AvgMCEarning = yd.AvgMCEarning / float64(yd.TotalOrders)
	}

	if yd.TotalRawMat > 0 {
		totalProjected := yd.TotalNominated + yd.TotalNonNominated
		if totalProjected > 0 {
			yd.TotalNominated = (yd.TotalNominated / yd.TotalRawMat) * 100
			yd.TotalNonNominated = (yd.TotalNonNominated / yd.TotalRawMat) * 100
		}
	}
}

//commented out fields are for future use
// ApproveStatus ProductSpeedometer  `json:"approve_status" gorm:"embedded;embeddedPrefix:approve_"`
// TnaChart      []TnaChartItem      `json:"tna_chart" gorm:"type:jsonb;serializer:json"`
// DangerMatrix DangerHighlightMatrix `json:"danger_matrix" gorm:"type:jsonb;serializer:json"`
// //Department Performance Graph
// DepartmentPerformance []DepartmentPerformanceItem `json:"department_performance" gorm:"type:jsonb;serializer:json"`
