package dbmodel_test

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
)

// widget is a minimal stand-in for a real backend2 model: it embeds
// dbmodel.Base (method promotion gives it GetID/GetOUId/GetOrigin/
// SetOrigin/BumpVersion for free) plus two of its own fields, one of which
// (Secret) a Patch payload should never be able to touch unless the caller
// explicitly includes it.
type widget struct {
	dbmodel.Base
	Name   string `json:"name"`
	Secret string `json:"secret"`
}

// widgetSummary is widget's "less" DTO — deliberately narrower than widget
// itself (no Secret), so field-filtering on a patch.less caller has
// something real to reject (see TestGenericService_PatchLessRejectsFieldOutsideDTO).
type widgetSummary struct {
	Name string `json:"name"`
}

// widgetPolicy grants ADMIN every action on every row (the "all"/"any"
// tiers), and "member" the mine-scoped tier of every action on rows it
// owns or is resource-scoped-assigned to — the widget-test analog of
// rbac.PermissionCache.AccessPolicyFor for a resource called "widget".
func widgetPolicy(assignedRole func(ctx context.Context, resourceID, callerUserID uint) (string, bool)) dbmodel.AccessPolicy {
	return dbmodel.AccessPolicy{
		Can: func(role, action string) bool {
			if role == "ADMIN" {
				return true
			}
			if role != "member" {
				return false
			}
			switch action {
			case dbmodel.ActionViewLess, dbmodel.ActionPatchLess, dbmodel.ActionCreate,
				dbmodel.ActionUpdateMine, dbmodel.ActionDeleteMine:
				return true
			default:
				return false
			}
		},
		AssignedRole: assignedRole,
	}
}

func newWidgetService(t *testing.T) *dbmodel.GenericService[widget, *widget, widget] {
	t.Helper()
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db, "name")
	return dbmodel.NewGenericService[widget, *widget, widget](repo, widgetPolicy(nil), func(w *widget) widget { return *w })
}

func TestGenericService_CreateStampsOrigin(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	origin := dbmodel.Origin{UserID: 7, Name: "alice", GroupID: 1}
	require.NoError(t, svc.Create(ctx, "member", origin, w))

	require.Equal(t, uint(7), w.OUId)
	require.Equal(t, "alice", w.OUName)
	require.NotZero(t, w.ID)
}

func TestGenericService_CreateForbiddenWithoutGrant(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	err := svc.Create(ctx, "nobody", dbmodel.Origin{UserID: 1}, &widget{Name: "x"})
	require.ErrorIs(t, err, dbmodel.ErrForbidden)
}

func TestGenericService_UpdateCannotRewriteOrigin(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7, Name: "alice"}, w))

	// Caller 7 attempts to update, but their payload tries to claim a
	// different creator and a different id — both should be forced back to
	// the real, stored values.
	raw, err := json.Marshal(map[string]any{"name": "gizmo-v2", "ouId": 999, "ouName": "mallory", "id": 999})
	require.NoError(t, err)
	updated, err := svc.Update(ctx, 7, "member", w.ID, raw)
	require.NoError(t, err)
	require.Equal(t, w.ID, updated.ID)
	require.Equal(t, uint(7), updated.OUId)
	require.Equal(t, "gizmo-v2", updated.Name)

	got, err := svc.Get(ctx, 7, "member", w.ID)
	require.NoError(t, err)
	gotWidget, ok := got.(widget)
	require.True(t, ok, "owner with only view.less gets the DTO shape (widget itself, in this fixture)")
	require.Equal(t, uint(7), gotWidget.OUId)
	require.Equal(t, "gizmo-v2", gotWidget.Name)
}

