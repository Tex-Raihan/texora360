ALTER TABLE public.buyer_materials
    DROP COLUMN IF EXISTS material_name,
    DROP COLUMN IF EXISTS department,
    DROP COLUMN IF EXISTS item_category,
    DROP COLUMN IF EXISTS sub_category,
    DROP COLUMN IF EXISTS supplier_name;
