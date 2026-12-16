package models

type OrderExtra struct {
	ImagePath2 string `json:"imagePath2"`
	TotalColor string `json:"totalColor"`
	// Public client-view fields. Empty values keep existing rows compatible.
	PublicFinish         string  `json:"publicFinish"`
	PublicOrigin         string  `json:"publicOrigin"`
	PublicMOQ            int     `json:"publicMoq"`
	PublicUnitPrice      float64 `json:"publicUnitPrice"`
	ProductCO2Kg         float64 `json:"productCo2Kg"`
	IndustryAverageCO2Kg float64 `json:"industryAverageCo2Kg"`
	SMV                  float64 `json:"smv"`
	EPM                  float64 `json:"epm"`
	PayTeam              string  `json:"payTeam"`
	Type                 string  `json:"type"`
	McCost               float64 `json:"mcCost"`
	McCostPtwo           float64 `json:"mcCostPtwo"`
	AvgProduction        float64 `json:"avgProduction"`
	TotalMC              float64 `json:"totalMC"`
	DirectCost           float64 `json:"directCost"`
	Commercial           float64 `json:"commercial"`
	Moq                  float64 `json:"moq"`
	Finance              float64 `json:"finance"`
	Buying               float64 `json:"buying"`
	Commision            float64 `json:"commision"`
	MachineCost          float64 `json:"machineCost"`

	// DN (debit note) cost sheet user input.
	DnSupportingManpower *float64 `json:"dn_supportingManpower"`

	NoOfColor string  `json:"noOfColor"`
	SampleQty float64 `json:"sampleQty"`
	DevType   string  `json:"devType"`
}
