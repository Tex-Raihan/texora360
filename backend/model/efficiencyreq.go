package models


type EfficiencyReqModel struct {
	MinSMV      float64    	`json:"minSMV"`
	MaxSMV      float64    	`json:"maxSMV"`
	FirstDay    int    		`json:"firstDay"`
	SecondDay   int    		`json:"secondDay"`
	ThirdDay    int    		`json:"thirdDay"`
	FourthDay   int    		`json:"fourthDay"`
	FifthDay    int    		`json:"fifthDay"`
	SixthDay    int    		`json:"sixthDay"`
	SeventhDay  int    		`json:"seventhDay"`
	EightthDay  int    		`json:"eightthDay"`
	NinethDay   int    		`json:"ninethDay"`
	TenthDay    int    		`json:"tenthDay"`
	BaseModel
}
