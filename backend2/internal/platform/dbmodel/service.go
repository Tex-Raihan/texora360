package dbmodel

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
	"sort"
	"strings"

	"gorm.io/gorm"
)

var ErrForbidden = errors.New("dbmodel: not permitted")

// Model constrains the pointer type of a domain struct: *T must expose
// GetID/GetOUId/GetOrigin/SetOrigin/BumpVersion/GetVersion/SetVersion. Any model embedding Base
// (or models.BaseModel — see base.go's package doc) satisfies this
// automatically via method promotion — a domain never implements these
// itself.
type Model[T any] interface {
	*T
	GetID() uint
	SetID(uint)
	GetOUId() uint
	GetOrigin() Origin
	SetOrigin(Origin)
	BumpVersion()
	GetVersion() int
	SetVersion(int)
}

// GenericService is the CRUD business-rule layer every domain either
// embeds directly (pure-CRUD models) or wraps with extra domain-specific
// methods. It owns exactly two things beyond plain persistence: who is
// allowed to touch a given row, and how a row is shaped for a list
// response — both injected, never type-switched internally the way
// backend's BaseController[T] is. This is backend2's "one base controller"
// (requirement #1): one generic service type instantiated once per model
// instead of 14 hand-written CRUD implementations.
type GenericService[T any, PT Model[T], DTO any] struct {
	Repo   Repo[T]
	Policy AccessPolicy
	ToDTO  func(*T) DTO

	// OnChange, if set, is called after a successful Create/Update/Patch/
	// Delete with the action name and the row before/after the mutation
	// (before is nil for Create, after is nil for Delete). Optional — nil
	// for every model except the ones that opt in (see registry.go) — kept
	// generic here (no import of the sse package) so this package stays
	// free of any transport-layer dependency; a model that wants to publish
	// an SSE event supplies a closure that does so.
	OnChange func(action string, before, after *T)

	// OnActivity, if set, is called after a successful Create/Update/Patch/
	// Delete with everything an audit log needs that OnChange cannot carry:
	// the request context (so the actor and the produced version can be
	// read back out of WriteInfo) and a *deep* snapshot of the row as it
	// stood before the write. Optional — nil for a model that isn't
	// audited.
	//
	// It is deliberately a second hook rather than a wider OnChange: the
	// two have different needs (OnChange's consumer, controllers/
	// sse_publish.go, pushes a list-sync payload and wants the typed
	// before/after rows; this one wants pre-overlay JSON), and widening
	// OnChange would have meant touching all eleven of its wirings in
	// controllers/registry.go for no benefit to them.
	OnActivity func(ctx context.Context, ev ActivityEvent[T])

	// BuyerExpr is a SQL expression giving a row's buyer id in this model's
	// list query (e.g. "orderbook.buyer_id", or a subquery through the
	// parent cost sheet). When set, a caller the policy narrows to some
	// buyers (AccessPolicy.BuyerScope) only lists rows of those buyers.
	BuyerExpr string

	// BuyerOf returns an entity's own buyer id, for a model that stores one.
	// Row checks then use it directly instead of the policy's BuyerOfRow, and
	// Create/Update/Patch refuse a row of a buyer the caller may not reach.
	BuyerOf func(*T) uint

	// FactoryRestrict narrows a list query to rows of factoryIDs, for a model
	// whose rows name a factory (rbac.FactoryNameFilter for a free-text
	// factory column). When set, a caller the policy narrows to some
	// factories (AccessPolicy.FactoryScope) only lists rows of those.
	FactoryRestrict func(q *gorm.DB, factoryIDs []uint) *gorm.DB

	// FactoryOf returns an entity's own factory: known=false when it names
	// none (not narrowed), id 0 when it names one that matches no factory.
	// Row checks use it, and Create/Update/Patch refuse a row of a factory
	// the caller may not reach.
	FactoryOf func(db *gorm.DB, entity *T) (factoryID uint, known bool)

	// CheckCreate runs on create only, after CheckNew (initial status +
	// Validate) and before the insert, for rules that need the database —
	// e.g. "the parent record exists" (see registry.go's per-model wiring).
	// Return dbmodel.Invalid(...) for a 422 the client can read; any other
	// error is treated as a generic 500.
	CheckCreate func(db *gorm.DB, entity *T) error

	// ParentRef, if set, ties a row to the shareable root it hangs under (a
	// cost sheet): it returns that root's id and the group that owns it. A
	// child then inherits the root's group when created, and consults the
	// root's resource grants when accessed. Leave nil for rows nothing is
	// shared under.
	ParentRef func(db *gorm.DB, entity *T) (rootID, ownerGroupID uint)

	// GrantExpr is the SQL expression that maps one of this table's rows to
	// its root's id when listing (see ListScope). Set together with ParentRef.
	GrantExpr string

	// AfterCreate runs in the same transaction as the insert, right after
	// it, with the entity's now-known autoincrement ID — e.g. deriving a
	// human-readable number from it. Optional; most models don't need it.
	AfterCreate func(tx *gorm.DB, entity *T) error

	// AfterUpdate runs in the same transaction as a PUT or PATCH, after the
	// row is saved, with the row as it was and as it is now. An error rolls
	// the write back — e.g. keeping a derived table in step (see Role).
	AfterUpdate func(tx *gorm.DB, before, after *T) error

	// AfterDelete runs in the same transaction as the soft-delete, so a
	// failure rolls the delete back — e.g. cascading the delete to child
	// rows (see registry.go).
	AfterDelete func(tx *gorm.DB, entity *T) error
}

