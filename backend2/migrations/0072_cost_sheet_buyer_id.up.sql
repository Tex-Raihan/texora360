-- 0072_cost_sheet_buyer_id: cost sheets keep the buyer's identifier, not
-- only its name (#1852). Costing defaults, the supplier bid documents and
-- the dashboards all follow cost sheet -> buyer.
--
-- cost_sheets.buyer_id points at buyers.id. From now on the model fills it
-- (models.CostSheet.applyBuyer; applyOrderToCostSheet for an order's
-- sheet). This fills it for existing rows:
--   1. a sheet made from an order takes the order's buyer;
--   2. any other sheet whose buyer name matches exactly one buyer (case and
--      surrounding spaces ignored) takes that buyer.
-- Other rows stay NULL: their free-text buyer matched no single buyer.
--
-- The column is added here rather than by AutoMigrate because the backfill
-- needs it. The index name is the one GORM would choose, so AutoMigrate
-- finds it and adds nothing.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.cost_sheets') IS NULL THEN
        RETURN;
    END IF;
    ALTER TABLE public.cost_sheets ADD COLUMN IF NOT EXISTS buyer_id bigint;
    CREATE INDEX IF NOT EXISTS idx_cost_sheets_buyer_id ON public.cost_sheets (buyer_id);

    IF to_regclass('public.orderbook') IS NOT NULL THEN
        UPDATE public.cost_sheets cs
        SET buyer_id = o.buyer_id
        FROM public.orderbook o
        WHERE cs.order_book_id = o.id
          AND cs.buyer_id IS NULL
          AND o.buyer_id > 0;
    END IF;

    IF to_regclass('public.buyers') IS NOT NULL THEN
        UPDATE public.cost_sheets cs
        SET buyer_id = m.id
        FROM (
            SELECT LOWER(TRIM(buyer_name)) AS name, MIN(id) AS id
            FROM public.buyers
            WHERE deleted_at IS NULL AND TRIM(COALESCE(buyer_name, '')) <> ''
            GROUP BY LOWER(TRIM(buyer_name))
            HAVING COUNT(*) = 1
        ) m
        WHERE cs.buyer_id IS NULL
          AND LOWER(TRIM(cs.buyer)) = m.name;
    END IF;
END $$;

COMMIT;
