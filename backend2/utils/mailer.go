  // file: backend/utils/mailer.go
package utils

import (
	cryptorand "crypto/rand"
	"fmt"
	"html"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"

	"gopkg.in/gomail.v2"
)

// emailData holds the data for the email templates.
type emailData struct {
	Title      string
	Body       string
	ButtonText string
	ButtonLink string
	Signature  string
}

type inlineEmailImage struct {
	Name        string
	ContentType string
	Data        []byte
}

// getEmailTemplate returns the HTML and plain text email templates.
func getEmailTemplate(data emailData) (string, string) {
	// HTML body for rich email clients
	htmlBody := fmt.Sprintf(`
        <html>
        <body style="font-family: Arial, sans-serif; color: #333;">
            <h2>%s</h2>
            <p>%s</p>
            <p>
                <a href="%s" style="background-color: #4CAF50; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">
                    %s
                </a>
            </p>
            <p>If the button doesn't work, copy this link into your browser:</p>
            <p>%s</p>
            <br>
            <p>%s</p>
        </body>
        </html>
    `, data.Title, data.Body, data.ButtonLink, data.ButtonText, data.ButtonLink, data.Signature)

	// Plain text body for fallback
	textBody := fmt.Sprintf(`
%s

%s

Click the link below:

%s

%s
`, data.Title, data.Body, data.ButtonLink, data.Signature)

	return htmlBody, textBody
}

// sendEmail is a generic function to send emails.
func sendEmail(toEmail, subject, htmlBody, textBody string, inlineImages ...inlineEmailImage) error {
	return sendEmailWithCc(toEmail, "", subject, htmlBody, textBody, inlineImages...)
}

func sendEmailWithCc(toEmail, ccEmail, subject, htmlBody, textBody string, inlineImages ...inlineEmailImage) error {
	return sendEmailWithCcAndReference(toEmail, ccEmail, subject, htmlBody, textBody, "", inlineImages...)
}

func sendEmailWithCcAndReference(toEmail, ccEmail, subject, htmlBody, textBody, referenceID string, inlineImages ...inlineEmailImage) error {
	toEmails := []string{}
	if strings.TrimSpace(toEmail) != "" {
		toEmails = []string{toEmail}
	}
	ccEmails := []string{}
	if strings.TrimSpace(ccEmail) != "" {
		ccEmails = []string{ccEmail}
	}
	return sendEmailWithCcListAndReference(toEmails, ccEmails, subject, htmlBody, textBody, referenceID, inlineImages...)
}

// sendEmailWithCcListAndReference is the list-recipient counterpart of
// sendEmailWithCcAndReference, used by the quote flow so a single quote can
// be emailed to multiple To/Cc addresses at once.
func sendEmailWithCcListAndReference(toEmails, ccEmails []string, subject, htmlBody, textBody, referenceID string, inlineImages ...inlineEmailImage) error {
	// Load SMTP config from env
	smtpHost := os.Getenv("SMTP_HOST")
	smtpPortStr := os.Getenv("SMTP_PORT")
	fromEmail := os.Getenv("SMTP_EMAIL")
	smtpUser := os.Getenv("SMTP_EMAIL")
	smtpPass := os.Getenv("SMTP_PASS")

	smtpPort, err := strconv.Atoi(smtpPortStr)
	if err != nil {
		return fmt.Errorf("invalid SMTP_PORT: %w", err)
	}
	if strings.TrimSpace(smtpHost) == "" || strings.TrimSpace(fromEmail) == "" || smtpPass == "" {
		return fmt.Errorf("SMTP configuration is incomplete")
	}
	if len(toEmails) == 0 {
		return fmt.Errorf("at least one recipient email is required")
	}

	// Compose email
	m := gomail.NewMessage()
	m.SetHeader("From", fromEmail)
	m.SetHeader("To", toEmails...)
	if len(ccEmails) > 0 {
		m.SetHeader("Cc", ccEmails...)
	}
	m.SetHeader("Subject", subject)
	if strings.TrimSpace(referenceID) != "" {
		m.SetHeader("References", referenceID)
	}
	m.SetBody("text/plain", textBody)
	m.AddAlternative("text/html", htmlBody)
	for _, image := range inlineImages {
		if image.Name == "" || len(image.Data) == 0 {
			continue
		}
		data := image.Data
		settings := []gomail.FileSetting{
			gomail.SetCopyFunc(func(w io.Writer) error {
				_, err := w.Write(data)
				return err
			}),
		}
		if image.ContentType != "" {
			settings = append(settings, gomail.SetHeader(map[string][]string{
				"Content-Type": {image.ContentType},
			}))
		}
		m.Embed(image.Name, settings...)
	}

	// Send email
	d := gomail.NewDialer(smtpHost, smtpPort, smtpUser, smtpPass)

	toList := strings.Join(toEmails, ", ")
	if err := smtpDelivery.send(smtpHost, func() error { return d.DialAndSend(m) }); err != nil {
		log.Printf("❌ Failed to send email to %s%s: %v\n", toList, quoteCcLogSuffix(ccEmails), err)
		return err
	} else {
		log.Printf("✅ Email with subject '%s' sent to %s%s\n", subject, toList, quoteCcLogSuffix(ccEmails))
	}
	return nil
}

