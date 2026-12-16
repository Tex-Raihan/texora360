package controllers

import (
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// bidding_offer_controller.go is Launch Bidding's Add Supplier popup: the
// supplier offers recorded against a bidding event — offer and negotiated
// price, capacity, delivery date and the supplier's papers — for one of its
// USNs or for all of them. Every answer is the event's offers, priced and
// ranked (sourcing.EventOffers). Offers change while the event is a draft,
// scheduled or live; deleting a draft removes them with it.
//
// Any staff token reads offers; writes need rbac.PermSourcingBidWrite
// (routes.go).

var biddingOfferResource = dbmodel.ResourceName[models.BiddingOffer]()

// maxOffersPerAdd caps one Add Now.
const maxOffersPerAdd = 50

var errOfferSupplier = errors.New("pick a supplier that exists")

var errOfferAboveTarget = errors.New("offer and negotiated price must be less than or equal to the target price")

// checkTarget refuses an offer above the event's target price; the answer names
// the target used and the supplier. No target price, no check.
func checkTarget(e *models.BiddingEvent, o *models.BiddingOffer) error {
	if e.TargetPrice > 0 && (o.OfferPrice > e.TargetPrice || o.NegotiatedPrice > e.TargetPrice) {
		return fmt.Errorf("%w (%s): %s", errOfferAboveTarget,
			strconv.FormatFloat(e.TargetPrice, 'f', -1, 64), o.SupplierName)
	}
	return nil
}

// checkEventTargets is checkTarget over every offer the event already holds, for
// Save as Draft, Schedule and Launch. A supplier's own bid from the portal is
// not held to the target.
func checkEventTargets(tx *gorm.DB, e *models.BiddingEvent) error {
	var offers []models.BiddingOffer
	if err := tx.Where("bidding_event_id = ?", e.ID).Order("id ASC").Find(&offers).Error; err != nil {
		return err
	}
	for i := range offers {
		if offers[i].UpdatedByRole == rbac.RoleSupplier {
			continue
		}
		if err := checkTarget(e, &offers[i]); err != nil {
			return err
		}
	}
	return nil
}

// writeOfferError answers the offers' own errors, else bidding's.
func writeOfferError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, errOfferSupplier):
		httpx.Fail(c, http.StatusBadRequest, "invalid_supplier", err.Error())
	case errors.Is(err, sourcing.ErrOfferNotLine):
		httpx.Fail(c, http.StatusBadRequest, "invalid_item", err.Error())
	case errors.Is(err, sourcing.ErrOfferDuplicate):
		httpx.Fail(c, http.StatusConflict, "duplicate_offer", err.Error())
	case errors.Is(err, sourcing.ErrOfferClosed):
		httpx.Fail(c, http.StatusConflict, "illegal_transition", err.Error())
	case errors.Is(err, sourcing.ErrOfferPaused):
		httpx.Fail(c, http.StatusConflict, "bidding_paused", err.Error())

	case errors.Is(err, errOfferAboveTarget):
		httpx.Fail(c, http.StatusBadRequest, "above_target", err.Error())
	default:
		writeBiddingError(c, err)
	}
}

// offersResponse is every answer here: the event's offers.
type offersResponse struct {
	Items []sourcing.OfferView `json:"items"`
}

func loadOffers(db *gorm.DB, eventID uint) (offersResponse, error) {
	views, err := sourcing.EventOffers(db, eventID)
	if views == nil {
		views = []sourcing.OfferView{}
	}
	return offersResponse{Items: views}, err
}

// offerBody is one offer as the popup sends it. ItemID is the USN it is
// for; omitted, it is for all of the event's USNs.
type offerBody struct {
	ItemID            *uint      `json:"itemId"`
	SupplierID        uint       `json:"supplierId"`
	OfferDate         *time.Time `json:"offerDate"`
	OfferPrice        float64    `json:"offerPrice"`
	NegotiatedPrice   float64    `json:"negotiatedPrice"`
	Capacity          string     `json:"capacity"`
	DeliveryDate      *time.Time `json:"deliveryDate"`
	MaterialFileURL   string     `json:"materialFileUrl"`
	DataSheetURL      string     `json:"dataSheetUrl"`
	QuotationProofURL string     `json:"quotationProofUrl"`
	Comment           string     `json:"comment"`
}

