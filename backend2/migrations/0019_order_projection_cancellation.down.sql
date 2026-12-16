DROP INDEX IF EXISTS public.idx_order_projections_is_cancelled;

ALTER TABLE public.order_projections
DROP COLUMN IF EXISTS is_cancelled;