func quoteCcLogSuffix(ccEmails []string) string {
	if len(ccEmails) == 0 {
		return ""
	}
	return fmt.Sprintf(" cc %s", strings.Join(ccEmails, ", "))
}

type QuoteEmailData struct {
	Style                string
	ItemDescription      string
	Fabrics              []string
	Finish               string
	Origin               string
	Colors               []string
	LeadTime             string
	LeadTimeDays         int
	Quantity             int
	MOQ                  int
	UnitPrice            float64
	EstimatedOrderValue  float64
	ProductCO2Kg         float64
	IndustryAverageCO2Kg float64
	ProductImageURL      string
	UpdatedAt            time.Time
}

const quoteEmailOrigin = "Bangladesh"

// quoteEmailNotSpecified is the placeholder shown for any product detail the
// quote request did not provide. The row itself is always rendered so the
// email layout stays identical whether or not cost_qr sent every field.
const quoteEmailNotSpecified = "Not specified"

// cleanQuoteList joins a list of detail values (fabrics, colors) into a
// single comma-separated string, dropping blank entries. It returns "" when
// nothing usable was provided so the caller can render the placeholder.
func cleanQuoteList(values []string) string {
	cleaned := make([]string, 0, len(values))
	for _, value := range values {
		if trimmed := strings.TrimSpace(value); trimmed != "" {
			cleaned = append(cleaned, trimmed)
		}
	}
	return strings.Join(cleaned, ", ")
}

// quoteDetailRow renders one icon + label/value line inside the product
// details card, mirroring the app's fabric/finish/color/origin/lead-time rows.
// The row is always rendered; an empty value falls back to a placeholder so
// the field is visible with an empty/"Not specified" data slot.
func quoteDetailRow(icon, label, value string) string {
	if strings.TrimSpace(value) == "" {
		value = quoteEmailNotSpecified
	}
	return fmt.Sprintf(`
<tr>
  <td class="detail-icon-cell" width="26" valign="top" style="padding-bottom:10px">
    <table class="detail-icon-box" role="presentation" width="20" height="20" cellpadding="0" cellspacing="0" style="background:#f0f0f0;border-radius:3px">
      <tr><td align="center" valign="middle"><img src="%s" width="14" height="14" alt="" style="display:block"></td></tr>
    </table>
  </td>
  <td class="detail-copy" valign="top" style="padding-bottom:10px;padding-left:6px">
    <div class="detail-label" style="font-size:12px;color:#707070;font-family:'Inter',Arial,sans-serif">%s</div>
    <div class="detail-value" style="font-size:13.5px;font-weight:600;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">%s</div>
  </td>
</tr>`, icon, label, value)
}

func SendQuoteEmail(toEmail string, quote QuoteEmailData) error {
	return SendQuoteEmailWithCc([]string{toEmail}, nil, quote)
}

// SendQuoteEmailWithCc sends a quote to one or more To recipients, optionally
// Cc'ing one or more additional addresses.
func SendQuoteEmailWithCc(toEmails, ccEmails []string, quote QuoteEmailData) error {
	htmlBody, textBody := buildQuoteEmail(quote)
	return sendEmailWithCcListAndReference(
		toEmails,
		ccEmails,
		"Your Texora360 Quote",
		htmlBody,
		textBody,
		newQuoteEmailReferenceID(),
	)
}

// newQuoteEmailReferenceID keeps standalone automated quotes out of an
// existing Gmail conversation without changing the visible subject or body.
func newQuoteEmailReferenceID() string {
	randomBytes := make([]byte, 16)
	if _, err := cryptorand.Read(randomBytes); err == nil {
		return fmt.Sprintf("<quote-%x@texora360.local>", randomBytes)
	}
	return fmt.Sprintf("<quote-%d@texora360.local>", time.Now().UnixNano())
}


