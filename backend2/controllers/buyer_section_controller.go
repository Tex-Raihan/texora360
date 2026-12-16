package controllers

import (
	"encoding/json"
	"net/http"
	"strings"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// buyer_section_controller.go: section-by-section setup. A merchant saves
// the draft's Identity & Contacts. Finance completes Commercial & Finance,
// and Compliance completes Compliance & Quality, each in their own save. A
// section save names only its own fields and grids in the versioned save,
// so saves of different sections on the same version merge instead of
// conflicting.

// UpdateBuyerSection handles PUT /api/v0.1/buyers/:id/sections/:section.
// The body is a buyer (same shape as PUT /buyers/:id). Only the section's
// scalar fields (models.BuyerSections[].Fields) and grids
// (models.BuyerGrids with that Section) are read from it, and only those
// the body actually sends: a key left out keeps its stored value, so a
// save of just "contacts" doesn't clear the identity fields. A grid that
// is sent replaces all of that grid's rows; send [] to clear it, and null
// to clear billToBuyerId / payerBuyerId. Keys outside the section are
// ignored; a body with none of the section's keys is a 400.
func UpdateBuyerSection(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	section, ok := models.FindBuyerSection(c.Param("section"))
	if !ok {
		keys := make([]string, 0, len(models.BuyerSections))
		for _, s := range models.BuyerSections {
			keys = append(keys, s.Key)
		}
		httpx.Fail(c, http.StatusNotFound, "not_found", "unknown buyer section; use one of: "+strings.Join(keys, ", "))
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}
	raw, err := c.GetRawData()
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var body models.Buyer
	var sent map[string]json.RawMessage
	if err := json.Unmarshal(raw, &body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if err := json.Unmarshal(raw, &sent); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	// changed: the section's keys the body sent. It is both what gets
	// copied and the changed-field list for the versioned save.
	var changed []string
	for _, key := range models.BuyerSectionKeys(section.Key) {
		if _, ok := sent[key]; ok {
			changed = append(changed, key)
		}
	}
	if len(changed) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body",
			"the body has none of this section's fields: "+strings.Join(models.BuyerSectionKeys(section.Key), ", "))
		return
	}

	var beforeJSON []byte
	err = dbmodel.WithRetry(func() error {
		existing, err := loadBuyerDetail(config.DB, id)
		if err != nil {
			return err
		}
		current := existing.Version
		beforeJSON = activity.Snapshot(&existing)
		models.CopyBuyerSectionFields(&existing, &body, changed)
		existing.UpdatedByName, existing.UpdatedByRole = claims.Name, claims.Role

		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := prepareBuyerWrite(tx, &existing); err != nil {
				return err
			}
			existing.AssignBrandCodes()
			if err := dbmodel.SaveVersioned[models.Buyer](ctx, tx, buyerResource, &existing, current, changed); err != nil {
				return err
			}
			return models.ReplaceBuyerGrids(tx, &existing, changed)
		})
	})
	if err != nil {
		writeBuyerError(c, ctx, id, err)
		return
	}

	updated, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("buyer", updated.ID, 0, "update", buyerSummary(config.DB, updated))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: updated.ID,
		Action: activity.ActionUpdate, BeforeJSON: beforeJSON, After: &updated, ChangedKeys: changed,
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, updated))
}

// GetBuyerSetup handles GET /api/v0.1/buyers/:id/setup: the buyer's
// readiness, with each section's completion, owner and missing items,
// whether it can be submitted, and whether it is selectable.
func GetBuyerSetup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	buyer, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, buyerSetup(config.DB, &buyer))
}

// UpdateBuyerSectionOwners handles PUT /api/v0.1/buyers/:id/section-owners
// with a body of {"<section key>": {"userId": n} | null, ...}. It assigns
// the user responsible for completing each section. Name and role are read
// from the user, not the body. null removes the assignment, and the
// section falls back to its default owner role. Sections left out of the
// body keep their current owner.
func UpdateBuyerSectionOwners(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}
	var body map[string]*models.BuyerSectionOwner
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	resolved := map[string]*models.BuyerSectionOwner{}
	var errs []models.FieldValidationError
	for key, owner := range body {
		if _, ok := models.FindBuyerSection(key); !ok {
			errs = append(errs, models.FieldValidationError{Field: key, Tag: "oneof", Message: key + " is not a buyer section"})
			continue
		}
		if owner == nil || owner.UserID == 0 {
			resolved[key] = nil
			continue
		}
		var user models.User
		if err := config.DB.Select("id", "name", "role").First(&user, owner.UserID).Error; err != nil {
			errs = append(errs, models.FieldValidationError{Field: key + ".userId", Tag: "exists", Message: "not an existing user"})
			continue
		}
		resolved[key] = &models.BuyerSectionOwner{UserID: user.ID, Name: user.Name, Role: user.Role}
	}
	if len(errs) > 0 {
		writeServiceError(c, &models.ValidationErrors{Errors: errs})
		return
	}

	changed := []string{"sectionOwners"}
	var beforeJSON []byte
	var buyer models.Buyer
	err := dbmodel.WithRetry(func() error {
		buyer = models.Buyer{}
		if err := config.DB.First(&buyer, id).Error; err != nil {
			return err
		}
		current := buyer.Version
		beforeJSON = activity.Snapshot(&buyer)
		owners := map[string]models.BuyerSectionOwner{}
		for k, v := range buyer.SectionOwners.Data() {
			owners[k] = v
		}
		for k, v := range resolved {
			if v == nil {
				delete(owners, k)
			} else {
				owners[k] = *v
			}
		}
		buyer.SectionOwners = datatypes.NewJSONType(owners)
		buyer.UpdatedByName, buyer.UpdatedByRole = claims.Name, claims.Role
		return config.DB.Transaction(func(tx *gorm.DB) error {
			return dbmodel.SaveVersioned[models.Buyer](ctx, tx, buyerResource, &buyer, current, changed)
		})
	})
	if err != nil {
		writeBuyerError(c, ctx, id, err)
		return
	}
	updated, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	publishResourceChange("buyer", updated.ID, 0, "patch", buyerSummary(config.DB, updated))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: updated.ID,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &buyer, ChangedKeys: changed,
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})
	c.JSON(http.StatusOK, toBuyerDetail(config.DB, updated))
}
