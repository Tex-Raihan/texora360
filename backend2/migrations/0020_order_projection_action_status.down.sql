DROP INDEX IF EXISTS public.idx_order_projections_action_status;

ALTER TABLE public.order_projections
DROP COLUMN IF EXISTS action_status;
