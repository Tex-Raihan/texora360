-- 0048_material_master_list: the Trims Material Master
-- (models/material_master_list.go) — which Type and Construction / Count
-- each trim Category comes in, suggested by the Cost Details page's Add
-- Stitching Trim popup. The rows are inserted by hand from
-- backend2/sql/material_master_list_seed.sql.

CREATE TABLE IF NOT EXISTS public.material_master_list (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1 NOT NULL,
    change_reason text,
    material_code varchar(40),
    section varchar(20) NOT NULL,
    group_name varchar(150),
    category varchar(150) NOT NULL,
    type varchar(255),
    construction varchar(255),
    uom varchar(20),
    merged_codes text
);

CREATE INDEX IF NOT EXISTS idx_material_master_list_ou_id ON public.material_master_list (ou_id);
CREATE INDEX IF NOT EXISTS idx_material_master_list_ou_gid ON public.material_master_list (ou_gid);
CREATE INDEX IF NOT EXISTS idx_material_master_list_deleted_at ON public.material_master_list (deleted_at);
CREATE INDEX IF NOT EXISTS idx_material_master_list_material_code ON public.material_master_list (material_code);
CREATE INDEX IF NOT EXISTS idx_material_master_list_section_category
    ON public.material_master_list (section, category);