func fetchEmailImage(rawURL string) ([]byte, string, error) {
	rawURL = strings.TrimSpace(rawURL)
	if rawURL == "" {
		return nil, "", fmt.Errorf("product image URL is empty")
	}

	imageURL, err := url.Parse(rawURL)
	if err != nil {
		return nil, "", fmt.Errorf("invalid product image URL: %w", err)
	}
	if !imageURL.IsAbs() {
		baseURL := strings.TrimRight(strings.TrimSpace(os.Getenv("WEB_URL")), "/") + "/"
		base, parseErr := url.Parse(baseURL)
		if parseErr != nil || !base.IsAbs() {
			return nil, "", fmt.Errorf("relative product image URL requires an absolute WEB_URL")
		}
		imageURL = base.ResolveReference(imageURL)
	}
	if imageURL.Scheme != "http" && imageURL.Scheme != "https" {
		return nil, "", fmt.Errorf("unsupported product image URL scheme %q", imageURL.Scheme)
	}

	client := &http.Client{Timeout: 10 * time.Second}
	response, err := client.Get(imageURL.String())
	if err != nil {
		return nil, "", fmt.Errorf("download product image: %w", err)
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return nil, "", fmt.Errorf("download product image: status %s", response.Status)
	}

	const maxImageBytes = 8 << 20
	data, err := io.ReadAll(io.LimitReader(response.Body, maxImageBytes+1))
	if err != nil {
		return nil, "", fmt.Errorf("read product image: %w", err)
	}
	if len(data) == 0 {
		return nil, "", fmt.Errorf("product image is empty")
	}
	if len(data) > maxImageBytes {
		return nil, "", fmt.Errorf("product image exceeds %d bytes", maxImageBytes)
	}

	contentType := strings.TrimSpace(strings.Split(response.Header.Get("Content-Type"), ";")[0])
	if contentType == "" || contentType == "application/octet-stream" {
		contentType = http.DetectContentType(data)
	}
	if !strings.HasPrefix(contentType, "image/") {
		return nil, "", fmt.Errorf("product image has content type %q", contentType)
	}
	return data, contentType, nil
}

