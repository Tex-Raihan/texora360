package models

type FeasibilityModel struct {
	ProductID                     uint    `json:"productId" gorm:"uniqueIndex"`
	DollarRate                    float64 `json:"dollarRate"`
	Buyer                         string  `json:"buyer"`
	Style                         string  `json:"style"`
	ItemDes                       string  `json:"itemDes"`
	PlanProdFactory               string  `json:"planProdFactory"`
	Season                        string  `json:"season"`
	Target                        float64 `json:"target"`
	ReqDays                       float64 `json:"reqDays"`
	TargetCM                      float64 `json:"targetCM"`
	Qty                           float64 `json:"qty"`
	Machine                       float64 `json:"machine"`
	Helper                        float64 `json:"helper"`
	ReqSMV                        float64 `json:"reqSMV"`
	AntieffTarget                 float64 `json:"antieffTarget"`
	ProdPerHrs                    float64 `json:"prodperhrs"`
	WorkHrsDay                    float64 `json:"workhrsDay"`
	AvrProdDay                    float64 `json:"avrprodDay"`
	WorkDayMonth                  float64 `json:"workDayMonth"`
	ProdCostMachinePerMonth       float64 `json:"prodCostMachineperMonth"`
	DayMachineCost                float64 `json:"dayMachineCost"`
	CostMinTk                     float64 `json:"costMintk"`
	CostMinDollar                 float64 `json:"costMindollar"`
	DayLineCostMachineUse         float64 `json:"dayLineCostMachineUse"`
	ConcernStyle                  float64 `json:"concernStyle"`
	ConcernStyleMachineUseReqDays float64 `json:"concernStyleMachineuseReqdays"`
	ConcernStyleProdDaySetupTime  float64 `json:"concernStyleProdDaySetuptime"`
	ProductionCostIncurredStyle   float64 `json:"productionCostIncurredStyle"`
	PerPieceUnitCost              float64 `json:"perPieceUnitcost"`
	BreakevenCM                   float64 `json:"breakevenCM"`
	ReqCMStyle                    float64 `json:"reqCMstyle"`
	ProjectedCM                   float64 `json:"projectedCM"`
	ProfitLossPerPc               float64 `json:"profitLossperpPc"`
	TotalTargetEff                float64 `json:"totalTargetEff"`
	TotalProductionDay            float64 `json:"totalproductionDay"`
	TotalSetupLossHr              float64 `json:"totalsetupLosshr"`
	TotalUtilizedHr               float64 `json:"totalutilizedhr"`
	Antisetupdayline              float64 `json:"antisetupdayline"`
	BaseModel
}
