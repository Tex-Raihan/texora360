DROP TABLE IF EXISTS public.assignments CASCADE;
DROP TABLE IF EXISTS public.groups CASCADE;
DROP TABLE IF EXISTS public.role_permissions CASCADE;
DROP TABLE IF EXISTS public.permissions CASCADE;
DROP TABLE IF EXISTS public.roles CASCADE;

ALTER TABLE public.users DROP COLUMN IF EXISTS group_id;

DO $$
DECLARE
    t text;
BEGIN
    FOREACH t IN ARRAY ARRAY[
        'feasibility_models', 'feasibility_sub_models', 'item_sets', 'items',
        'order_breaks', 'pi', 'price_quotations', 'products',
        'review_informations', 'users'
    ]
    LOOP
        EXECUTE format('DROP INDEX IF EXISTS idx_%I_ou_id', t);
        EXECUTE format('DROP INDEX IF EXISTS idx_%I_ou_gid', t);
        EXECUTE format('ALTER TABLE public.%I DROP COLUMN IF EXISTS ou_id', t);
        EXECUTE format('ALTER TABLE public.%I DROP COLUMN IF EXISTS ou_name', t);
        EXECUTE format('ALTER TABLE public.%I DROP COLUMN IF EXISTS ou_gid', t);
    END LOOP;
END $$;
