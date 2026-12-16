DROP INDEX IF EXISTS public.idx_material_requests_master_list_id;
DROP INDEX IF EXISTS public.idx_material_requests_kind;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS master_list_id;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS construction;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS type;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS category;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS section;
ALTER TABLE public.material_requests DROP COLUMN IF EXISTS kind;
