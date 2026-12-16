-- Undoes 0074: groups match on category, item name and supplier key again.
-- Restoring the old unique index fails if two open groups of one item now
-- differ only by buyer or kind; merge or close those first.

BEGIN;

DROP INDEX IF EXISTS public.ux_item_groups_open_key;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_open_match
    ON public.item_groups (category, item_name_key, supplier_key)
    WHERE deleted_at IS NULL AND status = '6100_group_open';

ALTER TABLE public.item_groups DROP COLUMN IF EXISTS buyer_name;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS buyer_id;
ALTER TABLE public.item_groups DROP COLUMN IF EXISTS kind;

COMMIT;
