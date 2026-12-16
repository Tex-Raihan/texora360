-- 0041_create_supplier_tables: backs models.Supplier and its three child
-- grids (models/supplier.go), the data behind the frontend's Add Supplier
-- page (lib/pages/dev/supplier_list/add_supplier_page.dart). Payment, Bank
-- and Documents are embedded columns (pay_/bank_/doc_ prefixes) on
-- suppliers itself; Business Configuration, Certification and Nomination
-- Configuration are their own tables keyed by supplier_id.

CREATE TABLE public.suppliers (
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
    supplier_name text,
    email text,
    phone_country_code text,
    phone_number text,
    website text,
    employee_count bigint,
    country text,
    city text,
    factory_type text,
    year_established bigint,
    address text,
    status text DEFAULT '10_supplier_draft',
    pay_payment_terms text,
    pay_credit_days bigint,
    pay_credit_limit numeric,
    pay_currency text,
    bank_bank_name text,
    bank_branch_name text,
    bank_account_holder_name text,
    bank_account_number text,
    bank_swift_code text,
    bank_bank_country text,
    bank_currency text,
    doc_trade_license_url text,
    doc_tin_certificate_url text,
    doc_bin_vat_certificate_url text,
    doc_irc_certificate_url text,
    doc_general_bond_license_url text,
    doc_item_catalog_url text,
    doc_bank_certificate_url text,
    doc_agreement_url text,
    doc_factory_audit_url text,
    doc_business_profile_url text
);

CREATE INDEX idx_suppliers_ou_id ON public.suppliers (ou_id);
CREATE INDEX idx_suppliers_ou_gid ON public.suppliers (ou_gid);
CREATE INDEX idx_suppliers_deleted_at ON public.suppliers (deleted_at);
CREATE INDEX idx_suppliers_supplier_name ON public.suppliers (supplier_name);
CREATE INDEX idx_suppliers_country ON public.suppliers (country);
CREATE INDEX idx_suppliers_status ON public.suppliers (status);

CREATE TABLE public.supplier_business_configs (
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
    supplier_id bigint,
    item_category text,
    item_sub_category text,
    item_name text,
    monthly_capacity_qty bigint
);

CREATE INDEX idx_supplier_business_configs_ou_id ON public.supplier_business_configs (ou_id);
CREATE INDEX idx_supplier_business_configs_ou_gid ON public.supplier_business_configs (ou_gid);
CREATE INDEX idx_supplier_business_configs_deleted_at ON public.supplier_business_configs (deleted_at);
CREATE INDEX idx_supplier_business_configs_supplier_id ON public.supplier_business_configs (supplier_id);

CREATE TABLE public.supplier_certifications (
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
    supplier_id bigint,
    certificate_name text,
    expiry_date text,
    certificate_file_url text
);

CREATE INDEX idx_supplier_certifications_ou_id ON public.supplier_certifications (ou_id);
CREATE INDEX idx_supplier_certifications_ou_gid ON public.supplier_certifications (ou_gid);
CREATE INDEX idx_supplier_certifications_deleted_at ON public.supplier_certifications (deleted_at);
CREATE INDEX idx_supplier_certifications_supplier_id ON public.supplier_certifications (supplier_id);

CREATE TABLE public.supplier_nominations (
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
    supplier_id bigint,
    product_category text,
    product_sub_category text,
    buyer_name text,
    brand text,
    nomination_letter_url text,
    nomination_validity_date text
);

CREATE INDEX idx_supplier_nominations_ou_id ON public.supplier_nominations (ou_id);
CREATE INDEX idx_supplier_nominations_ou_gid ON public.supplier_nominations (ou_gid);
CREATE INDEX idx_supplier_nominations_deleted_at ON public.supplier_nominations (deleted_at);
CREATE INDEX idx_supplier_nominations_supplier_id ON public.supplier_nominations (supplier_id);
