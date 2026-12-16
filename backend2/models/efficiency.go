package models

import "gorm.io/gorm"

type Efficiency struct {
	BaseModel

	MinSMV     float64 `json:"minSMV"     gorm:"column:min_smv"     validate:"min=0"`
	MaxSMV     float64 `json:"maxSMV"     gorm:"column:max_smv"     validate:"min=0,gtefield=MinSMV"`
	FirstDay   int     `json:"firstDay"   gorm:"column:first_day"   validate:"min=0,max=100"`
	SecondDay  int     `json:"secondDay"  gorm:"column:second_day"  validate:"min=0,max=100"`
	ThirdDay   int     `json:"thirdDay"   gorm:"column:third_day"   validate:"min=0,max=100"`
	FourthDay  int     `json:"fourthDay"  gorm:"column:fourth_day"  validate:"min=0,max=100"`
	FifthDay   int     `json:"fifthDay"   gorm:"column:fifth_day"   validate:"min=0,max=100"`
	SixthDay   int     `json:"sixthDay"   gorm:"column:sixth_day"   validate:"min=0,max=100"`
	SeventhDay int     `json:"seventhDay" gorm:"column:seventh_day" validate:"min=0,max=100"`
	EightthDay int     `json:"eightthDay" gorm:"column:eighth_day"  validate:"min=0,max=100"`
	NinethDay  int     `json:"ninethDay"  gorm:"column:ninth_day"   validate:"min=0,max=100"`
	TenthDay   int     `json:"tenthDay"   gorm:"column:tenth_day"   validate:"min=0,max=100"`
}

func (Efficiency) TableName() string { return "efficiencies" }

func (e *Efficiency) Validate() error { return validateStruct(e) }

func (e *Efficiency) BeforeCreate(_ *gorm.DB) error { return e.Validate() }
func (e *Efficiency) BeforeUpdate(_ *gorm.DB) error { return e.Validate() }