func NewGenericService[T any, PT Model[T], DTO any](repo Repo[T], policy AccessPolicy, toDTO func(*T) DTO) *GenericService[T, PT, DTO] {
	return &GenericService[T, PT, DTO]{Repo: repo, Policy: policy, ToDTO: toDTO}
}

// Create stamps entity's immutable Origin (see Base.SetOrigin) and persists
// it, after checking callerRole holds the resource's ActionCreate grant —
// there's no row yet to check ownership against, so Create is the one
// action gated directly against Policy.Can rather than through Allow.
// origin should come from the caller's own identity — never from
// client-supplied payload fields, so a row's recorded creator can't be
// spoofed.
//
// Before the insert: ResetForCreate discards any client-supplied identity/
// version/audit-stamp/read-only value (a PATCH-style {"id":999} in the
// create body must not be able to target or overwrite another row —
// see fieldindex.go), SetDefaults fills whatever the model leaves for
// itself, and CheckNew enforces new records start in InitialStatus (for a
// Statusful model) before Validate() runs via the model's own BeforeCreate/
// BeforeSave GORM hook. CheckCreate/AfterCreate, if set, run around the
// insert in one transaction — a CheckCreate failure never reaches the
// database, and an AfterCreate failure rolls the insert back.
func (s *GenericService[T, PT, DTO]) Create(ctx context.Context, callerRole string, origin Origin, entity *T) error {
	if !CanAction(ctx, s.Policy, origin.UserID, callerRole, ActionCreate) {
		return ErrForbidden
	}
	// A child row belongs to its root's group, so the root's whole group
	// tree sees it; any other row goes to a group the creator may create in
	// (claims don't carry one yet, so the policy picks their primary group).
	if s.ParentRef != nil {
		if _, gid := s.ParentRef(s.Repo.DB(), entity); gid != 0 {
			origin.GroupID = gid
		}
	} else if s.Policy.OwnerGroup != nil {
		if gid, ok := s.Policy.OwnerGroup(ctx, origin.UserID, origin.GroupID); ok {
			origin.GroupID = gid
		}
	}
	ResetForCreate(entity)
	PT(entity).SetOrigin(origin)
	if d, ok := any(entity).(Defaulter); ok {
		d.SetDefaults()
	}
	if err := CheckNew(entity); err != nil {
		return err
	}
	if s.CheckCreate != nil {
		if err := s.CheckCreate(s.Repo.DB(), entity); err != nil {
			return err
		}
	}
	if !s.buyerAllowed(ctx, entity, 0, origin.UserID) {
		return ErrForbidden
	}

	if err := s.Repo.Transaction(ctx, func(tx *gorm.DB) error {
		if err := tx.Create(entity).Error; err != nil {
			return err
		}
		if s.AfterCreate != nil {
			return s.AfterCreate(tx, entity)
		}
		return nil
	}); err != nil {
		return err
	}
	s.fireOnChange("create", nil, entity)
	s.fireOnActivity(ctx, "create", PT(entity).GetID(), nil, entity, nil)
	return nil
}

