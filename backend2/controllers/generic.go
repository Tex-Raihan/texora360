package controllers

// BaseController is backend2's "one base controller" (requirement #1):
// instantiated once per model, it exposes List/Get/Create/Update/Patch/
// Delete gin handlers backed by a dbmodel.GenericService[T,PT,DTO]. Unlike
// backend's BaseController[T] (backend/controllers/base_controller.go),
// which is generic in signature only and internally uses reflect/type
// switches to special-case individual models, every method here is generic
// in behavior too — a new model is "wired in" purely by satisfying
// dbmodel.Model[T] (automatic via embedding models.BaseModel or
// dbmodel.Base — see internal/platform/dbmodel/base.go) and providing a
// GenericService, with zero code added here.
//
// CostSheet and Buyer keep their own hand-written controllers
// (cost_sheet_controller.go, buyer_controller.go) rather than going through
// this — their Create/Update orchestrate several related tables in one
// request (Order/Items/OrderBreak/Feasibility for CostSheet; 8 child grids
// for Buyer), which is a different shape of problem than single-table CRUD.
// Every other model that previously had zero controller/route surface
// (Item, PI, PriceQuotation, ReviewInformation, FeasibilityModel,
// FeasibilitySubModel, OrderBreak, ItemSets) plus the new RBAC domain now
// gets real endpoints through this.
import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

type BaseController[T any, PT dbmodel.Model[T], DTO any] struct {
	Service *dbmodel.GenericService[T, PT, DTO]
}

func NewBaseController[T any, PT dbmodel.Model[T], DTO any](service *dbmodel.GenericService[T, PT, DTO]) *BaseController[T, PT, DTO] {
	return &BaseController[T, PT, DTO]{Service: service}
}

// RegisterRoutes wires the standard 6 CRUD routes under base and base/:id.
// Callers add role/permission middleware on the group beforehand (see
// routes/routes.go) — this only knows about CRUD, not who's allowed to
// call it.
func (bc *BaseController[T, PT, DTO]) RegisterRoutes(group *gin.RouterGroup, base string) {
	group.GET(base, bc.List)
	group.POST(base, bc.Create)
	group.GET(base+"/:id", bc.Get)
	group.PUT(base+"/:id", bc.Update)
	group.PATCH(base+"/:id", bc.Patch)
	group.DELETE(base+"/:id", bc.Delete)
}

func requireClaims(c *gin.Context) (*authn.Claims, bool) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
	}
	return claims, ok
}

// writeContext builds the request context for a PATCH/PUT/DELETE: it carries
// the record version the client loaded (If-Match) and who is writing, which
// the service needs for conflict detection and the revision log. A malformed
// If-Match is answered with 400 here. The returned WriteInfo is filled in by
// the service (new version, merged-from) for the response headers.
func writeContext(c *gin.Context, claims *authn.Claims) (context.Context, *dbmodel.WriteInfo, bool) {
	info := &dbmodel.WriteInfo{ActorUserID: claims.UserID, ActorName: claims.Name, ActorRole: claims.Role}
	if raw := c.GetHeader("If-Match"); raw != "" {
		v, err := strconv.Atoi(strings.Trim(strings.TrimPrefix(strings.TrimSpace(raw), "W/"), `"`))
		if err != nil || v < 1 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_version", "If-Match must be the record version, a positive integer")
			return nil, nil, false
		}
		info.ExpectedVersion = v
	}
	return dbmodel.WithWriteInfo(c.Request.Context(), info), info, true
}

// actorContext is writeContext for a request that carries no version to
// check — a create. It attaches only who is writing, which is what the
// audit log needs (see controllers/activity_log.go); parsing an If-Match on
// a POST would mean a malformed one could 400 a create that has no stored
// version to compare against in the first place.
func actorContext(c *gin.Context, claims *authn.Claims) context.Context {
	return dbmodel.WithWriteInfo(c.Request.Context(), &dbmodel.WriteInfo{
		ActorUserID: claims.UserID, ActorName: claims.Name, ActorRole: claims.Role,
	})
}

// setMergedHeader tells the client its write was merged on top of newer
// changes (X-Merged-From = the stale version it started from).
func setMergedHeader(c *gin.Context, info *dbmodel.WriteInfo) {
	if info != nil && info.MergedFrom > 0 {
		c.Header("X-Merged-From", strconv.Itoa(info.MergedFrom))
	}
}

func parseIDParam(c *gin.Context) (uint, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "id must be a positive integer")
		return 0, false
	}
	return uint(id), true
}

