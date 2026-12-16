-- 0070_supplier_create_permission: adding a supplier gets its own permission,
-- supplier:create ("Can add a supplier?" on the Role Permission page), apart
-- from supplier:write ("Can edit a supplier?"). Everyone who could add a
-- supplier until now did it with supplier:write, so every role and group
-- ceiling holding supplier:write is given supplier:create too — nobody
-- loses Add Supplier with this change.
--
-- Some of these tables are created by AutoMigrate rather than a numbered
-- migration, so each one is checked first.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.role_permissions') IS NOT NULL THEN
        INSERT INTO public.role_permissions (role_name, permission_key)
        SELECT role_name, 'supplier:create' FROM public.role_permissions
        WHERE permission_key = 'supplier:write'
        ON CONFLICT DO NOTHING;
    END IF;
    IF to_regclass('public.group_permissions') IS NOT NULL THEN
        INSERT INTO public.group_permissions (group_id, permission_key)
        SELECT group_id, 'supplier:create' FROM public.group_permissions
        WHERE permission_key = 'supplier:write'
        ON CONFLICT DO NOTHING;
    END IF;
END $$;

COMMIT;