// TestGenericService_UpdatePreservesOmittedFields is Update's analog of
// TestGenericService_PatchPreservesOmittedFields: a PUT body that omits a
// field must not zero it out (the bug row #3 in this plan's write-safety
// table describes for the old bind-into-zero-value-struct Save).
func TestGenericService_UpdatePreservesOmittedFields(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	raw, err := json.Marshal(map[string]any{"name": "gizmo-v2"})
	require.NoError(t, err)
	updated, err := svc.Update(ctx, 7, "member", w.ID, raw)
	require.NoError(t, err)
	require.Equal(t, "gizmo-v2", updated.Name)
	require.Equal(t, "s3cr3t", updated.Secret, "PUT must not wipe fields the payload omitted")
}

func TestGenericService_UpdateForbiddenForNonOwner(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	raw, _ := json.Marshal(map[string]any{"name": "hijacked"})
	_, err := svc.Update(ctx, 42, "member", w.ID, raw)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)
}

func TestGenericService_GetReturnsFullEntityForViewAll(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	got, err := svc.Get(ctx, 999, "ADMIN", w.ID)
	require.NoError(t, err)
	full, ok := got.(*widget)
	require.True(t, ok, "view.all caller gets the full entity, not the DTO")
	require.Equal(t, "s3cr3t", full.Secret)
}

func TestGenericService_ListMineScopedToCaller(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &widget{Name: "a"}))
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 2}, &widget{Name: "b"}))

	page, err := svc.ListMine(ctx, 1, "member", nil, 1, 20)
	require.NoError(t, err)
	require.Len(t, page.Items, 1)
	require.Equal(t, "a", page.Items[0].Name)
}

func TestGenericService_ListMineRequiresViewGrant(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &widget{Name: "a"}))

	_, err := svc.ListMine(ctx, 1, "nobody", nil, 1, 20)
	require.ErrorIs(t, err, dbmodel.ErrForbidden, "a role with no view.less/view.all grant can't list even its own rows")
}

func TestGenericService_ListAllRequiresPrivilege(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &widget{Name: "a"}))

	_, err := svc.ListAll(ctx, 1, "member", nil, 1, 20)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)

	page, err := svc.ListAll(ctx, 1, "ADMIN", nil, 1, 20)
	require.NoError(t, err)
	require.Len(t, page.Items, 1)
}

// TestGenericService_PatchPreservesOmittedFields is the regression test for
// the bug this plan explicitly avoids reproducing from backend3: a PATCH
// payload that only sends one field must never zero out the others.
func TestGenericService_PatchPreservesOmittedFields(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7, Name: "alice"}, w))

	// Payload only mentions "name" — "secret" must survive untouched, and
	// so must the OU* origin fields, even though the JSON is silent on all
	// of them. (This service's DTO is widget itself, so "secret" is within
	// the patch.less allowlist here — field *restriction* is covered
	// separately below.)
	raw, err := json.Marshal(map[string]any{"name": "gizmo-patched"})
	require.NoError(t, err)

	patched, err := svc.Patch(ctx, 7, "member", w.ID, raw)
	require.NoError(t, err)
	require.Equal(t, "gizmo-patched", patched.Name)
	require.Equal(t, "s3cr3t", patched.Secret, "PATCH must not wipe fields the payload omitted")
	require.Equal(t, uint(7), patched.OUId, "PATCH must not disturb the immutable origin")

	reloaded, err := svc.Get(ctx, 7, "member", w.ID)
	require.NoError(t, err)
	require.Equal(t, "s3cr3t", reloaded.(widget).Secret)
}

func TestGenericService_PatchForbiddenForNonOwner(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	raw, _ := json.Marshal(map[string]any{"name": "hijacked"})
	_, err := svc.Patch(ctx, 42, "member", w.ID, raw)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)
}

