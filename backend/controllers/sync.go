package controllers

import (
	"crud-api/config"
	"crud-api/model"
	
	"net/http"
	"sync"
	"time"
	"fmt"

	"github.com/gin-gonic/gin"

)

// Update or insert sync status for a user and model
func UpdateSyncStatus(c *gin.Context) {
	var req struct {
		ModelName string    `json:"model_name"`
	}
	if err := c.BindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	now := time.Now()
	sync := models.SyncStatus{
		ModelName:   req.ModelName,
		LastUpdated: now,
	}

	err := config.DB.
		Where(" model_name = ?",  req.ModelName).
		Assign(sync).
		FirstOrCreate(&sync).Error

	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update sync status"})
		return
	}

	c.JSON(http.StatusOK, sync)
}

// Get Sync status for user & model
func GetSyncStatus(c *gin.Context) {
    var statuses []models.SyncStatus

    if err := config.DB.Find(&statuses).Error; err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
        return
    }

    statusMap := make(map[string]string)
    for _, s := range statuses {
        statusMap[s.ModelName] = s.LastUpdated.UTC().Format(time.RFC3339)
    }

    c.JSON(http.StatusOK, gin.H{"sync_status": statusMap})
}

	// Add to your controllers
	func StreamSyncStatus(c *gin.Context) {
		c.Header("Content-Type", "text/event-stream")
		c.Header("Cache-Control", "no-cache")
		c.Header("Connection", "keep-alive")
		c.Header("Access-Control-Allow-Origin", "*")

		clientChan := make(chan models.SyncStatus)
		syncBroadcaster.Register(clientChan)
		defer syncBroadcaster.Unregister(clientChan)

		ctx := c.Request.Context()
		for {
			select {
			case <-ctx.Done():
				return
			case status := <-clientChan:
				data := fmt.Sprintf("data: {\"model_name\":\"%s\",\"last_updated\":\"%s\"}\n\n",
					status.ModelName,
					status.LastUpdated.UTC().Format(time.RFC3339))
				c.Writer.WriteString(data)
				c.Writer.Flush()
			}
		}
	}

	// Broadcaster
	type Broadcaster struct {
		clients map[chan models.SyncStatus]bool
		mu      sync.RWMutex
	}

	var syncBroadcaster = &Broadcaster{
		clients: make(map[chan models.SyncStatus]bool),
	}

	func (b *Broadcaster) Register(ch chan models.SyncStatus) {
		b.mu.Lock()
		defer b.mu.Unlock()
		b.clients[ch] = true
	}

	func (b *Broadcaster) Unregister(ch chan models.SyncStatus) {
		b.mu.Lock()
		defer b.mu.Unlock()
		delete(b.clients, ch)
		close(ch)
	}

	func (b *Broadcaster) Broadcast(status models.SyncStatus) {
		b.mu.RLock()
		defer b.mu.RUnlock()
		for clientChan := range b.clients {
			select {
			case clientChan <- status:
			default:
			}
		}
	}

// Update your internal function
// func UpdateSyncStatusInternal(modelName string) error {
// 	now := time.Now().UTC()
// 	log.Printf("🕒 Updating sync status | model=%s | time=%v", modelName, now)
	
// 	status := models.SyncStatus{
// 		ModelName:   modelName,
// 		LastUpdated: now,
// 	}
	
// 	err := config.DB.Clauses(clause.OnConflict{
// 		Columns:   []clause.Column{{Name: "model_name"}},
// 		DoUpdates: clause.AssignmentColumns([]string{"last_updated"}),
// 	}).Create(&status).Error
	
// 	if err != nil {
// 		log.Printf("❌ Sync upsert failed for model=%s | err=%v", modelName, err)
// 		return err
// 	}	
// 	log.Printf("✅ Sync upsert OK for model=%s", modelName)
// 	syncBroadcaster.Broadcast(status)	
// 	return nil
// }