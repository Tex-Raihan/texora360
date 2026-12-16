-- 0067_buyer_master_redesign: moves buyers onto the new Add Buyer form
-- (models/buyer.go, buyer_grids.go):
--
--   * new identity / entity / activation-workflow columns on buyers, a
--     unique Texora360 Buyer ID (buyer_code = BY-0007), hq_address renamed
--     to registered_address;
--   * the old form's flat fields are moved into the new grid tables and
--     then dropped (contact_person_name/email/phone_number, brand,
--     required_certificates, the six doc_*_url slots, the settings jsonb,
--     and the buyer_sample_details table);
--   * status 11_buyer_add ("Add Now") becomes 13_buyer_active, and new
--     buyers default to 10_buyer_draft.
--
-- Nothing is lost: every dropped value is first copied verbatim into
-- buyer_legacy_archive (one jsonb row per buyer), which the .down.sql
-- restores from. Settings keys with no home on the new form (seasonality,
-- buyingHouse, exportHouse, buyingSourcing, fobValue, vendorExpiryDate,
-- vendorAnnualCost, ...) live only there.
--
-- Only the tables that receive moved data are created here, with just
-- their columns; GORM AutoMigrate (config/database.go, which runs after
-- the numbered migrations) adds their indexes and foreign keys and creates
-- the remaining new grid tables, which have nothing to back-fill. Rows this
-- migration inserts carry change_reason = 'migrated:0067' so the down
-- migration can remove exactly them.

BEGIN;

-- `brand` and `label` were added by AutoMigrate, not a numbered migration,
-- so a fresh database replaying the files doesn't have them yet.
ALTER TABLE public.buyers
    ADD COLUMN IF NOT EXISTS brand text,
    ADD COLUMN IF NOT EXISTS label text;

-- 1. Archive every value about to be dropped.
CREATE TABLE public.buyer_legacy_archive (
    buyer_id    bigint PRIMARY KEY,
    payload     jsonb NOT NULL,
    archived_at timestamp with time zone NOT NULL DEFAULT now()
);

INSERT INTO public.buyer_legacy_archive (buyer_id, payload)
SELECT b.id, jsonb_build_object(
    'status', b.status,
    'contact_person_name', b.contact_person_name,
    'email', b.email,
    'phone_number', b.phone_number,
    'brand', b.brand,
    'required_certificates', b.required_certificates,
    'doc_agreement_url', b.doc_agreement_url,
    'doc_buyer_manual_url', b.doc_buyer_manual_url,
    'doc_testing_manual_url', b.doc_testing_manual_url,
    'doc_packaging_manual_url', b.doc_packaging_manual_url,
    'doc_compliance_manual_url', b.doc_compliance_manual_url,
    'doc_quality_manual_url', b.doc_quality_manual_url,
    'settings', b.settings,
    'sample_details', COALESCE((
        SELECT jsonb_agg(to_jsonb(s) ORDER BY s.id)
        FROM public.buyer_sample_details s
        WHERE s.buyer_id = b.id
    ), '[]'::jsonb)
)
FROM public.buyers b;

-- 2. New buyers columns.
ALTER TABLE public.buyers RENAME COLUMN hq_address TO registered_address;

ALTER TABLE public.buyers
    ADD COLUMN IF NOT EXISTS buyer_code text,
    ADD COLUMN IF NOT EXISTS client_type text,
    ADD COLUMN IF NOT EXISTS client_legal_name text,
    ADD COLUMN IF NOT EXISTS registration_no text,
    ADD COLUMN IF NOT EXISTS tax_id text,
    ADD COLUMN IF NOT EXISTS vendor_code_at_buyer text,
    ADD COLUMN IF NOT EXISTS management_team text,
    ADD COLUMN IF NOT EXISTS billing_address text,
    ADD COLUMN IF NOT EXISTS billing_same_as_registered boolean,
    ADD COLUMN IF NOT EXISTS bill_to_buyer_id bigint,
    ADD COLUMN IF NOT EXISTS payer_buyer_id bigint,
    ADD COLUMN IF NOT EXISTS submitted_by_id bigint,
    ADD COLUMN IF NOT EXISTS submitted_by_name text,
    ADD COLUMN IF NOT EXISTS submitted_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS approved_by_id bigint,
    ADD COLUMN IF NOT EXISTS approved_by_name text,
    ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS pending_owner_id bigint,
    ADD COLUMN IF NOT EXISTS pending_owner_name text,
    ADD COLUMN IF NOT EXISTS pending_owner_role text,
    ADD COLUMN IF NOT EXISTS return_reason text,
    ADD COLUMN IF NOT EXISTS returned_by_name text,
    ADD COLUMN IF NOT EXISTS returned_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS inactive_reason text,
    ADD COLUMN IF NOT EXISTS deactivated_by_name text,
    ADD COLUMN IF NOT EXISTS deactivated_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS section_owners jsonb;

