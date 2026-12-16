package controllers

import (
	"crud-api/config"
	"net/http"

	"github.com/gin-gonic/gin"
)

func GetMerchandisers(ctx *gin.Context) {
    var users []struct {
        ID       uint   `json:"id"`
        UserID   string `json:"user_id"`
        Name     string `json:"name"`
        Email    string `json:"email"`
    }

    config.DB.
        Table("users").
        Where("role = ?", "Merchandiser").
        Select("id, user_id, name, email").
        Order("name ASC").
        Find(&users)

    ctx.JSON(http.StatusOK, users)
}