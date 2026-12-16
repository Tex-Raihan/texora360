package controllers

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// buyer_lookup_controller.go: read-only buyer lookups. These are the
// duplicate check the Add Buyer form runs before saving, and the order
// context Order Book and Costing read when a buyer is picked.

// checkHardBuyerDuplicates is models.CheckHardBuyerDuplicates for a write.
func checkHardBuyerDuplicates(tx *gorm.DB, b *models.Buyer) error {
	return models.CheckHardBuyerDuplicates(tx, b)
}

func asDuplicateBuyerError(err error) (*models.DuplicateBuyerError, bool) {
	var dup *models.DuplicateBuyerError
	if errors.As(err, &dup) {
		return dup, true
	}
	return nil, false
}

// buyerDuplicateRequest is POST /buyers/check-duplicates' body. ID is the
// buyer being edited (omit or 0 for a new one), so it doesn't match itself.
type buyerDuplicateRequest struct {
	ID              uint   `json:"id"`
	ClientLegalName string `json:"clientLegalName"`
	Country         string `json:"country"`
	RegistrationNo  string `json:"registrationNo"`
	TaxID           string `json:"taxId"`
}

// CheckBuyerDuplicates handles POST /api/v0.1/buyers/check-duplicates: the
// existing buyers that may be the same legal entity. A legal name + country
// match is a warning. A registration number or tax ID match in the same
// country is also refused on save (blocksSave). See
// models/buyer_duplicates.go.
func CheckBuyerDuplicates(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	var req buyerDuplicateRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	matches, err := models.FindBuyerDuplicates(config.DB, models.BuyerDuplicateQuery{
		ExcludeID: req.ID, ClientLegalName: req.ClientLegalName, Country: req.Country,
		RegistrationNo: req.RegistrationNo, TaxID: req.TaxID,
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := make([]dto.BuyerDuplicateDTO, 0, len(matches))
	blocks := false
	for _, m := range matches {
		blocks = blocks || m.Hard()
		out = append(out, dto.BuyerDuplicateDTO{
			ID: m.ID, BuyerCode: m.BuyerCode, BuyerName: m.BuyerName, ClientLegalName: m.ClientLegalName,
			Country: m.Country, Status: m.Status, StatusLabel: models.BuyerStatusLabel(m.Status), MatchedOn: m.MatchedOn,
		})
	}
	c.JSON(http.StatusOK, gin.H{"possibleDuplicates": out, "blocksSave": blocks})
}

// GetBuyerOrderContext handles GET /api/v0.1/buyers/:id/order-context. It
// returns what an order or cost sheet created for this buyer needs to show:
//   - the legal buyer, the bill-to entity and the payer;
//   - which entity supplies the payment terms and carries the credit
//     exposure (the payer), with the payer's terms, exposures, facilities,
//     credit ratings and insurance policies;
//   - the primary contact per role, the currencies and the sampling plan;
//   - the documents shared with suppliers;
//   - whether the buyer is selectable at all.
func GetBuyerOrderContext(c *gin.Context) {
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

	payer := buyer
	if pid := buyer.PayerID(); pid != buyer.ID {
		if payer, err = loadBuyerDetail(config.DB, pid); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	billTo := buyer
	if bid := buyer.BillToID(); bid != buyer.ID {
		if err := config.DB.First(&billTo, bid).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}

	primary := map[string]*models.BuyerContact{}
	for _, role := range models.BuyerContactRoles {
		if contact := dto.PrimaryBuyerContact(buyer.Contacts, role, ""); contact != nil {
			primary[role] = contact
		}
	}
	shared := []models.BuyerDocument{}
	for _, d := range buyer.Documents {
		if d.ShareWithSuppliers {
			shared = append(shared, d)
		}
	}
	payerRef := dto.ToBuyerEntityRef(&payer)
	c.JSON(http.StatusOK, dto.BuyerOrderContextDTO{
		Buyer:                dto.ToBuyerEntityRef(&buyer),
		BuyerGroup:           buyer.BuyerGroup,
		Selectable:           buyerSetup(config.DB, &buyer).Selectable,
		BillTo:               dto.ToBuyerEntityRef(&billTo),
		Payer:                payerRef,
		PaymentTermsFrom:     payerRef,
		CreditExposureFrom:   payerRef,
		PaymentTerms:         orEmpty(payer.PaymentTerms),
		Exposures:            orEmpty(payer.Exposures),
		Facilities:           orEmpty(payer.Facilities),
		CreditRatings:        orEmpty(payer.CreditRatings),
		InsurancePolicies:    orEmpty(payer.InsurancePolicies),
		Currencies:           orEmpty(buyer.Currencies),
		PrimaryContacts:      primary,
		SamplingPlan:         orEmpty(buyer.SamplingRequirements),
		SupplierDocuments:    shared,
		ShippingDestinations: orEmpty(buyer.ShippingDestinations),
	})
}

// orEmpty turns a nil slice into an empty one, so it encodes as [] rather
// than null.
func orEmpty[T any](s []T) []T {
	if s == nil {
		return []T{}
	}
	return s
}

// GetBuyerCostingDefaults handles GET
// /api/v0.1/buyers/:id/costing-defaults?brand=&factory=&date= (#1852). It
// returns what a cost sheet takes from its buyer for one order: the payer's
// payment term (the one for the order's factory, else the general one), the
// Commercial + Finance and Buying Commission percentages from the buyer's
// other charges, and every charge that applies to the order's brand,
// factory and day (date, YYYY-MM-DD, defaults to today) for reference.
func GetBuyerCostingDefaults(c *gin.Context) {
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
	date := strings.TrimSpace(c.Query("date"))
	if date == "" {
		date = time.Now().Format("2006-01-02")
	} else if _, err := time.Parse("2006-01-02", date); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_date", "date must be YYYY-MM-DD")
		return
	}
	buyer, err := loadBuyerDetail(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	payer := buyer
	if pid := buyer.PayerID(); pid != buyer.ID {
		if payer, err = loadBuyerDetail(config.DB, pid); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	c.JSON(http.StatusOK, dto.ToBuyerCostingDefaults(&buyer, &payer, models.CostingFor{
		Brand:   strings.TrimSpace(c.Query("brand")),
		Factory: strings.TrimSpace(c.Query("factory")),
		Date:    date,
	}))
}

// GetBuyerFactoryApproval handles GET /buyers/:id/factory-approval: how
// ?factory= (an order's factory) stands against the buyer's approved
// factories for an order of ?brand= today (#1854). The order forms and Add
// PO show its warning; nothing is refused.
func GetBuyerFactoryApproval(c *gin.Context) {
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
	out, err := models.CheckFactoryApproval(config.DB, id, c.Query("factory"), c.Query("brand"),
		time.Now().Format("2006-01-02"))
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}