// writeServiceError maps a GenericService/repo error onto the httpx
// envelope. Validation failures (from a model's BeforeCreate/BeforeUpdate
// hook — see models/validation.go) get the same 422 + structured
// field-error shape buyer_controller.go's respondValidationError already
// established, generalized here for every model instead of one controller
// — and reused directly by the hand-written CostSheet/Buyer/Factory
// controllers too (see Phase C), so a raw gorm/SQL error never reaches a
// client from any controller in this package.
func writeServiceError(c *gin.Context, err error) {
	// A PO number another live PO of the buyer already holds: 409 naming
	// that PO and who created it (models.DuplicatePoError).
	if dup, ok := models.AsDuplicatePoError(err); ok {
		httpx.FailWithDetails(c, http.StatusConflict, "duplicate_po", dup.Error(), dup.Existing)
		return
	}
	// A direct edit the PO's approval status doesn't allow.
	if locked, ok := models.AsPoLockedError(err); ok {
		httpx.FailWithDetails(c, http.StatusConflict, "po_locked", locked.Error(),
			gin.H{"status": models.NormalizePoStatus(locked.Status), "fields": locked.Fields})
		return
	}
	if ve, ok := models.AsValidationErrors(err); ok {
		c.JSON(http.StatusUnprocessableEntity, gin.H{"errors": ve.Errors})
		return
	}
	var fieldErr *dbmodel.ErrFieldNotAllowed
	if ce, ok := dbmodel.AsVersionConflict(err); ok {
		httpx.FailWithDetails(c, http.StatusConflict, "version_conflict", ce.Error(), ce.Details)
		return
	}
	switch {
	case errors.Is(err, dbmodel.ErrVersionRequired):
		httpx.Fail(c, http.StatusPreconditionRequired, "version_required", "send the record version in the If-Match header")
	case errors.Is(err, dbmodel.ErrNotFound), errors.Is(err, gorm.ErrRecordNotFound):
		httpx.Fail(c, http.StatusNotFound, "not_found", "resource not found")
	case errors.Is(err, dbmodel.ErrForbidden):
		httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
	case errors.Is(err, dbmodel.ErrInvalidFilterKey):
		httpx.Fail(c, http.StatusBadRequest, "invalid_filter", err.Error())
	case errors.Is(err, dbmodel.ErrBadBody), errors.Is(err, dbmodel.ErrUnknownField),
		errors.Is(err, dbmodel.ErrFieldReadOnly), errors.Is(err, dbmodel.ErrFieldImmutable):
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
	case errors.Is(err, dbmodel.ErrIllegalTransition):
		httpx.Fail(c, http.StatusConflict, "illegal_transition", err.Error())
	case errors.Is(err, models.ErrDuplicateBusinessConfig):
		httpx.Fail(c, http.StatusBadRequest, "duplicate_business_config", err.Error())
	case errors.Is(err, gorm.ErrDuplicatedKey):
		httpx.Fail(c, http.StatusConflict, "conflict", "a record with the same unique value already exists")
	case errors.Is(err, gorm.ErrForeignKeyViolated):
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid_reference", "referenced record does not exist")
	case dbmodel.IsInvalid(err):
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid", err.Error())
	case errors.As(err, &fieldErr):
		httpx.Fail(c, http.StatusUnprocessableEntity, "field_not_allowed", err.Error())
	default:
		slog.Error("service error", "err", err, "method", c.Request.Method, "path", c.Request.URL.Path)
		httpx.Fail(c, http.StatusInternalServerError, "internal_error", "something went wrong")
	}
}

// List defaults to "mine" (rows the caller created); ?scope=all returns
// every row, gated on the service's AccessPolicy (privileged roles/
// permissions only — see dbmodel.GenericService.ListAll).
func (bc *BaseController[T, PT, DTO]) List(c *gin.Context) {
	bc.listFiltered(c, nil)
}

// listFiltered is List plus extra equality filters (each validated against
// the repo's own allowedFilterKeys — see dbmodel.NewGormRepo), still
// mine/all-scoped and paginated the same way. Exists for controllers that
// need to narrow a generic list beyond the standard CRUD routes — e.g.
// po_orderbook_controller.go's GetPoOrderBookSummaries, which accepts
// ?orderBookId= so a caller can ask the server for one order's own POs
// instead of paging through every PO and filtering client-side (which
// silently drops rows once there are more POs than fit on one page).
func (bc *BaseController[T, PT, DTO]) listFiltered(c *gin.Context, filters []dbmodel.Filter) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	pageSize, _ := strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(dbmodel.DefaultPageSize)))

	var (
		result dbmodel.Page[DTO]
		err    error
	)
	if c.Query("scope") == "all" {
		result, err = bc.Service.ListAll(c.Request.Context(), claims.UserID, claims.Role, filters, page, pageSize)
	} else {
		result, err = bc.Service.ListMine(c.Request.Context(), claims.UserID, claims.Role, filters, page, pageSize)
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, result)
}

func (bc *BaseController[T, PT, DTO]) Get(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	entity, err := bc.Service.Get(c.Request.Context(), claims.UserID, claims.Role, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, entity)
}

func (bc *BaseController[T, PT, DTO]) Create(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var entity T
	if err := c.ShouldBindJSON(&entity); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	origin := dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: claims.GroupID}
	if err := bc.Service.Create(actorContext(c, claims), claims.Role, origin, &entity); err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.Created(c, entity)
}

// Update is a full PUT — the URL's :id always wins over anything the body
// carries, so a client can never redirect a PUT at a different row by
// forging the body's id. The raw body is passed straight through to
// GenericService.Update, which merges it onto the stored row rather than
// binding into a zero-value struct (see that method's doc for why).
func (bc *BaseController[T, PT, DTO]) Update(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	raw, err := io.ReadAll(c.Request.Body)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "could not read request body")
		return
	}

	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}
	entity, err := bc.Service.Update(ctx, claims.UserID, claims.Role, id, raw)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	httpx.OK(c, entity)
}

// Patch is the true partial update requirement #1 asks for — see
// dbmodel.GenericService.Patch's doc for why this, not a bind-into-
// zero-value-struct PUT, is what makes omitted fields survive.
func (bc *BaseController[T, PT, DTO]) Patch(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	raw, err := io.ReadAll(c.Request.Body)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "could not read request body")
		return
	}

	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return
	}
	entity, err := bc.Service.Patch(ctx, claims.UserID, claims.Role, id, raw)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	setMergedHeader(c, info)
	httpx.OK(c, entity)
}

func (bc *BaseController[T, PT, DTO]) Delete(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	ctx, _, ok := writeContext(c, claims)
	if !ok {
		return
	}
	if err := bc.Service.Delete(ctx, claims.UserID, claims.Role, id); err != nil {
		writeServiceError(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}
