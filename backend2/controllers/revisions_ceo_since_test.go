package controllers

import (
	"testing"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

// An approved sheet is on the CEO's list for a waiting revision; its Due
// Since counts from the longest-waiting one: an order revision from audit_at,
// an item revision from its last update.
func TestRevisionsCeoSince(t *testing.T) {
	db := testutil.SetupDB(t, &models.Item{}, &models.RevisionLogUpdateOrder{})
	raw := db.Session(&gorm.Session{SkipHooks: true})

	day := func(d int) time.Time { return time.Date(2026, 11, d, 9, 0, 0, 0, time.UTC) }

	// Sheet 1: an item revision at the CEO since the 20th, an order revision
	// that reached the CEO on the 18th -> the 18th (the longest wait).
	item := models.Item{CostSheetID: 1, RevisionStatus: models.RevisionStatusCeo}
	item.Visibility = true
	if err := raw.Create(&item).Error; err != nil {
		t.Fatal(err)
	}
	raw.Model(&item).UpdateColumn("updated_at", day(20))

	auditAt := day(18)
	order := models.RevisionLogUpdateOrder{
		CostSheetID: 1, Status: models.RevisionOrderStatusCeo, AuditAt: &auditAt,
	}
	order.Visibility = true
	if err := raw.Create(&order).Error; err != nil {
		t.Fatal(err)
	}

	// Sheet 2: a revision still with Audit does not count.
	audit := models.Item{CostSheetID: 2, RevisionStatus: models.RevisionStatusSubmitted}
	audit.Visibility = true
	if err := raw.Create(&audit).Error; err != nil {
		t.Fatal(err)
	}

	got, err := revisionsCeoSince(db, []uint{1, 2})
	if err != nil {
		t.Fatal(err)
	}
	if at, ok := got[1]; !ok || !at.Equal(day(18)) {
		t.Fatalf("sheet 1 should wait since the 18th, got %v (found %v)", at, ok)
	}
	if _, ok := got[2]; ok {
		t.Fatalf("sheet 2 has nothing with the CEO, got %v", got[2])
	}
}
