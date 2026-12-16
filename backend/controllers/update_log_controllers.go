package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

// SSE Event payload
type UpdateEvent struct {
	EntityName string `json:"entity_name"` // e.g., "trim", "fabric", "product"
	EntityID   string `json:"entity_id"`   // The ID of the changed item
	ProductID  string `json:"product_id"`  // The ID of the parent CostProductModel
	UpdatedAt  string `json:"updated_at"`
	UserID     string `json:"user_id,omitempty"`
	Role       string `json:"role,omitempty"`
	UserName   string `json:"user_name,omitempty"`
}

// Enhanced Broadcaster with filtering
type UpdateBroadcaster struct {
	clients map[chan UpdateEvent]*ClientInfo
	mu      sync.RWMutex
}

type ClientInfo struct {
	UserID uuid.UUID
	Role   string
}

var updateBroadcaster = &UpdateBroadcaster{
	clients: make(map[chan UpdateEvent]*ClientInfo),
}

func (b *UpdateBroadcaster) Register(ch chan UpdateEvent, info *ClientInfo) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.clients[ch] = info
	log.Printf("📡 Client registered | userID=%s | role=%s", info.UserID, info.Role)
}

func (b *UpdateBroadcaster) Unregister(ch chan UpdateEvent) {
	b.mu.Lock()
	defer b.mu.Unlock()
	delete(b.clients, ch)
	close(ch)
}

func (b *UpdateBroadcaster) Broadcast(event UpdateEvent, metadata models.UpdateMetadata) {
	b.mu.RLock()
	defer b.mu.RUnlock()

	for clientChan, clientInfo := range b.clients {
		shouldSend := false

		//FIX: Broadcast to specific roles that should see ALL updates
		allowedRoles := []string{"Audit", "CEO", "Source", "Merchandiser", "IE", "CAD"} // Add roles that see everything

		for _, allowedRole := range allowedRoles {
			if clientInfo.Role == allowedRole {
				shouldSend = true
				break
			}
		}

		// If specific user is targeted
		if !shouldSend && metadata.UserID != nil {
			if clientInfo.UserID == *metadata.UserID {
				shouldSend = true
			}
		}

		// If role is targeted
		if !shouldSend && metadata.Role != "" {
			if clientInfo.Role == metadata.Role {
				shouldSend = true
			}
		}

		//If no specific targeting AND user is in allowed roles, send
		if !shouldSend && metadata.UserID == nil && metadata.Role == "" {
			for _, allowedRole := range allowedRoles {
				if clientInfo.Role == allowedRole {
					shouldSend = true
					break
				}
			}
		}

		if shouldSend {
			select {
			case clientChan <- event:
				log.Printf("✉️ Event sent to client | role=%s | entity=%s/%s",
					clientInfo.Role, event.EntityName, event.EntityID)
			default:
				log.Printf("⚠️ Client channel full, skipping | role=%s", clientInfo.Role)
			}
		}
	}
}

// Stream updates to connected clients
func StreamUpdates(c *gin.Context) {
	c.Header("Content-Type", "text/event-stream")
	c.Header("Cache-Control", "no-cache")
	c.Header("Connection", "keep-alive")
	c.Header("Access-Control-Allow-Origin", "*")
	c.Header("Access-Control-Allow-Credentials", "true")
	c.Header("Access-Control-Allow-Headers", "Content-Type, Authorization")
	c.Header("X-Accel-Buffering", "no") // Disable nginx buffering

	//Extract authenticated user info from JWT (set by AuthMiddleware)
	var userID uuid.UUID
	var role string
	var userName string

	if uid, exists := c.Get("userId"); exists {
		if parsed, err := uuid.Parse(uid.(string)); err == nil {
			userID = parsed
		} else {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid user ID"})
			return
		}
	} else {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User not authenticated"})
		return
	}

	if r, exists := c.Get("role"); exists {
		role = r.(string)
	}

	if name, exists := c.Get("userName"); exists {
		userName = name.(string)
	}

	log.Printf("🔌 SSE connection request | userID=%s | role=%s | userName=%s",
		userID, role, userName)

	clientInfo := &ClientInfo{
		UserID: userID,
		Role:   role,
	}

	clientChan := make(chan UpdateEvent, 10)
	updateBroadcaster.Register(clientChan, clientInfo)
	defer updateBroadcaster.Unregister(clientChan)

	log.Printf("✅ SSE connection established | userID=%s | role=%s", userID, role)

	ctx := c.Request.Context()

	// Send connection confirmation
	c.Writer.WriteString("data: {\"type\":\"connected\",\"user\":\"" + userName + "\"}\n\n")
	c.Writer.Flush()

	// Keep-alive ticker (send heartbeat every 30 seconds)
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			log.Printf("🔌 SSE connection closed | userID=%s", userID)
			return
		case <-ticker.C:
			// Send heartbeat to keep connection alive
			c.Writer.WriteString(": heartbeat\n\n")
			c.Writer.Flush()
		case event := <-clientChan:
			data, _ := json.Marshal(event)
			msg := fmt.Sprintf("data: %s\n\n", string(data))
			c.Writer.WriteString(msg)
			if f, ok := c.Writer.(http.Flusher); ok {
				f.Flush()
			}
		}
	}
}

