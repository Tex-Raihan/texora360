package utils

import (
	"bytes"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestBuildQuoteEmailUsesCIDImages(t *testing.T) {
	htmlBody, _ := buildQuoteEmail(QuoteEmailData{
		Style:                "TEST-STYLE",
		Fabrics:              []string{"Cotton"},
		Finish:               "Washed",
		Origin:               "Bangladesh",
		Colors:               []string{"Blue"},
		LeadTimeDays:         30,
		ProductCO2Kg:         4.2,
		IndustryAverageCO2Kg: 6.8,
	})

	for _, source := range []string{
		"cid:logo.png",
		"cid:quote-product",
		"cid:fabric_icon.png",
		"cid:finish_icon.png",
		"cid:color_image.png",
		"cid:origin_image.png",
		"cid:time_image.png",
		"cid:cotton-flower.png",
		"cid:factory-image.png",
	} {
		if !strings.Contains(htmlBody, source) {
			t.Errorf("expected quote HTML to contain %q", source)
		}
	}
	if strings.Contains(htmlBody, "localhost") || strings.Contains(htmlBody, "/public/email-assets/") {
		t.Fatal("quote HTML must not depend on recipient-accessible asset URLs")
	}
}

func TestQuoteEmailInlineImagesUsesEmbeddedFallback(t *testing.T) {
	images := quoteEmailInlineImages(QuoteEmailData{})
	if len(images) != 6 {
		t.Fatalf("expected logo, product, hardcoded detail, and CO2 images, got %d images", len(images))
	}
	for _, image := range images {
		if image.Name == "quote-product" {
			if image.ContentType != "image/png" {
				t.Fatalf("expected PNG fallback, got %q", image.ContentType)
			}
			if !bytes.Equal(image.Data, demoProductPNG) {
				t.Fatal("expected embedded demo product image fallback")
			}
			return
		}
	}
	t.Fatal("expected quote-product inline image")
}

func TestBuildQuoteEmailUsesHardcodedDetailsAndCO2Fallbacks(t *testing.T) {
	htmlBody, textBody := buildQuoteEmail(QuoteEmailData{
		Finish: "Ignored Finish",
		Origin: "Ignored Origin",
	})

	for _, expected := range []string{
		"Finish:</div>",
		"Garment Finish",
		"Origin:</div>",
		"Bangladesh",
		"CO2 SAVINGS COMPARISON",
		"12.3",
		"21.8",
		"Non Specified",
	} {
		if !strings.Contains(htmlBody, expected) {
			t.Errorf("expected quote HTML to contain %q", expected)
		}
	}
	if strings.Contains(htmlBody, "Ignored Finish") || strings.Contains(htmlBody, "Ignored Origin") {
		t.Fatal("quote HTML must use the hardcoded finish and origin")
	}
	if !strings.Contains(textBody, "Finish: Garment Finish") ||
		!strings.Contains(textBody, "Origin: Bangladesh") ||
		!strings.Contains(textBody, "MOQ: Non Specified") ||
		!strings.Contains(textBody, "Your Product CO2e: 12.3 kg") ||
		!strings.Contains(textBody, "Industry Average CO2e: 21.8 kg") {
		t.Fatal("plain-text quote is missing hardcoded details or CO2 fallbacks")
	}
}

func TestBuildQuoteEmailHasCompactMobileLayout(t *testing.T) {
	htmlBody, _ := buildQuoteEmail(QuoteEmailData{
		Style:           "RT5374654",
		ItemDescription: "Premium Cotton Long Sleeve Shirt",
		Fabrics:         []string{"100% Cotton (Plain Weave)"},
		Colors:          []string{"Passion Plum"},
		LeadTimeDays:    60,
		Quantity:        20000,
		MOQ:             3000,
		UnitPrice:       6.90,
	})

	for _, expected := range []string{
		`<meta name="viewport" content="width=device-width, initial-scale=1.0">`,
		`-webkit-text-size-adjust:100%`,
		`.overview-photo { width:50% !important;`,
		`.overview-details { width:50% !important;`,
		`.overview-style { font-size:14px !important;`,
		`.overview-description { font-size:14px !important;`,
		`.detail-label { font-size:12px !important;`,
		`.detail-value { font-size:13px !important;`,
		`.metric-cell { padding:12px 2px !important;`,
		`.co2-grid, .co2-grid > tbody, .co2-grid > tbody > tr { display:block !important;`,
		`.co2-gap { display:none !important;`,
		`.co2-card-image { display:block !important;`,
		`.co2-card-image { display:block !important; width:105px !important; height:85px !important;`,
		`class="overview-photo" width="46%"`,
		`class="overview-details" width="54%"`,
		`class="metric-cell" width="33%"`,
		`class="quote-note"`,
		`class="co2-card-image"`,
		`class="co2-card-copy"`,
	} {
		if !strings.Contains(htmlBody, expected) {
			t.Errorf("expected responsive quote HTML to contain %q", expected)
		}
	}

	if strings.Contains(htmlBody, ".overview-cell { display:block") {
		t.Fatal("mobile quote must keep the product image and details side by side")
	}
	if count := strings.Count(htmlBody, `class="metric-cell"`); count != 3 {
		t.Fatalf("expected one three-column quotation row, got %d metric cells", count)
	}
}

func TestBuildQuoteEmailPlacesCO2ImagesBesideCopyByDefault(t *testing.T) {
	htmlBody, _ := buildQuoteEmail(QuoteEmailData{})

	imageStyle := `class="co2-card-image" src="%s" width="105" height="85" alt="" style="display:block;width:105px;height:85px;object-fit:contain"`
	for _, source := range []string{"cid:cotton-flower.png", "cid:factory-image.png"} {
		expected := fmt.Sprintf(imageStyle, source)
		if !strings.Contains(htmlBody, expected) {
			t.Errorf("expected CO2 image %q to use the default image-left layout", source)
		}
	}

	copyStyle := `class="co2-card-copy" valign="middle"`
	if count := strings.Count(htmlBody, copyStyle); count != 2 {
		t.Fatalf("expected both CO2 text blocks on the right, got %d matching blocks", count)
	}

	if !strings.Contains(htmlBody, `class="co2-card" width="49%"`) ||
		!strings.Contains(htmlBody, `class="co2-gap" width="2%"`) {
		t.Fatal("expected equal-width CO2 cards with one centered gap")
	}
}

func TestNewQuoteEmailReferenceIDIsUniqueAndRFCStyle(t *testing.T) {
	first := newQuoteEmailReferenceID()
	second := newQuoteEmailReferenceID()

	if first == second {
		t.Fatal("quote emails must use unique reference IDs")
	}
	for _, referenceID := range []string{first, second} {
		if !strings.HasPrefix(referenceID, "<quote-") ||
			!strings.HasSuffix(referenceID, "@texora360.local>") ||
			strings.ContainsAny(referenceID, " \t\r\n") {
			t.Fatalf("invalid quote email reference ID %q", referenceID)
		}
	}
}

func TestFetchEmailImageDownloadsImage(t *testing.T) {
	want := []byte("test-image-bytes")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "image/png")
		_, _ = w.Write(want)
	}))
	defer server.Close()

	got, contentType, err := fetchEmailImage(server.URL + "/product.png")
	if err != nil {
		t.Fatalf("fetchEmailImage returned error: %v", err)
	}
	if contentType != "image/png" {
		t.Fatalf("expected image/png, got %q", contentType)
	}
	if !bytes.Equal(got, want) {
		t.Fatalf("downloaded bytes differ: got %q", got)
	}
}
