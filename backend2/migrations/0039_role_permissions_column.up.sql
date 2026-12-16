-- What a role may do: [{"code": "<template code>", "value": true|false}, ...],
-- one entry per role_permission_templates row. See rbac.Role.Permissions.
-- NULL = never configured.

ALTER TABLE public.roles ADD COLUMN IF NOT EXISTS permissions jsonb;
