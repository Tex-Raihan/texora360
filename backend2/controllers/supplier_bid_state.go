package controllers

import (
	"backend2/config"
	"backend2/models"
	"github.com/gin-gonic/gin"
	"log"
	"time"
)

// Push only supplier-visible state, never the staff event DTO.
func publishPortalBidState(e *models.BiddingEvent) {
	if Hub() == nil {
		return
	}
	var users []uint
	if err := config.DB.Table("suppliers AS s").
		Joins("JOIN bidding_invites i ON i.supplier_id = s.id AND i.deleted_at IS NULL").
		Where("i.bidding_event_id = ? AND s.deleted_at IS NULL AND s.portal_user_id IS NOT NULL", e.ID).
		Distinct().Pluck("s.portal_user_id", &users).Error; err != nil {
		log.Printf("bid state notification: %v", err)
		return
	}
	from := biddingNow()
	if e.PausedAt != nil {
		from = *e.PausedAt
	}
	var remaining int64
	if e.EndAt != nil && e.EndAt.After(from) {
		remaining = int64((e.EndAt.Sub(from) + time.Second - 1) / time.Second)
	}
	data := gin.H{"kind": "supplier_bid.state", "id": e.ID, "paused": e.Paused(), "pausedAt": e.PausedAt, "status": e.Status, "deadline": e.EndAt, "remainingSeconds": remaining}
	for _, user := range users {
		notifyUser(user, data)
	}
}
