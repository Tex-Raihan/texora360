package models

import (
	"errors"
	"strings"

	"gorm.io/gorm"
)

// FeasibilityModel: numeric fields here are computed costing figures, so
// the only meaningful check is "not negative" — none of them have a
// natural upper bound. CostSheetID/Buyer/Style are the identifying fields.
type FeasibilityModel struct {
	CostSheetID                   uint    `json:"costSheetId" gorm:"uniqueIndex" validate:"required"`
	DollarRate                    float64 `json:"dollarRate" validate:"gte=0"`
	Buyer                         string  `json:"buyer" validate:"required"`
	Style                         string  `json:"style" validate:"required"`
	ItemDes                       string  `json:"itemDes"`
	PlanProdFactory               string  `json:"planProdFactory"`
	Season                        string  `json:"season"`
	Target                        float64 `json:"target"`
	ReqDays                       float64 `json:"reqDays" validate:"gte=0"`
	TargetCM                      float64 `json:"targetCM"`
	Qty                           float64 `json:"qty" validate:"gte=0"`
	Machine                       float64 `json:"machine" validate:"gte=0"`
	Helper                        float64 `json:"helper" validate:"gte=0"`
	ReqSMV                        float64 `json:"reqSMV" validate:"gte=0"`
	AntieffTarget                 float64 `json:"antieffTarget"`
	ProdPerHrs                    float64 `json:"prodperhrs" validate:"gte=0"`
	WorkHrsDay                    float64 `json:"workhrsDay" validate:"gte=0"`
	AvrProdDay                    float64 `json:"avrprodDay" validate:"gte=0"`
	WorkDayMonth                  float64 `json:"workDayMonth" validate:"gte=0"`
	ProdCostMachinePerMonth       float64 `json:"prodCostMachineperMonth" validate:"gte=0"`
	DayMachineCost                float64 `json:"dayMachineCost" validate:"gte=0"`
	CostMinTk                     float64 `json:"costMintk" validate:"gte=0"`
	CostMinDollar                 float64 `json:"costMindollar" validate:"gte=0"`
	DayLineCostMachineUse         float64 `json:"dayLineCostMachineUse" validate:"gte=0"`
	ConcernStyle                  float64 `json:"concernStyle"`
	ConcernStyleMachineUseReqDays float64 `json:"concernStyleMachineuseReqdays" validate:"gte=0"`
	ConcernStyleProdDaySetupTime  float64 `json:"concernStyleProdDaySetuptime" validate:"gte=0"`
	ProductionCostIncurredStyle   float64 `json:"productionCostIncurredStyle" validate:"gte=0"`
	PerPieceUnitCost              float64 `json:"perPieceUnitcost" validate:"gte=0"`
	BreakevenCM                   float64 `json:"breakevenCM"`
	ReqCMStyle                    float64 `json:"reqCMstyle"`
	ProjectedCM                   float64 `json:"projectedCM"`
	ProfitLossPerPc               float64 `json:"profitLossperpPc"` // can legitimately be negative (a loss)
	TotalTargetEff                float64 `json:"totalTargetEff"`
	TotalProductionDay            float64 `json:"totalproductionDay" validate:"gte=0"`
	TotalSetupLossHr              float64 `json:"totalsetupLosshr" validate:"gte=0"`
	TotalUtilizedHr               float64 `json:"totalutilizedhr" validate:"gte=0"`
	Antisetupdayline              float64 `json:"antisetupdayline"`

	// BuyerID is the buyer master row, taken with Buyer (its name) from
	// the feasibility's cost sheet (#1852, applyBuyer): whatever buyer a
	// client sends, the sheet's is stored. NULL only for a sheet that has
	// no buyer id itself (a free-text buyer from before buyer ids).
	BuyerID *uint `json:"buyerId" gorm:"index" validate:"-"`
	BaseModel
}

// ImmutableFields: costSheetId is chosen once at creation and never
// changed afterward — see registry.go's CheckCreate wiring for the
// parent-exists check.
func (f *FeasibilityModel) ImmutableFields() []string { return []string{"costSheetId"} }

func (f *FeasibilityModel) Validate() error { return validateStruct(f) }

func (f *FeasibilityModel) BeforeCreate(tx *gorm.DB) error {
	if err := f.applyBuyer(tx); err != nil {
		return err
	}
	return f.Validate()
}

func (f *FeasibilityModel) BeforeUpdate(tx *gorm.DB) error {
	if err := f.applyBuyer(tx); err != nil {
		return err
	}
	return f.Validate()
}

// applyBuyer takes the buyer from the feasibility's cost sheet: its
// buyer_id and name when it has one. A sheet with no buyer id (a legacy
// free-text buyer) leaves BuyerID empty and fills an empty Buyer with the
// sheet's name. An unknown sheet is left to the parent-exists check.
func (f *FeasibilityModel) applyBuyer(tx *gorm.DB) error {
	if f.CostSheetID == 0 {
		return nil
	}
	var sheet struct {
		BuyerID *uint
		Buyer   string
	}
	err := tx.Session(&gorm.Session{NewDB: true}).Model(&CostSheet{}).
		Select("buyer_id, buyer").Where("id = ?", f.CostSheetID).Take(&sheet).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil
	}
	if err != nil {
		return err
	}
	f.BuyerID = sheet.BuyerID
	if sheet.BuyerID != nil || strings.TrimSpace(f.Buyer) == "" {
		f.Buyer = sheet.Buyer
	}
	return nil
}
