package utils

import (
	"fmt"
	"html"
	"strings"
	"time"
)

// getCodeEmailTemplate renders the branded one-time-code email: logo, a
// heading, an introduction, the code in a shaded box, a small print note and a
// footer. The HTML uses a table layout and inline styles only, which is what
// mail clients (Outlook included) render reliably; the logo is referenced as
// an inline image, see texoraLogoImage.
//
// Every text argument is HTML-escaped. The code itself is only ever digits,
// but it is escaped like the rest.
func getCodeEmailTemplate(title, intro, code, note string) (htmlBody, textBody string) {
	year := time.Now().Year()
	esc := html.EscapeString

	htmlBody = fmt.Sprintf(`<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%[1]s</title>
</head>
<body style="margin:0;padding:0;background:#f4f5f7;">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f4f5f7;padding:32px 12px;">
<tr><td align="center">
  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:12px;border:1px solid #e6e8ec;">
    <tr><td align="center" style="padding:36px 32px 8px 32px;">
      <img src="cid:%[2]s" alt="Texora360 ERP Solutions" height="44" style="display:block;height:44px;max-width:100%%;border:0;">
    </td></tr>
    <tr><td align="center" style="padding:28px 40px 0 40px;font-family:Arial,Helvetica,sans-serif;font-size:20px;line-height:1.3;font-weight:700;color:#1f2328;">
      %[1]s
    </td></tr>
    <tr><td align="center" style="padding:16px 40px 0 40px;font-family:Arial,Helvetica,sans-serif;font-size:14px;line-height:1.6;color:#3e4349;">
      %[3]s
    </td></tr>
    <tr><td style="padding:24px 32px 0 32px;">
      <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#eeeff1;border-radius:10px;">
        <tr><td align="center" style="padding:26px 12px;font-family:Arial,Helvetica,sans-serif;font-size:34px;line-height:1;font-weight:700;letter-spacing:8px;color:#1f2328;">
          %[4]s
        </td></tr>
      </table>
    </td></tr>
    <tr><td align="center" style="padding:24px 40px 0 40px;font-family:Arial,Helvetica,sans-serif;font-size:12px;line-height:1.6;color:#7a8088;">
      %[5]s
    </td></tr>
    <tr><td style="padding:32px 40px 0 40px;"><div style="border-top:1px solid #e6e8ec;line-height:1px;font-size:1px;">&nbsp;</div></td></tr>
    <tr><td align="center" style="padding:20px 40px 32px 40px;font-family:Arial,Helvetica,sans-serif;font-size:12px;line-height:1.7;color:#7a8088;">
      Texora360 ERP Solutions<br>
      &copy; %[6]d Texora360. All rights reserved.
    </td></tr>
  </table>
</td></tr>
</table>
</body>
</html>`, esc(title), texoraLogoCID, esc(intro), esc(code), esc(note), year)

	textBody = strings.Join([]string{
		"Texora360 ERP Solutions",
		"",
		title,
		"",
		intro,
		"",
		"    " + code,
		"",
		note,
		"",
		fmt.Sprintf("(c) %d Texora360. All rights reserved.", year),
		"",
	}, "\n")
	return htmlBody, textBody
}
