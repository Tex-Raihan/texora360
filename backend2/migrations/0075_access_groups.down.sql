-- Undoes 0075: drops access groups. Every partial user becomes head again.

BEGIN;

DROP TABLE IF EXISTS public.access_group_members;
DROP TABLE IF EXISTS public.access_group_factories;
DROP TABLE IF EXISTS public.access_group_buyers;
DROP TABLE IF EXISTS public.access_groups;

COMMIT;
