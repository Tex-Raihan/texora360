package utils

import (
	"os"
	"testing"
)

func TestSendQuoteEmailLive(t *testing.T) {
	to := os.Getenv("SMTP_TEST_TO")
	if to == "" {
		t.Skip("set SMTP_TEST_TO to run the live SMTP test")
	}
	if err := SendQuoteEmail(to, QuoteEmailData{
		Style:               "TEST-STYLE",
		ItemDescription:     "SMTP test quote",
		Fabrics:             []string{"Test Fabric"},
		Quantity:            3000,
		UnitPrice:           6.65,
		EstimatedOrderValue: 19950,
	}); err != nil {
		t.Fatalf("send live quote email: %v", err)
	}
}
