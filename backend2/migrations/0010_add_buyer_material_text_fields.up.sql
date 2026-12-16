ALTER TABLE public.buyer_materials
    ADD COLUMN IF NOT EXISTS department text,
    ADD COLUMN IF NOT EXISTS item_category text,
    ADD COLUMN IF NOT EXISTS sub_category text,
    ADD COLUMN IF NOT EXISTS item_name text,
    ADD COLUMN IF NOT EXISTS certificate_name text,
    ADD COLUMN IF NOT EXISTS test_requirement_name text,
    ADD COLUMN IF NOT EXISTS nominated_supplier_name text;
