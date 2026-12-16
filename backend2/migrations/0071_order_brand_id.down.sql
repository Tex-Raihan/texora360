-- Drops the brand ids that 0071 added. The brand names stay on every row.

BEGIN;

DROP INDEX IF EXISTS public.idx_orderbook_brand_id;
DROP INDEX IF EXISTS public.idx_order_projections_brand_id;

DO $$
BEGIN
    IF to_regclass('public.orderbook') IS NOT NULL THEN
        ALTER TABLE public.orderbook DROP COLUMN IF EXISTS brand_id;
    END IF;
    IF to_regclass('public.order_projections') IS NOT NULL THEN
        ALTER TABLE public.order_projections DROP COLUMN IF EXISTS brand_id;
    END IF;
END $$;

COMMIT;
