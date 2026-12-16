package sourcing

import (
	"testing"
	"time"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

func TestAdvance(t *testing.T) {
	// Going live reads the event's lines to invite matching suppliers
	// (InviteMatching), so the line and supplier tables are needed too.
	db := testutil.SetupDB(t, &models.BiddingEvent{}, &models.BiddingEventItem{}, &models.BiddingInvite{},
		&models.Item{}, &models.CostSheet{}, &models.OrderBook{}, &models.ItemGroup{},
		&models.Supplier{}, &models.SupplierBusinessConfig{}, &models.BiddingEventLog{}, &models.PoOrderBook{})
	now :=time.Date(2026, 11, 1, 12, 0, 0, 0, time.UTC)
	event := func(status string, start time.Time) uint {
		e := models.BiddingEvent{Source: models.BiddingSourceUnsPool, Status: status, Currency: "USD", BiddingDays: 1}
		e.SetWindow(start)
		if err := db.Create(&e).Error; err != nil {
			t.Fatal(err)
		}
		return e.ID
	}
	due := event(models.BiddingStatusScheduled, now.Add(-time.Minute))
	notYet := event(models.BiddingStatusScheduled, now.Add(time.Minute))
	ended := event(models.BiddingStatusLive, now.AddDate(0, 0, -1).Add(-time.Minute))
	running := event(models.BiddingStatusLive, now.Add(-time.Hour))
	draft := event(models.BiddingStatusDraft, now.AddDate(0, 0, -5))
	// Past its end but paused: held open until resumed.
	paused := event(models.BiddingStatusLive, now.AddDate(0, 0, -1).Add(-time.Minute))
	pausedAt := now.Add(-2 * time.Hour)
	if err := db.Model(&models.BiddingEvent{}).Where("id = ?", paused).UpdateColumn("paused_at", pausedAt).Error; err != nil {
		t.Fatal(err)
	}

	changed, err := Advance(db, now)
	if err != nil {
		t.Fatal(err)
	}
	if len(changed) != 2 {
		t.Fatalf("changed %d events, want 2", len(changed))
	}
	for id, want := range map[uint]string{
		due: models.BiddingStatusLive, notYet: models.BiddingStatusScheduled,
		ended: models.BiddingStatusClosed, running: models.BiddingStatusLive,
		draft: models.BiddingStatusDraft, paused: models.BiddingStatusLive,
	} {
		var e models.BiddingEvent
		if err := db.First(&e, id).Error; err != nil {
			t.Fatal(err)
		}
		if e.Status != want {
			t.Errorf("event %d is %s, want %s", id, e.Status, want)
		}
		if id == due && (e.LaunchedAt == nil || e.Version != 2) {
			t.Errorf("a started event gets launchedAt and a new version: %+v", e)
		}
	}
}