// apply copies b onto o, with the supplier's current name.
func (b offerBody) apply(tx *gorm.DB, o *models.BiddingOffer) error {
	var s models.Supplier
	if b.SupplierID == 0 {
		return errOfferSupplier
	}
	if err := tx.Select("id", "supplier_name").First(&s, b.SupplierID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return errOfferSupplier
		}
		return err
	}
	o.ItemID = b.ItemID
	if o.ItemID != nil && *o.ItemID == 0 {
		o.ItemID = nil
	}
	o.SupplierID, o.SupplierName = s.ID, s.SupplierName
	o.OfferDate, o.DeliveryDate = b.OfferDate, b.DeliveryDate
	o.OfferPrice, o.NegotiatedPrice = b.OfferPrice, b.NegotiatedPrice
	o.Capacity = strings.TrimSpace(b.Capacity)
	o.MaterialFileURL = strings.TrimSpace(b.MaterialFileURL)
	o.DataSheetURL = strings.TrimSpace(b.DataSheetURL)
	o.QuotationURL = strings.TrimSpace(b.QuotationProofURL)
	o.Comment = strings.TrimSpace(b.Comment)
	return nil
}

// openEvent loads event id for an offer change: it must still take offers
// (not closed or cancelled, and not paused).
func openEvent(tx *gorm.DB, id uint) (models.BiddingEvent, error) {
	var e models.BiddingEvent
	if err := tx.First(&e, id).Error; err != nil {
		return e, err
	}
	if e.Paused() {
		return e, sourcing.ErrOfferPaused
	}
	if !sourcing.OffersOpen(&e) {
		return e, sourcing.ErrOfferClosed
	}
	return e, nil
}

// afterOfferSaved keeps the details page's records in step with a saved
// offer: the supplier is invited (if they weren't), and when priced is set
// the offer's price goes into its history.
func afterOfferSaved(tx *gorm.DB, e *models.BiddingEvent, o *models.BiddingOffer, priced bool, byName, byRole string) error {
	if _, err := sourcing.EnsureInvite(tx, e, o.SupplierID, o.SupplierName, models.BiddingInviteSourceOffer, byName, byRole); err != nil {
		return err
	}
	if !priced {
		return nil
	}
	return sourcing.RecordOfferPrice(tx, o, biddingNow())
}

// publishOfferChange tells open pages an event's offers changed.
func publishOfferChange(action string, eventID uint, resp offersResponse) {
	publishResourceChange("bidding_offer", eventID, 0, action, resp)
}

// GetBiddingOffers handles GET /api/v0.1/bidding-events/:id/offers — the
// event's offers, priced and ranked.
func GetBiddingOffers(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if err := config.DB.Select("id").First(&models.BiddingEvent{}, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	resp, err := loadOffers(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, resp)
}

// AddBiddingOffers handles POST /api/v0.1/bidding-events/:id/offers
// {offers: [...]} — the popup's Add Now: every row is saved, or none.
func AddBiddingOffers(c *gin.Context) {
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
	var added []models.BiddingOffer
	var resp offersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, err := openEvent(tx, id)
		if err != nil {
			return err
		}
		for _, b := range body.Offers {
			o := models.BiddingOffer{BiddingEventID: e.ID}
			if err := b.apply(tx, &o); err != nil {
				return err
			}
			// Checked against the rows inserted so far too, so two rows
			// for the same supplier and USN in one Add Now clash.
			if err := sourcing.CheckOffer(tx, &e, &o); err != nil {
				return err
			}
			if err := checkTarget(&e, &o); err != nil {
				return err
			}
			stampNew(&o.BaseModel, c, claims)
			if err := tx.Create(&o).Error; err != nil {
				return err
			}
			if err := afterOfferSaved(tx, &e, &o, true, claims.Name, claims.Role); err != nil {
				return err
			}
			added = append(added, o)
		}
		resp, err = loadOffers(tx, e.ID)
		return err
	})
	if err != nil {
		writeOfferError(c, err)
		return
	}
	for i := range added {
		o := &added[i]
		logRequestActivity(c, activityEntry{
			EntityType: biddingOfferResource, EntityID: o.ID, Action: activity.ActionCreate,
			After: o, OwnerID: o.OUId, OwnerGroupID: o.OUGid, RecordVersion: o.Version,
		})
	}
	publishOfferChange("create", id, resp)
	c.JSON(http.StatusCreated, resp)
}

