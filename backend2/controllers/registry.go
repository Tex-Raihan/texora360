package controllers

// registry.go instantiates the generic BaseController (see generic.go) for
// every model that previously had zero controller/route surface — Item, PI,
// PriceQuotation, ReviewInformation, FeasibilityModel, FeasibilitySubModel,
// OrderBreak, ItemSets, OrderProjection — plus the RBAC domain's own Role/
// Permission/Group/Assignment. CostSheet and Buyer keep their bespoke
// controllers (see generic.go's package doc for why).
import (
	"context"
	"errors"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/dto"
	"backend2/internal/costing"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/rbac"
	"backend2/models"
)

// checkCostSheetExists is the CheckCreate hook for every model whose
// parent is a CostSheet (Item, ItemSets, OrderBreak, FeasibilityModel,
// FeasibilitySubModel) — ported from basemodel-playground's
// costsheetitem.CheckSheetExists. Without it, a create for a missing
// parent hits the PG foreign-key constraint and surfaces as a raw 500
// (SQLite tests don't enforce FKs, so the gap only showed up against
// Postgres) — this turns it into a 422 the client can read.
func checkCostSheetExists(db *gorm.DB, costSheetID uint) error {
	if err := db.Select("id").First(&models.CostSheet{}, costSheetID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return dbmodel.Invalid("cost sheet %d does not exist", costSheetID)
		}
		return err
	}
	return nil
}

// checkItemExists is the CheckCreate hook for every model whose parent is
// an Item (PI, PriceQuotation, ReviewInformation).
func checkItemExists(db *gorm.DB, itemID uint) error {
	if err := db.Select("id").First(&models.Item{}, itemID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return dbmodel.Invalid("item %d does not exist", itemID)
		}
		return err
	}
	return nil
}

// costSheetScoped is the AccessPolicy every CostSheet-sub-resource
// controller below shares (Item, PI, PriceQuotation, etc. — they piggyback
// on CostSheet's 9-action permission keys since they don't have their own
// yet, see rbac/seed.go's doc). It's resolved fresh per call (not cached at
// package-init time) since it needs config.DB, which isn't connected until
// main() runs.
func costSheetScoped(db *gorm.DB) dbmodel.AccessPolicy {
	return rbac.Cache.AccessPolicyFor(rbac.ResourceCostSheet, rbac.NewAssignmentRepo(db))
}

// costSheetRoot resolves a cost sheet id to (id, owning group) for the
// children that hang under it. A missing/deleted sheet yields (0, 0): no
// grant lookup, and CheckCreate rejects the child anyway.
func costSheetRoot(db *gorm.DB, id uint) (rootID, groupID uint) {
	if id == 0 {
		return 0, 0
	}
	var cs models.CostSheet
	if err := db.Select("id", "ou_gid").First(&cs, id).Error; err != nil {
		return 0, 0
	}
	return cs.ID, cs.OUGid
}

// itemRoot is costSheetRoot for rows that hang under an item.
func itemRoot(db *gorm.DB, itemID uint) (rootID, groupID uint) {
	if itemID == 0 {
		return 0, 0
	}
	var it models.Item
	if err := db.Select("id", "cost_sheet_id").First(&it, itemID).Error; err != nil {
		return 0, 0
	}
	return costSheetRoot(db, it.CostSheetID)
}

// itemGrantExpr maps rows of table (which has an item_id column) to the cost
// sheet their item belongs to, for list-time grant matching.
func itemGrantExpr(table string) string {
	return "(SELECT i.cost_sheet_id FROM items i WHERE i.id = " + table + ".item_id)"
}

func rbacScoped() dbmodel.AccessPolicy { return rbac.Cache.FlatAccessPolicy(rbac.PermRBACManage) }