// TestGenericService_PatchLessRejectsFieldOutsideDTO proves the field-shape
// half of "patch.less": a caller who only holds patch.less (not patch.all)
// can't smuggle in a field that isn't part of their DTO's field set, even
// though the underlying Patch mechanism (json.Unmarshal onto the loaded
// row) would otherwise happily apply it.
func TestGenericService_PatchLessRejectsFieldOutsideDTO(t *testing.T) {
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db, "name")
	svc := dbmodel.NewGenericService[widget, *widget, widgetSummary](repo, widgetPolicy(nil), func(w *widget) widgetSummary { return widgetSummary{Name: w.Name} })
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	raw, _ := json.Marshal(map[string]any{"secret": "leaked"})
	_, err := svc.Patch(ctx, 7, "member", w.ID, raw)
	var fieldErr *dbmodel.ErrFieldNotAllowed
	require.ErrorAs(t, err, &fieldErr, "patch.less caller must not be able to patch a field outside their DTO")
	require.Contains(t, fieldErr.Fields, "secret")

	raw, _ = json.Marshal(map[string]any{"name": "renamed"})
	patched, err := svc.Patch(ctx, 7, "member", w.ID, raw)
	require.NoError(t, err, "a field that IS in the DTO's field set must still be patchable")
	require.Equal(t, "renamed", patched.Name)
}

func TestGenericService_AssignedRoleGrantsAccess(t *testing.T) {
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db, "name")
	// User 99 isn't the owner (7 is), but is "assigned" ADMIN on this one
	// resource — resolved via a stub AssignedRole instead of a real
	// rbac.AssignmentRepo, to keep this test package-independent of rbac.
	policy := widgetPolicy(func(_ context.Context, resourceID, callerUserID uint) (string, bool) {
		if callerUserID == 99 {
			return "ADMIN", true
		}
		return "", false
	})
	svc := dbmodel.NewGenericService[widget, *widget, widget](repo, policy, func(w *widget) widget { return *w })
	ctx := context.Background()

	w := &widget{Name: "gizmo", Secret: "s3cr3t"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, w))

	// Unassigned outsider: forbidden.
	_, err := svc.Get(ctx, 42, "member", w.ID)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)

	// Assigned-as-ADMIN user 99: full entity, and can delete it too.
	got, err := svc.Get(ctx, 99, "member", w.ID)
	require.NoError(t, err)
	require.IsType(t, &widget{}, got)

	require.NoError(t, svc.Delete(ctx, 99, "member", w.ID))
}

func TestGenericService_DeleteIsSoft(t *testing.T) {
	svc := newWidgetService(t)
	ctx := context.Background()

	w := &widget{Name: "gizmo"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, w))
	require.NoError(t, svc.Delete(ctx, 1, "member", w.ID))

	_, err := svc.Get(ctx, 1, "member", w.ID)
	require.ErrorIs(t, err, dbmodel.ErrNotFound)
}

func TestGormRepo_ListRejectsUnallowedFilterKey(t *testing.T) {
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db, "name") // "secret" deliberately not allowlisted

	_, err := repo.List(context.Background(), dbmodel.ListParams{
		Filters: []dbmodel.Filter{{Key: "secret", Value: "x"}},
	})
	require.ErrorIs(t, err, dbmodel.ErrInvalidFilterKey)

	_, err = repo.List(context.Background(), dbmodel.ListParams{
		Filters: []dbmodel.Filter{{Key: "id; drop table widgets;--", Value: "x"}},
	})
	require.ErrorIs(t, err, dbmodel.ErrInvalidFilterKey)
}

func TestGormRepo_ListPagination(t *testing.T) {
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db)
	ctx := context.Background()
	for i := 0; i < 5; i++ {
		require.NoError(t, repo.Create(ctx, &widget{Name: "w"}))
	}

	page, err := repo.List(ctx, dbmodel.ListParams{Page: 1, PageSize: 2})
	require.NoError(t, err)
	require.Len(t, page.Items, 2)
	require.EqualValues(t, 5, page.TotalCount)
	require.Equal(t, 2, page.PageSize)
}