UPDATE public.buyers
SET buyer_code = 'BY-' || lpad(id::text, 4, '0'),
    client_legal_name = COALESCE(NULLIF(client_legal_name, ''), buyer_name),
    vendor_code_at_buyer = NULLIF(settings->>'vendorCode', '');

CREATE UNIQUE INDEX ux_buyers_buyer_code ON public.buyers (buyer_code)
    WHERE deleted_at IS NULL AND buyer_code <> '';

-- 3. Tables that receive moved data (AutoMigrate adds indexes/FKs/the rest).
CREATE TABLE public.buyer_contacts (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    contact_name text, designation text, department text, email text, telephone text,
    brand text, buyer_office text, roles jsonb, is_primary boolean
);

CREATE TABLE public.buyer_documents (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    doc_type text, title text, brand text, doc_version text, issue_date text, effective_date text,
    source text, file_url text, share_with_suppliers boolean
);

CREATE TABLE public.buyer_certificate_requirements (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    requirement text, required_condition text, brand text, special_rules text, evidence_url text
);

CREATE TABLE public.buyer_sampling_requirements (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    sample_stage text, brand text, qty bigint, uom text, color_wise boolean,
    prerequisite1 text, prerequisite2 text, needed_before_bulk boolean, position bigint
);

CREATE TABLE public.buyer_currencies (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    currency text, factory_id bigint, factory text, reporting_currency text, fx_rate numeric,
    rate_date text, rate_source text
);

CREATE TABLE public.buyer_payment_terms (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    factory_id bigint, factory text, payment_terms text, count_days_from text, incoterm text,
    incoterm_version text, named_place text, shipping_mode text, evidence_url text, other_conditions text
);

CREATE TABLE public.buyer_other_charges (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    charge_type text, rate numeric, currency text, charge_basis text, brand text,
    valid_from text, valid_until text, factory_id bigint, factory text, agreement_url text
);

CREATE TABLE public.buyer_insurance_policies (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    policy_ref text, insurer text, insured_factory text, limit_type text, buyer_limit numeric,
    currency text, cover_percent numeric, policy_url text
);

CREATE TABLE public.buyer_insurance_covers (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    policy_ref text, start_date text, expiry_date text, deductible text, eligibility text,
    reporting_claim_due text, used_cover numeric, available_cover numeric
);

CREATE TABLE public.buyer_quality_assessments (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    brand text, aql_level text, initial_rating text, assessment_reason text, assessed_by text,
    assessment_date text, intel_rating text
);

CREATE TABLE public.buyer_inspection_arrangements (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1 NOT NULL, change_reason text,
    buyer_id bigint,
    brand text, conducted_by text, agency text, cost_borne_by text, factory_share_percent numeric, manual_url text
);

-- 4. Move the data. Every row copies its buyer's owner/group so group
--    access and group moves cover it, and is marked migrated:0067.
--    Soft-deleted buyers are skipped (their values are in the archive).

-- Contact person -> one primary PO contact.
INSERT INTO public.buyer_contacts (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    contact_name, email, telephone, roles, is_primary)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    COALESCE(b.contact_person_name, ''), COALESCE(b.email, ''), COALESCE(b.phone_number, ''),
    '["PO"]'::jsonb, true
