package models

import "time"

// TrimsReview is Consumption Control's review of one trim line of a cost
// sheet (controllers/trims_review_controller.go): the CCT waste the CAD team
// settles on, whether they approve the line, and when it was submitted.
//
// It covers the four "Trims And Others" sections of the Cost Details page —
// Stitching Trims (trim), Packing Trims (packing), Value Addition (mis) and
// Other Charge (other). A line with no row has not been reviewed yet: its
// CCT waste is its costed wastage and it counts as approved.
//
// The table is created by AutoMigrate (config/database.go): it is new, has
// nothing to back-fill and nothing to undo.
type TrimsReview struct {
	ID          uint `json:"id" gorm:"primaryKey;autoIncrement"`
	ItemID      uint `json:"itemId" gorm:"not null;uniqueIndex:ux_trims_reviews_item"`
	CostSheetID uint `json:"costSheetId" gorm:"not null;index"`

	// CctWaste is the wastage % Consumption Control set; nil keeps the
	// costed wastage.
	CctWaste *float64 `json:"cctWaste"`
	Approved bool     `json:"approved" gorm:"not null"`

	// Set when the line is submitted; nil while it is still being reviewed.
	SubmittedAt     *time.Time `json:"submittedAt" gorm:"index"`
	SubmittedByID   uint       `json:"submittedById"`
	SubmittedByName string     `json:"submittedByName"`
	// Status is ReviewStatusCadApproved once submitted, blank before (and
	// on rows submitted before the column existed — read it through
	// SubmittedAt too).
	Status string `json:"status" gorm:"index"`

	UpdatedByID   uint      `json:"updatedById"`
	UpdatedByName string    `json:"updatedByName"`
	CreatedAt     time.Time `json:"createdAt"`
	UpdatedAt     time.Time `json:"updatedAt"`
}

func (TrimsReview) TableName() string { return "trims_reviews" }

// ItemQuery is one question Consumption Control raises on a cost sheet line
// and the merchandiser's answer to it — the Trims And Others query /
// response dialog. A query is open until it is answered; the asker then
// reads the answer (AnswerReadAt) and may confirm it.
//
// The attachment is uploaded first through POST /upload/firebase and only
// its URL, name and size are kept here.
//
// Created by AutoMigrate (config/database.go), like TrimsReview.
type ItemQuery struct {
	ID          uint `json:"id" gorm:"primaryKey;autoIncrement"`
	ItemID      uint `json:"itemId" gorm:"not null;index"`
	CostSheetID uint `json:"costSheetId" gorm:"not null;index"`

	Title       string    `json:"title" gorm:"size:150;not null"`
	Description string    `json:"description" gorm:"type:text"`
	AskedByID   uint      `json:"askedById" gorm:"not null"`
	AskedByName string    `json:"askedByName"`
	AskedAt     time.Time `json:"askedAt" gorm:"not null"`

	Answer         string     `json:"answer" gorm:"type:text"`
	AnsweredByID   uint       `json:"answeredById"`
	AnsweredByName string     `json:"answeredByName"`
	AnsweredAt     *time.Time `json:"answeredAt"`
	AttachmentURL  string     `json:"attachmentUrl"`
	AttachmentName string     `json:"attachmentName"`
	AttachmentSize int64      `json:"attachmentSize"`

	// AnswerReadAt is when the asker opened the answer; an answered query
	// with none is "unread".
	AnswerReadAt *time.Time `json:"answerReadAt"`
	Confirmed    bool       `json:"confirmed" gorm:"not null"`
	ConfirmedAt  *time.Time `json:"confirmedAt"`

	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

func (ItemQuery) TableName() string { return "item_queries" }