// fireOnChange calls OnChange if set. Kept as a method (rather than inlining
// the nil check at every call site) so a future change to this contract
// (e.g. adding more context) only touches one place.
func (s *GenericService[T, PT, DTO]) fireOnChange(action string, before, after *T) {
	if s.OnChange != nil {
		s.OnChange(action, before, after)
	}
}

// ActivityEvent is one mutation, as an audit log needs to see it.
type ActivityEvent[T any] struct {
	// Action is "create", "update", "patch" or "delete".
	Action string
	ID     uint

	// BeforeJSON is the row's JSON encoding as it stood before the write —
	// nil on a create. It is captured by auditSnapshot *before* the request
	// body is overlaid onto the loaded row, because the overlay is not
	// value-safe: Update/Patch take `before := *existing` (a shallow struct
	// copy) and then json.Unmarshal the payload onto `existing`, and
	// encoding/json writes into the existing backing array of a slice field
	// and into the existing map of a map field. A diff built from that
	// shallow copy would therefore report the *new* value as the old one
	// for exactly the nested jsonb fields (Order, Financials, the PO
	// matrix, ...) where the detail matters most.
	BeforeJSON []byte

	// After is the stored row after the write — nil on a delete.
	After *T

	// ChangedKeys are the JSON keys the request named, when it named any (a
	// PATCH). Nil for a PUT/create/delete, which don't carry a field set.
	// The audit diff doesn't need this to find changes — it compares both
	// sides itself — but it records what the client claimed to be changing.
	ChangedKeys []string
}

// auditSnapshot encodes entity for ActivityEvent.BeforeJSON, and only when
// something is actually listening — an unaudited model pays nothing.
func (s *GenericService[T, PT, DTO]) auditSnapshot(entity *T) []byte {
	if s.OnActivity == nil || entity == nil {
		return nil
	}
	raw, err := json.Marshal(entity)
	if err != nil {
		return nil
	}
	return raw
}

// fireOnActivity calls OnActivity if set.
func (s *GenericService[T, PT, DTO]) fireOnActivity(ctx context.Context, action string, id uint, beforeJSON []byte, after *T, changedKeys []string) {
	if s.OnActivity == nil {
		return
	}
	s.OnActivity(ctx, ActivityEvent[T]{
		Action: action, ID: id, BeforeJSON: beforeJSON, After: after, ChangedKeys: changedKeys,
	})
}

// Get returns the full entity (*T) if callerRole holds ActionViewAll on
// this row, or its DTO (the "less" field set — see fields.go) if it only
// holds ActionViewLess on a row it owns or is resource-scoped-assigned to.
// Neither grant held is ErrForbidden.
func (s *GenericService[T, PT, DTO]) Get(ctx context.Context, callerUserID uint, callerRole string, id uint) (any, error) {
	entity, err := s.Repo.FindByID(ctx, id)
	if err != nil {
		return nil, err
	}
	row := s.rowRef(entity, id)
	if AllowRow(ctx, s.Policy, ActionViewAll, "", row, callerUserID, callerRole) {
		return entity, nil
	}
	if AllowRow(ctx, s.Policy, "", ActionViewLess, row, callerUserID, callerRole) {
		return s.ToDTO(entity), nil
	}
	return nil, ErrForbidden
}

