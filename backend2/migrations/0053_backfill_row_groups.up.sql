-- Attach rows that have no group (ou_gid NULL or 0) to one — the same
-- backfill as step 6 of 0036_group_rbac, run again for rows written since.
-- The demo seed files (seed_demo_5.sql, seed_demo_masterdata.sql, ...)
-- inserted rows with an owner but no group, and a group-scoped role (IE,
-- Audit, CEO, ...) can't see a row outside every group it belongs to: their
-- orders' Cost Details answered 403 while ADMIN, which covers every group,
-- still saw them. The owner's group when users.group_id points at a real
-- group, otherwise the Default group.
DO $$
DECLARE
    t text;
    default_gid bigint;
BEGIN
    SELECT id INTO default_gid FROM public.groups WHERE parent_group_id = 0 AND name = 'Default' LIMIT 1;
    IF default_gid IS NULL THEN
        RETURN;
    END IF;

    FOR t IN
        SELECT c.table_name
        FROM information_schema.columns c
        JOIN information_schema.tables tb
          ON tb.table_schema = c.table_schema AND tb.table_name = c.table_name AND tb.table_type = 'BASE TABLE'
        WHERE c.table_schema = 'public' AND c.column_name = 'ou_gid'
          AND c.table_name NOT IN ('groups', 'roles', 'permissions', 'assignments', 'group_members', 'resource_grants')
    LOOP
        IF EXISTS (SELECT 1 FROM information_schema.columns
                   WHERE table_schema = 'public' AND table_name = t AND column_name = 'ou_id') THEN
            EXECUTE format(
                'UPDATE public.%I x SET ou_gid = u.group_id FROM public.users u
                 WHERE x.ou_id = u.id AND u.group_id > 0
                   AND EXISTS (SELECT 1 FROM public.groups g WHERE g.id = u.group_id)
                   AND (x.ou_gid IS NULL OR x.ou_gid = 0)', t);
        END IF;
        EXECUTE format('UPDATE public.%I SET ou_gid = $1 WHERE ou_gid IS NULL OR ou_gid = 0', t) USING default_gid;
    END LOOP;
END $$;
