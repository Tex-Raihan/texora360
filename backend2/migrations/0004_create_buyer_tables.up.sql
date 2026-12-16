-- 0004_create_buyer_tables: creates buyers + its 8 child grid tables
-- (models/buyer.go). These never actually existed on this dev database —
-- Buyer was added to backend2 wholesale from main and its AutoMigrate
-- entries were only ever run against a different database (see the
-- Phase 7 migration cutover notes) — flagged as an out-of-scope gap at the
-- time, now fixed since it was silently blocking every buyer endpoint
-- (endpoint_test/buyer_test.http's very first request 500'd on a missing
-- relation).
--
-- Captured via `go run ./cmd/buyerschema` (a throwaway AutoMigrate against
-- a scratch database, deleted after) + `pg_dump --schema-only -t ...` on
-- just these 9 tables, from the *current* models/buyer.go — so, unlike
-- 0001/0002 for cost_sheets, this already includes ou_id/ou_name/ou_gid
-- natively; no separate follow-up migration needed.
--
-- PostgreSQL database dump
--


-- Dumped from database version 18.1
-- Dumped by pg_dump version 18.1 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: buyer_audit_compliances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_audit_compliances (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    audit_name text,
    expiry_date text,
    annual_cost numeric
);


--
-- Name: buyer_audit_compliances_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_audit_compliances_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_audit_compliances_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_audit_compliances_id_seq OWNED BY public.buyer_audit_compliances.id;


--
-- Name: buyer_bank_infos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_bank_infos (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    bank_name text,
    branch_name text,
    account_holder_name text,
    account_number text,
    swift_code text,
    currency text
);


--
-- Name: buyer_bank_infos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_bank_infos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_bank_infos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_bank_infos_id_seq OWNED BY public.buyer_bank_infos.id;


--
-- Name: buyer_brands; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_brands (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    brand_name text
);


--
-- Name: buyer_brands_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_brands_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_brands_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_brands_id_seq OWNED BY public.buyer_brands.id;


--
-- Name: buyer_business_infos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_business_infos (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    business_category text,
    product_category text,
    annual_business_turnover numeric,
    annual_order_quantity bigint
);


--
-- Name: buyer_business_infos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_business_infos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_business_infos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_business_infos_id_seq OWNED BY public.buyer_business_infos.id;


--
-- Name: buyer_materials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_materials (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    material_id bigint,
    nominated_supplier_id bigint,
    default_price numeric,
    currency text,
    notes text,
    is_active boolean DEFAULT true,
    certificate_overrides jsonb,
    test_requirement_overrides jsonb
);


--
-- Name: buyer_materials_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_materials_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_materials_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_materials_id_seq OWNED BY public.buyer_materials.id;


--
-- Name: buyer_sample_details; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_sample_details (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    sample_type text,
    total_qty bigint
);


--
-- Name: buyer_sample_details_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_sample_details_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_sample_details_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_sample_details_id_seq OWNED BY public.buyer_sample_details.id;


--
-- Name: buyer_shipping_destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_shipping_destinations (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    destination_country text,
    address text,
    port_origin text,
    port_destination text
);


--
-- Name: buyer_shipping_destinations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_shipping_destinations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_shipping_destinations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_shipping_destinations_id_seq OWNED BY public.buyer_shipping_destinations.id;


--
-- Name: buyer_size_lists; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyer_size_lists (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_id bigint,
    department text,
    product_category text,
    product_type text,
    size_type text
);


--
-- Name: buyer_size_lists_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyer_size_lists_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyer_size_lists_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyer_size_lists_id_seq OWNED BY public.buyer_size_lists.id;


--
-- Name: buyers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyers (
    id bigint NOT NULL,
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
    version bigint DEFAULT 1,
    change_reason text,
    buyer_name text,
    contact_person_name text,
    email text,
    phone_number text,
    website text,
    buyer_group text,
    country text,
    region text,
    hq_address text,
    required_certificates jsonb,
    doc_agreement_url text,
    doc_buyer_manual_url text,
    doc_testing_manual_url text,
    doc_packaging_manual_url text,
    doc_compliance_manual_url text,
    doc_quality_manual_url text,
    settings jsonb
);


--
-- Name: buyers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.buyers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: buyers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.buyers_id_seq OWNED BY public.buyers.id;


--
-- Name: buyer_audit_compliances id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_audit_compliances ALTER COLUMN id SET DEFAULT nextval('public.buyer_audit_compliances_id_seq'::regclass);


--
-- Name: buyer_bank_infos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_bank_infos ALTER COLUMN id SET DEFAULT nextval('public.buyer_bank_infos_id_seq'::regclass);