// GenericControllers holds every generic-controller instance, built once
// from a *gorm.DB in main.go/routes.go.
type GenericControllers struct {
	Items                *BaseController[models.Item, *models.Item, dto.ItemSummaryDTO]
	PIs                  *BaseController[models.PI, *models.PI, dto.PISummaryDTO]
	PriceQuotations      *BaseController[models.PriceQuotation, *models.PriceQuotation, dto.PriceQuotationSummaryDTO]
	ReviewInformations   *BaseController[models.ReviewInformation, *models.ReviewInformation, dto.ReviewInformationSummaryDTO]
	FeasibilityModels    *BaseController[models.FeasibilityModel, *models.FeasibilityModel, dto.FeasibilityModelSummaryDTO]
	FeasibilitySubModels *BaseController[models.FeasibilitySubModel, *models.FeasibilitySubModel, dto.FeasibilitySubModelSummaryDTO]
	OrderBreaks          *BaseController[models.OrderBreak, *models.OrderBreak, dto.OrderBreakSummaryDTO]
	ItemSets             *BaseController[models.ItemSets, *models.ItemSets, dto.ItemSetsSummaryDTO]
	OrderBooks           *BaseController[models.OrderBook, *models.OrderBook, dto.OrderBookSummaryDTO]
	PoOrderBooks         *BaseController[models.PoOrderBook, *models.PoOrderBook, dto.PoOrderBookSummaryDTO]
	OrderProjections     *BaseController[models.OrderProjection, *models.OrderProjection, dto.OrderProjectionSummaryDTO]

	Roles               *BaseController[rbac.Role, *rbac.Role, rbac.Role]
	Permissions         *BaseController[rbac.Permission, *rbac.Permission, rbac.Permission]
	PermissionTemplates *BaseController[rbac.RolePermissionTemplate, *rbac.RolePermissionTemplate, rbac.RolePermissionTemplate]
	Groups              *BaseController[rbac.Group, *rbac.Group, rbac.Group]
	Assignments         *BaseController[rbac.Assignment, *rbac.Assignment, rbac.Assignment]
}

