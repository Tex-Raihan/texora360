-- Reverses 0003_rename_product_to_cost_sheet.up.sql.

UPDATE public.role_permissions SET permission_key = 'product:delete' WHERE permission_key = 'costsheet:delete';
UPDATE public.role_permissions SET permission_key = 'product:write' WHERE permission_key = 'costsheet:write';
UPDATE public.role_permissions SET permission_key = 'product:read' WHERE permission_key = 'costsheet:read';
UPDATE public.permissions SET key = 'product:delete' WHERE key = 'costsheet:delete';
UPDATE public.permissions SET key = 'product:write' WHERE key = 'costsheet:write';
UPDATE public.permissions SET key = 'product:read' WHERE key = 'costsheet:read';

ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT fk_user_cost_sheets_user TO fk_user_products_user;
ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT fk_user_cost_sheets_cost_sheet TO fk_user_products_product;
ALTER TABLE public.user_cost_sheets RENAME CONSTRAINT user_cost_sheets_pkey TO user_products_pkey;
ALTER TABLE public.user_cost_sheets RENAME COLUMN cost_sheet_id TO product_id;
ALTER TABLE public.user_cost_sheets RENAME TO user_products;

ALTER INDEX public.ux_orderbreak_cs_po_color RENAME TO ux_orderbreak_prod_po_color;
ALTER TABLE public.order_breaks RENAME COLUMN cost_sheet_id TO product_id;

ALTER INDEX public.ux_itemsets_costsheet_item RENAME TO ux_itemsets_product_item;
ALTER TABLE public.item_sets RENAME COLUMN cost_sheet_id TO product_id;

ALTER INDEX public.idx_items_cost_sheet_id RENAME TO idx_items_product_id;
ALTER TABLE public.items RENAME COLUMN cost_sheet_id TO product_id;

ALTER INDEX public.ux_feasibilitysub_cs_day RENAME TO ux_feasibilitysub_prod_day;
ALTER TABLE public.feasibility_sub_models RENAME COLUMN cost_sheet_id TO product_id;

ALTER INDEX public.idx_feasibility_models_cost_sheet_id RENAME TO idx_feasibility_models_product_id;
ALTER TABLE public.feasibility_models RENAME COLUMN cost_sheet_id TO product_id;

ALTER INDEX public.idx_cost_sheets_ou_gid RENAME TO idx_products_ou_gid;
ALTER INDEX public.idx_cost_sheets_ou_id RENAME TO idx_products_ou_id;
ALTER INDEX public.idx_cost_sheets_status RENAME TO idx_products_status;
ALTER INDEX public.idx_cost_sheets_public_id RENAME TO idx_products_public_id;
ALTER INDEX public.idx_cost_sheets_order_no RENAME TO idx_products_order_no;
ALTER INDEX public.idx_cost_sheets_deleted_at RENAME TO idx_products_deleted_at;

ALTER TABLE public.cost_sheets RENAME CONSTRAINT cost_sheets_pkey TO products_pkey;
ALTER SEQUENCE public.cost_sheets_id_seq RENAME TO products_id_seq;
ALTER TABLE public.cost_sheets RENAME TO products;