func TestGormRepo_ListFilterByAllowedKey(t *testing.T) {
	db := testutil.SetupDB(t, &widget{})
	repo := dbmodel.NewGormRepo[widget](db, "name")
	ctx := context.Background()
	require.NoError(t, repo.Create(ctx, &widget{Name: "a"}))
	require.NoError(t, repo.Create(ctx, &widget{Name: "b"}))

	page, err := repo.List(ctx, dbmodel.ListParams{Filters: []dbmodel.Filter{{Key: "name", Value: "a"}}})
	require.NoError(t, err)
	require.Len(t, page.Items, 1)
	require.Equal(t, "a", page.Items[0].Name)
}

// ---------- gadget: a fixture with ReadOnly/Immutable/Statusful/Defaulter/Validator ----------
//
// widget above exercises the plain CRUD/access-control path; gadget below
// exercises the write-safety layer this plan adds (fieldindex.go,
// contracts.go) — a read-only field (Serial), an immutable one (Kind), and
// a validated status machine, all absent from widget on purpose so the two
// fixtures stay easy to reason about independently.
type gadget struct {
	dbmodel.Base
	Name   string         `json:"name"`
	Serial string         `json:"serial"` // read-only: server-generated (see SetDefaults)
	Kind   string         `json:"kind"`   // immutable: chosen once at creation
	Status dbmodel.Status `json:"status"`
}

func (g *gadget) ReadOnlyFields() []string  { return []string{"serial"} }
func (g *gadget) ImmutableFields() []string { return []string{"kind"} }
func (g *gadget) GetStatus() dbmodel.Status { return g.Status }
func (g *gadget) Transitions() dbmodel.Transitions {
	return dbmodel.Transitions{"draft": {"active"}, "active": {}}
}
func (g *gadget) InitialStatus() dbmodel.Status { return "draft" }
func (g *gadget) SetDefaults() {
	if g.Serial == "" {
		g.Serial = "SN-DEFAULT"
	}
	if g.Status == "" {
		g.Status = g.InitialStatus()
	}
}
func (g *gadget) Validate() error {
	if g.Name == "" {
		return errors.New("name is required")
	}
	return nil
}

func newGadgetService(t *testing.T) *dbmodel.GenericService[gadget, *gadget, gadget] {
	t.Helper()
	db := testutil.SetupDB(t, &gadget{})
	repo := dbmodel.NewGormRepo[gadget](db)
	return dbmodel.NewGenericService[gadget, *gadget, gadget](repo, widgetPolicy(nil), func(g *gadget) gadget { return *g })
}

func TestGenericService_CreateResetsIdentityAndFillsDefaults(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()

	g := &gadget{Name: "x", Kind: "sensor"}
	g.ID = 999 // a client-supplied id must never be honored or inserted at
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))

	require.NotEqual(t, uint(999), g.ID)
	require.NotZero(t, g.CreatedAt, "CreatedAt is stamped by the database, not reset to zero")
	require.Equal(t, "SN-DEFAULT", g.Serial, "SetDefaults must run on create, after ResetForCreate")
	require.Equal(t, dbmodel.Status("draft"), g.GetStatus())
}

func TestGenericService_CreateRejectsNonInitialStatus(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()

	err := svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, &gadget{Name: "x", Kind: "sensor", Status: "active"})
	require.True(t, dbmodel.IsInvalid(err), "a new record starting in a non-initial status must be a 422, not silently accepted")
}

func TestGenericService_PatchRejectsProtectedReadOnlyImmutableAndUnknownFields(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()
	g := &gadget{Name: "x", Kind: "sensor"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))

	cases := []struct {
		name string
		body map[string]any
		want error
	}{
		{"id", map[string]any{"id": 5}, dbmodel.ErrFieldReadOnly},
		{"createdAt", map[string]any{"createdAt": "2020-01-01T00:00:00Z"}, dbmodel.ErrFieldReadOnly},
		{"ouId", map[string]any{"ouId": 999}, dbmodel.ErrFieldReadOnly},
		{"serial (read-only)", map[string]any{"serial": "hijacked"}, dbmodel.ErrFieldReadOnly},
		{"kind (immutable)", map[string]any{"kind": "actuator"}, dbmodel.ErrFieldImmutable},
		{"unknown", map[string]any{"nope": true}, dbmodel.ErrUnknownField},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			raw, err := json.Marshal(tc.body)
			require.NoError(t, err)
			_, err = svc.Patch(ctx, 7, "member", g.ID, raw)
			require.ErrorIs(t, err, tc.want)
		})
	}
}

