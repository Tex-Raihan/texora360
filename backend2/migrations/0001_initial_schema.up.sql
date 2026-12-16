-- 0001_initial_schema: the exact schema backend2's dev database already
-- had (captured via `pg_dump --schema-only` — see the git commit that
-- added this file for the exact command), from back when it was managed
-- entirely by GORM's DB.AutoMigrate(...) on every boot (see
-- config/database.go before the golang-migrate cutover). This is the
-- adoption baseline, not a hand-authored migration: an existing database
-- gets this version marked applied without ever running it (its schema
-- already matches); a brand-new empty database runs it for real to reach
-- the same starting point. All schema changes from here on (ownership
-- columns, RBAC tables, ...) are real, numbered migrations layered on top
-- — see 0002_ownership_and_rbac.up.sql.
--
-- PostgreSQL database dump
--


-- Dumped from database version 18.1
-- Dumped by pg_dump version 18.1 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

-- *not* creating schema, since initdb creates it


--
-- Name: uuid-ossp; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA public;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: feasibility_models; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feasibility_models (
    product_id bigint,
    dollar_rate numeric,
    buyer text,
    style text,
    item_des text,
    plan_prod_factory text,
    season text,
    target numeric,
    req_days numeric,
    target_cm numeric,
    qty numeric,
    machine numeric,
    helper numeric,
    req_smv numeric,
    antieff_target numeric,
    prod_per_hrs numeric,
    work_hrs_day numeric,
    avr_prod_day numeric,
    work_day_month numeric,
    prod_cost_machine_per_month numeric,
    day_machine_cost numeric,
    cost_min_tk numeric,
    cost_min_dollar numeric,
    day_line_cost_machine_use numeric,
    concern_style numeric,
    concern_style_machine_use_req_days numeric,
    concern_style_prod_day_setup_time numeric,
    production_cost_incurred_style numeric,
    per_piece_unit_cost numeric,
    breakeven_cm numeric,
    req_cm_style numeric,
    projected_cm numeric,
    profit_loss_per_pc numeric,
    total_target_eff numeric,
    total_production_day numeric,
    total_setup_loss_hr numeric,
    total_utilized_hr numeric,
    antisetupdayline numeric,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: feasibility_models_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.feasibility_models_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: feasibility_models_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.feasibility_models_id_seq OWNED BY public.feasibility_models.id;


--
-- Name: feasibility_sub_models; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feasibility_sub_models (
    product_id bigint,
    days bigint,
    production_day bigint,
    target_eff numeric,
    setup_loss_hr numeric,
    utilized_hr numeric,
    total_target_eff numeric,
    total_production_day numeric,
    total_setup_loss_hr numeric,
    total_utilized_hr numeric,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: feasibility_sub_models_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.feasibility_sub_models_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: feasibility_sub_models_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.feasibility_sub_models_id_seq OWNED BY public.feasibility_sub_models.id;


--
-- Name: item_sets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_sets (
    product_id bigint,
    item_name text,
    set_smv numeric,
    set_mc numeric,
    req_cm numeric,
    target_percent numeric,
    target_eff numeric,
    target numeric,
    req_days numeric,
    target_cm numeric,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: item_sets_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_sets_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_sets_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_sets_id_seq OWNED BY public.item_sets.id;


--
-- Name: items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.items (
    product_id bigint,
    category text NOT NULL,
    usn text,
    item_name text,
    item_type text,
    description text,
    source text,
    per_pcs_value numeric,
    gsm text,
    yy numeric,
    um text,
    wastage numeric,
    price numeric,
    total numeric,
    total_req numeric,
    total_projected_amount numeric,
    cost numeric,
    sum_total_req numeric,
    image_path text,
    item_thumbnail_path text,
    item_thumbnail_name text,
    status text,
    comment text,
    target text,
    ceo_comment text,
    ceo_user_name text,
    approved_price numeric,
    itemsubmitdate text,
    audit_submit_date text,
    ceo_approve_date text,
    audit_send_back_date text,
    ceo_send_back_date text,
    total_material_value text,
    total_pi_price numeric,
    total_pi_qty numeric,
    total_pi_value numeric,
    total_pi_price_arr jsonb,
    total_pi_qty_arr jsonb,
    total_pi_value_arr jsonb,
    pi_item text,
    pi_um text,
    total_multi_pi_value numeric,
    earlier_pi_qty numeric,
    earlier_pi_value numeric,
    earlier_size_breakdown text,
    total_earlier_booked_qty numeric,
    excess_short numeric,
    excess_short_value numeric,
    total_allowed_qty numeric,
    order_no jsonb,
    unorder_no jsonb,
    submitted_order_nos jsonb,
    extra jsonb,
    source_user_name text,
    source_user_role text,
    source_at text,
    audit_by_name text,
    audit_by_role text,
    audit_at text,
    price_approved_by_name text,
    price_approved_by_role text,
    price_approved_at text,
    pi_user_name text,
    pi_user_role text,
    pi_at text,
    pi_audit_by_name text,
    pi_audit_by_role text,
    pi_audit_at text,
    pi_approved_by_name text,
    pi_approved_by_role text,
    pi_approved_at text,
    supplier_audit_user_name text,
    supplier_audit_user_role text,
    supplier_audit_at text,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.items_id_seq OWNED BY public.items.id;


--
-- Name: order_breaks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_breaks (
    product_id bigint,
    po text,
    color text,
    qty bigint,
    size_breakdown text,
    pcd_date text,
    shipment_date text,
    image_po text,
    uploade_sales text,
    status text,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: order_breaks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.order_breaks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: order_breaks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.order_breaks_id_seq OWNED BY public.order_breaks.id;


--
-- Name: pi; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pi (
    item_id bigint,
    pi_id bigint,
    pi_number text,
    usn_value text,
    pi_type text,
    pi_similarity text,
    supplier_name text,
    um text,
    all_pi_qty numeric,
    currency text,
    all_pi_value numeric,
    receive_date text,
    submit_date text,
    image_paths jsonb,
    pi_sub_comment text,
    sub_image_paths jsonb,
    merchant_user_name text,
    audit_user_name text,
    ceo_user_name text,
    ceo_user_role text,
    term text,
    status text,
    user_name text,
    user_role text,
    order_no jsonb,
    usn jsonb,
    approved_price numeric,
    pi_comment text,
    pi_ceo_comment text,
    pi_edit_date text,
    approve_date text,
    audit_submit_date text,
    associated_items jsonb,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: pi_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.pi_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: pi_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.pi_id_seq OWNED BY public.pi.id;


--
-- Name: price_quotations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.price_quotations (
    pq_id bigint,
    cs_id bigint,
    cs_order_id text,
    group_id bigint,
    item_id bigint,
    category text,
    item text,
    description text,
    supplier_id bigint,
    supplier text,
    usn text,
    csstyle text,
    qty text,
    uom text,
    sup_offer_price text,
    offer_price text,
    total_value text,
    remarks text,
    price_receive_date text,
    comment text,
    role text,
    target text,
    ceo_comment text,
    quality_requi text,
    test_requi text,
    certificate_requi text,
    nominated_status text,
    buyer_req_docs text,
    traceability_docs text,
    repeated_items text,
    repeated_style text,
    user_role text,
    user_name text,
    delivery_date text,
    rating text,
    audit_price text,
    audit_comment text,
    approved_price numeric,
    status text,
    order_no jsonb,
    unorder_no jsonb,
    submitted_order_nos jsonb,
    upload_material_photo text,
    upload_buyer_com text,
    upload_data_sheet text,
    upload_dev_booking text,
    upload_items_ref text,
    upload_quotation_image_url text,
    submit_date text,
    audit_submit_date text,
    ceo_approve_date text,
    audit_send_back_date text,
    ceo_send_back_date text,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: price_quotations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.price_quotations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: price_quotations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.price_quotations_id_seq OWNED BY public.price_quotations.id;


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text,
    order_no text,
    sales_contract text,
    buyer text,
    style text,
    season text,
    item text,
    assign text,
    status text,
    qr_code_url text,
    comment text,
    order_lead bigint,
    approved_date text,
    shipment text,
    pcddate text,
    podate text,
    submitdate text,
    qty bigint,
    pack_qty bigint,
    pack bigint,
    plan_line_qty text,
    plannedline bigint,
    image_paths jsonb,
    image_secondary_path text,
    image_tach_path text,
    image_thumbnail_path text,
    image_thumbnail_name text,
    financials jsonb,
    approvals jsonb,
    total_color text,
    no_of_color text,
    sample_qty numeric,
    dev_type text,
    order_lead_time text,
    wash_type text,
    smv numeric,
    epm numeric,
    pay_team text,
    type text,
    public_finish text,
    public_origin text,
    public_moq bigint,
    public_unit_price numeric,
    public_id uuid,
    activities jsonb,
    child_id jsonb DEFAULT '[]'::jsonb
);


--
-- Name: products_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.products_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: products_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.products_id_seq OWNED BY public.products.id;


--
-- Name: refresh_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.refresh_tokens (
    id bigint NOT NULL,
    user_id text NOT NULL,
    token_hash text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked boolean DEFAULT false,
    created_at timestamp with time zone
);


--
-- Name: refresh_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.refresh_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: refresh_tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.refresh_tokens_id_seq OWNED BY public.refresh_tokens.id;


--
-- Name: review_informations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review_informations (
    item_id bigint,
    stage text NOT NULL,
    revise_consumption text,
    size_range text,
    ratio text,
    wash_type text,
    wash_shrinkage text,
    specific_comments text,
    comment text,
    status text,
    um text,
    upload_cad_dx_ffile text,
    upload_mini_marker text,
    approved_by_name text,
    approved_by_role text,
    approved_at text,
    submitted_to_merchant_by text,
    rejected_by_name text,
    submit_date text,
    reject_date text,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: review_informations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_informations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: review_informations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_informations_id_seq OWNED BY public.review_informations.id;


--
-- Name: user_products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_products (
    product_id bigint NOT NULL,
    user_id bigint NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    name text,
    address text,
    company_name text,
    email text,
    image_url text,
    phone_number text,
    password text,
    role text,
    status text,
    child_ids jsonb,
    is_verified boolean,
    verification_code text,
    verification_expires timestamp with time zone,
    is_google_sign_in boolean DEFAULT false,
    google_client_id text,
    password_reset_token text,
    password_reset_expires timestamp with time zone,
    must_reset_password boolean DEFAULT true,
    email_verified_at timestamp with time zone,
    id bigint NOT NULL,
    user_id uuid,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: feasibility_models id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_models ALTER COLUMN id SET DEFAULT nextval('public.feasibility_models_id_seq'::regclass);


--
-- Name: feasibility_sub_models id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_sub_models ALTER COLUMN id SET DEFAULT nextval('public.feasibility_sub_models_id_seq'::regclass);


--
-- Name: item_sets id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_sets ALTER COLUMN id SET DEFAULT nextval('public.item_sets_id_seq'::regclass);


--
-- Name: items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items ALTER COLUMN id SET DEFAULT nextval('public.items_id_seq'::regclass);


--
-- Name: order_breaks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_breaks ALTER COLUMN id SET DEFAULT nextval('public.order_breaks_id_seq'::regclass);


--
-- Name: pi id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pi ALTER COLUMN id SET DEFAULT nextval('public.pi_id_seq'::regclass);


--
-- Name: price_quotations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.price_quotations ALTER COLUMN id SET DEFAULT nextval('public.price_quotations_id_seq'::regclass);


--
-- Name: products id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products ALTER COLUMN id SET DEFAULT nextval('public.products_id_seq'::regclass);


--
-- Name: refresh_tokens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens ALTER COLUMN id SET DEFAULT nextval('public.refresh_tokens_id_seq'::regclass);


--
-- Name: review_informations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_informations ALTER COLUMN id SET DEFAULT nextval('public.review_informations_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: feasibility_models feasibility_models_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_models
    ADD CONSTRAINT feasibility_models_pkey PRIMARY KEY (id);


--
-- Name: feasibility_sub_models feasibility_sub_models_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_sub_models
    ADD CONSTRAINT feasibility_sub_models_pkey PRIMARY KEY (id);


--
-- Name: item_sets item_sets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_sets
    ADD CONSTRAINT item_sets_pkey PRIMARY KEY (id);


--
-- Name: items items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT items_pkey PRIMARY KEY (id);


--
-- Name: order_breaks order_breaks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_breaks
    ADD CONSTRAINT order_breaks_pkey PRIMARY KEY (id);


--
-- Name: pi pi_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pi
    ADD CONSTRAINT pi_pkey PRIMARY KEY (id);


--
-- Name: price_quotations price_quotations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.price_quotations
    ADD CONSTRAINT price_quotations_pkey PRIMARY KEY (id);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: refresh_tokens refresh_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_pkey PRIMARY KEY (id);


--
-- Name: review_informations review_informations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_informations
    ADD CONSTRAINT review_informations_pkey PRIMARY KEY (id);


--
-- Name: users uni_users_google_client_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uni_users_google_client_id UNIQUE (google_client_id);


--
-- Name: user_products user_products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_products
    ADD CONSTRAINT user_products_pkey PRIMARY KEY (product_id, user_id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: idx_feasibility_models_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_feasibility_models_deleted_at ON public.feasibility_models USING btree (deleted_at);


--
-- Name: idx_feasibility_models_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_feasibility_models_product_id ON public.feasibility_models USING btree (product_id);


--
-- Name: idx_feasibility_sub_models_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_feasibility_sub_models_deleted_at ON public.feasibility_sub_models USING btree (deleted_at);


--
-- Name: idx_item_sets_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_item_sets_deleted_at ON public.item_sets USING btree (deleted_at);


--
-- Name: idx_items_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_items_category ON public.items USING btree (category);


--
-- Name: idx_items_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_items_deleted_at ON public.items USING btree (deleted_at);


--
-- Name: idx_items_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_items_product_id ON public.items USING btree (product_id);


--
-- Name: idx_items_usn; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_items_usn ON public.items USING btree (usn);


--
-- Name: idx_order_breaks_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_order_breaks_deleted_at ON public.order_breaks USING btree (deleted_at);


--
-- Name: idx_pi_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pi_deleted_at ON public.pi USING btree (deleted_at);


--
-- Name: idx_pi_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_pi_item ON public.pi USING btree (pi_number, item_id, usn_value);


--
-- Name: idx_pi_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pi_item_id ON public.pi USING btree (item_id);


--
-- Name: idx_price_quotations_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_price_quotations_deleted_at ON public.price_quotations USING btree (deleted_at);


--
-- Name: idx_price_quotations_pq_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_price_quotations_pq_id ON public.price_quotations USING btree (pq_id);


--
-- Name: idx_products_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_deleted_at ON public.products USING btree (deleted_at);


--
-- Name: idx_products_order_no; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_order_no ON public.products USING btree (order_no);


--
-- Name: idx_products_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_products_public_id ON public.products USING btree (public_id);


--
-- Name: idx_products_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_products_status ON public.products USING btree (status);


--
-- Name: idx_refresh_tokens_token_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_refresh_tokens_token_hash ON public.refresh_tokens USING btree (token_hash);


--
-- Name: idx_refresh_tokens_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_refresh_tokens_user_id ON public.refresh_tokens USING btree (user_id);


--
-- Name: idx_review_informations_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_informations_deleted_at ON public.review_informations USING btree (deleted_at);


--
-- Name: idx_review_informations_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_informations_item_id ON public.review_informations USING btree (item_id);


--
-- Name: idx_review_informations_stage; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_informations_stage ON public.review_informations USING btree (stage);


--
-- Name: idx_users_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_users_deleted_at ON public.users USING btree (deleted_at);


--
-- Name: idx_users_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_users_email ON public.users USING btree (email);


--
-- Name: uq_pq; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_pq ON public.price_quotations USING btree (cs_id, cs_order_id, group_id, item_id, category, item, description, supplier_id);


--
-- Name: ux_feasibilitysub_prod_day; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_feasibilitysub_prod_day ON public.feasibility_sub_models USING btree (product_id, days);


--
-- Name: ux_itemsets_product_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_itemsets_product_item ON public.item_sets USING btree (product_id, item_name);


--
-- Name: ux_orderbreak_prod_po_color; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_orderbreak_prod_po_color ON public.order_breaks USING btree (product_id, po, color) WHERE (deleted_at IS NULL);


--
-- Name: pi fk_items_p_idata; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pi
    ADD CONSTRAINT fk_items_p_idata FOREIGN KEY (item_id) REFERENCES public.items(id);


--
-- Name: review_informations fk_items_reviews; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_informations
    ADD CONSTRAINT fk_items_reviews FOREIGN KEY (item_id) REFERENCES public.items(id);


--
-- Name: feasibility_models fk_products_feasibility; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_models
    ADD CONSTRAINT fk_products_feasibility FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: feasibility_sub_models fk_products_feasibility_sub; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feasibility_sub_models
    ADD CONSTRAINT fk_products_feasibility_sub FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: item_sets fk_products_item_sets; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_sets
    ADD CONSTRAINT fk_products_item_sets FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: items fk_products_items; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_products_items FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: order_breaks fk_products_order_break; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_breaks
    ADD CONSTRAINT fk_products_order_break FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: user_products fk_user_products_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_products
    ADD CONSTRAINT fk_user_products_product FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: user_products fk_user_products_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_products
    ADD CONSTRAINT fk_user_products_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- PostgreSQL database dump complete
--


-- pg_dump cleared search_path above; golang-migrate runs every pending
-- migration on the same session, so restore it or later migrations that
-- use unqualified table names fail with "relation does not exist".
RESET search_path;