// sameItem is whether two offers' USNs are the same (nil = the whole event).
func sameItem(a, b *uint) bool {
	if a == nil || b == nil {
		return a == nil && b == nil
	}
	return *a == *b
}

// offerParams reads :id and :offerId.
func offerParams(c *gin.Context) (eventID, offerID uint, ok bool) {
	eventID, ok = parseIDParam(c)
	if !ok {
		return 0, 0, false
	}
	n, err := strconv.ParseUint(c.Param("offerId"), 10, 64)
	if err != nil || n == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "offerId must be a positive integer")
		return 0, 0, false
	}
	return eventID, uint(n), true
}

// UpdateBiddingOffer handles PUT /api/v0.1/bidding-events/:id/offers/:offerId
// — edits one offer (the whole row, as the popup sends it).
func UpdateBiddingOffer(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	eventID, offerID, ok := offerParams(c)
	if !ok {
		return
	}
	var body offerBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var before []byte
	var o models.BiddingOffer
	var resp offersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, err := openEvent(tx, eventID)
		if err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ?", e.ID).First(&o, offerID).Error; err != nil {
			return err
		}
		before = activity.Snapshot(&o)
		was := o
		if err := body.apply(tx, &o); err != nil {
			return err
		}
		if err := sourcing.CheckOffer(tx, &e, &o); err != nil {
			return err
		}
		if err := checkTarget(&e, &o); err != nil {
			return err
		}
		o.UpdatedByName, o.UpdatedByRole = claims.Name, claims.Role
		o.Version++
		if err := tx.Save(&o).Error; err != nil {
			return err
		}
		// A new price point when the price — or what it is a price of
		// (the supplier or the USN) — changed.
		priced := was.OfferPrice != o.OfferPrice || was.NegotiatedPrice != o.NegotiatedPrice ||
			was.SupplierID != o.SupplierID || !sameItem(was.ItemID, o.ItemID)
		if err := afterOfferSaved(tx, &e, &o, priced, claims.Name, claims.Role); err != nil {
			return err
		}
		resp, err = loadOffers(tx, e.ID)
		return err
	})
	if err != nil {
		writeOfferError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingOfferResource, EntityID: o.ID, Action: activity.ActionUpdate,
		BeforeJSON: before, After: &o, RecordVersion: o.Version,
	})
	publishOfferChange("update", eventID, resp)
	c.JSON(http.StatusOK, resp)
}

// DeleteBiddingOffer handles DELETE /api/v0.1/bidding-events/:id/offers/:offerId.
func DeleteBiddingOffer(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	eventID, offerID, ok := offerParams(c)
	if !ok {
		return
	}
	var o models.BiddingOffer
	var resp offersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, err := openEvent(tx, eventID)
		if err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ?", e.ID).First(&o, offerID).Error; err != nil {
			return err
		}
		if err := tx.Delete(&o).Error; err != nil {
			return err
		}
		resp, err = loadOffers(tx, e.ID)
		return err
	})
	if err != nil {
		writeOfferError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingOfferResource, EntityID: o.ID, Action: activity.ActionDelete,
		BeforeJSON: activity.Snapshot(&o),
	})
	publishOfferChange("delete", eventID, resp)
	c.JSON(http.StatusOK, resp)
}