// Update applies a full replace, but as a merge onto the *loaded* row
// (raw is unmarshalled directly onto a copy of the stored entity) rather
// than a bind-into-zero-value-struct Save — a field the request omits
// keeps its stored value instead of being zeroed (the bug this plan
// explicitly avoids reproducing from GenericService.Patch's doc). Access is
// checked against the *existing* row's origin (not whatever the payload's
// OU* fields might claim) against ActionUpdateAny (any row) /
// ActionUpdateMine (own or assigned row).
//
// After the merge, RestoreServerFields puts every identity/read-only/
// immutable field back to its stored value — the payload cannot move the
// row's id, rewrite its origin, or touch a read-only/immutable field via
// PUT any more than via PATCH — Version is then bumped from the *stored*
// value (never whatever the payload sent), a Statusful model's transition
// is checked, and Validate() runs via the model's own BeforeSave hook.
func (s *GenericService[T, PT, DTO]) Update(ctx context.Context, callerUserID uint, callerRole string, id uint, raw []byte) (*T, error) {
	var out *T
	err := WithRetry(func() error {
		existing, err := s.Repo.FindByID(ctx, id)
		if err != nil {
			return err
		}
		if !AllowRow(ctx, s.Policy, ActionUpdateAny, ActionUpdateMine, s.rowRef(existing, id), callerUserID, callerRole) {
			return ErrForbidden
		}

		// Taken before the overlay below, which mutates values `before`
		// shares with `existing` — see ActivityEvent.BeforeJSON.
		beforeJSON := s.auditSnapshot(existing)

		before := *existing
		if err := json.Unmarshal(raw, existing); err != nil {
			return fmt.Errorf("%w: %v", ErrBadBody, err)
		}
		RestoreServerFields(existing, &before)
		// The new body must not move the row to a buyer the caller cannot
		// reach.
		if !s.buyerAllowed(ctx, existing, id, callerUserID) {
			return ErrForbidden
		}

		if err := CheckTransition(&before, existing); err != nil {
			return err
		}
		// A PUT replaces the whole row, so it carries no "changed fields" set:
		// a stale one always conflicts (keys == nil), a current one bumps the
		// stored version by one.
		if err := s.Repo.Transaction(ctx, func(tx *gorm.DB) error {
			if err := SaveVersioned[T, PT](ctx, tx, ResourceName[T](), existing, PT(&before).GetVersion(), nil); err != nil {
				return err
			}
			if s.AfterUpdate != nil {
				return s.AfterUpdate(tx, &before, existing)
			}
			return nil
		}); err != nil {
			return err
		}
		s.fireOnChange("update", &before, existing)
		s.fireOnActivity(ctx, "update", id, beforeJSON, existing, nil)
		out = existing
		return nil
	})
	if err != nil {
		return nil, s.withConflictRecord(ctx, callerUserID, callerRole, id, err)
	}
	return out, nil
}

