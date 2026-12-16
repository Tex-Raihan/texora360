-- Renames the Product model to CostSheet (models/cost_sheet.go), and every
-- place that name leaked into the schema: the table itself, every child
-- table's product_id FK column, the user_products join table, related
-- indexes/constraints, and the seeded RBAC permission keys
-- (product:read/write/delete -> costsheet:read/write/delete). Pure renames
-- — no data is added, dropped, or reshaped, so this is safe to run against
-- a database that already has rows in these tables.

ALTER TABLE public.products RENAME TO cost_sheets;
ALTER SEQUENCE public.products_id_seq RENAME TO cost_sheets_id_seq;
ALTER TABLE public.cost_sheets RENAME CONSTRAINT products_pkey TO cost_sheets_pkey;

ALTER INDEX public.idx_products_deleted_at RENAME TO idx_cost_sheets_deleted_at;
ALTER INDEX public.idx_products_order_no RENAME TO idx_cost_sheets_order_no;
ALTER INDEX public.idx_products_public_id RENAME TO idx_cost_sheets_public_id;
ALTER INDEX public.idx_products_status RENAME TO idx_cost_sheets_status;
ALTER INDEX public.idx_products_ou_id RENAME TO idx_cost_sheets_ou_id;
ALTER INDEX public.idx_products_ou_gid RENAME TO idx_cost_sheets_ou_gid;

-- product_id -> cost_sheet_id on every child table, plus renaming the
-- indexes/constraints whose names embedded the old column name.
ALTER TABLE public.feasibility_models RENAME COLUMN product_id TO cost_sheet_id;
ALTER INDEX public.idx_feasibility_models_product_id RENAME TO idx_feasibility_models_cost_sheet_id;

ALTER TABLE public.feasibility_sub_models RENAME COLUMN product_id TO cost_sheet_id;
ALTER INDEX public.ux_feasibilitysub_prod_day RENAME TO ux_feasibilitysub_cs_day;

ALTER TABLE public.items RENAME COLUMN product_id TO cost_sheet_id;
ALTER INDEX public.idx_items_product_id RENAME TO idx_items_cost_sheet_id;

ALTER TABLE public.item_sets RENAME COLUMN product_id TO cost_sheet_id;
ALTER INDEX public.ux_itemsets_product_item RENAME TO ux_itemsets_costsheet_item;

ALTER TABLE public.order_breaks RENAME COLUMN product_id TO cost_sheet_id;
ALTER INDEX public.ux_orderbreak_prod_po_color RENAME TO ux_orderbreak_cs_po_color;

-- user_products -> user_cost_sheets (models.User.AssignedCostSheets'
-- many2many join table).
ALTER TABLE public.user_products RENAME TO user_cost_sheets;
ALTER TABLE public.user_cost_sheets RENAME COLUMN product_id TO cost_sheet_id;
ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT user_products_pkey TO user_cost_sheets_pkey;
ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT fk_user_products_product TO fk_user_cost_sheets_cost_sheet;
ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT fk_user_products_user TO fk_user_cost_sheets_user;

-- Existing seeded RBAC data (internal/rbac/seed.go) — Seed() only ever
-- INSERTs, so the old-keyed rows need an explicit rename here or they'd be
-- orphaned duplicates once Seed() next runs with the new key constants.
UPDATE public.permissions SET key = 'costsheet:read' WHERE key = 'product:read';
UPDATE public.permissions SET key = 'costsheet:write' WHERE key = 'product:write';
UPDATE public.permissions SET key = 'costsheet:delete' WHERE key = 'product:delete';
UPDATE public.role_permissions SET permission_key = 'costsheet:read' WHERE permission_key = 'product:read';
UPDATE public.role_permissions SET permission_key = 'costsheet:write' WHERE permission_key = 'product:write';
UPDATE public.role_permissions SET permission_key = 'costsheet:delete' WHERE permission_key = 'product:delete';
