-- Drops the buyer ids that 0073 added. The buyer names stay on every row.

BEGIN;

DROP INDEX IF EXISTS public.idx_feasibility_models_buyer_id;

DO $$
BEGIN
    IF to_regclass('public.feasibility_models') IS NOT NULL THEN
        ALTER TABLE public.feasibility_models DROP COLUMN IF EXISTS buyer_id;
    END IF;
END $$;

COMMIT;
