package controllers

import (
	"bytes"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/models"
)

func extractRequestContext(t *testing.T, userID uint, fields map[string]string) (*gin.Context, *httptest.ResponseRecorder) {
	t.Helper()
	var body bytes.Buffer
	mw := multipart.NewWriter(&body)
	part, err := mw.CreateFormFile("myFile", "po.csv")
	require.NoError(t, err)
	_, _ = part.Write([]byte("PO,Size,Qty\nKE1,S,10\n"))
	for k, v := range fields {
		require.NoError(t, mw.WriteField(k, v))
	}
	require.NoError(t, mw.Close())

	gin.SetMode(gin.TestMode)
	rec := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(rec)
	c.Request = httptest.NewRequest(http.MethodPost, "/orderbook/auto-extract", &body)
	c.Request.Header.Set("Content-Type", mw.FormDataContentType())
	c.Set(authz.ClaimsContextKey, &authn.Claims{UserID: userID})
	return c, rec
}

// TestAutoExtract_BuyerHintsComeFromTheBuyer: with a buyerId, the expected
// buyer, its brands and the allowed destinations are the buyer's own, not
// what the form sent.
func TestAutoExtract_BuyerHintsComeFromTheBuyer(t *testing.T) {
	config.DB = testutil.SetupDB(t, models.BuyerModels()...)
	buyer := models.Buyer{
		BuyerName:            "Acme",
		Brands:               []models.BuyerBrand{{BrandName: "Acme Kids"}, {BrandName: "Acme Men"}},
		ShippingDestinations: []models.BuyerShippingDestination{{DestinationCountry: "Germany"}, {DestinationCountry: "Spain"}},
	}
	buyer.OUId = 7
	require.NoError(t, config.DB.Create(&buyer).Error)

	c, _ := extractRequestContext(t, 7, map[string]string{
		"buyerId":      "1",
		"buyerName":    "Someone Else",
		"buyerBrands":  `["Fake Brand"]`,
		"destinations": `["Mars"]`,
		"sizes":        `["S","M"]`,
	})
	req, ok := parseAutoExtractRequest(c)
	require.True(t, ok)
	require.Equal(t, buyer.ID, req.buyerID)
	require.Equal(t, "Acme", req.in.ExpectedBuyer)
	require.Equal(t, []string{"Acme Kids", "Acme Men"}, req.in.ExpectedBuyerBrands)
	require.Equal(t, []string{"Germany", "Spain"}, req.in.AllowedDestinations)
	require.Equal(t, []string{"S", "M"}, req.in.AllowedSizes, "sizes still come from the form")

	// Without a buyerId the form's hints are used as before.
	c, _ = extractRequestContext(t, 7, map[string]string{"buyerName": "Someone Else", "destinations": `["Mars"]`})
	req, ok = parseAutoExtractRequest(c)
	require.True(t, ok)
	require.Equal(t, "Someone Else", req.in.ExpectedBuyer)
	require.Equal(t, []string{"Mars"}, req.in.AllowedDestinations)

	// An unknown buyer is refused.
	c, rec := extractRequestContext(t, 7, map[string]string{"buyerId": "99"})
	_, ok = parseAutoExtractRequest(c)
	require.False(t, ok)
	require.Equal(t, http.StatusNotFound, rec.Code, rec.Body.String())
}
