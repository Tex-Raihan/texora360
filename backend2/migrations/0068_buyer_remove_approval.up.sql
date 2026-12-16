-- 0068_buyer_remove_approval: buyers no longer go through approval. A
-- merchant or admin activates a buyer once its minimum setup is complete
-- (models/buyer_status.go, models.BuyerSetup).
--
--   * Statuses go back to the codes the app already used, plus Inactive:
--       10_buyer_draft (Draft), 11_buyer_add (Active), 12_buyer_inactive.
--     0067's 13_buyer_active -> 11_buyer_add, 14_buyer_inactive ->
--     12_buyer_inactive, and a buyer still 12_buyer_pending_approval goes
--     back to Draft (its submitter activates it).
--   * The approval columns 0067 added are dropped: submitted_by_*,
--     approved_by_*, pending_owner_*, return_reason, returned_by_name,
--     returned_at. inactive_reason / deactivated_by_name / deactivated_at
--     stay.
--   * The buyer:approve permission and its "by_approve" template are
--     removed from every role, group, user override and the catalog
--     (internal/rbac/seed.go no longer seeds them).
--
-- Pending buyers become Draft first, so the 12 code is free for Inactive.

BEGIN;

UPDATE public.buyers SET status = '10_buyer_draft' WHERE status = '12_buyer_pending_approval';
UPDATE public.buyers SET status = '11_buyer_add' WHERE status = '13_buyer_active';
UPDATE public.buyers SET status = '12_buyer_inactive' WHERE status = '14_buyer_inactive';
ALTER TABLE public.buyers ALTER COLUMN status SET DEFAULT '10_buyer_draft';

ALTER TABLE public.buyers
    DROP COLUMN IF EXISTS submitted_by_id,
    DROP COLUMN IF EXISTS submitted_by_name,
    DROP COLUMN IF EXISTS submitted_at,
    DROP COLUMN IF EXISTS approved_by_id,
    DROP COLUMN IF EXISTS approved_by_name,
    DROP COLUMN IF EXISTS approved_at,
    DROP COLUMN IF EXISTS pending_owner_id,
    DROP COLUMN IF EXISTS pending_owner_name,
    DROP COLUMN IF EXISTS pending_owner_role,
    DROP COLUMN IF EXISTS return_reason,
    DROP COLUMN IF EXISTS returned_by_name,
    DROP COLUMN IF EXISTS returned_at;

-- RBAC leftovers. Some of these tables are created by AutoMigrate rather
-- than a numbered migration, so each one is checked first.
DO $$
BEGIN
    IF to_regclass('public.role_permissions') IS NOT NULL THEN
        DELETE FROM public.role_permissions WHERE permission_key = 'buyer:approve';
    END IF;
    IF to_regclass('public.group_permissions') IS NOT NULL THEN
        DELETE FROM public.group_permissions WHERE permission_key = 'buyer:approve';
    END IF;
    IF to_regclass('public.permissions') IS NOT NULL THEN
        DELETE FROM public.permissions WHERE key = 'buyer:approve';
    END IF;
    IF to_regclass('public.user_permission_overrides') IS NOT NULL THEN
        DELETE FROM public.user_permission_overrides WHERE code = 'by_approve';
    END IF;
    IF to_regclass('public.role_permission_templates') IS NOT NULL THEN
        DELETE FROM public.role_permission_templates WHERE code = 'by_approve';
    END IF;
    -- A role's stored selections are the whole catalog; drop the retired
    -- code so saving the role from the Role Permission page doesn't send
    -- an unknown permission back.
    IF to_regclass('public.roles') IS NOT NULL THEN
        UPDATE public.roles r
        SET permissions = (
            SELECT COALESCE(jsonb_agg(e), '[]'::jsonb)
            FROM jsonb_array_elements(r.permissions) e
            WHERE e->>'code' IS DISTINCT FROM 'by_approve'
        )
        WHERE jsonb_typeof(r.permissions) = 'array'
          AND EXISTS (SELECT 1 FROM jsonb_array_elements(r.permissions) e WHERE e->>'code' = 'by_approve');
    END IF;
END $$;

COMMIT;