// Patch applies a true partial update: only the JSON keys raw names may be
// touched, and never a protected/read-only/immutable or unknown one (see
// fieldindex.go's PatchColumns, called here purely for that validation —
// malformed/empty body, protected, read-only, immutable and unknown keys
// all fail before anything is loaded onto existing).
//
// Access is ActionPatchAll (any row, any field) or ActionPatchLess (own/
// assigned row, fields restricted to DTO's json tags — see fields.go's
// AllowedJSONFields); a "less"-tier body naming a field outside that set is
// rejected with ErrFieldNotAllowed rather than silently ignored. This is a
// second, narrower filter than PatchColumns — a field can be in the DTO's
// set yet still be globally read-only/immutable and rejected there.
//
// The merge itself is fetch-then-overlay (raw unmarshalled directly onto
// the already-loaded existing row, same as Update) rather than a
// Select(cols)-restricted write: a model's BeforeUpdate hook may derive
// other columns from whatever the payload just changed (e.g.
// OrderBook.applyBuyer recomputing BuyerName from a patched BuyerID —
// see models/orderbook.go), and a Select() restricted to only the payload's
// own keys would silently drop that recomputed column instead of
// persisting it. PatchColumns having already rejected any protected/
// read-only/immutable key means the overlay can only touch fields the
// entity actually allows a client to patch. The whole thing — overlay,
// save, re-read, Validate() (via the model's own BeforeSave hook, plus a
// second explicit check here against the reloaded row) — runs in one
// transaction and rolls back on any failure.
func (s *GenericService[T, PT, DTO]) Patch(ctx context.Context, callerUserID uint, callerRole string, id uint, raw []byte) (*T, error) {
	var out *T
	err := WithRetry(func() error {
		existing, err := s.Repo.FindByID(ctx, id)
		if err != nil {
			return err
		}
		patchRow := s.rowRef(existing, id)
		canAll := AllowRow(ctx, s.Policy, ActionPatchAll, "", patchRow, callerUserID, callerRole)
		if !canAll && !AllowRow(ctx, s.Policy, "", ActionPatchLess, patchRow, callerUserID, callerRole) {
			return ErrForbidden
		}

		// PatchColumns runs before the less-tier DTO-field check below so a
		// malformed body, or a name that's protected/read-only/immutable for
		// every caller, always answers the same way (400) regardless of which
		// tier the caller holds — see fieldindex.go's PatchColumns.
		_, keys, _, err := PatchColumns[T](raw)
		if err != nil {
			return err
		}
		if !canAll {
			if err := CheckAllowedFields(raw, AllowedJSONFields[DTO]()); err != nil {
				return err
			}
		}

		// The overlay below is applied to the row just loaded — the latest
		// stored state, not whatever the client last saw — so a patch whose
		// fields do not overlap newer changes merges naturally (see
		// SaveVersioned/CheckVersion for the conflict rule).
		beforeJSON := s.auditSnapshot(existing) // before the overlay — see ActivityEvent.BeforeJSON

		before := *existing
		if err := json.Unmarshal(raw, existing); err != nil {
			return fmt.Errorf("%w: %v", ErrBadBody, err)
		}
		RestoreServerFields(existing, &before) // defense-in-depth: PatchColumns already guarantees raw named none of these
		if !s.buyerAllowed(ctx, existing, id, callerUserID) {
			return ErrForbidden
		}

		if _, hasStatus := keys["status"]; hasStatus {
			if err := CheckTransition(&before, existing); err != nil {
				return err
			}
		}

		changed := make([]string, 0, len(keys))
		for k := range keys {
			changed = append(changed, k)
		}
		sort.Strings(changed)

		if err := s.Repo.Transaction(ctx, func(tx *gorm.DB) error {
			if err := SaveVersioned[T, PT](ctx, tx, ResourceName[T](), existing, PT(&before).GetVersion(), changed); err != nil {
				return err
			}
			if err := tx.First(existing, id).Error; err != nil {
				return err
			}
			if v, ok := any(existing).(Validator); ok {
				if err := v.Validate(); err != nil { // rolls the whole patch back
					return err
				}
			}
			if s.AfterUpdate != nil {
				return s.AfterUpdate(tx, &before, existing)
			}
			return nil
		}); err != nil {
			return err
		}
		s.fireOnChange("patch", &before, existing)
		s.fireOnActivity(ctx, "patch", id, beforeJSON, existing, changed)
		out = existing
		return nil
	})
	if err != nil {
		return nil, s.withConflictRecord(ctx, callerUserID, callerRole, id, err)
	}
	return out, nil
}