func NewGenericControllers(db *gorm.DB) *GenericControllers {
	costSheetPolicy := costSheetScoped(db)
	rbacPolicy := rbacScoped()

	// Every GenericService below gets OnChange wired to publishChanges,
	// which publishes a "<resource>.changed" event (envelope:
	// {action,id,data}) to "<resource>:all" and "<resource>:owner:<id>" on
	// every successful Create/Update/Patch/Delete — see
	// controllers/sse_publish.go. Each service is built as a local first
	// (rather than inline in the GenericControllers{} literal below) so
	// OnChange can be assigned before it's wrapped in NewBaseController.
	// RBAC's own Roles/Permissions/Groups/Assignments deliberately get NO
	// OnChange — admin tooling, not live-UI material.

	itemService := dbmodel.NewGenericService[models.Item, *models.Item, dto.ItemSummaryDTO](
		dbmodel.NewGormRepo[models.Item](db, "cost_sheet_id", "category"),
		costSheetPolicy,
		func(i *models.Item) dto.ItemSummaryDTO { return dto.ToItemSummaryDTO(i) },
	)
	itemService.OnChange = publishChanges[models.Item, *models.Item](
		"item", func(i *models.Item) any { return dto.ToItemSummaryDTO(i) },
	)
	itemService.CheckCreate = func(db *gorm.DB, i *models.Item) error { return checkCostSheetExists(db, i.CostSheetID) }
	itemService.ParentRef = func(db *gorm.DB, i *models.Item) (uint, uint) { return costSheetRoot(db, i.CostSheetID) }
	itemService.GrantExpr = "items.cost_sheet_id"
	// Access groups: a partial user lists only rows of their buyers, read
	// from the parent cost sheet (rbac.WithAccessGroupScope does the row
	// checks the same way).
	itemService.BuyerExpr = rbac.BuyerViaCostSheet("items.cost_sheet_id")

	piService := dbmodel.NewGenericService[models.PI, *models.PI, dto.PISummaryDTO](
		dbmodel.NewGormRepo[models.PI](db, "item_id"),
		costSheetPolicy,
		func(p *models.PI) dto.PISummaryDTO { return dto.ToPISummaryDTO(p) },
	)
	piService.OnChange = publishChanges[models.PI, *models.PI](
		"pi", func(p *models.PI) any { return dto.ToPISummaryDTO(p) },
	)
	piService.CheckCreate = func(db *gorm.DB, p *models.PI) error { return checkItemExists(db, p.ItemID) }
	piService.ParentRef = func(db *gorm.DB, p *models.PI) (uint, uint) { return itemRoot(db, p.ItemID) }
	piService.GrantExpr = itemGrantExpr("pi")
	piService.BuyerExpr = rbac.BuyerViaItem("pi.item_id")

	priceQuotationService := dbmodel.NewGenericService[models.PriceQuotation, *models.PriceQuotation, dto.PriceQuotationSummaryDTO](
		dbmodel.NewGormRepo[models.PriceQuotation](db, "item_id"),
		costSheetPolicy,
		func(p *models.PriceQuotation) dto.PriceQuotationSummaryDTO { return dto.ToPriceQuotationSummaryDTO(p) },
	)
	priceQuotationService.OnChange = publishChanges[models.PriceQuotation, *models.PriceQuotation](
		"pricequotation", func(p *models.PriceQuotation) any { return dto.ToPriceQuotationSummaryDTO(p) },
	)
	priceQuotationService.CheckCreate = func(db *gorm.DB, p *models.PriceQuotation) error { return checkItemExists(db, p.ItemID) }
	priceQuotationService.ParentRef = func(db *gorm.DB, p *models.PriceQuotation) (uint, uint) { return itemRoot(db, p.ItemID) }
	priceQuotationService.GrantExpr = itemGrantExpr("price_quotations")
	priceQuotationService.BuyerExpr = rbac.BuyerViaItem("price_quotations.item_id")

	reviewInformationService := dbmodel.NewGenericService[models.ReviewInformation, *models.ReviewInformation, dto.ReviewInformationSummaryDTO](
		dbmodel.NewGormRepo[models.ReviewInformation](db, "item_id", "stage"),
		costSheetPolicy,
		func(r *models.ReviewInformation) dto.ReviewInformationSummaryDTO {
			return dto.ToReviewInformationSummaryDTO(r)
		},
	)
	reviewInformationService.OnChange = publishChanges[models.ReviewInformation, *models.ReviewInformation](
		"reviewinformation", func(r *models.ReviewInformation) any { return dto.ToReviewInformationSummaryDTO(r) },
	)
	reviewInformationService.CheckCreate = func(db *gorm.DB, r *models.ReviewInformation) error { return checkItemExists(db, r.ItemID) }
	reviewInformationService.ParentRef = func(db *gorm.DB, r *models.ReviewInformation) (uint, uint) { return itemRoot(db, r.ItemID) }
	reviewInformationService.GrantExpr = itemGrantExpr("review_informations")
	reviewInformationService.BuyerExpr = rbac.BuyerViaItem("review_informations.item_id")

	feasibilityModelService := dbmodel.NewGenericService[models.FeasibilityModel, *models.FeasibilityModel, dto.FeasibilityModelSummaryDTO](
		dbmodel.NewGormRepo[models.FeasibilityModel](db, "cost_sheet_id"),
		costSheetPolicy,
		func(f *models.FeasibilityModel) dto.FeasibilityModelSummaryDTO {
			return dto.ToFeasibilityModelSummaryDTO(f)
		},
	)
	feasibilityModelService.OnChange = publishChanges[models.FeasibilityModel, *models.FeasibilityModel](
		"feasibilitymodel", func(f *models.FeasibilityModel) any { return dto.ToFeasibilityModelSummaryDTO(f) },
	)
	feasibilityModelService.CheckCreate = func(db *gorm.DB, f *models.FeasibilityModel) error { return checkCostSheetExists(db, f.CostSheetID) }
	feasibilityModelService.ParentRef = func(db *gorm.DB, f *models.FeasibilityModel) (uint, uint) { return costSheetRoot(db, f.CostSheetID) }
	feasibilityModelService.GrantExpr = "feasibility_models.cost_sheet_id"
	feasibilityModelService.BuyerExpr = rbac.BuyerViaCostSheet("feasibility_models.cost_sheet_id")

	feasibilitySubModelService := dbmodel.NewGenericService[models.FeasibilitySubModel, *models.FeasibilitySubModel, dto.FeasibilitySubModelSummaryDTO](
		dbmodel.NewGormRepo[models.FeasibilitySubModel](db, "cost_sheet_id"),
		costSheetPolicy,
		func(f *models.FeasibilitySubModel) dto.FeasibilitySubModelSummaryDTO {
			return dto.ToFeasibilitySubModelSummaryDTO(f)
		},
	)
	feasibilitySubModelService.OnChange = publishChanges[models.FeasibilitySubModel, *models.FeasibilitySubModel](
		"feasibilitysubmodel", func(f *models.FeasibilitySubModel) any { return dto.ToFeasibilitySubModelSummaryDTO(f) },
	)
	feasibilitySubModelService.CheckCreate = func(db *gorm.DB, f *models.FeasibilitySubModel) error { return checkCostSheetExists(db, f.CostSheetID) }
	feasibilitySubModelService.ParentRef = func(db *gorm.DB, f *models.FeasibilitySubModel) (uint, uint) { return costSheetRoot(db, f.CostSheetID) }
	feasibilitySubModelService.GrantExpr = "feasibility_sub_models.cost_sheet_id"
	feasibilitySubModelService.BuyerExpr = rbac.BuyerViaCostSheet("feasibility_sub_models.cost_sheet_id")

	orderBreakService := dbmodel.NewGenericService[models.OrderBreak, *models.OrderBreak, dto.OrderBreakSummaryDTO](
		dbmodel.NewGormRepo[models.OrderBreak](db, "cost_sheet_id"),
		costSheetPolicy,
		func(o *models.OrderBreak) dto.OrderBreakSummaryDTO { return dto.ToOrderBreakSummaryDTO(o) },
	)
	orderBreakService.OnChange = publishChanges[models.OrderBreak, *models.OrderBreak](
		"orderbreak", func(o *models.OrderBreak) any { return dto.ToOrderBreakSummaryDTO(o) },
	)
	orderBreakService.CheckCreate = func(db *gorm.DB, o *models.OrderBreak) error { return checkCostSheetExists(db, o.CostSheetID) }
	orderBreakService.ParentRef = func(db *gorm.DB, o *models.OrderBreak) (uint, uint) { return costSheetRoot(db, o.CostSheetID) }
	orderBreakService.GrantExpr = "order_breaks.cost_sheet_id"
	orderBreakService.BuyerExpr = rbac.BuyerViaCostSheet("order_breaks.cost_sheet_id")

	itemSetsService := dbmodel.NewGenericService[models.ItemSets, *models.ItemSets, dto.ItemSetsSummaryDTO](
		dbmodel.NewGormRepo[models.ItemSets](db, "cost_sheet_id"),
		costSheetPolicy,
		func(i *models.ItemSets) dto.ItemSetsSummaryDTO { return dto.ToItemSetsSummaryDTO(i) },
	)
	itemSetsService.OnChange = publishChanges[models.ItemSets, *models.ItemSets](
		"itemsets", func(i *models.ItemSets) any { return dto.ToItemSetsSummaryDTO(i) },
	)
	itemSetsService.CheckCreate = func(db *gorm.DB, i *models.ItemSets) error { return checkCostSheetExists(db, i.CostSheetID) }
	itemSetsService.ParentRef = func(db *gorm.DB, i *models.ItemSets) (uint, uint) { return costSheetRoot(db, i.CostSheetID) }
	itemSetsService.GrantExpr = "item_sets.cost_sheet_id"
	itemSetsService.BuyerExpr = rbac.BuyerViaCostSheet("item_sets.cost_sheet_id")

	// OrderBook previously only published a status-only "orderbook:<id>"
	// event; this replaces that with the generic every-mutation event, same
	// as every other model here.
	orderBookService := dbmodel.NewGenericService[models.OrderBook, *models.OrderBook, dto.OrderBookSummaryDTO](
		dbmodel.NewGormRepo[models.OrderBook](db, "buyer_id", "style_num"),
		costSheetPolicy,
		func(o *models.OrderBook) dto.OrderBookSummaryDTO { return dto.ToOrderBookSummaryDTO(o) },
	)
	// Access groups: an order is its own buyer's (rbac.WithAccessGroupScope).
	orderBookService.BuyerExpr = "orderbook.buyer_id"
	orderBookService.BuyerOf = func(o *models.OrderBook) uint { return o.BuyerID }
	// ...and its factory is the one its free-text Factory names.
	orderBookService.FactoryRestrict = rbac.FactoryNameFilter("orderbook.factory")
	orderBookService.FactoryOf = func(db *gorm.DB, o *models.OrderBook) (uint, bool) {
		return rbac.FactoryIDByName(db, o.Factory)
	}
	orderBookService.OnChange = publishChanges[models.OrderBook, *models.OrderBook](
		"orderbook", func(o *models.OrderBook) any { return dto.ToOrderBookSummaryDTO(o) },
	)
	// Deleting an order deletes all of its data with it — POs (whatever
	// their status), change requests, revision logs and its cost sheet(s).
	orderBookService.AfterDelete = func(tx *gorm.DB, o *models.OrderBook) error {
		return cascadeDeleteOrderBookChildren(tx, o.ID)
	}

	poOrderBookService := dbmodel.NewGenericService[models.PoOrderBook, *models.PoOrderBook, dto.PoOrderBookSummaryDTO](
		dbmodel.NewGormRepo[models.PoOrderBook](db, "order_book_id", "buyer_id", "po_number"),
		costSheetPolicy,
		func(o *models.PoOrderBook) dto.PoOrderBookSummaryDTO { return dto.ToPoOrderBookSummaryDTO(o) },
	)
	poOrderBookService.BuyerExpr = "po_orderbook.buyer_id"
	poOrderBookService.BuyerOf = func(o *models.PoOrderBook) uint { return o.BuyerID }
	poOrderBookService.OnChange = publishChanges[models.PoOrderBook, *models.PoOrderBook](
		"poorderbook", func(o *models.PoOrderBook) any { return dto.ToPoOrderBookSummaryDTO(o) },
	)
	// A PO's quantities are the cost sheet's order qty, which every line's
	// Total Required Quantity is worked out from: recompute the sheet's
	// stored figures in the PO write's own transaction, so the Sourcing
	// pages never show a quantity the Cost Details page wouldn't (see
	// internal/costing). The order book Excel import creates its POs
	// through this service too.
	//
	// The PO approval flow (models/po_status.go) also hangs off these hooks:
	// a PO number another live PO of the same buyer holds is refused on
	// create and on edit, a PO's status decides which direct edits stand
	// (see models.CheckPoEditable), and only a Draft or Rejected PO may be
	// deleted — an approved one is cancelled through an edit request.
	poOrderBookService.CheckCreate = func(db *gorm.DB, po *models.PoOrderBook) error {
		return models.CheckDuplicatePo(db, po.BuyerID, po.PoNumber)
	}
	poOrderBookService.AfterCreate = func(tx *gorm.DB, po *models.PoOrderBook) error {
		if err := settlePoOnSave(tx, po); err != nil {
			return err
		}
		return costing.RefreshOrderBook(tx, po.OrderBookID)
	}
	poOrderBookService.AfterUpdate = func(tx *gorm.DB, before, after *models.PoOrderBook) error {
		if err := applyPoDirectEdit(tx, before, after); err != nil {
			return err
		}
		if err := settlePoOnSave(tx, after); err != nil {
			return err
		}
		if before != nil && before.OrderBookID != after.OrderBookID {
			if err := costing.RefreshOrderBook(tx, before.OrderBookID); err != nil {
				return err
			}
		}
		return costing.RefreshOrderBook(tx, after.OrderBookID)
	}
	poOrderBookService.AfterDelete = func(tx *gorm.DB, po *models.PoOrderBook) error {
		if err := checkPoDeletable(po); err != nil {
			return err
		}
		return costing.RefreshOrderBook(tx, po.OrderBookID)
	}

	orderProjectionService := dbmodel.NewGenericService[models.OrderProjection, *models.OrderProjection, dto.OrderProjectionSummaryDTO](
		dbmodel.NewGormRepo[models.OrderProjection](db, "buyer_id", "brand", "style", "product", "factory", "order_type", "order_status"),
		costSheetPolicy,
		func(o *models.OrderProjection) dto.OrderProjectionSummaryDTO {
			return dto.ToOrderProjectionSummaryDTO(o)
		},
	)
	orderProjectionService.BuyerExpr = "order_projections.buyer_id"
	orderProjectionService.BuyerOf = func(o *models.OrderProjection) uint { return o.BuyerID }
	orderProjectionService.FactoryRestrict = rbac.FactoryNameFilter("order_projections.factory")
	orderProjectionService.FactoryOf = func(db *gorm.DB, o *models.OrderProjection) (uint, bool) {
		return rbac.FactoryIDByName(db, o.Factory)
	}
	orderProjectionService.OnChange = publishChanges[models.OrderProjection, *models.OrderProjection](
		"orderprojection", func(o *models.OrderProjection) any { return dto.ToOrderProjectionSummaryDTO(o) },
	)

	// Audit log: every mutation of these models records who changed which
	// field, from what, to what (see controllers/activity_log.go and
	// internal/platform/activity). Kept as one block rather than a line
	// next to each OnChange above so the audited set is readable at a
	// glance; the resource name is the same one that model's SSE topics and
	// dbmodel.RecordRevision rows already use.
	//
	// RBAC's own Role/Permission/Group/Assignment are deliberately left
	// out, for the same reason they get no OnChange: they're admin tooling,
	// and their own grant/membership changes are already recorded by the
	// access controller.
	itemService.OnActivity = logActivity[models.Item, *models.Item](db, "item")
	piService.OnActivity = logActivity[models.PI, *models.PI](db, "pi")
	priceQuotationService.OnActivity = logActivity[models.PriceQuotation, *models.PriceQuotation](db, "pricequotation")
	reviewInformationService.OnActivity = logActivity[models.ReviewInformation, *models.ReviewInformation](db, "reviewinformation")
	feasibilityModelService.OnActivity = logActivity[models.FeasibilityModel, *models.FeasibilityModel](db, "feasibilitymodel")
	feasibilitySubModelService.OnActivity = logActivity[models.FeasibilitySubModel, *models.FeasibilitySubModel](db, "feasibilitysubmodel")
	orderBreakService.OnActivity = logActivity[models.OrderBreak, *models.OrderBreak](db, "orderbreak")
	itemSetsService.OnActivity = logActivity[models.ItemSets, *models.ItemSets](db, "itemsets")
	orderBookService.OnActivity = logActivity[models.OrderBook, *models.OrderBook](db, "orderbook")
	poOrderBookService.OnActivity = logActivity[models.PoOrderBook, *models.PoOrderBook](db, "poorderbook")
	orderProjectionService.OnActivity = logActivity[models.OrderProjection, *models.OrderProjection](db, "orderprojection")

	// A role's template selections drive its RolePermission grants; the sync
	// runs in the write's own transaction (see rbac.SyncRoleDefinition), and
	// the permission cache is refreshed once the write has committed.
	roleService := dbmodel.NewGenericService[rbac.Role, *rbac.Role, rbac.Role](
		dbmodel.NewGormRepo[rbac.Role](db, "name"),
		rbacPolicy,
		func(r *rbac.Role) rbac.Role { return *r },
	)
	roleService.AfterCreate = func(tx *gorm.DB, r *rbac.Role) error { return rbac.SyncRoleDefinition(tx, r, nil) }
	roleService.AfterUpdate = func(tx *gorm.DB, before, r *rbac.Role) error { return rbac.SyncRoleDefinition(tx, r, before) }
	roleService.AfterDelete = func(tx *gorm.DB, r *rbac.Role) error { return rbac.RemoveRoleGrants(tx, r) }
	roleService.OnChange = func(string, *rbac.Role, *rbac.Role) {
		if rbac.Cache == nil {
			return
		}
		if err := rbac.Cache.Reload(context.Background()); err == nil && rbac.Auth != nil {
			rbac.Auth.Invalidate()
		}
	}

	gc := &GenericControllers{
		Items:                NewBaseController[models.Item, *models.Item, dto.ItemSummaryDTO](itemService),
		PIs:                  NewBaseController[models.PI, *models.PI, dto.PISummaryDTO](piService),
		PriceQuotations:      NewBaseController[models.PriceQuotation, *models.PriceQuotation, dto.PriceQuotationSummaryDTO](priceQuotationService),
		ReviewInformations:   NewBaseController[models.ReviewInformation, *models.ReviewInformation, dto.ReviewInformationSummaryDTO](reviewInformationService),
		FeasibilityModels:    NewBaseController[models.FeasibilityModel, *models.FeasibilityModel, dto.FeasibilityModelSummaryDTO](feasibilityModelService),
		FeasibilitySubModels: NewBaseController[models.FeasibilitySubModel, *models.FeasibilitySubModel, dto.FeasibilitySubModelSummaryDTO](feasibilitySubModelService),
		OrderBreaks:          NewBaseController[models.OrderBreak, *models.OrderBreak, dto.OrderBreakSummaryDTO](orderBreakService),
		ItemSets:             NewBaseController[models.ItemSets, *models.ItemSets, dto.ItemSetsSummaryDTO](itemSetsService),
		OrderBooks:           NewBaseController[models.OrderBook, *models.OrderBook, dto.OrderBookSummaryDTO](orderBookService),
		PoOrderBooks:         NewBaseController[models.PoOrderBook, *models.PoOrderBook, dto.PoOrderBookSummaryDTO](poOrderBookService),
		OrderProjections:     NewBaseController[models.OrderProjection, *models.OrderProjection, dto.OrderProjectionSummaryDTO](orderProjectionService),

		Roles: NewBaseController[rbac.Role, *rbac.Role, rbac.Role](roleService),
		Permissions: NewBaseController[rbac.Permission, *rbac.Permission, rbac.Permission](
			dbmodel.NewGenericService[rbac.Permission, *rbac.Permission, rbac.Permission](
				dbmodel.NewGormRepo[rbac.Permission](db, "key"),
				rbacPolicy,
				func(p *rbac.Permission) rbac.Permission { return *p },
			)),
		PermissionTemplates: NewBaseController[rbac.RolePermissionTemplate, *rbac.RolePermissionTemplate, rbac.RolePermissionTemplate](
			dbmodel.NewGenericService[rbac.RolePermissionTemplate, *rbac.RolePermissionTemplate, rbac.RolePermissionTemplate](
				dbmodel.NewGormRepo[rbac.RolePermissionTemplate](db, "code", "section"),
				rbacPolicy,
				func(t *rbac.RolePermissionTemplate) rbac.RolePermissionTemplate { return *t },
			)),
		Groups: NewBaseController[rbac.Group, *rbac.Group, rbac.Group](
			dbmodel.NewGenericService[rbac.Group, *rbac.Group, rbac.Group](
				dbmodel.NewGormRepo[rbac.Group](db, "name"),
				rbacPolicy,
				func(g *rbac.Group) rbac.Group { return *g },
			)),
		Assignments: NewBaseController[rbac.Assignment, *rbac.Assignment, rbac.Assignment](
			dbmodel.NewGenericService[rbac.Assignment, *rbac.Assignment, rbac.Assignment](
				dbmodel.NewGormRepo[rbac.Assignment](db, "resource_type", "resource_id", "assignee_user_id"),
				rbacPolicy,
				func(a *rbac.Assignment) rbac.Assignment { return *a },
			)),
	}

	// A role or permission edit changes what the cached/authorizer views
	// derive from, so refresh both (nothing did before — the cache was only
	// ever loaded at boot).
	refreshRBAC := func() {
		if rbac.Cache != nil {
			_ = rbac.Cache.Reload(context.Background())
		}
		if rbac.Auth != nil {
			rbac.Auth.Invalidate()
		}
	}
	gc.Roles.Service.OnChange = func(string, *rbac.Role, *rbac.Role) { refreshRBAC() }
	gc.Permissions.Service.OnChange = func(string, *rbac.Permission, *rbac.Permission) { refreshRBAC() }

	// poOrderBookController (po_orderbook_controller.go) backs the named
	// GetPoOrderBookSummaries/GetPoOrderBook/CreatePoOrderBook/
	// UpdatePoOrderBook/PatchPoOrderBook/DeletePoOrderBook functions
	// routes.go wires explicitly for /po-orderbook — set here rather than
	// via registerScoped/RegisterRoutes, since PoOrderBook is deliberately
	// not one of the models looped over below.
	poOrderBookController = gc.PoOrderBooks
	// orderBookController (orderbook_controller.go) supplies the access
	// policy for GetOrderBookPendingBreakdown's scoped read.
	orderBookController = gc.OrderBooks

	return gc
}

