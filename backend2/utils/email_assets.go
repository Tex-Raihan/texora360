package utils

import (
	_ "embed"
)

// texoraLogoPNG is the company logo shown at the top of branded emails. It is
// embedded in the binary and attached to each message as an inline image
// (Content-ID "texora_logo.png"), so it renders without the recipient's mail
// client having to fetch anything from the internet, and keeps working
// whatever WEB_URL points at.
//
//go:embed assets/email/texora_logo.png
var texoraLogoPNG []byte

const texoraLogoCID = "texora_logo.png"

// texoraLogoImage is the inline attachment for texoraLogoCID.
func texoraLogoImage() inlineEmailImage {
	return inlineEmailImage{Name: texoraLogoCID, ContentType: "image/png", Data: texoraLogoPNG}
}
