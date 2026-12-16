package models

type TaskStatusData struct {
	CriticalPending int `json:"critical_pending"`
	LatePending     int `json:"late_pending"`
	WithinTime      int `json:"within_time"`
}

// Category-wise Pending
type CategoryPendingData struct {
	Fabric         CategoryCount `json:"fabric"`
	Trim           CategoryCount `json:"trim"`
	Packing        CategoryCount `json:"packing"`
	OtherCharge    CategoryCount `json:"other_charge"`
	Subcontracting CategoryCount `json:"subcontracting"`
	GrandTotal     CategoryCount `json:"grand_total"`
}

type CategoryCount struct {
	PriceApprovalPending int `json:"price_approval_pending"`
	PISubmissionPending  int `json:"pi_submission_pending"`
	PIApprovalPending    int `json:"pi_approval_pending"`
	// Total                int `json:"total"`
}

// PCD Status
type PCDStatusData struct {
    PassPercent   float64 `json:"pass_percent"`
    FailedPercent float64 `json:"failed_percent"`
}
type CMBandAnalysis struct {
	Above40    float64 `json:"above_40"`    // >40%
	Range35_40 float64 `json:"range_35_40"` // 35-39.99%
	Range30_35 float64 `json:"range_30_35"` // 30-34.99%
	Below30    float64 `json:"below_30"`    // <29.99%
}

type MachineEarning struct {
	Above42    float64 `json:"above_42"`    // >42$
	Range40_42 float64 `json:"range_40_42"` // 40-42$
	Range35_40 float64 `json:"range_35_40"` // 35-40$
	Range30_35 float64 `json:"range_30_35"` // 30-35$
	AvgEarning float64 `json:"avg_earning"` // Average in center
}

type EPMCostDistribution struct {
	Below006     float64 `json:"below_006"`     // <30$
	Range006_007 float64 `json:"range_006_007"` // >0.09
	Range007_008 float64 `json:"range_007_008"` // 0.06-0.07
	Range008_009 float64 `json:"range_008_009"` // 0.08-0.09
	Above009     float64 `json:"above_009"`     // 0.07-0.08
}

type MonthlyData struct {
	Month string  `json:"month"` // "Jan", "Feb", etc.
	Value float64 `json:"value"` // Total CM value
}

type MonthlyChartData struct {
	PCDMonths         []MonthlyData `json:"pcd_months" gorm:"type:jsonb;serializer:json"`
	ShipmentMonths    []MonthlyData `json:"shipment_months" gorm:"type:jsonb;serializer:json"`
	ShipmentFOBMonths []MonthlyData `json:"shipment_fob_months" gorm:"type:jsonb;serializer:json"` //Add this
}

type ProductSpeedometer struct {
	TotalProducts  int     `json:"total_products"`
	PassedProducts int     `json:"passed_products"`
	FailedProducts int     `json:"failed_products"`
	PassedPercent  float64 `json:"passed_percent"`
	FailedPercent  float64 `json:"failed_percent"`
}

type TnaChartItem struct {
	Style     string `json:"style"`
	CreatedAt string `json:"created_at"`
	ShipDate  string `json:"ship_date"`
	Status    string `json:"status"`
}

type OrderShipmentChart struct {
	Month      string  `json:"month"`
	OrderQty   float64 `json:"order_qty"`
	ShipQty    float64 `json:"ship_qty"`
	OrderLabel string  `json:"order_label"` // "Order: 12k, Ship: 13k (61k)"
	ShipLabel  string  `json:"ship_label"`  // for future use
}

type OrderShipmentSummary struct {
	TotalOrder   float64 `json:"total_order"`
	TotalShipped float64 `json:"total_shipped"`
	Shortfall    float64 `json:"shortfall"`
	HitRate      float64 `json:"hit_rate"`
}
type DangerMatrixCell struct {
	Buyer      string `json:"buyer"`
	Under9Days int    `json:"under_9_days"`
	Days10_19  int    `json:"days_10_19"`
	Days20_35  int    `json:"days_20_35"`
	Over35Days int    `json:"over_35_days"`
}

type DangerHighlightMatrix struct {
	Matrix []DangerMatrixCell `json:"matrix"`
}