// Delete soft-deletes entity and, in the same transaction, runs
// AfterDelete if set — a failure there rolls the delete back, so a
// cascade-delete hook (see registry.go) can't leave orphaned children.
func (s *GenericService[T, PT, DTO]) Delete(ctx context.Context, callerUserID uint, callerRole string, id uint) error {
	var deleted *T
	var deletedJSON []byte
	err := WithRetry(func() error {
		entity, err := s.Repo.FindByID(ctx, id)
		if err != nil {
			return err
		}
		if !AllowRow(ctx, s.Policy, ActionDeleteAny, ActionDeleteMine, s.rowRef(entity, id), callerUserID, callerRole) {
			return ErrForbidden
		}
		current := PT(entity).GetVersion()
		if err := s.Repo.Transaction(ctx, func(tx *gorm.DB) error {
			if err := GuardDelete(ctx, tx, ResourceName[T](), id, current); err != nil {
				return err
			}
			// The version predicate makes a delete that raced an edit fail
			// instead of silently discarding that edit.
			res := tx.Where("version = ?", current).Delete(entity)
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				return ErrStaleWrite
			}
			if s.AfterDelete != nil {
				return s.AfterDelete(tx, entity)
			}
			return nil
		}); err != nil {
			return err
		}
		deleted = entity
		deletedJSON = s.auditSnapshot(entity)
		return nil
	})
	if err != nil {
		return s.withConflictRecord(ctx, callerUserID, callerRole, id, err)
	}
	s.fireOnChange("delete", deleted, nil)
	s.fireOnActivity(ctx, "delete", id, deletedJSON, nil, nil)
	return nil
}

// ListMine scopes to the caller's own rows — gated on holding either
// ActionViewLess or ActionViewAll (View is itself a grantable permission
// now; a role with neither can't list even its own rows). Rows the caller
// only has access to via a resource-scoped Assignment (not ownership) don't
// appear here — Get/Update/Patch/Delete on their specific id still honor
// the assignment; only listing-by-ownership is scoped this way.
func (s *GenericService[T, PT, DTO]) ListMine(ctx context.Context, callerUserID uint, callerRole string, filters []Filter, page, pageSize int) (Page[DTO], error) {
	params := ListParams{Filters: filters, Page: page, PageSize: pageSize, GrantExpr: s.GrantExpr, Restrict: s.buyerRestrict(ctx, callerUserID)}
	if scope, allowed, handled := ScopeFor(ctx, s.Policy, callerUserID, ListModeMine); handled {
		if !allowed {
			return Page[DTO]{}, ErrForbidden
		}
		params.Scope = scope
		return s.list(ctx, params)
	}
	if s.Policy.Can == nil || (!s.Policy.Can(callerRole, ActionViewLess) && !s.Policy.Can(callerRole, ActionViewAll)) {
		return Page[DTO]{}, ErrForbidden
	}
	params.OUId = &callerUserID
	return s.list(ctx, params)
}

// ListAll returns every row regardless of origin — gated on the caller
// holding ActionViewAll.
func (s *GenericService[T, PT, DTO]) ListAll(ctx context.Context, callerUserID uint, callerRole string, filters []Filter, page, pageSize int) (Page[DTO], error) {
	params := ListParams{Filters: filters, Page: page, PageSize: pageSize, GrantExpr: s.GrantExpr, Restrict: s.buyerRestrict(ctx, callerUserID)}
	if scope, allowed, handled := ScopeFor(ctx, s.Policy, callerUserID, ListModeAll); handled {
		if !allowed {
			return Page[DTO]{}, ErrForbidden
		}
		params.Scope = scope
		return s.list(ctx, params)
	}
	if s.Policy.Can == nil || !s.Policy.Can(callerRole, ActionViewAll) {
		return Page[DTO]{}, ErrForbidden
	}
	return s.list(ctx, params)
}

