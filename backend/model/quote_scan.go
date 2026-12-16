package models

import (
	"time"

	"gorm.io/datatypes"
)

// QuoteScan records a public hang-tag QR "Email Me" send: who requested the
// quote, for which item, from where, and when.
type QuoteScan struct {
	ID        uint   `gorm:"primaryKey;autoIncrement" json:"id"`
	ProductID uint   `json:"productId" gorm:"index"`
	ItemName  string `json:"itemName"`
	Style     string `json:"style"`
	// Email is deprecated in favor of EmailTo; kept read-only for old rows.
	Email               string         `json:"email"`
	EmailTo             datatypes.JSON `json:"emailTo" gorm:"type:jsonb"` // []string
	EmailCC             datatypes.JSON `json:"emailCC" gorm:"type:jsonb"` // []string
	Location            string         `json:"location"`
	Qty                 int            `json:"qty"`
	Fob                 float64        `json:"fob"`
	EstimatedOrderValue float64        `json:"estimatedOrderValue"`
	ScannedAt           time.Time      `json:"scannedAt"`
	CreatedAt           time.Time      `json:"createdAt"`
}
