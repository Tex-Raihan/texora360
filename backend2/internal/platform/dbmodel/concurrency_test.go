package dbmodel_test

import (
	"context"
	"encoding/json"
	"sync"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
)

// gizmo is a two-field model: the two "users" in these tests edit different
// fields (merge) or the same one (conflict).
type gizmo struct {
	dbmodel.Base
	Name  string `json:"name"`
	Color string `json:"color"`
}

func newGizmoService(t *testing.T) (*dbmodel.GenericService[gizmo, *gizmo, gizmo], *gizmo) {
	t.Helper()
	db := testutil.SetupDB(t, &gizmo{})
	svc := dbmodel.NewGenericService[gizmo, *gizmo, gizmo](
		dbmodel.NewGormRepo[gizmo](db), widgetPolicy(nil), func(g *gizmo) gizmo { return *g })
	g := &gizmo{Name: "n", Color: "red"}
	require.NoError(t, svc.Create(context.Background(), "ADMIN", dbmodel.Origin{UserID: 1}, g))
	require.Equal(t, 1, g.Version)
	return svc, g
}

// writeCtx is what controllers.writeContext builds: the version the client
// loaded plus who is writing.
func writeCtx(expected int, name string) (context.Context, *dbmodel.WriteInfo) {
	info := &dbmodel.WriteInfo{ExpectedVersion: expected, ActorUserID: 1, ActorName: name}
	return dbmodel.WithWriteInfo(context.Background(), info), info
}

func body(t *testing.T, kv map[string]any) []byte {
	t.Helper()
	b, err := json.Marshal(kv)
	require.NoError(t, err)
	return b
}

func TestVersion_CurrentVersionBumpsByOne(t *testing.T) {
	svc, g := newGizmoService(t)
	ctx, info := writeCtx(1, "alice")

	out, err := svc.Patch(ctx, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "a"}))
	require.NoError(t, err)
	require.Equal(t, 2, out.Version)
	require.Equal(t, 2, info.NewVersion)
	require.Zero(t, info.MergedFrom, "an up-to-date write is not a merge")
}

func TestVersion_StaleWriteOnDifferentFieldMerges(t *testing.T) {
	svc, g := newGizmoService(t)

	// A (at v1) changes name -> v2.
	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Patch(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-alice"}))
	require.NoError(t, err)

	// B still holds v1 and changes color: no overlap -> merged, v2 -> v3.
	ctxB, infoB := writeCtx(1, "bob")
	out, err := svc.Patch(ctxB, 1, "ADMIN", g.ID, body(t, map[string]any{"color": "blue"}))
	require.NoError(t, err)
	require.Equal(t, 3, out.Version)
	require.Equal(t, 1, infoB.MergedFrom)
	require.Equal(t, "from-alice", out.Name, "A's change must survive B's merge")
	require.Equal(t, "blue", out.Color)
}

func TestVersion_StaleWriteOnSameFieldConflicts(t *testing.T) {
	svc, g := newGizmoService(t)

	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Patch(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-alice"}))
	require.NoError(t, err)

	ctxB, _ := writeCtx(1, "bob")
	_, err = svc.Patch(ctxB, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-bob", "color": "blue"}))
	ce, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok, "expected a version conflict, got %v", err)
	require.Equal(t, []string{"name"}, ce.Details.Fields, "only the clashing field is reported")
	require.Equal(t, "alice", ce.Details.UpdatedBy)
	require.Equal(t, 2, ce.Details.CurrentVersion)
	require.Equal(t, 1, ce.Details.YourVersion)
	require.NotNil(t, ce.Details.Record, "the latest record travels with the conflict")
	require.Contains(t, ce.Error(), "alice already updated")

	// Nothing of B's write (not even the non-clashing field) was applied.
	got, err := svc.Get(context.Background(), 1, "ADMIN", g.ID)
	require.NoError(t, err)
	require.Equal(t, "from-alice", got.(*gizmo).Name)
	require.Equal(t, "red", got.(*gizmo).Color)
	require.Equal(t, 2, got.(*gizmo).Version)
}

func TestVersion_StalePutAlwaysConflicts(t *testing.T) {
	svc, g := newGizmoService(t)
	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Patch(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-alice"}))
	require.NoError(t, err)

	ctxB, _ := writeCtx(1, "bob")
	_, err = svc.Update(ctxB, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "n", "color": "blue"}))
	_, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok, "a stale full replace has no field set to merge, so it conflicts")
}

func TestVersion_StalePatchAfterPutConflicts(t *testing.T) {
	svc, g := newGizmoService(t)
	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Update(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "x", "color": "y"}))
	require.NoError(t, err)

	// A PUT may have changed anything, so a stale PATCH cannot be merged.
	ctxB, _ := writeCtx(1, "bob")
	_, err = svc.Patch(ctxB, 1, "ADMIN", g.ID, body(t, map[string]any{"color": "blue"}))
	_, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok)
}

