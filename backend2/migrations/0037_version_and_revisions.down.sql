DROP TABLE IF EXISTS public.record_revisions;

-- Only the RBAC tables gained their version column in 0037; BaseModel tables
-- had one already and keep it.
ALTER TABLE public.groups DROP COLUMN IF EXISTS version;
ALTER TABLE public.roles DROP COLUMN IF EXISTS version;
ALTER TABLE public.permissions DROP COLUMN IF EXISTS version;
ALTER TABLE public.assignments DROP COLUMN IF EXISTS version;
ALTER TABLE public.group_members DROP COLUMN IF EXISTS version;
ALTER TABLE public.resource_grants DROP COLUMN IF EXISTS version;
