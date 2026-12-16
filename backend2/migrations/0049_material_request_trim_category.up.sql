-- 0049_material_request_trim_category: material requests can also ask for
-- a new Trims Material Master row (models.MaterialRequestKindTrimCategory),
-- sent from the Cost Details page's Add Stitching Trim. Approving one adds
-- it to material_master_list. Existing requests are SAP Material Master
-- ones (kind 'sap_material').

ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS kind varchar(20) DEFAULT 'sap_material' NOT NULL;
ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS section varchar(20);
ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS category varchar(150);
ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS type varchar(255);
ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS construction varchar(255);
ALTER TABLE public.material_requests ADD COLUMN IF NOT EXISTS master_list_id bigint;

CREATE INDEX IF NOT EXISTS idx_material_requests_kind ON public.material_requests (kind);
CREATE INDEX IF NOT EXISTS idx_material_requests_master_list_id ON public.material_requests (master_list_id);