FROM public.buyers b
WHERE b.deleted_at IS NULL
  AND (COALESCE(b.contact_person_name, '') <> '' OR COALESCE(b.email, '') <> '' OR COALESCE(b.phone_number, '') <> '');

-- The six document slots -> document rows. The buyer and testing manuals
-- are the ones shared with suppliers.
INSERT INTO public.buyer_documents (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    doc_type, title, file_url, share_with_suppliers)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    d.doc_type, d.doc_type, d.url, d.shared
FROM public.buyers b
CROSS JOIN LATERAL (VALUES
    ('Agreement', b.doc_agreement_url, false),
    ('Buyer Manual', b.doc_buyer_manual_url, true),
    ('Test Manual', b.doc_testing_manual_url, true),
    ('Packaging Manual', b.doc_packaging_manual_url, false),
    ('Compliance Manual', b.doc_compliance_manual_url, false),
    ('Quality Manual', b.doc_quality_manual_url, false)
) AS d(doc_type, url, shared)
WHERE b.deleted_at IS NULL AND COALESCE(d.url, '') <> '';

-- Required certificate chips -> certificate requirement rows.
INSERT INTO public.buyer_certificate_requirements (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, requirement)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id, c.cert
FROM public.buyers b
CROSS JOIN LATERAL jsonb_array_elements_text(
    CASE WHEN jsonb_typeof(b.required_certificates) = 'array' THEN b.required_certificates ELSE '[]'::jsonb END
) AS c(cert)
WHERE b.deleted_at IS NULL AND btrim(c.cert) <> '';

-- Sample details -> sampling requirements, in their original order.
INSERT INTO public.buyer_sampling_requirements (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    sample_stage, qty, position, color_wise, needed_before_bulk)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    COALESCE(s.sample_type, ''), COALESCE(s.total_qty, 0),
    row_number() OVER (PARTITION BY s.buyer_id ORDER BY s.id), false, false
FROM public.buyer_sample_details s
JOIN public.buyers b ON b.id = s.buyer_id
WHERE b.deleted_at IS NULL AND s.deleted_at IS NULL;

-- The single brand field -> a brand row, unless the buyer already lists it.
INSERT INTO public.buyer_brands (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, brand_name)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id, btrim(b.brand)
FROM public.buyers b
WHERE b.deleted_at IS NULL AND btrim(COALESCE(b.brand, '')) <> ''
  AND NOT EXISTS (
      SELECT 1 FROM public.buyer_brands x
      WHERE x.buyer_id = b.id AND x.deleted_at IS NULL AND lower(btrim(x.brand_name)) = lower(btrim(b.brand))
  );

-- settings.currency -> a currency row.
INSERT INTO public.buyer_currencies (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, currency, fx_rate)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id, b.settings->>'currency', 0
FROM public.buyers b
WHERE b.deleted_at IS NULL AND COALESCE(b.settings->>'currency', '') <> '';

-- Payment system / credit terms / credit days -> a payment term row.
INSERT INTO public.buyer_payment_terms (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, payment_terms, other_conditions)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    COALESCE(NULLIF(b.settings->>'creditTerms', ''), NULLIF(b.settings->>'paymentTermsOption', ''),
             NULLIF(b.settings->>'paymentSystem', ''), ''),
    concat_ws('; ',
        'Payment system: ' || NULLIF(b.settings->>'paymentSystem', ''),
        'Payment terms option: ' || NULLIF(b.settings->>'paymentTermsOption', ''),
        'Credit days: ' || NULLIF(NULLIF(b.settings->>'creditDays', ''), '0'))
FROM public.buyers b
WHERE b.deleted_at IS NULL
  AND (COALESCE(b.settings->>'creditTerms', '') <> '' OR COALESCE(b.settings->>'paymentTermsOption', '') <> ''
       OR COALESCE(b.settings->>'paymentSystem', '') <> '' OR COALESCE((b.settings->>'creditDays')::numeric, 0) > 0);

