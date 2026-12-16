package sourcing

import (
	"testing"
	"time"
)

func TestDueDays(t *testing.T) {
	now = func() time.Time { return time.Date(2026, 10, 27, 18, 30, 0, 0, time.Local) }
	t.Cleanup(func() { now = time.Now })

	for pcd, want := range map[string]int{
		"2026-11-06":           10,
		"06/11/2026":           10,
		"2026-10-27":           0,
		"2026-10-20":           -7,
		"2026-11-06T00:00:00Z": 10,
	} {
		got := DueDays(pcd)
		if got == nil || *got != want {
			t.Errorf("DueDays(%q) = %v, want %d", pcd, got, want)
		}
	}
	for _, pcd := range []string{"", "  ", "soon"} {
		if got := DueDays(pcd); got != nil {
			t.Errorf("DueDays(%q) = %d, want nil", pcd, *got)
		}
	}
}
