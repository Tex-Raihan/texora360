package utils

import (
	_ "embed"
	"os"
	"strings"
)

//go:embed assets/email/logo.png
var logoPNG []byte

//go:embed assets/email/fabric_icon.png
var fabricIconPNG []byte

//go:embed assets/email/finish_icon.png
var finishIconPNG []byte

//go:embed assets/email/color_image.png
var colorIconPNG []byte

//go:embed assets/email/origin_image.png
var originIconPNG []byte

//go:embed assets/email/time_image.png
var timeIconPNG []byte

//go:embed assets/email/cotton-flower.png
var cottonFlowerPNG []byte

//go:embed assets/email/factory-image.png
var factoryImagePNG []byte

//go:embed assets/email/demo_image.png
var demoProductPNG []byte

// EmailAssetFiles maps the public file name served at
// GET /api/:version/public/email-assets/:name to its embedded PNG bytes.
// Quote emails reference these by absolute URL (built from WEB_URL) rather
// than inlining them as base64 data: URIs, because Gmail and several other
// mail clients strip data: URIs from <img src>, leaving broken image icons.
var EmailAssetFiles = map[string][]byte{
	"logo.png":          logoPNG,
	"fabric_icon.png":   fabricIconPNG,
	"finish_icon.png":   finishIconPNG,
	"color_image.png":   colorIconPNG,
	"origin_image.png":  originIconPNG,
	"time_image.png":    timeIconPNG,
	"cotton-flower.png": cottonFlowerPNG,
	"factory-image.png": factoryImagePNG,
	"demo_image.png":    demoProductPNG,
}

// emailAssetBaseURL returns the public origin quote emails should use for
// image URLs. WEB_URL is already the app's single public origin (also used
// for verification/reset/invite links) and, per the production nginx config,
// proxies /api/ to this backend on the same domain.
func emailAssetBaseURL() string {
	base := strings.TrimRight(strings.TrimSpace(os.Getenv("WEB_URL")), "/")
	return base
}

func emailAssetURL(name string) string {
	base := emailAssetBaseURL()
	if base == "" {
		return ""
	}
	version := strings.TrimSpace(os.Getenv("VERSION"))
	if version == "" {
		version = "v0.1"
	}
	return base + "/api/" + version + "/public/email-assets/" + name
}
