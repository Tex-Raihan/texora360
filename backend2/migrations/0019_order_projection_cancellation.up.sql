-- Cancellation is a row lifecycle action, not an order pipeline status.
ALTER TABLE public.order_projections
ADD COLUMN is_cancelled boolean NOT NULL DEFAULT false;

-- Before this separation, Cancel was represented by order_status=dropped.
-- Preserve those existing rows in the Dropped Orders page during upgrade.
UPDATE public.order_projections
SET is_cancelled = true
WHERE order_status = 'dropped';

CREATE INDEX idx_order_projections_is_cancelled
ON public.order_projections (is_cancelled);
