package dbmodel

import (
	"context"
	"errors"
	"fmt"
	"regexp"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrNotFound         = errors.New("dbmodel: not found")
	ErrInvalidFilterKey = errors.New("dbmodel: filter key not allowed")
)

// columnNamePattern guards against SQL injection through a filter Key: it
// must look like a plain snake_case column name, never arbitrary SQL. This
// is a second line of defense — the first is that every GormRepo is
// constructed with an explicit allowlist (allowedFilterKeys) of the only
// columns it will ever accept, so an attacker can't widen a query beyond
// what the domain deliberately exposed even if this pattern alone were
// bypassed. This directly replaces backend2's old pattern of building
// dynamic Where clauses straight from query-string keys with no allowlist
// at all.
var columnNamePattern = regexp.MustCompile(`^[a-z_][a-z0-9_]*$`)

// Filter is one equality condition ("key = value") for List. Keys are
// validated against the repo's allowlist before ever reaching a query.
type Filter struct {
	Key   string
	Value any
}

// ListParams controls List: OUId (nil = every row, set = only that
// creator's rows — this is what ListMine vs ListAll pass through), an
// optional set of equality Filters, and 1-based pagination.
type ListParams struct {
	OUId *uint
	// Scope, when set, narrows the query to what the caller's groups and
	// grants allow (see AccessPolicy.ListScope). It replaces OUId filtering
	// for group-aware callers.
	Scope ListScope
	// GrantExpr is handed to Scope; see ListScope.
	GrantExpr string
	// Restrict, when set, is ANDed onto the query after Scope/OUId — it only
	// ever narrows (GenericService's buyer filter).
	Restrict func(q *gorm.DB) *gorm.DB
	Filters  []Filter
	Page      int
	PageSize  int
}

const (
	DefaultPageSize = 20
	MaxPageSize     = 100
)

// Page is one page of results plus enough metadata for the caller to
// render pagination controls.
type Page[T any] struct {
	Items      []T   `json:"items"`
	Page       int   `json:"page"`
	PageSize   int   `json:"pageSize"`
	TotalCount int64 `json:"totalCount"`
}

// Repo is the generic persistence boundary every domain's repo either
// embeds directly or wraps. Domain-specific lookups (FindByEmail,
// FindByPublicID, ...) are added on the embedding struct, not here.
type Repo[T any] interface {
	Create(ctx context.Context, entity *T) error
	Update(ctx context.Context, entity *T) error
	UpdateOmitAssociations(ctx context.Context, entity *T) error
	SoftDelete(ctx context.Context, id uint) error
	FindByID(ctx context.Context, id uint) (*T, error)
	List(ctx context.Context, params ListParams) (Page[T], error)

	// DB exposes the underlying connection for a service hook that needs
	// to run its own query (e.g. CheckCreate's "does the parent row
	// exist" check) outside of any write transaction.
	DB() *gorm.DB
	// Transaction runs fn in one database transaction, rolling back on
	// any returned error — used by GenericService.Create/Delete so an
	// AfterCreate/AfterDelete hook's writes commit or roll back with the
	// row's own insert/delete.
	Transaction(ctx context.Context, fn func(tx *gorm.DB) error) error
}

// GormRepo is the GORM-backed Repo[T] implementation. allowedFilterKeys is
// mandatory: List rejects any Filter whose Key isn't in this set, so a
// domain must deliberately opt a column into being filterable rather than
// every column being queryable by construction.
type GormRepo[T any] struct {
	db                *gorm.DB
	allowedFilterKeys map[string]struct{}
}

// NewGormRepo builds a GormRepo[T]. allowedFilterKeys lists every column
// name List's Filters are permitted to reference for this model — pass
// nil/empty if the domain never filters.
func NewGormRepo[T any](db *gorm.DB, allowedFilterKeys ...string) *GormRepo[T] {
	allowed := make(map[string]struct{}, len(allowedFilterKeys))
	for _, k := range allowedFilterKeys {
		allowed[k] = struct{}{}
	}
	return &GormRepo[T]{db: db, allowedFilterKeys: allowed}
}

func (r *GormRepo[T]) Create(ctx context.Context, entity *T) error {
	return r.db.WithContext(ctx).Create(entity).Error
}

func (r *GormRepo[T]) Update(ctx context.Context, entity *T) error {
	return r.db.WithContext(ctx).Save(entity).Error
}

// UpdateOmitAssociations saves only entity's own columns, leaving any
// has-many/many2many associations untouched — used by GenericService.Patch
// so a scalar-field partial update never triggers GORM's association
// auto-save (which would otherwise try to re-save/replace child rows the
// patch payload never mentioned).
func (r *GormRepo[T]) UpdateOmitAssociations(ctx context.Context, entity *T) error {
	return r.db.WithContext(ctx).Omit(clause.Associations).Save(entity).Error
}

func (r *GormRepo[T]) SoftDelete(ctx context.Context, id uint) error {
	var zero T
	res := r.db.WithContext(ctx).Delete(&zero, id)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return ErrNotFound
	}
	return nil
}

func (r *GormRepo[T]) DB() *gorm.DB { return r.db }

func (r *GormRepo[T]) Transaction(ctx context.Context, fn func(tx *gorm.DB) error) error {
	return r.db.WithContext(ctx).Transaction(fn)
}

func (r *GormRepo[T]) FindByID(ctx context.Context, id uint) (*T, error) {
	var entity T
	if err := r.db.WithContext(ctx).First(&entity, id).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	return &entity, nil
}

func (r *GormRepo[T]) List(ctx context.Context, params ListParams) (Page[T], error) {
	var zero T
	q := r.db.WithContext(ctx).Model(&zero)

	if params.OUId != nil {
		q = q.Where("ou_id = ?", *params.OUId)
	}
	if params.Scope != nil {
		stmt := &gorm.Statement{DB: r.db}
		if err := stmt.Parse(&zero); err != nil {
			return Page[T]{}, err
		}
		q = params.Scope(q, stmt.Schema.Table, params.GrantExpr)
	}
	if params.Restrict != nil {
		q = params.Restrict(q)
	}
	for _, f := range params.Filters {
		if !columnNamePattern.MatchString(f.Key) {
			return Page[T]{}, fmt.Errorf("%w: %q", ErrInvalidFilterKey, f.Key)
		}
		if _, ok := r.allowedFilterKeys[f.Key]; !ok {
			return Page[T]{}, fmt.Errorf("%w: %q", ErrInvalidFilterKey, f.Key)
		}
		q = q.Where(f.Key+" = ?", f.Value)
	}

	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return Page[T]{}, err
	}

	page, pageSize := normalizePage(params.Page, params.PageSize)
	var items []T
	if err := q.Order("id desc").Offset((page - 1) * pageSize).Limit(pageSize).Find(&items).Error; err != nil {
		return Page[T]{}, err
	}

	return Page[T]{Items: items, Page: page, PageSize: pageSize, TotalCount: total}, nil
}

func normalizePage(page, pageSize int) (int, int) {
	if page < 1 {
		page = 1
	}
	switch {
	case pageSize < 1:
		pageSize = DefaultPageSize
	case pageSize > MaxPageSize:
		pageSize = MaxPageSize
	}
	return page, pageSize
}
