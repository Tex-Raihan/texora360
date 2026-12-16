package controllers

import (
	"net/http"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// GetFactories handles GET /api/v0.1/factories — the list for the Company
// List page (lib/pages/dev/Company_list). Factory has no separate summary
// shape (unlike Buyer) since it only has a few fields, so this returns the
// model directly.
func GetFactories(c *gin.Context) {
	var factories []models.Factory
	if err := config.DB.Order("id ASC").Find(&factories).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, factories)
}

// GetFactory handles GET /api/v0.1/factories/:id.
func GetFactory(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var factory models.Factory
	if err := config.DB.First(&factory, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, factory)
}

// CreateFactory handles POST /api/v0.1/factories — backs the frontend's
// "Add Company" dialog, which collects FullName/ShortName/Address.
func CreateFactory(c *gin.Context) {
	var factory models.Factory
	if err := c.ShouldBindJSON(&factory); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// A client-supplied id/CreatedAt/Version/etc. must not be trusted on
	// create — reset BaseModel so the DB assigns these, not the request.
	factory.BaseModel = models.BaseModel{}

	if err := config.DB.Create(&factory).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("factory", factory.ID, 0, "create", factory)
	logRequestActivity(c, activityEntry{
		EntityType: "factory", EntityID: factory.ID,
		Action: activity.ActionCreate, After: &factory,
		OwnerID: factory.OUId, OwnerGroupID: factory.OUGid, RecordVersion: factory.Version,
	})

	c.JSON(http.StatusCreated, factory)
}

// factoryPatchRequest carries only the fields a PATCH is allowed to touch.
// Pointers so an omitted field means "leave unchanged," not "set to zero
// value" — same convention as buyerPatchRequest.
type factoryPatchRequest struct {
	FullName     *string `json:"fullName"`
	ShortName    *string `json:"shortName"`
	Address      *string `json:"address"`
	ChangeReason *string `json:"changeReason"`
}

// PatchFactory handles PATCH /api/v0.1/factories/:id — partial update.
// Only fields present in the request body are changed. Increments
// BaseModel.Version on every successful patch.
func PatchFactory(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var factory models.Factory
	if err := config.DB.First(&factory, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var req factoryPatchRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	beforeJSON := activity.Snapshot(&factory) // before the overlay below

	if req.FullName != nil {
		factory.FullName = *req.FullName
	}
	if req.ShortName != nil {
		factory.ShortName = *req.ShortName
	}
	if req.Address != nil {
		factory.Address = *req.Address
	}
	if req.ChangeReason != nil {
		factory.ChangeReason = *req.ChangeReason
	}
	factory.Version++

	if err := config.DB.Omit(clause.Associations).Save(&factory).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("factory", factory.ID, 0, "patch", factory)
	logRequestActivity(c, activityEntry{
		EntityType: "factory", EntityID: factory.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &factory,
		OwnerID: factory.OUId, OwnerGroupID: factory.OUGid, RecordVersion: factory.Version,
	})

	c.JSON(http.StatusOK, factory)
}

// DeleteFactory handles DELETE /api/v0.1/factories/:id. Soft-deletes the
// factory row, same convention as DeleteBuyer, together with every
// configuration under it (all its monthly_capacity and
// monthly_performance rows, every year) in one transaction — otherwise
// they'd be left behind on the Factory Configuration page.
func DeleteFactory(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	// Read the row before deleting it, so the activity log can say what was
	// deleted rather than only that id N went away.
	var deleted models.Factory
	deletedFound := config.DB.First(&deleted, id).Error == nil

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		res := tx.Delete(&models.Factory{}, id)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		if err := tx.Where("factory_id = ?", id).Delete(&models.MonthlyCapacity{}).Error; err != nil {
			return err
		}
		return tx.Where("factory_id = ?", id).Delete(&models.MonthlyPerformance{}).Error
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("factory", id, 0, "delete", nil)
	if deletedFound {
		logRequestActivity(c, activityEntry{
			EntityType: "factory", EntityID: id,
			Action: activity.ActionDelete, BeforeJSON: activity.Snapshot(&deleted),
			OwnerID: deleted.OUId, OwnerGroupID: deleted.OUGid, RecordVersion: deleted.Version,
		})
	}

	c.Status(http.StatusNoContent)
}