// buildQuoteEmail renders the HTML/plain-text quote email bodies. Split out
// from SendQuoteEmail so the markup can be rendered and inspected in tests
// without needing SMTP configuration.
func buildQuoteEmail(quote QuoteEmailData) (string, string) {
	style := html.EscapeString(strings.TrimSpace(quote.Style))
	itemDescription := html.EscapeString(strings.TrimSpace(quote.ItemDescription))
	// Every product detail is passed through as-is; an empty field is left
	// empty here and rendered as a "Not specified" placeholder by
	// quoteDetailRow, so the row is always visible with an empty data slot.
	fabrics := html.EscapeString(cleanQuoteList(quote.Fabrics))
	finishRaw := strings.TrimSpace(quote.Finish)
	finish := html.EscapeString(finishRaw)
	// Origin is always Bangladesh regardless of what the quote request sends.
	originRaw := "Bangladesh"
	origin := html.EscapeString(originRaw)
	colors := html.EscapeString(cleanQuoteList(quote.Colors))
	leadTimeRaw := strings.TrimSpace(quote.LeadTime)
	if leadTimeRaw == "" && quote.LeadTimeDays > 0 {
		leadTimeRaw = fmt.Sprintf("%d Days", quote.LeadTimeDays)
	}
	leadTime := html.EscapeString(leadTimeRaw)
	moq := quoteEmailNotSpecified
	if quote.MOQ > 0 {
		moq = formatThousands(quote.MOQ)
	}
	productImage := "cid:quote-product"
	updatedAt := quote.UpdatedAt
	if updatedAt.IsZero() {
		updatedAt = time.Now()
	}

	// CO2 SAVINGS COMPARISON card is intentionally disabled: leave the
	// section empty so the quote email ends after the LIVE QUOTATION card.
	co2Section := ""

	detailRows := quoteDetailRow("cid:fabric_icon.png", "Fabric:", fabrics) +
		quoteDetailRow("cid:finish_icon.png", "Finish:", finish) +
		quoteDetailRow("cid:color_image.png", "Color:", colors) +
		quoteDetailRow("cid:origin_image.png", "Origin:", origin) +
		quoteDetailRow("cid:leadtime_icon.png", "Lead Time:", leadTime)

	htmlBody := fmt.Sprintf(`<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<meta charset="utf-8">
<style>
  body, table, td, div, span { -webkit-text-size-adjust:100%%; -ms-text-size-adjust:100%%; }
  table { border-collapse:separate; }
  img { border:0; outline:none; text-decoration:none; height:auto; }
  @media only screen and (max-width:600px) {
    .email-bg { background:#fff !important; }
    .email-gutter { padding:0 10px !important; }
    .logo-cell { text-align:left !important; padding:14px 4px 26px !important; }
    .logo-image { height:36px !important; max-width:82%% !important; }
    .section-card { box-shadow:none !important; }
    .section-padding { padding:14px 10px !important; }
    .section-title { font-size:14px !important; }
    .overview-photo { width:50%% !important; padding:7px 5px 7px 7px !important; }
    .overview-details { width:50%% !important; padding:7px 7px 7px 5px !important; }
    .overview-image { width:100%% !important; max-width:100%% !important; height:auto !important; }
    .overview-style { font-size:14px !important; }
    .overview-description { font-size:14px !important; margin-bottom:7px !important; }
    .detail-icon-cell { width:22px !important; padding-bottom:7px !important; }
    .detail-icon-box { width:18px !important; height:18px !important; }
    .detail-copy { padding:0 0 7px 4px !important; overflow-wrap:anywhere !important; word-break:break-word !important; }
    .detail-label { font-size:12px !important; }
    .detail-value { font-size:13px !important; }
    .quote-heading { font-size:14px !important; }
    .best-value { font-size:10px !important; padding:6px 8px !important; }
    .metric-cell { padding:12px 2px !important; }
    .metric-label { font-size:8.5px !important; }
    .metric-value { font-size:13px !important; }
    .metric-note { font-size:8.5px !important; }
    .quote-note { font-size:9.5px !important; line-height:1.45 !important; padding:10px 8px 10px 0 !important; }
    .co2-grid, .co2-grid > tbody, .co2-grid > tbody > tr { display:block !important; width:100%% !important; }
    .co2-card { display:block !important; width:auto !important; margin:10px 0 0 !important; padding:10px 12px !important; }
    .co2-gap { display:none !important; }
    .co2-image-cell { width:117px !important; padding-right:12px !important; }
    .co2-card-image { display:block !important; width:105px !important; height:85px !important; margin:0 !important; }
    .co2-card-copy { vertical-align:middle !important; }
  }
  @media only screen and (max-width:360px) {
    .email-gutter { padding:0 6px !important; }
    .section-padding { padding:12px 7px !important; }
    .overview-photo { width:48%% !important; }
    .overview-details { width:52%% !important; }
    .detail-value { font-size:12.5px !important; }
    .co2-image-cell { padding-right:8px !important; }
  }
</style>
</head>
<body class="email-bg" style="margin:0;padding:0;background:#f5f5f5;font-family:'Inter',Arial,Helvetica,sans-serif;color:#333">
<table class="email-bg" role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f5f5f5">
<tr><td class="email-gutter" align="center" style="padding:20px 12px">
<table role="presentation" width="100%%" style="max-width:520px" cellpadding="0" cellspacing="0">
<tr><td class="logo-cell" style="text-align:center;padding-bottom:16px">
  <img class="logo-image" src="%s" alt="Goodearth Apparels Ltd." height="42" style="display:inline-block;max-width:90%%;height:42px">
</td></tr>

<tr><td>
  <table class="section-card" role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#fff;border-radius:8px;box-shadow:0 2px 7px rgba(0,0,0,0.08)">
    <tr>
      <td class="overview-photo" width="46%%" valign="top" style="padding:10px">
        <img class="overview-image" src="%s" width="100%%" alt="%s" style="display:block;max-width:100%%;height:auto;border-radius:6px">
      </td>
      <td class="overview-details" width="54%%" valign="top" style="padding:10px">
        <div class="overview-style" style="font-size:14px;font-weight:600;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">STYLE: %s</div>
        <div class="overview-description" style="font-size:14px;font-weight:500;color:#3e3e3e;margin:4px 0 10px;line-height:1.3;font-family:'Inter',Arial,sans-serif">%s</div>
        <table role="presentation" width="100%%" cellpadding="0" cellspacing="0">%s</table>
      </td>
    </tr>
  </table>
</td></tr>

<tr><td style="padding-top:16px">
  <table class="section-card" role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#fff;border-radius:8px;box-shadow:0 2px 7px rgba(0,0,0,0.08)">
    <tr><td class="section-padding" style="padding:16px">
      <table role="presentation" width="100%%" cellpadding="0" cellspacing="0">
        <tr>
          <td class="quote-heading" style="font-size:15px;font-weight:500;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">LIVE QUOTATION</td>
          <td align="right">
            <span class="best-value" style="background:#ffebc7;color:#f59e0b;font-size:12px;font-weight:500;border-radius:6px;padding:6px 10px;font-family:'Inter',Arial,sans-serif;white-space:nowrap">&#9733; Best Value</span>
          </td>
        </tr>
      </table>
      <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f7f7f7;border:1px solid #d8d8d8;border-radius:7px;margin-top:12px">
        <tr>
          <td class="metric-cell" width="33%%" align="center" style="padding:14px 4px">
            <div class="metric-label" style="font-size:9.5px;font-weight:500;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">UNIT PRICE</div>
            <div class="metric-value" style="font-size:14px;font-weight:600;color:#f59e0b;margin-top:4px;font-family:'Inter',Arial,sans-serif">$%.2f</div>
            <div class="metric-note" style="font-size:9.5px;color:#707070;margin-top:2px;font-family:'Inter',Arial,sans-serif">/PC</div>
          </td>
          <td class="metric-cell" width="34%%" align="center" style="padding:14px 4px;border-left:1px solid #d8d8d8;border-right:1px solid #d8d8d8">
            <div class="metric-label" style="font-size:9.5px;font-weight:500;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">EST. ORDER VALUE</div>
            <div class="metric-value" style="font-size:14px;font-weight:600;color:#f59e0b;margin-top:4px;font-family:'Inter',Arial,sans-serif">$%s</div>
            <div class="metric-note" style="font-size:9.5px;color:#707070;margin-top:2px;font-family:'Inter',Arial,sans-serif">/%s PCS</div>
          </td>
          <td class="metric-cell" width="33%%" align="center" style="padding:14px 4px">
            <div class="metric-label" style="font-size:9.5px;font-weight:500;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">MOQ</div>
            <div class="metric-value" style="font-size:14px;font-weight:600;color:#f59e0b;margin-top:4px;font-family:'Inter',Arial,sans-serif">%s</div>
          </td>
        </tr>
      </table>
      <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f7f7f7;border:1px solid #d8d8d8;border-radius:7px;margin-top:9px">
        <tr>
          <td width="38" valign="top" align="center" style="padding:11px 0 11px 10px">
            <span style="display:inline-block;width:17px;height:17px;line-height:17px;border:1.5px solid #555;border-radius:50%%;font-size:11px;font-weight:700;color:#555;font-family:Arial,sans-serif">i</span>
          </td>
          <td class="quote-note" style="padding:11px 12px 11px 7px;font-size:10.5px;line-height:1.5;color:#3e3e3e;font-family:'Inter',Arial,sans-serif">
            Prices are based on Non-Nominated Trims and Non-Nominated Fabric with Standard Packing. Any deviation or changes will impact the prices accordingly | Last Update: %s.
          </td>
        </tr>
      </table>
    </td></tr>
  </table>
</td></tr>
%s
</table>
</td></tr>
</table>
</body>
</html>`,
		"cid:logo.png",
		productImage, style,
		style,
		itemDescription,
		detailRows,
		quote.UnitPrice,
		formatThousands(int(quote.EstimatedOrderValue)),
		formatThousands(quote.Quantity),
		moq,
		formatEmailDate(updatedAt),
		co2Section,
	)

	textLines := []string{"Your Texora360 Quote", ""}
	// Optional identity lines are only added when present...
	addLine := func(label, value string) {
		if strings.TrimSpace(value) != "" {
			textLines = append(textLines, fmt.Sprintf("%s: %s", label, value))
		}
	}
	// ...but every product-detail field is always listed, falling back to the
	// placeholder, so the plain-text part mirrors the always-visible HTML rows.
	addDetailLine := func(label, value string) {
		if strings.TrimSpace(value) == "" {
			value = quoteEmailNotSpecified
		}
		textLines = append(textLines, fmt.Sprintf("%s: %s", label, value))
	}
	addLine("Style", quote.Style)
	addLine("Item", quote.ItemDescription)
	addDetailLine("Fabric", cleanQuoteList(quote.Fabrics))
	addDetailLine("Finish", finishRaw)
	addDetailLine("Origin", originRaw)
	addDetailLine("Color", cleanQuoteList(quote.Colors))
	addDetailLine("Lead Time", leadTimeRaw)
	textLines = append(textLines,
		fmt.Sprintf("Quantity: %d PCS", quote.Quantity),
		fmt.Sprintf("Unit price: $%.2f", quote.UnitPrice),
		fmt.Sprintf("Estimated order value: $%.2f", quote.EstimatedOrderValue),
		fmt.Sprintf("MOQ: %s", moq),
	)
	textBody := strings.Join(textLines, "\n") + "\n"

	return htmlBody, textBody
}

