package controllers

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// group_offer_controller.go is Item's Groups' Add Supplier: the supplier offers
// saved against a group before it goes out to bid. They make no bidding event
// and take no bid number; Launch Bidding shows them with the group, and they
// move onto the event when the group is saved as a draft, scheduled or
// launched (CreateBiddingEvent). Reads need only a token; writes need
// sourcing:bid.write (routes.go).

// groupOffersResponse is one group's offers, priced and ranked.
type groupOffersResponse struct {
	Items []sourcing.OfferView `json:"items"`
}

// groupOffersByGroup is the offers of several groups, by group id.
type groupOffersByGroup struct {
	Groups map[string][]sourcing.OfferView `json:"groups"`
}

func writeGroupOfferError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, sourcing.ErrGroupOfferItem):
		httpx.Fail(c, http.StatusBadRequest, "invalid_item", err.Error())
	case errors.Is(err, errGroupLocked):
		httpx.Fail(c, http.StatusConflict, "group_locked", err.Error())
	default:
		writeOfferError(c, err)
	}
}

// openGroup loads group id for an offer change: it must still be open (not out
// to bid).
func openGroup(tx *gorm.DB, id uint) (models.ItemGroup, error) {
	var g models.ItemGroup
	if err := tx.First(&g, id).Error; err != nil {
		return g, err
	}
	if g.Status != models.ItemGroupStatusOpen {
		return g, errGroupLocked
	}
	return g, nil
}

func loadGroupOffers(db *gorm.DB, groupID uint) (groupOffersResponse, error) {
	byGroup, err := sourcing.GroupOffers(db, []uint{groupID})
	views := byGroup[groupID]
	if views == nil {
		views = []sourcing.OfferView{}
	}
	return groupOffersResponse{Items: views}, err
}

// fillGroupOffer copies the popup's row onto o, with the supplier's name.
func fillGroupOffer(tx *gorm.DB, b offerBody, o *models.GroupOffer) error {
	var as models.BiddingOffer
	if err := b.apply(tx, &as); err != nil {
		return err
	}
	o.ItemID, o.SupplierID, o.SupplierName = as.ItemID, as.SupplierID, as.SupplierName
	o.OfferDate, o.DeliveryDate = as.OfferDate, as.DeliveryDate
	o.OfferPrice, o.NegotiatedPrice = as.OfferPrice, as.NegotiatedPrice
	o.Capacity, o.MaterialFileURL, o.DataSheetURL = as.Capacity, as.MaterialFileURL, as.DataSheetURL
	o.QuotationURL, o.Comment = as.QuotationURL, as.Comment
	return nil
}

// GetGroupOffers handles GET /api/v0.1/item-group-offers?ids=1,2 — the offers
// held for those groups, priced and ranked, by group id.
func GetGroupOffers(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	ids, ok := idsQuery(c)
	if !ok {
		return
	}
	byGroup, err := sourcing.GroupOffers(config.DB, ids)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := groupOffersByGroup{Groups: map[string][]sourcing.OfferView{}}
	for gid, views := range byGroup {
		out.Groups[strconv.FormatUint(uint64(gid), 10)] = views
	}
	c.JSON(http.StatusOK, out)
}

// GetHeldOffers handles GET /api/v0.1/item-held-offers?ids=1,2 — the suppliers
// a cancelled bid left behind for those pool USNs, priced and ranked. They stay
// until deleted, and the next bid made with the USN takes them over.
func GetHeldOffers(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	ids, ok := idsQuery(c)
	if !ok {
		return
	}
	views, err := sourcing.HeldOffers(config.DB, ids)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if views == nil {
		views = []sourcing.OfferView{}
	}
	c.JSON(http.StatusOK, groupOffersResponse{Items: views})
}

