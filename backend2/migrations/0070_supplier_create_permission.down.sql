-- Folds supplier:create back into supplier:write, as before 0070.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.role_permissions') IS NOT NULL THEN
        DELETE FROM public.role_permissions WHERE permission_key = 'supplier:create';
    END IF;
    IF to_regclass('public.group_permissions') IS NOT NULL THEN
        DELETE FROM public.group_permissions WHERE permission_key = 'supplier:create';
    END IF;
    IF to_regclass('public.permissions') IS NOT NULL THEN
        DELETE FROM public.permissions WHERE key = 'supplier:create';
    END IF;
    IF to_regclass('public.roles') IS NOT NULL THEN
        UPDATE public.roles r
        SET permissions = (
            SELECT COALESCE(jsonb_agg(e), '[]'::jsonb)
            FROM jsonb_array_elements(r.permissions) e
            WHERE e->>'code' NOT IN ('src_create_supplier', 'src_edit_supplier', 'src_delete_supplier')
        )
        WHERE jsonb_typeof(r.permissions) = 'array';
    END IF;
    IF to_regclass('public.role_permission_templates') IS NOT NULL THEN
        DELETE FROM public.role_permission_templates
        WHERE code IN ('src_create_supplier', 'src_edit_supplier', 'src_delete_supplier');
    END IF;
END $$;

COMMIT;
