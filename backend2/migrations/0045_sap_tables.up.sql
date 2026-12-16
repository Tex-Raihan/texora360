-- 0045_sap_tables: the SAP team's data (models/sap.go), brought over from
-- the old backend's texora_accsap app: the Bill of Materials and Material
-- Master imported from SAP's Excel exports, and the material requests the
-- SAP team approves into the Material Master.

CREATE TABLE IF NOT EXISTS public.sap_bom (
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
    fg_sfg_material varchar(100),
    plant varchar(50),
    bom_usage varchar(50),
    valid_from varchar(50),
    component varchar(100),
    consumption_qty numeric,
    wastage_percent numeric
);

CREATE INDEX IF NOT EXISTS idx_sap_bom_ou_id ON public.sap_bom (ou_id);
CREATE INDEX IF NOT EXISTS idx_sap_bom_ou_gid ON public.sap_bom (ou_gid);
CREATE INDEX IF NOT EXISTS idx_sap_bom_deleted_at ON public.sap_bom (deleted_at);
CREATE INDEX IF NOT EXISTS idx_sap_bom_fg_sfg_material ON public.sap_bom (fg_sfg_material);
CREATE INDEX IF NOT EXISTS idx_sap_bom_component ON public.sap_bom (component);

CREATE TABLE IF NOT EXISTS public.sap_material_master (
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
    plant varchar(50),
    purchasing_group varchar(50),
    mrp_type varchar(50),
    material_group varchar(100),
    material varchar(100),
    material_description varchar(255),
    price numeric,
    material_type varchar(50),
    valuation_class varchar(50),
    price_control varchar(50),
    price_unit varchar(50),
    base_unit_of_measure varchar(50),
    currency varchar(10),
    valuation_type varchar(50),
    abc_indicator varchar(10),
    sap_created_by varchar(100),
    last_change varchar(50)
);

CREATE INDEX IF NOT EXISTS idx_sap_material_master_ou_id ON public.sap_material_master (ou_id);
CREATE INDEX IF NOT EXISTS idx_sap_material_master_ou_gid ON public.sap_material_master (ou_gid);
CREATE INDEX IF NOT EXISTS idx_sap_material_master_deleted_at ON public.sap_material_master (deleted_at);
CREATE INDEX IF NOT EXISTS idx_sap_material_master_material ON public.sap_material_master (material);

CREATE TABLE IF NOT EXISTS public.material_requests (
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
    material varchar(100),
    material_description text,
    quantity bigint,
    requested_by varchar(150),
    request_date varchar(20),
    status varchar(40) DEFAULT '40_matreq_pending',
    decision_note text,
    decided_by_name varchar(150),
    decided_at timestamp with time zone,
    sap_material_id bigint
);

CREATE INDEX IF NOT EXISTS idx_material_requests_ou_id ON public.material_requests (ou_id);
CREATE INDEX IF NOT EXISTS idx_material_requests_ou_gid ON public.material_requests (ou_gid);
CREATE INDEX IF NOT EXISTS idx_material_requests_deleted_at ON public.material_requests (deleted_at);
CREATE INDEX IF NOT EXISTS idx_material_requests_material ON public.material_requests (material);
CREATE INDEX IF NOT EXISTS idx_material_requests_status ON public.material_requests (status);
CREATE INDEX IF NOT EXISTS idx_material_requests_sap_material_id ON public.material_requests (sap_material_id);
