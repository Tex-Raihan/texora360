package utils

import (
	"bytes"
	"strings"
	"testing"
)

func TestCodeEmailTemplate_HasLogoCodeAndFooter(t *testing.T) {
	htmlBody, textBody := getCodeEmailTemplate("Verify your sign-up", "Enter this code.", "123456", "Active for 10 minutes.")

	for _, want := range []string{
		`src="cid:` + texoraLogoCID + `"`, // the inline logo
		"Verify your sign-up",
		"123456",
		"Active for 10 minutes.",
		"Texora360 ERP Solutions",
	} {
		if !strings.Contains(htmlBody, want) {
			t.Errorf("HTML body is missing %q", want)
		}
	}
	for _, want := range []string{"Verify your sign-up", "123456", "Active for 10 minutes."} {
		if !strings.Contains(textBody, want) {
			t.Errorf("text body is missing %q", want)
		}
	}
}

func TestCodeEmailTemplate_EscapesHTML(t *testing.T) {
	htmlBody, _ := getCodeEmailTemplate("<b>T</b>", "<script>alert(1)</script>", "1<2", `"quoted" & more`)
	for _, raw := range []string{"<b>T</b>", "<script>", "1<2"} {
		if strings.Contains(htmlBody, raw) {
			t.Errorf("HTML body contains unescaped %q", raw)
		}
	}
}

func TestTexoraLogoIsEmbedded(t *testing.T) {
	if !bytes.HasPrefix(texoraLogoPNG, []byte("\x89PNG\r\n\x1a\n")) {
		t.Fatal("the embedded logo is not a PNG")
	}
	img := texoraLogoImage()
	if img.Name != texoraLogoCID || img.ContentType != "image/png" || len(img.Data) == 0 {
		t.Fatalf("unexpected inline image: %+v", img)
	}
}
