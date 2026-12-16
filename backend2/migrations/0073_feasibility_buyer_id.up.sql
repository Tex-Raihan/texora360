-- 0073_feasibility_buyer_id: a feasibility keeps its buyer's identifier,
-- not only its name (#1852), like its cost sheet (0072).
--
-- feasibility_models.buyer_id points at buyers.id. From now on the model
-- fills it from the feasibility's cost sheet (FeasibilityModel.applyBuyer),
-- and a cost sheet moving to another buyer moves its feasibility too. This
-- fills it for existing rows from their cost sheet, and takes the sheet's
-- buyer name with it. Rows whose sheet has no buyer id stay NULL.
--
-- The column is added here rather than by AutoMigrate because the backfill
-- needs it. The index name is the one GORM would choose, so AutoMigrate
-- finds it and adds nothing.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.feasibility_models') IS NULL THEN
        RETURN;
    END IF;
    ALTER TABLE public.feasibility_models ADD COLUMN IF NOT EXISTS buyer_id bigint;
    CREATE INDEX IF NOT EXISTS idx_feasibility_models_buyer_id ON public.feasibility_models (buyer_id);

    IF to_regclass('public.cost_sheets') IS NOT NULL THEN
        UPDATE public.feasibility_models f
        SET buyer_id = cs.buyer_id, buyer = cs.buyer
        FROM public.cost_sheets cs
        WHERE f.cost_sheet_id = cs.id
          AND f.buyer_id IS NULL
          AND cs.buyer_id IS NOT NULL;
    END IF;
END $$;

COMMIT;
