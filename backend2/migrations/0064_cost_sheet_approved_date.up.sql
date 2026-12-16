-- 0064_cost_sheet_approved_date: CEO-approved cost sheets get the day they
-- were approved in cost_sheets.approved_date (#1452). Nothing wrote that
-- column before; from now on the CEO's approval stamps it
-- (models.StampCeoApproval). The USN Pool's Due Day counts the days since it
-- (sourcing.DueSince): a USN enters the pool when its cost sheet is approved.
--
-- The date is taken from the activity log entry that moved the sheet to
-- 400_cs_ceo_approved; a sheet with no such entry falls back to the day it
-- was last updated. The activities table is created by AutoMigrate after the
-- migrations run, so on a brand-new database (no sheets yet) it is skipped.

DO $$
BEGIN
    IF to_regclass('public.activities') IS NOT NULL THEN
        UPDATE public.cost_sheets cs
        SET approved_date = to_char(a.approved_at, 'YYYY-MM-DD')
        FROM (
            SELECT entity_id, MIN(created_at) AS approved_at
            FROM public.activities
            WHERE entity_type = 'costsheet'
              AND changes @> '[{"path": "status", "newValue": "400_cs_ceo_approved"}]'::jsonb
            GROUP BY entity_id
        ) a
        WHERE a.entity_id = cs.id
          AND cs.status = '400_cs_ceo_approved'
          AND COALESCE(TRIM(cs.approved_date), '') = '';
    END IF;
END $$;

UPDATE public.cost_sheets
SET approved_date = to_char(COALESCE(updated_at, created_at, now()), 'YYYY-MM-DD')
WHERE status = '400_cs_ceo_approved'
  AND COALESCE(TRIM(approved_date), '') = '';