// LogUpdateInternal logs updates for any entity and broadcasts via SSE
func LogUpdateInternal(entityName, entityID string, metadata models.UpdateMetadata) error {
	now := time.Now().UTC()

	// Resolve ProductID if not provided
	if metadata.ProductID == "" {
		metadata.ProductID = resolveProductID(entityName, entityID)
	}

	// Check if record changed before broadcasting
	var existingLog models.UpdateLog
	err := config.DB.
		Where("entity_name = ? AND entity_id = ?", entityName, entityID).
		First(&existingLog).Error

	updateLog := models.UpdateLog{
		EntityName: entityName,
		EntityID:   entityID,
		UpdatedAt:  now,
		Metadata:   metadata,
	}

	// Only broadcast if this is new OR time changed significantly (>1 second)
	shouldBroadcast := err != nil || now.Sub(existingLog.UpdatedAt) > time.Second

	// Upsert
	err = config.DB.
		Where("entity_name = ? AND entity_id = ?", entityName, entityID).
		Assign(models.UpdateLog{
			UpdatedAt: now,
			Metadata:  metadata,
		}).
		FirstOrCreate(&updateLog).Error

	if err != nil {
		log.Printf("❌ Failed to log update | entity=%s/%s error=%v", entityName, entityID, err)
		return err
	}

	log.Printf("✅ Update logged | entity=%s/%s | productID=%s", entityName, entityID, metadata.ProductID)

	// Only broadcast if significant change
	if shouldBroadcast {
		event := UpdateEvent{
			EntityName: entityName,
			EntityID:   entityID,
			ProductID:  metadata.ProductID,
			UpdatedAt:  now.Format(time.RFC3339),
			Role:       metadata.Role,
			UserName:   metadata.UserName,
		}

		if metadata.UserID != nil {
			event.UserID = metadata.UserID.String()
		}

		updateBroadcaster.Broadcast(event, metadata)
		log.Printf("📡 Broadcasted update for %s/%s (Product: %s)", entityName, entityID, metadata.ProductID)
	}

	return nil
}

// Helper to resolve parent ProductID
func resolveProductID(entityName, entityID string) string {
	switch strings.ToLower(entityName) {
	case "product":
		return entityID
	case "fabric":
		var fabric models.Fabric
		if err := config.DB.First(&fabric, entityID).Error; err == nil {
			return fmt.Sprintf("%d", fabric.ProductID)
		}
	case "trim":
		var trim models.Trim
		if err := config.DB.First(&trim, entityID).Error; err == nil {
			return fmt.Sprintf("%d", trim.ProductID)
		}
	case "packing":
		var packing models.Packing
		if err := config.DB.First(&packing, entityID).Error; err == nil {
			return fmt.Sprintf("%d", packing.ProductID)
		}
	case "mis":
		var mis models.Mis
		if err := config.DB.First(&mis, entityID).Error; err == nil {
			return fmt.Sprintf("%d", mis.ProductID)
		}
	case "other":
		var other models.Other
		if err := config.DB.First(&other, entityID).Error; err == nil {
			return fmt.Sprintf("%d", other.ProductID)
		}
	case "pidata":
		var piData models.PIData
		if err := config.DB.First(&piData, entityID).Error; err == nil {
			if piData.FabricID != nil {
				return resolveProductID("fabric", fmt.Sprintf("%d", *piData.FabricID))
			}
			if piData.TrimID != nil {
				return resolveProductID("trim", fmt.Sprintf("%d", *piData.TrimID))
			}
			if piData.PackingID != nil {
				return resolveProductID("packing", fmt.Sprintf("%d", *piData.PackingID))
			}
			if piData.MisID != nil {
				return resolveProductID("mis", fmt.Sprintf("%d", *piData.MisID))
			}
			if piData.OtherID != nil {
				return resolveProductID("other", fmt.Sprintf("%d", *piData.OtherID))
			}
		}
	case "suppliermatchingcs":
		var smcs models.GroupItem
		if err := config.DB.First(&smcs, entityID).Error; err == nil {
			return fmt.Sprintf("%d", smcs.CSId)
		}
	}
	return ""
}

// Helper function to get user metadata from gin context
func getUserMetadata(c *gin.Context) models.UpdateMetadata {
	var userID uuid.UUID
	var userName string
	var role string

	if uid, exists := c.Get("userId"); exists {
		if uidStr, ok := uid.(string); ok {
			if parsed, err := uuid.Parse(uidStr); err == nil {
				userID = parsed
			}
		}
	}
	if name, exists := c.Get("userName"); exists {
		if nameStr, ok := name.(string); ok {
			userName = nameStr
		}
	}
	if r, exists := c.Get("role"); exists {
		if roleStr, ok := r.(string); ok {
			role = roleStr
		}
	}

	return models.UpdateMetadata{
		UserID:   &userID,
		Role:     role,
		UserName: userName,
	}
}