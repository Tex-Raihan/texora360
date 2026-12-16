package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"reflect"
	"strings"

	"github.com/gin-gonic/gin"
)

// ModelFactory is a map to dynamically get a new instance of a model by name
var ModelFactory = map[string]func() interface{}{
	"users":  func() interface{} { return &models.User{} },
	"buyers": func() interface{} { return &models.BuyerAllInfo{} },
	"supplier": func() interface{} { return &models.Supplier{} },
}

// DropdownHandler handles generic dropdown requests
func DropdownHandler(ctx *gin.Context) {
	modelName := strings.ToLower(ctx.Query("model"))
	fmt.Println("model name --------->>>>>>>>> ",modelName)
	field := ctx.DefaultQuery("field", "name")
    fmt.Println("model name --------->>>>>>>>> ",field)
	factory, ok := ModelFactory[modelName]
	if !ok {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "Unknown model"})
		return
	}

	// Create a new instance and get its type
	entity := factory()
	sliceType := reflect.SliceOf(reflect.TypeOf(entity))
	slicePtr := reflect.New(sliceType).Interface()

	db := config.DB // Assuming config.DB is your *gorm.DB instance

	if err := db.Select("id", field).Where("visibility = ?", true).Find(slicePtr).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	sliceVal := reflect.ValueOf(slicePtr).Elem()

	result := make([]map[string]interface{}, 0, sliceVal.Len())

	for i := 0; i < sliceVal.Len(); i++ {
		item := sliceVal.Index(i).Elem()
		idField := item.FieldByName("ID")
		labelField := item.FieldByNameFunc(func(s string) bool {
			return strings.EqualFold(s, field)
		})

		if !idField.IsValid() || !labelField.IsValid() {
			continue
		}

		result = append(result, map[string]interface{}{
			"id":    idField.Interface(),
			"label": labelField.Interface(),
		})
	}

	ctx.JSON(http.StatusOK, result)
}