var emailMonths = [...]string{"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}

func formatEmailDate(t time.Time) string {
	return fmt.Sprintf("%d %s, %d", t.Day(), emailMonths[t.Month()-1], t.Year())
}

func formatThousands(value int) string {
	negative := value < 0
	if negative {
		value = -value
	}
	digits := strconv.Itoa(value)
	var out []byte
	for i, d := range []byte(digits) {
		if i > 0 && (len(digits)-i)%3 == 0 {
			out = append(out, ',')
		}
		out = append(out, d)
	}
	if negative {
		return "-" + string(out)
	}
	return string(out)
}

// SendVerificationEmail sends an email to verify the user's email address.
func SendVerificationEmail(toEmail, verificationUrl string) {
	data := emailData{
		Title:      "Verify Your Email Address",
		Body:       "Thanks for signing up! Please click the button below to verify your email address.",
		ButtonText: "Verify Email",
		ButtonLink: verificationUrl,
		Signature:  "If you didn't request this, please ignore this email.\n\nBest regards,\nThe Texora360 Team",
	}

	subject := "Verify your Email"
	htmlBody, textBody := getEmailTemplate(data)

	sendEmail(toEmail, subject, htmlBody, textBody)
}

// SendUserCreatedVerificationEmail tells a user an administrator created
// their account (POST /users) and asks them to verify the address. The
// password is never in the email: the administrator shares it separately.
func SendUserCreatedVerificationEmail(toEmail, name, role, verificationUrl string) {
	data := emailData{
		Title: "Verify Your Email Address",
		Body: fmt.Sprintf("Hi %s, an administrator has created a Texora360 account for you with the role %s. "+
			"Please click the button below to verify your email address. You can sign in after verifying, "+
			"with the password your administrator gives you.", html.EscapeString(name), html.EscapeString(role)),
		ButtonText: "Verify Email",
		ButtonLink: verificationUrl,
		Signature:  "This link expires in 7 days. If you didn't expect this email, please ignore it.\n\nBest regards,\nThe Texora360 Team",
	}

	htmlBody, textBody := getEmailTemplate(data)
	sendEmail(toEmail, "Verify your Texora360 account", htmlBody, textBody)
}

// SendPasswordResetEmail sends an email with a password reset link.
func SendPasswordResetEmail(toEmail, resetUrl string) {
	data := emailData{
		Title:      "Password Reset Request",
		Body:       "You have requested to reset your password. Click the button below to reset it.",
		ButtonText: "Reset Password",
		ButtonLink: resetUrl,
		Signature:  "This link will expire in 30 minutes.\nIf you didn't request a reset, please ignore this email.\n\nBest regards,\nThe Texora360 Team",
	}

	subject := "Password Reset"
	htmlBody, textBody := getEmailTemplate(data)

	sendEmail(toEmail, subject, htmlBody, textBody)
}

// SendInviteEmail sends an email to invite a new user to the platform.
func SendInviteEmail(toEmail, inviteUrl string) {
	data := emailData{
		Title:      "You're Invited to Join Texora360!",
		Body:       "An administrator has invited you to join Texora360. Click the button below to set up your account.",
		ButtonText: "Set Up Account",
		ButtonLink: inviteUrl,
		Signature:  "If you didn't expect this invitation, please ignore this email.\n\nBest regards,\nThe Texora360 Team",
	}

	subject := "You're Invited to Join Texora360!"
	htmlBody, textBody := getEmailTemplate(data)

	sendEmail(toEmail, subject, htmlBody, textBody)
}

const supplierEmailSignature = "Best regards,\nThe Texora360 Team"

// getNoticeEmailTemplate is getEmailTemplate for a message with no button.
// lines are escaped, since some of them (a rejection reason) come from user
// input.
func getNoticeEmailTemplate(title, signature string, lines ...string) (string, string) {
	var htmlLines, textLines strings.Builder
	for _, line := range lines {
		htmlLines.WriteString("<p>" + strings.ReplaceAll(html.EscapeString(line), "\n", "<br>") + "</p>\n")
		textLines.WriteString(line + "\n\n")
	}
	htmlBody := fmt.Sprintf(`
        <html>
        <body style="font-family: Arial, sans-serif; color: #333;">
            <h2>%s</h2>
            %s
            <br>
            <p>%s</p>
        </body>
        </html>
    `, html.EscapeString(title), htmlLines.String(), strings.ReplaceAll(html.EscapeString(signature), "\n", "<br>"))
	textBody := fmt.Sprintf("\n%s\n\n%s%s\n", title, textLines.String(), signature)
	return htmlBody, textBody
}

// SendSupplierOtpEmail sends the 6-digit code an external supplier enters
// on the sign-up page's email verification step.
func SendSupplierOtpEmail(toEmail, code string, validFor time.Duration) error {
	htmlBody, textBody := getCodeEmailTemplate(
		"Verify your Texora360 sign-up",
		"We have received a supplier sign-up attempt with the following code. Please enter it in the browser window where you started signing up for Texora360.",
		code,
		fmt.Sprintf("If you did not attempt to sign up but received this email, please disregard it. The code will remain active for %d minutes.", int(validFor.Minutes())),
	)
	return sendEmail(toEmail, "Your Texora360 supplier verification code", htmlBody, textBody, texoraLogoImage())
}

// SendSupplierSubmittedEmail confirms an external supplier's application
// has been received and is under review.
func SendSupplierSubmittedEmail(toEmail, supplierName string) error {
	htmlBody, textBody := getNoticeEmailTemplate(
		"Application received",
		supplierEmailSignature,
		fmt.Sprintf("Thank you, %s. Your supplier application and documents have been received and are now under review by our team.", supplierName),
		"You will receive an email once your application has been reviewed.",
	)
	return sendEmail(toEmail, "Your Texora360 supplier application was received", htmlBody, textBody)
}

// SendSupplierApprovedEmail tells an external supplier their application
// was approved, with their supplier ID and where to sign in.
func SendSupplierApprovedEmail(toEmail, supplierName string, supplierID uint, loginURL string) error {
	data := emailData{
		Title: "Your supplier application is approved",
		Body: fmt.Sprintf("Congratulations, %s. Your supplier application has been approved. Your supplier ID is %d.",
			html.EscapeString(supplierName), supplierID),
		ButtonText: "Sign in",
		ButtonLink: loginURL,
		Signature:  supplierEmailSignature,
	}
	htmlBody, textBody := getEmailTemplate(data)
	return sendEmail(toEmail, "Your Texora360 supplier application is approved", htmlBody, textBody)
}

// SendSupplierInviteEmail invites an approved internal supplier (one Source
// created, which never signed up) to the supplier portal: the link opens the
// portal's "Set your password" page with a one-time token.
func SendSupplierInviteEmail(toEmail, supplierName, setPasswordURL string) error {
	data := emailData{
		Title: "Your supplier account is ready",
		Body: fmt.Sprintf("Hello %s, your supplier account has been approved. Set your password to sign in "+
			"to the Texora360 supplier portal, where you can see and answer bidding invitations. "+
			"The link is valid for 7 days.", html.EscapeString(supplierName)),
		ButtonText: "Set your password",
		ButtonLink: setPasswordURL,
		Signature:  supplierEmailSignature,
	}
	htmlBody, textBody := getEmailTemplate(data)
	return sendEmail(toEmail, "Set your Texora360 supplier portal password", htmlBody, textBody)
}

// BidInvitation is one supplier's invitation to a bid that has just gone
// live (SendBidInvitationEmail).
type BidInvitation struct {
	SupplierName string
	// BidCode is the bidding id (BE-0007).
	BidCode string
	// Items are the bid's lines as the supplier reads them, e.g.
	// "Button (Stitching Trims)".
	Items []string
	// Deadline is when bidding closes; nil when the bid has none.
	Deadline *time.Time
	// Link opens the supplier portal.
	Link string
}

// bidInvitationItemLimit caps the items listed in the email; the rest are
// counted.
const bidInvitationItemLimit = 10

// SendBidInvitationEmail invites a supplier to bid inv.BidCode, with its
// items, its deadline and a link to the supplier portal.
func SendBidInvitationEmail(toEmail string, inv BidInvitation) error {
	var body strings.Builder
	fmt.Fprintf(&body, "Hello %s, you are invited to take part in bid %s.",
		html.EscapeString(inv.SupplierName), html.EscapeString(inv.BidCode))
	body.WriteString(bidInvitationItemList(inv))
	if inv.Deadline != nil {
		fmt.Fprintf(&body, " Bidding closes on %s.", inv.Deadline.Local().Format("2 Jan 2006, 3:04 PM"))
	}
	body.WriteString(" Sign in to the Texora360 supplier portal to see the bid and submit your price.")
	data := emailData{
		Title:      "You are invited to bid " + html.EscapeString(inv.BidCode),
		Body:       body.String(),
		ButtonText: "Open the bid",
		ButtonLink: inv.Link,
		Signature:  supplierEmailSignature,
	}
	htmlBody, textBody := getEmailTemplate(data)
	return sendEmail(toEmail, "Invitation to bid "+inv.BidCode+" - Texora360", htmlBody, textBody)
}

// bidInvitationItemList is inv's items for an email body ("Items: a, b and
// 3 more."), escaped; "" when it has none.
func bidInvitationItemList(inv BidInvitation) string {
	if len(inv.Items) == 0 {
		return ""
	}
	shown := inv.Items
	if len(shown) > bidInvitationItemLimit {
		shown = shown[:bidInvitationItemLimit]
	}
	escaped := make([]string, len(shown))
	for i, item := range shown {
		escaped[i] = html.EscapeString(item)
	}
	list := strings.Join(escaped, ", ")
	if more := len(inv.Items) - len(shown); more > 0 {
		list += fmt.Sprintf(" and %d more", more)
	}
	return " Items: " + list + "."
}

// SendBidClosingReminderEmail tells a supplier invited to bid inv.BidCode
// that it closes in about 2 hours, with its items, its deadline and a link
// to the bid.
func SendBidClosingReminderEmail(toEmail string, inv BidInvitation) error {
	var body strings.Builder
	fmt.Fprintf(&body, "Hello %s, bid %s", html.EscapeString(inv.SupplierName), html.EscapeString(inv.BidCode))
	if inv.Deadline != nil {
		fmt.Fprintf(&body, " closes on %s (in about 2 hours).", inv.Deadline.Local().Format("2 Jan 2006, 3:04 PM"))
	} else {
		body.WriteString(" closes in about 2 hours.")
	}
	body.WriteString(bidInvitationItemList(inv))
	body.WriteString(" Sign in to the Texora360 supplier portal to submit or revise your price before it closes.")
	data := emailData{
		Title:      "Bid " + html.EscapeString(inv.BidCode) + " closes in 2 hours",
		Body:       body.String(),
		ButtonText: "Open the bid",
		ButtonLink: inv.Link,
		Signature:  supplierEmailSignature,
	}
	htmlBody, textBody := getEmailTemplate(data)
	return sendEmail(toEmail, "Bid "+inv.BidCode+" closes in 2 hours - Texora360", htmlBody, textBody)
}

// SendLoginOtpEmail sends the 6-digit code for the email one-time-code login
// (POST /auth/request-otp). The code appears only in the message body; it is
// never logged.
func SendLoginOtpEmail(toEmail, code string, validFor time.Duration) error {
	htmlBody, textBody := getCodeEmailTemplate(
		"Your Texora360 sign-in code",
		"We have received a sign-in request with the following code. Please enter it in the browser window where you started signing in to Texora360.",
		code,
		fmt.Sprintf("If you did not request this, please disregard this email. The code will remain active for %d minutes. Never share it with anyone.", int(validFor.Minutes())),
	)
	return sendEmail(toEmail, "Your Texora360 sign-in code", htmlBody, textBody, texoraLogoImage())
}

// SendSupplierRejectedEmail tells an external supplier their application
// was sent back, with the reviewer's reason, so they can fix and resubmit.
func SendSupplierRejectedEmail(toEmail, supplierName, reason string) error {
	htmlBody, textBody := getNoticeEmailTemplate(
		"Your supplier application needs changes",
		supplierEmailSignature,
		fmt.Sprintf("Hello %s, our team has reviewed your supplier application and could not approve it yet.", supplierName),
		"Reason: "+reason,
		"Please sign in to the supplier portal, update your information and submit again.",
	)
	return sendEmail(toEmail, "Your Texora360 supplier application needs changes", htmlBody, textBody)
}
