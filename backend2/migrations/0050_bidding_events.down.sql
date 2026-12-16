DROP TABLE IF EXISTS public.bidding_event_items;
DROP TABLE IF EXISTS public.bidding_events;
DROP INDEX IF EXISTS public.ux_item_groups_open_match;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_match_supplier
    ON public.item_groups (category, item_name_key, supplier_key) WHERE deleted_at IS NULL;
DROP INDEX IF EXISTS public.idx_item_groups_status;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS status;
