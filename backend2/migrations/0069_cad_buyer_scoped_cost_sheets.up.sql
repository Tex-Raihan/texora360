-- 0069_cad_buyer_scoped_cost_sheets: CAD users stop seeing every cost
-- sheet. From now on a CAD user sees and works on the sheets of the buyers
-- Head of CAD assigned them (internal/rbac/cad_buyer.go), plus their own.
--
-- CAD used to be a full-access role, so it holds every cost sheet action.
-- This takes away the "any row" tier — view.all, patch.all, update.any,
-- delete.any, share.any — and switches the matching Role Permission ticks
-- off. internal/rbac/seed.go no longer grants them to CAD on boot, so an
-- admin who ticks one back on the Role Permission page keeps it.
--
-- Some of these tables are created by AutoMigrate rather than a numbered
-- migration, so each one is checked first.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.role_permissions') IS NOT NULL THEN
        DELETE FROM public.role_permissions
        WHERE role_name = 'CAD'
          AND permission_key IN ('costsheet:view.all', 'costsheet:patch.all', 'costsheet:update.any',
                                 'costsheet:delete.any', 'costsheet:share.any');
    END IF;
    IF to_regclass('public.roles') IS NOT NULL THEN
        UPDATE public.roles r
        SET permissions = (
            SELECT COALESCE(jsonb_agg(
                       CASE WHEN e->>'code' IN ('cs_view_all', 'cs_patch_all', 'cs_update_any', 'cs_delete_any', 'cs_share_any')
                            THEN jsonb_set(e, '{value}', 'false'::jsonb)
                            ELSE e END
                       ORDER BY ord), '[]'::jsonb)
            FROM jsonb_array_elements(r.permissions) WITH ORDINALITY AS t(e, ord)
        )
        WHERE r.name = 'CAD' AND jsonb_typeof(r.permissions) = 'array';
    END IF;
END $$;

COMMIT;
