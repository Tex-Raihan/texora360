-- 0007_add_buyer_material_freetext_fields: the buyer form's Materials List
-- grid (add_buyer_page.dart) collects free-text material/supplier identity
-- (department, item category, sub-category, item name, nominated supplier)
-- rather than picking rows from the catalog Material/Supplier tables that
-- buyer_materials.material_id/nominated_supplier_id point at. Those two FK
-- columns stay for when the form gets real catalog pickers; until then a
-- row is saved with material_id = 0 and its identity in these free-text
-- columns instead (see models.BuyerMaterial in models/buyer.go).

ALTER TABLE public.buyer_materials
    ADD COLUMN material_name text,
    ADD COLUMN department text,
    ADD COLUMN item_category text,
    ADD COLUMN sub_category text,
    ADD COLUMN supplier_name text;
