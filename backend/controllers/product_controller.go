package controllers

// import (
// 	models "crud-api/model"
// 	"fmt"
// 	"net/http"
// 	"strconv"

// 	"gorm.io/gorm"

// 	"github.com/gin-gonic/gin"
// )

// // UpdateProduct handles saving/updating a product along with its fabrics
// func UpdateProduct(c *gin.Context) {
// 	db, ok := c.MustGet("db").(*gorm.DB) // assuming you pass *gorm.DB in context
// 	if !ok {
// 		c.JSON(http.StatusInternalServerError, gin.H{"error": "db not found in context"})
// 		return
// 	}

// 	// parse product ID from URL
// 	idParam := c.Param("id")
// 	id, err := strconv.Atoi(idParam)
// 	if err != nil {
// 		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid product ID"})
// 		return
// 	}

// 	var product models.Product
// 	if err := c.ShouldBindJSON(&product); err != nil {
// 		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
// 		return
// 	}

// 	product.ID = uint(id)
// 	tx := db.Begin()

// 	// Save product main table
// 	if err := tx.Save(&product).Error; err != nil {
// 		tx.Rollback()
// 		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
// 		return
// 	}

// 	// Handle fabrics
// 	for _, fabric := range product.Fabrics {
// 		fabric.ProductID = product.ID

// 		var existing models.Fabric
// 		err := tx.Where("usn = ?", fabric.Usn).First(&existing).Error
// 		if err != nil {
// 			if err == gorm.ErrRecordNotFound {
// 				if err := tx.Create(&fabric).Error; err != nil {
// 					tx.Rollback()
// 					c.JSON(http.StatusInternalServerError, gin.H{"error": fmt.Sprintf("failed to create fabric: %v", err)})
// 					return
// 				}
// 			} else {
// 				tx.Rollback()
// 				c.JSON(http.StatusInternalServerError, gin.H{"error": fmt.Sprintf("db error: %v", err)})
// 				return
// 			}
// 		} else {
// 			// Update existing fabric
// 			fabric.ID = existing.ID
// 			if err := tx.Save(&fabric).Error; err != nil {
// 				tx.Rollback()
// 				c.JSON(http.StatusInternalServerError, gin.H{"error": fmt.Sprintf("failed to update fabric: %v", err)})
// 				return
// 			}
// 		}
// 	}

// 	tx.Commit()
// 	c.JSON(http.StatusOK, product)
// }
