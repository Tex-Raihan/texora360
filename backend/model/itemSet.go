package models

type ItemSets struct {
	ProductID     uint    `json:"productId" gorm:"uniqueIndex:ux_itemsets_product_item"` // include in unique index
	ItemName      string  `json:"itemName" gorm:"uniqueIndex:ux_itemsets_product_item"`
	SetSMV        float64 `json:"setSMV"`
	SetMC         float64 `json:"setMC"`
	ReqCM         float64 `json:"reqCM"`
	TargetPercent float64 `json:"targetPercent"`
	TargetEff     float64 `json:"targetEff"`
	Target        float64 `json:"target"`
	ReqDays       float64 `json:"reqDays"`
	TargetCM      float64 `json:"targetCM"`
	BaseModel
}
