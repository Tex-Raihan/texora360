-- Gives CAD back every cost sheet ("any row" tier), as before 0069.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.role_permissions') IS NOT NULL THEN
        INSERT INTO public.role_permissions (role_name, permission_key)
        SELECT 'CAD', k
        FROM unnest(ARRAY['costsheet:view.all', 'costsheet:patch.all', 'costsheet:update.any',
                          'costsheet:delete.any', 'costsheet:share.any']) AS k
        ON CONFLICT DO NOTHING;
    END IF;
    IF to_regclass('public.roles') IS NOT NULL THEN
        UPDATE public.roles r
        SET permissions = (
            SELECT COALESCE(jsonb_agg(
                       CASE WHEN e->>'code' IN ('cs_view_all', 'cs_patch_all', 'cs_update_any', 'cs_delete_any', 'cs_share_any')
                            THEN jsonb_set(e, '{value}', 'true'::jsonb)
                            ELSE e END
                       ORDER BY ord), '[]'::jsonb)
            FROM jsonb_array_elements(r.permissions) WITH ORDINALITY AS t(e, ord)
        )
        WHERE r.name = 'CAD' AND jsonb_typeof(r.permissions) = 'array';
    END IF;
END $$;

COMMIT;