func TestGenericService_PatchRejectsMalformedOrEmptyBody(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()
	g := &gadget{Name: "x", Kind: "sensor"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))

	_, err := svc.Patch(ctx, 7, "member", g.ID, []byte(`not json`))
	require.ErrorIs(t, err, dbmodel.ErrBadBody)

	_, err = svc.Patch(ctx, 7, "member", g.ID, []byte(`{}`))
	require.ErrorIs(t, err, dbmodel.ErrBadBody)
}

func TestGenericService_PatchRejectsIllegalTransition(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()
	g := &gadget{Name: "x", Kind: "sensor"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))

	raw, _ := json.Marshal(map[string]any{"status": "retired"}) // not a legal move from draft
	_, err := svc.Patch(ctx, 7, "member", g.ID, raw)
	require.ErrorIs(t, err, dbmodel.ErrIllegalTransition)

	raw, _ = json.Marshal(map[string]any{"status": "active"})
	patched, err := svc.Patch(ctx, 7, "member", g.ID, raw)
	require.NoError(t, err)
	require.Equal(t, dbmodel.Status("active"), patched.GetStatus())
}

func TestGenericService_PatchFailedValidateRollsBack(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()
	g := &gadget{Name: "x", Kind: "sensor"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))

	raw, _ := json.Marshal(map[string]any{"name": ""})
	_, err := svc.Patch(ctx, 7, "member", g.ID, raw)
	require.Error(t, err)

	reloaded, err := svc.Get(ctx, 7, "member", g.ID)
	require.NoError(t, err)
	require.Equal(t, "x", reloaded.(gadget).Name, "a failed Validate() must roll the whole patch back")
}

func TestGenericService_UpdateRestoresReadOnlyAndImmutableFields(t *testing.T) {
	svc := newGadgetService(t)
	ctx := context.Background()
	g := &gadget{Name: "x", Kind: "sensor"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, g))
	originalSerial, originalCreatedAt := g.Serial, g.CreatedAt

	raw, _ := json.Marshal(map[string]any{"name": "y", "serial": "hijacked", "kind": "actuator"})
	updated, err := svc.Update(ctx, 7, "member", g.ID, raw)
	require.NoError(t, err)
	require.Equal(t, "y", updated.Name)
	require.Equal(t, originalSerial, updated.Serial, "PUT must not let the payload rewrite a read-only field")
	require.Equal(t, "sensor", updated.Kind, "PUT must not let the payload rewrite an immutable field")
	require.WithinDuration(t, originalCreatedAt, updated.CreatedAt, 0, "PUT must not let the payload rewrite CreatedAt")
}

// sprocket is a minimal model for the PUT version-bump test below; the
// version itself comes from dbmodel.Base.
type sprocket struct {
	dbmodel.Base
	Name string `json:"name"`
}

func TestGenericService_UpdateBumpsVersionFromStoredNeverFromPayload(t *testing.T) {
	db := testutil.SetupDB(t, &sprocket{})
	repo := dbmodel.NewGormRepo[sprocket](db)
	svc := dbmodel.NewGenericService[sprocket, *sprocket, sprocket](repo, widgetPolicy(nil), func(s *sprocket) sprocket { return *s })
	ctx := context.Background()

	s := &sprocket{Name: "a"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 7}, s))
	require.Equal(t, 1, s.Version, "a new row starts at version 1")

	raw, _ := json.Marshal(map[string]any{"name": "b", "version": 999})
	updated, err := svc.Update(ctx, 7, "member", s.ID, raw)
	require.NoError(t, err)
	require.Equal(t, 2, updated.Version, "version must become stored+1, never whatever the payload sent")
}

