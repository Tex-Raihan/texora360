package controllers

import (
	"crud-api/config"
	"crud-api/model"
	"net/http"
	"strings"
	"reflect"
	"github.com/gin-gonic/gin"
)


// Models is a map to dynamically get a new instance of a model by name
var Models = map[string]func() interface{}{
	"products":  func() interface{} { return &models.Product{} },
	"users":  func() interface{} { return &models.User{} },
}

func FilterDataHandler(ctx *gin.Context) {
	modelName := strings.ToLower(ctx.Query("model"))

	ignoredKeys := map[string]bool{
		"model": true,
	}

	// Build filters from query parameters
	filters := make(map[string]interface{})
	for key, values := range ctx.Request.URL.Query() {
		if _, ok := ignoredKeys[key]; !ok && len(values) > 0 {
			filters[key] = values[0]
		}
	}

	// Get model factory
	factory, ok := Models[modelName]
	if !ok {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "Unknown model"})
		return
	}

	entity := factory()
	sliceType := reflect.SliceOf(reflect.TypeOf(entity))
	slicePtr := reflect.New(sliceType).Interface()

	db := config.DB.Model(entity)

	// Apply filters dynamically
	for key, val := range filters {
		// Optional: handle LIKE or ILIKE for partial matching
		db = db.Where(key+" = ?", val)
	}

	// Optional: Add visibility check
	db = db.Where("visibility = ?", true)

	if err := db.Find(slicePtr).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// Return full records
	ctx.JSON(http.StatusOK, slicePtr)
}