func TestVersion_StaleDeleteConflicts(t *testing.T) {
	svc, g := newGizmoService(t)
	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Patch(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-alice"}))
	require.NoError(t, err)

	ctxB, _ := writeCtx(1, "bob")
	err = svc.Delete(ctxB, 1, "ADMIN", g.ID)
	_, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok, "deleting a row edited since it was loaded must not silently drop that edit")

	ctxC, _ := writeCtx(2, "bob")
	require.NoError(t, svc.Delete(ctxC, 1, "ADMIN", g.ID))
}

func TestVersion_FutureVersionIsInvalid(t *testing.T) {
	svc, g := newGizmoService(t)
	ctx, _ := writeCtx(9, "bob")
	_, err := svc.Patch(ctx, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "a"}))
	require.Error(t, err)
	require.True(t, dbmodel.IsInvalid(err))
}

func TestVersion_NoVersionIsLastWriteWins(t *testing.T) {
	svc, g := newGizmoService(t)
	ctxA, _ := writeCtx(1, "alice")
	_, err := svc.Patch(ctxA, 1, "ADMIN", g.ID, body(t, map[string]any{"name": "from-alice"}))
	require.NoError(t, err)

	// No If-Match at all (older client): accepted, version still bumps.
	out, err := svc.Patch(context.Background(), 1, "ADMIN", g.ID, body(t, map[string]any{"name": "legacy"}))
	require.NoError(t, err)
	require.Equal(t, 3, out.Version)
	require.Equal(t, "legacy", out.Name)
}

func TestVersion_MissingHistoryConflictsRatherThanGuess(t *testing.T) {
	db := testutil.SetupDB(t, &gizmo{})
	svc := dbmodel.NewGenericService[gizmo, *gizmo, gizmo](
		dbmodel.NewGormRepo[gizmo](db), widgetPolicy(nil), func(g *gizmo) gizmo { return *g })
	// A row that predates the revision log: version 5, no revisions.
	g := &gizmo{Name: "n", Color: "red"}
	require.NoError(t, svc.Create(context.Background(), "ADMIN", dbmodel.Origin{UserID: 1}, g))
	require.NoError(t, db.Model(&gizmo{}).Where("id = ?", g.ID).UpdateColumn("version", 5).Error)

	ctx, _ := writeCtx(3, "bob")
	_, err := svc.Patch(ctx, 1, "ADMIN", g.ID, body(t, map[string]any{"color": "blue"}))
	_, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok, "no history for versions 4..5 means the merge cannot be proven safe")
}

// Two writers hold the same version and patch different fields at once: the
// compare-and-swap lets one win first; the loser re-reads, re-evaluates, and
// merges. Both changes must survive and the version must advance twice.
func TestVersion_ConcurrentWritersBothLand(t *testing.T) {
	svc, g := newGizmoService(t)

	var wg sync.WaitGroup
	errs := make([]error, 2)
	for i, kv := range []map[string]any{{"name": "from-a"}, {"color": "from-b"}} {
		wg.Add(1)
		go func() {
			defer wg.Done()
			ctx, _ := writeCtx(1, "writer")
			_, errs[i] = svc.Patch(ctx, 1, "ADMIN", g.ID, body(t, kv))
		}()
	}
	wg.Wait()
	for _, err := range errs {
		require.NoError(t, err)
	}

	got, err := svc.Get(context.Background(), 1, "ADMIN", g.ID)
	require.NoError(t, err)
	row := got.(*gizmo)
	require.Equal(t, "from-a", row.Name)
	require.Equal(t, "from-b", row.Color)
	require.Equal(t, 3, row.Version)
}

// Found on a real Postgres: with several writers racing on one row, a writer
// can lose the compare-and-swap more than a couple of times before it lands.
// It must keep re-evaluating (and merge) rather than give up with a conflict
// it did not earn.
func TestWithRetry_OutlastsManyLostSwaps(t *testing.T) {
	calls := 0
	err := dbmodel.WithRetry(func() error {
		calls++
		if calls <= 7 {
			return dbmodel.ErrStaleWrite
		}
		return nil
	})
	require.NoError(t, err)
	require.Equal(t, 8, calls)
}

func TestWithRetry_GivesUpWithAConflictNotARawError(t *testing.T) {
	err := dbmodel.WithRetry(func() error { return dbmodel.ErrStaleWrite })
	_, ok := dbmodel.AsVersionConflict(err)
	require.True(t, ok, "an exhausted retry surfaces as a version conflict the client can handle")
}

func TestWithRetry_PassesOtherErrorsThroughUntouched(t *testing.T) {
	calls := 0
	want := dbmodel.Invalid("nope")
	err := dbmodel.WithRetry(func() error { calls++; return want })
	require.Equal(t, want, err)
	require.Equal(t, 1, calls, "only a lost swap is retried")
}