// DeleteHeldOffer handles DELETE /api/v0.1/item-held-offers/:offerId — removes
// a supplier a cancelled bid left behind, for good.
func DeleteHeldOffer(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, err := strconv.ParseUint(c.Param("offerId"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "offer id must be a positive number")
		return
	}
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		return sourcing.DropHeldOffer(tx, uint(id))
	})
	switch {
	case errors.Is(err, sourcing.ErrHeldOffer):
		httpx.Fail(c, http.StatusConflict, "not_held", err.Error())
	case err != nil:
		writeServiceError(c, err)
	default:
		c.JSON(http.StatusOK, gin.H{"deleted": true})
	}
}

// AddGroupOffers handles POST /api/v0.1/item-groups/:id/offers {offers: [...]}
// — the popup's Add Now on a group: every row is saved, or none.
func AddGroupOffers(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body struct {
		Offers []offerBody `json:"offers"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if len(body.Offers) == 0 || len(body.Offers) > maxOffersPerAdd {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "send between 1 and "+strconv.Itoa(maxOffersPerAdd)+" offers")
		return
	}
	var resp groupOffersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		g, err := openGroup(tx, id)
		if err != nil {
			return err
		}
		for _, b := range body.Offers {
			o := models.GroupOffer{ItemGroupID: g.ID}
			if err := fillGroupOffer(tx, b, &o); err != nil {
				return err
			}
			// Checked against the rows saved so far too, so two rows for
			// the same supplier and USN in one Add Now clash.
			if err := sourcing.CheckGroupOffer(tx, g.ID, &o); err != nil {
				return err
			}
			stampNew(&o.BaseModel, c, claims)
			if err := tx.Create(&o).Error; err != nil {
				return err
			}
		}
		resp, err = loadGroupOffers(tx, g.ID)
		return err
	})
	if err != nil {
		writeGroupOfferError(c, err)
		return
	}
	publishResourceChange("item_group", id, 0, "update", nil)
	c.JSON(http.StatusCreated, resp)
}

func groupOfferParams(c *gin.Context) (groupID, offerID uint, ok bool) {
	groupID, ok = parseIDParam(c)
	if !ok {
		return 0, 0, false
	}
	n, err := strconv.ParseUint(c.Param("offerId"), 10, 64)
	if err != nil || n == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "offerId must be a positive integer")
		return 0, 0, false
	}
	return groupID, uint(n), true
}

// UpdateGroupOffer handles PUT /api/v0.1/item-groups/:id/offers/:offerId.
func UpdateGroupOffer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	groupID, offerID, ok := groupOfferParams(c)
	if !ok {
		return
	}
	var body offerBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var resp groupOffersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		g, err := openGroup(tx, groupID)
		if err != nil {
			return err
		}
		var o models.GroupOffer
		if err := tx.Where("item_group_id = ?", g.ID).First(&o, offerID).Error; err != nil {
			return err
		}
		if err := fillGroupOffer(tx, body, &o); err != nil {
			return err
		}
		if err := sourcing.CheckGroupOffer(tx, g.ID, &o); err != nil {
			return err
		}
		o.UpdatedByName, o.UpdatedByRole = claims.Name, claims.Role
		o.Version++
		if err := tx.Save(&o).Error; err != nil {
			return err
		}
		resp, err = loadGroupOffers(tx, g.ID)
		return err
	})
	if err != nil {
		writeGroupOfferError(c, err)
		return
	}
	publishResourceChange("item_group", groupID, 0, "update", nil)
	c.JSON(http.StatusOK, resp)
}

// DeleteGroupOffer handles DELETE /api/v0.1/item-groups/:id/offers/:offerId.
func DeleteGroupOffer(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	groupID, offerID, ok := groupOfferParams(c)
	if !ok {
		return
	}
	var resp groupOffersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		g, err := openGroup(tx, groupID)
		if err != nil {
			return err
		}
		var o models.GroupOffer
		if err := tx.Where("item_group_id = ?", g.ID).First(&o, offerID).Error; err != nil {
			return err
		}
		if err := tx.Delete(&o).Error; err != nil {
			return err
		}
		resp, err = loadGroupOffers(tx, g.ID)
		return err
	})
	if err != nil {
		writeGroupOfferError(c, err)
		return
	}
	publishResourceChange("item_group", groupID, 0, "update", nil)
	c.JSON(http.StatusOK, resp)
}
