package models

import "time"

type FabricReviewDocument struct {
	ID          uint `json:"id" gorm:"primaryKey;autoIncrement"`
	ItemID      uint `json:"itemId" gorm:"not null;index"`
	CostSheetID uint `json:"costSheetId" gorm:"not null;index"`

	DocumentName string `json:"documentName" gorm:"size:255"`

	// The uploaded file; FileURL is "" while the row has none.
	FileURL  string `json:"fileUrl" gorm:"type:text"`
	FileName string `json:"fileName" gorm:"size:255"`
	FileSize int64  `json:"fileSize"` // bytes; 0 when unknown

	// Set when the file is attached (the card's Upload Date / Upload by);
	// nil while there is no file.
	UploadedAt     *time.Time `json:"uploadedAt"`
	UploadedByID   uint       `json:"uploadedById"`
	UploadedByName string     `json:"uploadedByName"`

	CreatedByID uint      `json:"createdById"`
	CreatedAt   time.Time `json:"createdAt"`
	UpdatedAt   time.Time `json:"updatedAt"`
}