--
-- Name: buyer_brands id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_brands ALTER COLUMN id SET DEFAULT nextval('public.buyer_brands_id_seq'::regclass);


--
-- Name: buyer_business_infos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_business_infos ALTER COLUMN id SET DEFAULT nextval('public.buyer_business_infos_id_seq'::regclass);


--
-- Name: buyer_materials id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_materials ALTER COLUMN id SET DEFAULT nextval('public.buyer_materials_id_seq'::regclass);


--
-- Name: buyer_sample_details id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_sample_details ALTER COLUMN id SET DEFAULT nextval('public.buyer_sample_details_id_seq'::regclass);


--
-- Name: buyer_shipping_destinations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_shipping_destinations ALTER COLUMN id SET DEFAULT nextval('public.buyer_shipping_destinations_id_seq'::regclass);


--
-- Name: buyer_size_lists id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_size_lists ALTER COLUMN id SET DEFAULT nextval('public.buyer_size_lists_id_seq'::regclass);


--
-- Name: buyers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyers ALTER COLUMN id SET DEFAULT nextval('public.buyers_id_seq'::regclass);


--
-- Name: buyer_audit_compliances buyer_audit_compliances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_audit_compliances
    ADD CONSTRAINT buyer_audit_compliances_pkey PRIMARY KEY (id);


--
-- Name: buyer_bank_infos buyer_bank_infos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_bank_infos
    ADD CONSTRAINT buyer_bank_infos_pkey PRIMARY KEY (id);


--
-- Name: buyer_brands buyer_brands_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_brands
    ADD CONSTRAINT buyer_brands_pkey PRIMARY KEY (id);


--
-- Name: buyer_business_infos buyer_business_infos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_business_infos
    ADD CONSTRAINT buyer_business_infos_pkey PRIMARY KEY (id);


--
-- Name: buyer_materials buyer_materials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_materials
    ADD CONSTRAINT buyer_materials_pkey PRIMARY KEY (id);


--
-- Name: buyer_sample_details buyer_sample_details_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_sample_details
    ADD CONSTRAINT buyer_sample_details_pkey PRIMARY KEY (id);


--
-- Name: buyer_shipping_destinations buyer_shipping_destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_shipping_destinations
    ADD CONSTRAINT buyer_shipping_destinations_pkey PRIMARY KEY (id);


--
-- Name: buyer_size_lists buyer_size_lists_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_size_lists
    ADD CONSTRAINT buyer_size_lists_pkey PRIMARY KEY (id);


--
-- Name: buyers buyers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyers
    ADD CONSTRAINT buyers_pkey PRIMARY KEY (id);


--
-- Name: idx_buyer_audit_compliances_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_audit_compliances_buyer_id ON public.buyer_audit_compliances USING btree (buyer_id);


--
-- Name: idx_buyer_audit_compliances_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_audit_compliances_deleted_at ON public.buyer_audit_compliances USING btree (deleted_at);


--
-- Name: idx_buyer_audit_compliances_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_audit_compliances_o_uid ON public.buyer_audit_compliances USING btree (ou_id);


--
-- Name: idx_buyer_audit_compliances_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_audit_compliances_ou_gid ON public.buyer_audit_compliances USING btree (ou_gid);


--
-- Name: idx_buyer_bank_infos_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_bank_infos_buyer_id ON public.buyer_bank_infos USING btree (buyer_id);


--
-- Name: idx_buyer_bank_infos_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_bank_infos_deleted_at ON public.buyer_bank_infos USING btree (deleted_at);


--
-- Name: idx_buyer_bank_infos_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_bank_infos_o_uid ON public.buyer_bank_infos USING btree (ou_id);


--
-- Name: idx_buyer_bank_infos_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_bank_infos_ou_gid ON public.buyer_bank_infos USING btree (ou_gid);


--
-- Name: idx_buyer_brands_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_brands_buyer_id ON public.buyer_brands USING btree (buyer_id);


--
-- Name: idx_buyer_brands_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_brands_deleted_at ON public.buyer_brands USING btree (deleted_at);


--
-- Name: idx_buyer_brands_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_brands_o_uid ON public.buyer_brands USING btree (ou_id);


--
-- Name: idx_buyer_brands_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_brands_ou_gid ON public.buyer_brands USING btree (ou_gid);


--
-- Name: idx_buyer_business_infos_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_business_infos_buyer_id ON public.buyer_business_infos USING btree (buyer_id);


--
-- Name: idx_buyer_business_infos_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_business_infos_deleted_at ON public.buyer_business_infos USING btree (deleted_at);