-- Commission / commercial finance / bank charge / testing / inspection
-- amounts -> one other-charge row each.
INSERT INTO public.buyer_other_charges (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    charge_type, rate, currency, charge_basis)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    c.charge_type, c.rate, COALESCE(c.currency, ''), c.basis
FROM public.buyers b
CROSS JOIN LATERAL (VALUES
    ('Buying commission', (b.settings->>'commissionPercent')::numeric, NULL::text, '% of FOB'),
    ('Commercial & finance', (b.settings->>'commercialFinance')::numeric, NULL::text, '% of FOB'),
    ('Bank charge', (b.settings->>'bankChargePercent')::numeric, NULL::text, '% of FOB'),
    ('Testing', (b.settings->>'testingAmount')::numeric, NULLIF(b.settings->>'testingCurrency', ''), 'Amount'),
    ('Inspection', (b.settings->>'inspectionAmount')::numeric, NULLIF(b.settings->>'inspectionCurrency', ''), 'Amount')
) AS c(charge_type, rate, currency, basis)
WHERE b.deleted_at IS NULL AND COALESCE(c.rate, 0) > 0;

-- Insurance checked-by / limit / approval document -> a policy row, and
-- the effective / expiry dates -> a dates-and-cover row.
INSERT INTO public.buyer_insurance_policies (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    insurer, buyer_limit, currency, cover_percent, policy_url)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    COALESCE(b.settings->>'insuranceCheckedBy', ''), COALESCE((b.settings->>'insuranceLimit')::numeric, 0),
    COALESCE(b.settings->>'commercialCurrency', ''), 0, COALESCE(b.settings->>'approvalDocumentUrl', '')
FROM public.buyers b
WHERE b.deleted_at IS NULL
  AND (COALESCE(b.settings->>'insuranceCheckedBy', '') <> '' OR COALESCE((b.settings->>'insuranceLimit')::numeric, 0) > 0
       OR COALESCE(b.settings->>'approvalDocumentUrl', '') <> '');

INSERT INTO public.buyer_insurance_covers (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id,
    start_date, expiry_date, used_cover, available_cover)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id,
    COALESCE(b.settings->>'effectiveDate', ''), COALESCE(b.settings->>'expiryDate', ''), 0, 0
FROM public.buyers b
WHERE b.deleted_at IS NULL
  AND (COALESCE(b.settings->>'effectiveDate', '') <> '' OR COALESCE(b.settings->>'expiryDate', '') <> '');

-- Inspection level -> quality assessment AQL; inspection authority ->
-- inspection arrangement.
INSERT INTO public.buyer_quality_assessments (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, aql_level)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id, b.settings->>'inspectionLevel'
FROM public.buyers b
WHERE b.deleted_at IS NULL AND COALESCE(b.settings->>'inspectionLevel', '') <> '';

INSERT INTO public.buyer_inspection_arrangements (ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, updated_by_name, version, change_reason, buyer_id, conducted_by, factory_share_percent)
SELECT b.ou_id, b.ou_name, b.ou_gid, now(), now(), true,
    b.updated_by_name, b.updated_by_name, 1, 'migrated:0067', b.id, b.settings->>'inspectionAuthority', 0
FROM public.buyers b
WHERE b.deleted_at IS NULL AND COALESCE(b.settings->>'inspectionAuthority', '') <> '';

-- 5. Statuses: the old "Add Now" buyers are the ones in use -> Active.
UPDATE public.buyers SET status = '13_buyer_active' WHERE status = '11_buyer_add';
ALTER TABLE public.buyers ALTER COLUMN status SET DEFAULT '10_buyer_draft';

-- 6. Drop the legacy columns and table.
ALTER TABLE public.buyers
    DROP COLUMN contact_person_name,
    DROP COLUMN email,
    DROP COLUMN phone_number,
    DROP COLUMN brand,
    DROP COLUMN required_certificates,
    DROP COLUMN doc_agreement_url,
    DROP COLUMN doc_buyer_manual_url,
    DROP COLUMN doc_testing_manual_url,
    DROP COLUMN doc_packaging_manual_url,
    DROP COLUMN doc_compliance_manual_url,
    DROP COLUMN doc_quality_manual_url,
    DROP COLUMN settings;

DROP TABLE public.buyer_sample_details;

COMMIT;
