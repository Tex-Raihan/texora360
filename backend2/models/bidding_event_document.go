package models

// bidding_event_document.go is the buyer documents a bidding event was
// published with (Buyer Profile spec §2): the buyer's manuals shared with
// suppliers, as they stood when the event went live. The supplier portal
// shows these, so a later Buyer Profile update doesn't silently replace a
// document a bid was published with. BiddingEvent.DocumentsSnapshotAt
// marks the event as snapshotted (also when it had none to take).

// BiddingEventDocument is one buyer document an event was published with:
// the BuyerDocument it was copied from and the revision it had then.
type BiddingEventDocument struct {
	BaseModel
	BiddingEventID  uint   `json:"biddingEventId" gorm:"not null;index"`
	BuyerID         uint   `json:"buyerId" gorm:"not null;index"`
	BuyerDocumentID uint   `json:"buyerDocumentId" gorm:"not null"`
	DocType         string `json:"docType" gorm:"size:60"`
	Title           string `json:"title" gorm:"size:200"`
	Brand           string `json:"brand" gorm:"size:150"`
	DocVersion      string `json:"docVersion" gorm:"size:40"`
	EffectiveDate   string `json:"effectiveDate" gorm:"size:10"`
	FileURL         string `json:"fileUrl"`
}

func (BiddingEventDocument) TableName() string { return "bidding_event_documents" }
