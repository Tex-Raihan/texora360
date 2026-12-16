-- 0071_order_brand_id: orders keep the buyer brand's identifier, not only
-- its name (Buyer Profile spec §1, Brand -> Order Book).
--
-- orderbook.brand_id and order_projections.brand_id point at
-- buyer_brands.id. Buyer grid rows now keep their id when a buyer is saved
-- (models.BuyerGrid.Replace), so the link survives edits to the buyer and
-- renames of the brand. From now on the model hooks fill brand_id
-- (models.resolveBrand, OrderProjection.fillBrandID); this fills it for
-- existing rows whose brand name matches one of their buyer's brands
-- (case and surrounding spaces ignored, lowest id on a tie). Other rows
-- stay NULL.
--
-- The columns are added here rather than by AutoMigrate because the
-- backfill needs them. The index names are the ones GORM would choose, so
-- AutoMigrate finds them and adds nothing.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.orderbook') IS NOT NULL THEN
        ALTER TABLE public.orderbook ADD COLUMN IF NOT EXISTS brand_id bigint;
        CREATE INDEX IF NOT EXISTS idx_orderbook_brand_id ON public.orderbook (brand_id);
    END IF;
    IF to_regclass('public.order_projections') IS NOT NULL THEN
        ALTER TABLE public.order_projections ADD COLUMN IF NOT EXISTS brand_id bigint;
        CREATE INDEX IF NOT EXISTS idx_order_projections_brand_id ON public.order_projections (brand_id);
    END IF;

    IF to_regclass('public.buyer_brands') IS NULL THEN
        RETURN;
    END IF;
    IF to_regclass('public.orderbook') IS NOT NULL THEN
        UPDATE public.orderbook o
        SET brand_id = (
            SELECT MIN(bb.id) FROM public.buyer_brands bb
            WHERE bb.buyer_id = o.buyer_id
              AND bb.deleted_at IS NULL
              AND LOWER(TRIM(bb.brand_name)) = LOWER(TRIM(o.brand))
        )
        WHERE o.brand_id IS NULL AND TRIM(COALESCE(o.brand, '')) <> '';
    END IF;
    IF to_regclass('public.order_projections') IS NOT NULL THEN
        UPDATE public.order_projections p
        SET brand_id = (
            SELECT MIN(bb.id) FROM public.buyer_brands bb
            WHERE bb.buyer_id = p.buyer_id
              AND bb.deleted_at IS NULL
              AND LOWER(TRIM(bb.brand_name)) = LOWER(TRIM(p.brand))
        )
        WHERE p.brand_id IS NULL AND TRIM(COALESCE(p.brand, '')) <> '';
    END IF;
END $$;

COMMIT;