// registerScoped wires the standard 6 routes for one generic controller.
// Every access decision (can this caller even hit this verb, and if so on
// which rows) now happens inside GenericService — see dbmodel.Allow and its
// 9 Action* grants — so the route layer only needs authz.AuthMiddleware
// (already applied to the whole protected group in routes/routes.go), not a
// separate per-verb permission middleware.
func registerScoped[T any, PT dbmodel.Model[T], DTO any](group *gin.RouterGroup, base string, bc *BaseController[T, PT, DTO]) {
	group.GET(base, bc.List)
	group.GET(base+"/:id", bc.Get)
	group.POST(base, bc.Create)
	group.PUT(base+"/:id", bc.Update)
	group.PATCH(base+"/:id", bc.Patch)
	group.DELETE(base+"/:id", bc.Delete)
}

// RegisterRoutes wires every generic controller under protected (see
// routes/routes.go — protected already has authz.AuthMiddleware applied).
func (gc *GenericControllers) RegisterRoutes(protected *gin.RouterGroup) {
	registerScoped(protected, "/items", gc.Items)
	registerScoped(protected, "/pi", gc.PIs)
	registerScoped(protected, "/price-quotations", gc.PriceQuotations)
	registerScoped(protected, "/review-information", gc.ReviewInformations)
	registerScoped(protected, "/feasibility", gc.FeasibilityModels)
	registerScoped(protected, "/feasibility-sub", gc.FeasibilitySubModels)
	registerScoped(protected, "/order-breaks", gc.OrderBreaks)
	registerScoped(protected, "/item-sets", gc.ItemSets)
	registerScoped(protected, "/orderbook", gc.OrderBooks)
	registerScoped(protected, "/order-projections", gc.OrderProjections)
	// PoOrderBook is deliberately NOT registered here — routes/routes.go
	// wires it explicitly with named handler functions instead (see
	// po_orderbook_controller.go), alongside CostSheet/Buyer.

	registerScoped(protected, "/rbac/roles", gc.Roles)
	registerScoped(protected, "/rbac/permissions", gc.Permissions)
	registerScoped(protected, "/rbac/permission-templates", gc.PermissionTemplates)
	// Groups are deliberately NOT generic CRUD: a group's path and its
	// permission ceiling must be maintained by rbac.GroupService, so they
	// have their own routes (access_controller.go).
	RegisterAccessRoutes(protected)
	registerScoped(protected, "/rbac/assignments", gc.Assignments)
}
