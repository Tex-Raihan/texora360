-- Structure only: the ou_gid backfill and the Default group's rows are not
-- reverted (rows keep pointing at a group id that no longer exists, which
-- every pre-RBAC code path ignores).
DROP TABLE IF EXISTS public.access_audit;
DROP TABLE IF EXISTS public.resource_grants;
DROP TABLE IF EXISTS public.group_members;
DROP TABLE IF EXISTS public.group_permissions;

DROP INDEX IF EXISTS public.idx_groups_path;
DROP INDEX IF EXISTS public.ux_group_parent_name;
ALTER TABLE public.groups DROP COLUMN IF EXISTS is_active;
ALTER TABLE public.groups DROP COLUMN IF EXISTS kind;
ALTER TABLE public.groups DROP COLUMN IF EXISTS path;
ALTER TABLE public.groups DROP COLUMN IF EXISTS parent_group_id;
CREATE UNIQUE INDEX IF NOT EXISTS idx_groups_name ON public.groups (name);
