DROP INDEX IF EXISTS public.idx_item_sets_usn;

ALTER TABLE public.item_sets
    DROP COLUMN IF EXISTS usn;
