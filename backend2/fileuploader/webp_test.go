package fileuploader

import (
	"bytes"
	"image"
	"image/color"
	"image/png"
	"testing"

	_ "golang.org/x/image/webp" // registers the "webp" decoder with image.Decode, for this test only

	"github.com/stretchr/testify/require"
)

func testPNG(t *testing.T, width, height int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, width, height))
	for y := range height {
		for x := range width {
			img.Set(x, y, color.RGBA{R: uint8(x), G: uint8(y), B: 200, A: 255})
		}
	}
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))
	return buf.Bytes()
}

func TestConvertImageToWebP(t *testing.T) {
	webpBytes, err := ConvertImageToWebP(testPNG(t, 40, 30))
	require.NoError(t, err)
	require.NotEmpty(t, webpBytes)
	require.Equal(t, "RIFF", string(webpBytes[0:4]), "should be a RIFF container")
	require.Equal(t, "WEBP", string(webpBytes[8:12]))

	decoded, _, err := image.Decode(bytes.NewReader(webpBytes))
	require.NoError(t, err, "the encoded bytes must decode back as an image")
	require.Equal(t, 40, decoded.Bounds().Dx())
	require.Equal(t, 30, decoded.Bounds().Dy())
}

func TestCreateWebPThumbnail(t *testing.T) {
	thumbBytes, err := CreateWebPThumbnail(testPNG(t, 800, 600), 200, 200)
	require.NoError(t, err)
	require.NotEmpty(t, thumbBytes)

	decoded, _, err := image.Decode(bytes.NewReader(thumbBytes))
	require.NoError(t, err)
	require.Equal(t, 200, decoded.Bounds().Dx())
	require.Equal(t, 200, decoded.Bounds().Dy())
}

func TestConvertImageToWebP_InvalidInput(t *testing.T) {
	_, err := ConvertImageToWebP([]byte("not an image"))
	require.Error(t, err)
}