func (s *GenericService[T, PT, DTO]) list(ctx context.Context, params ListParams) (Page[DTO], error) {
	page, err := s.Repo.List(ctx, params)
	if err != nil {
		return Page[DTO]{}, err
	}
	items := make([]DTO, len(page.Items))
	for i := range page.Items {
		items[i] = s.ToDTO(&page.Items[i])
	}
	return Page[DTO]{Items: items, Page: page.Page, PageSize: page.PageSize, TotalCount: page.TotalCount}, nil
}

// rowRef builds the access-check reference for a loaded entity.
func (s *GenericService[T, PT, DTO]) rowRef(entity *T, id uint) RowRef {
	origin := PT(entity).GetOrigin()
	ref := RowRef{ID: id, OwnerID: origin.UserID, OwnerGroupID: origin.GroupID}
	if s.ParentRef != nil {
		ref.GrantID, _ = s.ParentRef(s.Repo.DB(), entity)
	}
	if s.BuyerOf != nil {
		ref.BuyerID, ref.HasBuyer = s.BuyerOf(entity), true
	}
	if s.FactoryOf != nil {
		ref.FactoryID, ref.HasFactory = s.FactoryOf(s.Repo.DB(), entity)
	}
	return ref
}

// buyerRestrict is the list filter for a caller narrowed to some buyers
// and/or factories, or nil when there is nothing to narrow.
func (s *GenericService[T, PT, DTO]) buyerRestrict(ctx context.Context, callerUserID uint) func(q *gorm.DB) *gorm.DB {
	var filters []func(q *gorm.DB) *gorm.DB
	if s.BuyerExpr != "" {
		if ids, restricted := BuyerScopeFor(ctx, s.Policy, callerUserID); restricted {
			expr := s.BuyerExpr
			filters = append(filters, func(q *gorm.DB) *gorm.DB { return RestrictToBuyers(q, expr, ids) })
		}
	}
	if s.FactoryRestrict != nil {
		if ids, restricted := FactoryScopeFor(ctx, s.Policy, callerUserID); restricted {
			restrict := s.FactoryRestrict
			filters = append(filters, func(q *gorm.DB) *gorm.DB { return restrict(q, ids) })
		}
	}
	if len(filters) == 0 {
		return nil
	}
	return func(q *gorm.DB) *gorm.DB {
		for _, f := range filters {
			q = f(q)
		}
		return q
	}
}

// buyerAllowed reports whether entity (new or as it would be saved) belongs
// to a buyer and a factory the caller may reach. id is 0 for a row not
// created yet.
func (s *GenericService[T, PT, DTO]) buyerAllowed(ctx context.Context, entity *T, id, callerUserID uint) bool {
	return ScopeAllowed(ctx, s.Policy, s.rowRef(entity, id), callerUserID)
}

// withConflictRecord attaches the latest stored record to a version conflict
// so the client can refresh itself from the 409 alone. The record is shaped
// like Get's answer for this caller (full entity or "less" DTO). Any other
// error is returned unchanged.
func (s *GenericService[T, PT, DTO]) withConflictRecord(ctx context.Context, callerUserID uint, callerRole string, id uint, err error) error {
	ce, ok := AsVersionConflict(err)
	if !ok {
		return err
	}
	if latest, ferr := s.Repo.FindByID(ctx, id); ferr == nil {
		ce.Details.CurrentVersion = PT(latest).GetVersion()
		row := s.rowRef(latest, id)
		switch {
		case AllowRow(ctx, s.Policy, ActionViewAll, "", row, callerUserID, callerRole):
			ce.Details.Record = latest
		case AllowRow(ctx, s.Policy, "", ActionViewLess, row, callerUserID, callerRole):
			ce.Details.Record = s.ToDTO(latest)
		}
	}
	return ce
}

// ResourceName is the stable key a type's revisions are stored under.
func ResourceName[T any]() string {
	return strings.ToLower(reflect.TypeOf((*T)(nil)).Elem().Name())
}
