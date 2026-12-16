-- Switch on the cost sheet flow's page codes for the roles that walk it:
-- the merchant opens the list, saves drafts and submits; IE, Audit and CEO
-- open the list to reach their review queue. rbac.roleTemplateDefaults only
-- adds a code a role doesn't list yet, and these roles already list them
-- as false, so it takes this one-time update. A role never configured
-- (permissions IS NULL) is left to rbac.BackfillRoleDefinitions.

UPDATE public.roles r
SET permissions = (
    SELECT jsonb_agg(
        CASE WHEN e.value->>'code' = ANY (w.codes)
             THEN jsonb_set(e.value, '{value}', 'true'::jsonb)
             ELSE e.value
        END ORDER BY e.ord)
    FROM jsonb_array_elements(r.permissions) WITH ORDINALITY AS e(value, ord)
)
FROM (VALUES
    ('Merchandiser', ARRAY['cs_view_list', 'cs_save_draft', 'cs_submit']),
    ('IE',           ARRAY['cs_view_list']),
    ('Audit',        ARRAY['cs_view_list']),
    ('CEO',          ARRAY['cs_view_list'])
) AS w(name, codes)
WHERE r.name = w.name
  AND r.permissions IS NOT NULL
  AND jsonb_array_length(r.permissions) > 0;
