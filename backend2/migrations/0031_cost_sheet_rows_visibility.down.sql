DROP INDEX IF EXISTS public.ux_itemsets_costsheet_item;
CREATE UNIQUE INDEX ux_itemsets_costsheet_item
    ON public.item_sets USING btree (cost_sheet_id, item_name);

ALTER TABLE public.items ALTER COLUMN visibility DROP DEFAULT;
ALTER TABLE public.item_sets ALTER COLUMN visibility DROP DEFAULT;
