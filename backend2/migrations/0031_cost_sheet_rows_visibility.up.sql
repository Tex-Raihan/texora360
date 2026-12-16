-- 0031_cost_sheet_rows_visibility: cost sheet rows are "deleted" by
-- setting visibility false instead of removing them (see
-- controllers/cost_sheet_order_controller.go).
--
-- BaseModel.Visibility's `default:"true"` was never a GORM tag, so rows
-- were stored with visibility false/NULL until now; every live row is
-- marked visible here, and new rows default to visible.
UPDATE public.item_sets SET visibility = true WHERE deleted_at IS NULL;
UPDATE public.items SET visibility = true WHERE deleted_at IS NULL;

ALTER TABLE public.item_sets ALTER COLUMN visibility SET DEFAULT true;
ALTER TABLE public.items ALTER COLUMN visibility SET DEFAULT true;

-- A hidden breakdown row must not block re-adding its item name.
DROP INDEX IF EXISTS public.ux_itemsets_costsheet_item;
CREATE UNIQUE INDEX ux_itemsets_costsheet_item
    ON public.item_sets USING btree (cost_sheet_id, item_name)
    WHERE visibility = true;
