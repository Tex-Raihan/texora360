-- Drops the buyer ids that 0072 added. The buyer names stay on every row.

BEGIN;

DROP INDEX IF EXISTS public.idx_cost_sheets_buyer_id;

DO $$
BEGIN
    IF to_regclass('public.cost_sheets') IS NOT NULL THEN
        ALTER TABLE public.cost_sheets DROP COLUMN IF EXISTS buyer_id;
    END IF;
END $$;

COMMIT;
