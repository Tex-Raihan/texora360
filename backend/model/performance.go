package models

import (
	"time"

	"github.com/google/uuid"
	"gorm.io/gorm"
)

type Performance struct {
	BaseModel

	// Role Information (instead of department)
	Role string `json:"role" gorm:"type:varchar(100);not null;index"` // IE, Merchandising, Audit, CEO, Sourcing, CAD

	// Entity Information (what work was done)
	EntityType string `json:"entity_type" gorm:"type:varchar(50);not null"` // product, item, fabric, trim, pi, etc.
	EntityID   int    `json:"entity_id" gorm:"type:int;not null;index"`

	// Time Tracking
	Date          time.Time  `json:"date" gorm:"type:date;not null;index"`         // When task was assigned
	AssignedTime  time.Time  `json:"assigned_time" gorm:"type:timestamp;not null"` // When work should be done
	CompletedTime *time.Time `json:"completed_time" gorm:"type:timestamp"`         // When work was actually done

	// Status
	Status string `json:"status" gorm:"type:varchar(50);not null;default:'pending'"` // pending, completed, delayed, in_progress

	// Performance Calculation (auto-calculated)
	IsOnTime   bool    `json:"is_on_time" gorm:"default:false"`
	Percentage float64 `json:"percentage" gorm:"type:decimal(5,2);default:0"` // Performance percentage

	// Optional Context
	Notes string `json:"notes" gorm:"type:text"`
}

// Table name
func (Performance) TableName() string {
	return "performances"
}

// BeforeUpdate hook to calculate performance when status changes to completed
func (p *Performance) BeforeUpdate(tx *gorm.DB) error {
	if p.Status == "completed" && p.CompletedTime != nil {
		p.calculatePerformance()
	}
	return nil
}

// Calculate performance percentage based on assigned time vs completed time
func (p *Performance) calculatePerformance() {
	if p.CompletedTime == nil {
		p.Percentage = 0
		p.IsOnTime = false
		return
	}

	// Check if completed on time or before
	if p.CompletedTime.Before(p.AssignedTime) || p.CompletedTime.Equal(p.AssignedTime) {
		p.IsOnTime = true
		p.Percentage = 100
		return
	}

	// Calculate delay
	delay := p.CompletedTime.Sub(p.AssignedTime)
	assignedDuration := p.AssignedTime.Sub(p.Date)

	if assignedDuration > 0 {
		delayPercentage := (delay.Hours() / assignedDuration.Hours()) * 100
		p.Percentage = max(0, 100-delayPercentage)
	} else {
		p.Percentage = 0
	}

	p.IsOnTime = false
}

func max(a, b float64) float64 {
	if a > b {
		return a
	}
	return b
}

// Helper struct for aggregated role performance (for graph display)
type RolePerformanceSummary struct {
	Role             string  `json:"role"`
	TotalTasks       int64   `json:"total_tasks"`
	CompletedOnTime  int64   `json:"completed_on_time"`
	OnTimePercentage float64 `json:"on_time_percentage"`
	AvgPerformance   float64 `json:"avg_performance"`
}

// Query to get role-wise performance summary
func GetRolePerformanceSummary(db *gorm.DB, startDate, endDate time.Time) ([]RolePerformanceSummary, error) {
	var results []RolePerformanceSummary

	err := db.Model(&Performance{}).
		Select(`
			role,
			COUNT(*) as total_tasks,
			SUM(CASE WHEN is_on_time = true THEN 1 ELSE 0 END) as completed_on_time,
			ROUND(AVG(CASE WHEN is_on_time = true THEN 100 ELSE 0 END), 0) as on_time_percentage,
			ROUND(AVG(percentage), 2) as avg_performance
		`).
		Where("date BETWEEN ? AND ?", startDate, endDate).
		Where("status = ?", "completed").
		Group("role").
		Scan(&results).Error

	return results, err
}

// Query to get individual user performance
func GetUserPerformance(db *gorm.DB, userID uuid.UUID, startDate, endDate time.Time) ([]Performance, error) {
	var performances []Performance

	err := db.Where("user_id = ?", userID).
		Where("date BETWEEN ? AND ?", startDate, endDate).
		Order("date DESC").
		Find(&performances).Error

	return performances, err
}
