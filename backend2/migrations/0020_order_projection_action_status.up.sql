-- Confirm/Cancel are terminal row actions, distinct from the order-status
-- pipeline. Both are displayed in the Dropped Orders/history table.
ALTER TABLE public.order_projections
ADD COLUMN action_status text NOT NULL DEFAULT '';

UPDATE public.order_projections
SET action_status = '28_order_projection_cancel'
WHERE is_cancelled = true;

CREATE INDEX idx_order_projections_action_status
ON public.order_projections (action_status);
