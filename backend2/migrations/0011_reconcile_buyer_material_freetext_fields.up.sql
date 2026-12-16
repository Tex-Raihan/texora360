-- Some databases recorded version 7 while the repository contained multiple
-- migrations with that version. Ensure every free-text field used by
-- models.BuyerMaterial exists regardless of which former version-7 migration
-- was applied.
ALTER TABLE public.buyer_materials
    ADD COLUMN IF NOT EXISTS material_name text,
    ADD COLUMN IF NOT EXISTS department text,
    ADD COLUMN IF NOT EXISTS item_category text,
    ADD COLUMN IF NOT EXISTS sub_category text,
    ADD COLUMN IF NOT EXISTS supplier_name text;