// ---------- CheckCreate / AfterCreate / AfterDelete hooks ----------

func TestGenericService_CheckCreateBlocksInsert(t *testing.T) {
	svc := newWidgetService(t)
	svc.CheckCreate = func(db *gorm.DB, w *widget) error { return dbmodel.Invalid("nope") }
	ctx := context.Background()

	err := svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &widget{Name: "a"})
	require.True(t, dbmodel.IsInvalid(err))
}

func TestGenericService_AfterCreateRunsInSameTransactionAsInsert(t *testing.T) {
	svc := newWidgetService(t)
	var afterCreateID uint
	svc.AfterCreate = func(tx *gorm.DB, w *widget) error {
		afterCreateID = w.ID
		return tx.Model(w).UpdateColumn("name", "renamed-by-hook").Error
	}
	ctx := context.Background()

	w := &widget{Name: "a"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, w))
	require.Equal(t, w.ID, afterCreateID)

	reloaded, err := svc.Get(ctx, 1, "member", w.ID)
	require.NoError(t, err)
	require.Equal(t, "renamed-by-hook", reloaded.(widget).Name)
}

func TestGenericService_AfterDeleteFailureRollsBackDelete(t *testing.T) {
	svc := newWidgetService(t)
	svc.AfterDelete = func(tx *gorm.DB, w *widget) error { return errors.New("boom") }
	ctx := context.Background()

	w := &widget{Name: "a"}
	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, w))

	require.Error(t, svc.Delete(ctx, 1, "member", w.ID))

	_, err := svc.Get(ctx, 1, "member", w.ID)
	require.NoError(t, err, "the delete must have rolled back, so the row still exists")
}

// ---------- duplicate / foreign-key violations surface as gorm sentinels ----------

// dupUnique has its own uniqueIndex so a second insert with the same Name
// exercises gorm.ErrDuplicatedKey end to end (config.database.go and
// testutil.SetupDB both now open with TranslateError: true — see Phase C).
type dupUnique struct {
	dbmodel.Base
	Name string `json:"name" gorm:"uniqueIndex"`
}

func TestGenericService_CreateDuplicateKeySurfacesAsGormSentinel(t *testing.T) {
	db := testutil.SetupDB(t, &dupUnique{})
	repo := dbmodel.NewGormRepo[dupUnique](db)
	svc := dbmodel.NewGenericService[dupUnique, *dupUnique, dupUnique](repo, widgetPolicy(nil), func(d *dupUnique) dupUnique { return *d })
	ctx := context.Background()

	require.NoError(t, svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &dupUnique{Name: "dup"}))
	err := svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &dupUnique{Name: "dup"})
	require.ErrorIs(t, err, gorm.ErrDuplicatedKey)
}

// fkParent/fkChild declare a real belongs-to association (not just a bare
// uint id column) so GORM's AutoMigrate actually creates a foreign-key
// constraint — testutil.SetupDB's `_pragma=foreign_keys(1)` (Phase C) makes
// SQLite enforce it, the same way Postgres always has.
type fkParent struct {
	dbmodel.Base
	Name string `json:"name"`
}

type fkChild struct {
	dbmodel.Base
	ParentID uint      `json:"parentId"`
	Parent   *fkParent `json:"-" gorm:"constraint:OnDelete:CASCADE"`
}

func TestGenericService_CreateForeignKeyViolationSurfacesAsGormSentinel(t *testing.T) {
	db := testutil.SetupDB(t, &fkParent{}, &fkChild{})
	repo := dbmodel.NewGormRepo[fkChild](db)
	svc := dbmodel.NewGenericService[fkChild, *fkChild, fkChild](repo, widgetPolicy(nil), func(c *fkChild) fkChild { return *c })
	ctx := context.Background()

	err := svc.Create(ctx, "member", dbmodel.Origin{UserID: 1}, &fkChild{ParentID: 999})
	require.ErrorIs(t, err, gorm.ErrForeignKeyViolated)
}