type DepartmentPerformanceItem struct {
	Role             string  `json:"role"`               // Merchandising, IE, Audit, CEO, Sourcing, CAD
	TotalTasks       int     `json:"total_tasks"`        // Total number of tasks
	CompletedOnTime  int     `json:"completed_on_time"`  // Tasks completed on time
	CompletedDelayed int     `json:"completed_delayed"`  // Tasks completed but delayed
	Pending          int     `json:"pending"`            // Tasks still pending
	OnTimePercentage float64 `json:"on_time_percentage"` // Percentage of on-time completion
	Status           string  `json:"status"`             // "excellent", "good", "warning", "danger"
}

type TopProduct struct {
	ImageURL string `json:"image_url"`
	Qty      int    `json:"qty"`
}

type AllProduct struct {
	ID             uint    `json:"id"`
	OrderNo        string  `json:"orderNo"`
	Pcddate        string  `json:"pcddate"`
	Qty            int     `json:"qty"`
	Style          string  `json:"style"`
	Buyer          string  `json:"buyer"`
	Item           string  `json:"item"`
	Fob            float64 `json:"fob"`
	Cm             float64 `json:"cm"`
	SMV            float64 `json:"smv"`
	Shipment       string  `json:"shipment"`
	NumberOfPO     string  `json:"number_of_po"`
	NumberOforders string  `json:"number_of_orders"`
	
	// Added fields from CostProductModel
	OrderLead        int     `json:"orderLead"`
	ImagePath        string  `json:"imagePath"`
	SalesContract    string  `json:"salesContract"`
	ApprovedDate     string  `json:"approvedDate"`
	ImageSales       string  `json:"imageSales"`
	ImageTach        string  `json:"imageTach"`
	Season           string  `json:"season"`
	PackQty          int     `json:"packQty"`
	PlanLineQty      string  `json:"planLineQty"`
	OrderCreateDate  string  `json:"orderCreateDate"`
	Podate           string  `json:"podate"`
	Assign           *string `json:"assign"`
	Status           *string `json:"status"`
	ImagePath2       string  `json:"imagePath2"`
	TotalColor       string  `json:"totalColor"`
	Epm              float64 `json:"epm"`
	PayTeam          string  `json:"payTeam"`
	Type             string  `json:"type"`
	McCost           float64 `json:"mcCost"`
	McCostPtwo       float64 `json:"mcCostPtwo"`
	AvgProduction    float64 `json:"avgProduction"`
	TotalMC          float64 `json:"totalMC"`
	DirectCost       float64 `json:"directCost"`
	Commercial       float64 `json:"commercial"`
	CmPercent        float64 `json:"cmPercent"`
	CmPercentPtwo    float64 `json:"cmPercentPtwo"`
	Finance          float64 `json:"finance"`
	Buying           float64 `json:"buying"`
	Commision        float64 `json:"commision"`
	MachineCost      float64 `json:"machineCost"`
	Pack             int     `json:"pack"`
	Plannedline      int     `json:"plannedline"`
	BreakevenCM      float64 `json:"breakevenCM"`
	ProductionDays   float64 `json:"productionDays"`
	TotalTargetCM    float64 `json:"totalTargetCM"`
	BookedCM         float64 `json:"bookedCM"`
	PL               float64 `json:"pl"`
	QrCodeUrl        string  `json:"qrCodeUrl"`
	MasterLc         float64 `json:"masterLc"`
	TotalRawMat      float64 `json:"totalRawMat"`
	TotalPiValueAll  float64 `json:"totalPiValueAll"`
	TotalCommercial  float64 `json:"totalCommercial"`
	BuyingComission  float64 `json:"buyingComission"`
	TotalCmValue     float64 `json:"totalCmValue"`
	TotalCmValuePtwo float64 `json:"totalCmValuePtwo"`
	PerPcsCm         float64 `json:"perPcsCm"`
	PerDznCm         float64 `json:"perDznCm"`
	PerPcsCmPtwo     float64 `json:"perPcsCmPtwo"`
	PerDznCmPtwo     float64 `json:"perDznCmPtwo"`
	AdditionalEff    float64 `json:"additionalEff"`
	Comment          *string `json:"comment"`
	TotalCost        *float64 `json:"totalCost"`
	TotalCmEarn      *float64 `json:"totalCmEarn"`
	Submitdate       *string `json:"submitdate"`
}
