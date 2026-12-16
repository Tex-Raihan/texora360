package controllers_test

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"

	"backend2/config"
	"backend2/models"
)

// seedReadyBuyer creates, on config.DB, a buyer that orders, POs and
// projections may be booked against (see newReadyBuyer) and returns its id.
// The test DB must have every buyer grid table (models.BuyerModels).
func seedReadyBuyer(t *testing.T, name string, brands ...string) uint {
	t.Helper()
	b := newReadyBuyer(name, brands...)
	require.NoError(t, config.DB.Create(b).Error)
	return b.ID
}

// newReadyBuyer is an unsaved buyer that is Active and meets the minimum
// setup (models.BuyerSetup), priced in USD or EUR, with one shipping
// destination, Germany. brands are its brand names; just its own name when
// none are given (the Order Book import sheets use the buyer name as brand).
func newReadyBuyer(name string, brands ...string) *models.Buyer {
	if len(brands) == 0 {
		brands = []string{name}
	}
	b := &models.Buyer{
		ClientType: "Brand owner", ClientLegalName: name + " Ltd", BuyerName: name, Label: "Key Account",
		BuyerGroup: name + " Group", Country: "Germany", Region: "Europe", RegisteredAddress: "1 Main St",
		BillingSameAsRegistered: true,
		Status:                  models.BuyerStatusActive,
		Contacts: []models.BuyerContact{
			{ContactName: "Pia", Roles: datatypes.JSONSlice[string]{models.BuyerContactRolePO}, IsPrimary: true},
			{ContactName: "Ola", Roles: datatypes.JSONSlice[string]{models.BuyerContactRoleAccountsPayable}, IsPrimary: true},
		},
		ShippingDestinations: []models.BuyerShippingDestination{{DestinationCountry: "Germany"}},
		SizeList:             []models.BuyerSizeList{{Department: "Kids", ProductCategory: "Tops", ProductType: "Tee", SizeType: "Alpha"}},
		Currencies:           []models.BuyerCurrency{{Currency: "USD"}, {Currency: "EUR"}},
		PaymentTerms:         []models.BuyerPaymentTerm{{PaymentTerms: "60 days", Incoterm: "FOB"}},
	}
	for _, brand := range brands {
		b.Brands = append(b.Brands, models.BuyerBrand{BrandName: brand})
	}
	return b
}

// setBuyerStatus moves a buyer straight to status, e.g. to make it Inactive
// after orders were booked for it.
func setBuyerStatus(t *testing.T, id uint, status string) {
	t.Helper()
	require.NoError(t, config.DB.Model(&models.Buyer{}).Where("id = ?", id).UpdateColumn("status", status).Error)
}

// acmeBuyerID is the id of a ready buyer named "Acme" on config.DB, created
// (with the buyer tables) on first use: the buyer standalone cost sheets are
// costed for in tests (POST /cost-sheets requires a selectable buyerId).
func acmeBuyerID(t *testing.T) uint {
	t.Helper()
	require.NoError(t, config.DB.AutoMigrate(models.BuyerModels()...))
	var b models.Buyer
	if err := config.DB.Where("buyer_name = ?", "Acme").First(&b).Error; err == nil {
		return b.ID
	}
	return seedReadyBuyer(t, "Acme")
}
