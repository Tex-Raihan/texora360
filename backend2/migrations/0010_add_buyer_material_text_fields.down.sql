ALTER TABLE public.buyer_materials
    DROP COLUMN IF EXISTS nominated_supplier_name,
    DROP COLUMN IF EXISTS test_requirement_name,
    DROP COLUMN IF EXISTS certificate_name,
    DROP COLUMN IF EXISTS item_name,
    DROP COLUMN IF EXISTS sub_category,
    DROP COLUMN IF EXISTS item_category,
    DROP COLUMN IF EXISTS department;
