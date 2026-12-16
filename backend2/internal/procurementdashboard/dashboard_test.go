package procurementdashboard

import (
	"testing"
	"time"

	"github.com/stretchr/testify/require"
)

func TestParsePCD(t *testing.T) {
	loc := time.FixedZone("BDT", 6*60*60)
	want := time.Date(2026, time.November, 10, 0, 0, 0, 0, loc)
	for _, raw := range []string{"2026-11-10", "10/11/2026", "10-11-2026"} {
		got, ok := parsePCD(raw, loc)
		require.True(t, ok, raw)
		require.True(t, want.Equal(got), raw)
	}
	_, ok := parsePCD("not-a-date", loc)
	require.False(t, ok)
}

func TestCategoryLabel(t *testing.T) {
	require.Equal(t, "Fabric", categoryLabel("fabric"))
	require.Equal(t, "Stitching Trims", categoryLabel("trim"))
	require.Equal(t, "Packing Trims", categoryLabel("packing"))
	require.Equal(t, "Accessories", categoryLabel("mis"))
	require.Equal(t, "Others", categoryLabel("other"))
}