--
-- Name: idx_buyer_business_infos_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_business_infos_o_uid ON public.buyer_business_infos USING btree (ou_id);


--
-- Name: idx_buyer_business_infos_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_business_infos_ou_gid ON public.buyer_business_infos USING btree (ou_gid);


--
-- Name: idx_buyer_materials_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_buyer_id ON public.buyer_materials USING btree (buyer_id);


--
-- Name: idx_buyer_materials_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_deleted_at ON public.buyer_materials USING btree (deleted_at);


--
-- Name: idx_buyer_materials_is_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_is_active ON public.buyer_materials USING btree (is_active);


--
-- Name: idx_buyer_materials_material_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_material_id ON public.buyer_materials USING btree (material_id);


--
-- Name: idx_buyer_materials_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_o_uid ON public.buyer_materials USING btree (ou_id);


--
-- Name: idx_buyer_materials_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_materials_ou_gid ON public.buyer_materials USING btree (ou_gid);


--
-- Name: idx_buyer_sample_details_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_sample_details_buyer_id ON public.buyer_sample_details USING btree (buyer_id);


--
-- Name: idx_buyer_sample_details_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_sample_details_deleted_at ON public.buyer_sample_details USING btree (deleted_at);


--
-- Name: idx_buyer_sample_details_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_sample_details_o_uid ON public.buyer_sample_details USING btree (ou_id);


--
-- Name: idx_buyer_sample_details_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_sample_details_ou_gid ON public.buyer_sample_details USING btree (ou_gid);


--
-- Name: idx_buyer_shipping_destinations_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_shipping_destinations_buyer_id ON public.buyer_shipping_destinations USING btree (buyer_id);


--
-- Name: idx_buyer_shipping_destinations_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_shipping_destinations_deleted_at ON public.buyer_shipping_destinations USING btree (deleted_at);


--
-- Name: idx_buyer_shipping_destinations_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_shipping_destinations_o_uid ON public.buyer_shipping_destinations USING btree (ou_id);


--
-- Name: idx_buyer_shipping_destinations_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_shipping_destinations_ou_gid ON public.buyer_shipping_destinations USING btree (ou_gid);


--
-- Name: idx_buyer_size_lists_buyer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_size_lists_buyer_id ON public.buyer_size_lists USING btree (buyer_id);


--
-- Name: idx_buyer_size_lists_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_size_lists_deleted_at ON public.buyer_size_lists USING btree (deleted_at);


--
-- Name: idx_buyer_size_lists_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_size_lists_o_uid ON public.buyer_size_lists USING btree (ou_id);


--
-- Name: idx_buyer_size_lists_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyer_size_lists_ou_gid ON public.buyer_size_lists USING btree (ou_gid);


--
-- Name: idx_buyers_buyer_group; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyers_buyer_group ON public.buyers USING btree (buyer_group);


--
-- Name: idx_buyers_buyer_name; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyers_buyer_name ON public.buyers USING btree (buyer_name);


--
-- Name: idx_buyers_deleted_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyers_deleted_at ON public.buyers USING btree (deleted_at);


--
-- Name: idx_buyers_o_uid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyers_o_uid ON public.buyers USING btree (ou_id);


--
-- Name: idx_buyers_ou_gid; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_buyers_ou_gid ON public.buyers USING btree (ou_gid);


--
-- Name: buyer_audit_compliances fk_buyers_audit_compliance; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_audit_compliances
    ADD CONSTRAINT fk_buyers_audit_compliance FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_bank_infos fk_buyers_bank_info; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_bank_infos
    ADD CONSTRAINT fk_buyers_bank_info FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_brands fk_buyers_brands; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_brands
    ADD CONSTRAINT fk_buyers_brands FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_business_infos fk_buyers_business_info; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_business_infos
    ADD CONSTRAINT fk_buyers_business_info FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_materials fk_buyers_materials; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_materials
    ADD CONSTRAINT fk_buyers_materials FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_sample_details fk_buyers_sample_details; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_sample_details
    ADD CONSTRAINT fk_buyers_sample_details FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_shipping_destinations fk_buyers_shipping_destinations; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_shipping_destinations
    ADD CONSTRAINT fk_buyers_shipping_destinations FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- Name: buyer_size_lists fk_buyers_size_list; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyer_size_lists
    ADD CONSTRAINT fk_buyers_size_list FOREIGN KEY (buyer_id) REFERENCES public.buyers(id);


--
-- PostgreSQL database dump complete
--


-- pg_dump cleared search_path above; golang-migrate runs every pending
-- migration on the same session, so restore it or later migrations that
-- use unqualified table names fail with "relation does not exist".
RESET search_path;
