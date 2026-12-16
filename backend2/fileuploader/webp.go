package fileuploader

// ConvertImageToWebP / CreateWebPThumbnail back OrderBook's style-image
// upload (see UploadOrderBookStyleImage below and models/orderbook.go's
// StyleImages/StyleImageThumbnails) — every style image OrderBook stores is
// converted to WebP server-side, and a resized WebP thumbnail is generated
// alongside it, so the frontend never has to do either itself.
//
// Uses github.com/HugoSmits86/nativewebp — a pure-Go (no cgo) lossless
// WebP encoder — matching this codebase's existing no-cgo posture
// (glebarez/sqlite is used for exactly the same reason; see go.mod).

import (
	"bytes"
	"image"

	"github.com/HugoSmits86/nativewebp"
)

// ConvertImageToWebP decodes any image format the standard library
// recognizes (jpeg/png — both already imported elsewhere in this package,
// which is what registers their decoders with image.Decode) and re-encodes
// it as WebP.
func ConvertImageToWebP(imageBytes []byte) ([]byte, error) {
	src, _, err := image.Decode(bytes.NewReader(imageBytes))
	if err != nil {
		return nil, err
	}
	return encodeWebP(src)
}

// CreateWebPThumbnail decodes imageBytes, resizes it to width x height
// (reusing this package's existing nearest-neighbor resizeImageNearest —
// see fileuploader.go), and encodes the result as WebP.
func CreateWebPThumbnail(imageBytes []byte, width, height int) ([]byte, error) {
	src, _, err := image.Decode(bytes.NewReader(imageBytes))
	if err != nil {
		return nil, err
	}
	resized := resizeImageNearest(src, width, height)
	return encodeWebP(resized)
}

func encodeWebP(img image.Image) ([]byte, error) {
	var buf bytes.Buffer
	if err := nativewebp.Encode(&buf, img, nil); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}
