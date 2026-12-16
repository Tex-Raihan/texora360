DROP INDEX IF EXISTS public.ux_item_groups_match_supplier;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_match
    ON public.item_groups (category, item_name_key) WHERE deleted_at IS NULL;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS supplier_key;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS supplier_name;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS nominated;
