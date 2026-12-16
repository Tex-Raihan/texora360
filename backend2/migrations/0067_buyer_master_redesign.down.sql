-- 0067_buyer_master_redesign (down): restores the old buyer shape from
-- buyer_legacy_archive. Buyers created after the up migration have no
-- archive row and come back with empty legacy fields. Statuses map back
-- onto the old two-code set: Active/Inactive -> 11_buyer_add,
-- Draft/Pending -> 10_buyer_draft.

BEGIN;

-- 1. Legacy columns, restored from the archive.
ALTER TABLE public.buyers
    ADD COLUMN contact_person_name text,
    ADD COLUMN email text,
    ADD COLUMN phone_number text,
    ADD COLUMN brand text,
    ADD COLUMN required_certificates jsonb,
    ADD COLUMN doc_agreement_url text,
    ADD COLUMN doc_buyer_manual_url text,
    ADD COLUMN doc_testing_manual_url text,
    ADD COLUMN doc_packaging_manual_url text,
    ADD COLUMN doc_compliance_manual_url text,
    ADD COLUMN doc_quality_manual_url text,
    ADD COLUMN settings jsonb;

UPDATE public.buyers b
SET contact_person_name = a.payload->>'contact_person_name',
    email = a.payload->>'email',
    phone_number = a.payload->>'phone_number',
    brand = a.payload->>'brand',
    required_certificates = NULLIF(a.payload->'required_certificates', 'null'::jsonb),
    doc_agreement_url = a.payload->>'doc_agreement_url',
    doc_buyer_manual_url = a.payload->>'doc_buyer_manual_url',
    doc_testing_manual_url = a.payload->>'doc_testing_manual_url',
    doc_packaging_manual_url = a.payload->>'doc_packaging_manual_url',
    doc_compliance_manual_url = a.payload->>'doc_compliance_manual_url',
    doc_quality_manual_url = a.payload->>'doc_quality_manual_url',
    settings = NULLIF(a.payload->'settings', 'null'::jsonb)
FROM public.buyer_legacy_archive a
WHERE a.buyer_id = b.id;

-- 2. buyer_sample_details, restored from the archive.
CREATE TABLE public.buyer_sample_details (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL, ou_name text, ou_gid bigint,
    created_at timestamp with time zone, updated_at timestamp with time zone, deleted_at timestamp with time zone,
    visibility boolean, created_by_name text, created_by_role text, updated_by_name text, updated_by_role text,
    version bigint DEFAULT 1, change_reason text,
    buyer_id bigint,
    sample_type text,
    total_qty bigint
);
CREATE INDEX idx_buyer_sample_details_buyer_id ON public.buyer_sample_details (buyer_id);

INSERT INTO public.buyer_sample_details
SELECT s.*
FROM public.buyer_legacy_archive a
CROSS JOIN LATERAL jsonb_populate_recordset(NULL::public.buyer_sample_details, a.payload->'sample_details') AS s;

SELECT setval(pg_get_serial_sequence('public.buyer_sample_details', 'id'),
              COALESCE((SELECT max(id) FROM public.buyer_sample_details), 0) + 1, false);

-- 3. Statuses and the renamed address column.
UPDATE public.buyers SET status = '11_buyer_add' WHERE status IN ('13_buyer_active', '14_buyer_inactive');
UPDATE public.buyers SET status = '10_buyer_draft' WHERE status = '12_buyer_pending_approval';
ALTER TABLE public.buyers ALTER COLUMN status SET DEFAULT '11_buyer_add';
ALTER TABLE public.buyers RENAME COLUMN registered_address TO hq_address;

-- 4. New buyers columns (the unique buyer_code index goes with its column).
ALTER TABLE public.buyers
    DROP COLUMN IF EXISTS buyer_code,
    DROP COLUMN IF EXISTS client_type,
    DROP COLUMN IF EXISTS client_legal_name,
    DROP COLUMN IF EXISTS registration_no,
    DROP COLUMN IF EXISTS tax_id,
    DROP COLUMN IF EXISTS vendor_code_at_buyer,
    DROP COLUMN IF EXISTS management_team,
    DROP COLUMN IF EXISTS billing_address,
    DROP COLUMN IF EXISTS billing_same_as_registered,
    DROP COLUMN IF EXISTS bill_to_buyer_id,
    DROP COLUMN IF EXISTS payer_buyer_id,
    DROP COLUMN IF EXISTS submitted_by_id,
    DROP COLUMN IF EXISTS submitted_by_name,
    DROP COLUMN IF EXISTS submitted_at,
    DROP COLUMN IF EXISTS approved_by_id,
    DROP COLUMN IF EXISTS approved_by_name,
    DROP COLUMN IF EXISTS approved_at,
    DROP COLUMN IF EXISTS pending_owner_id,
    DROP COLUMN IF EXISTS pending_owner_name,
    DROP COLUMN IF EXISTS pending_owner_role,
    DROP COLUMN IF EXISTS return_reason,
    DROP COLUMN IF EXISTS returned_by_name,
    DROP COLUMN IF EXISTS returned_at,
    DROP COLUMN IF EXISTS inactive_reason,
    DROP COLUMN IF EXISTS deactivated_by_name,
    DROP COLUMN IF EXISTS deactivated_at,
    DROP COLUMN IF EXISTS section_owners;

-- 5. New grid tables (those created here and those AutoMigrate created).
DROP TABLE IF EXISTS
    public.buyer_contacts,
    public.buyer_documents,
    public.buyer_currencies,
    public.buyer_payment_terms,
    public.buyer_other_charges,
    public.buyer_commercial_expenses,
    public.buyer_early_payment_discounts,
    public.buyer_default_fundings,
    public.buyer_facilities,
    public.buyer_facility_costs,
    public.buyer_credit_ratings,
    public.buyer_exposures,
    public.buyer_insurance_policies,
    public.buyer_insurance_covers,
    public.buyer_insurance_charges,
    public.buyer_certificate_requirements,
    public.buyer_approved_factories,
    public.buyer_sampling_requirements,
    public.buyer_testing_requirements,
    public.buyer_quality_assessments,
    public.buyer_inspection_arrangements,
    public.buyer_nominated_items
    CASCADE;

-- 6. Brand rows the up migration added, and the columns AutoMigrate added
--    to the grids that already existed.
DELETE FROM public.buyer_brands WHERE change_reason = 'migrated:0067';

ALTER TABLE public.buyer_brands
    DROP COLUMN IF EXISTS brand_code,
    DROP COLUMN IF EXISTS department,
    DROP COLUMN IF EXISTS product_category,
    DROP COLUMN IF EXISTS logo_url,
    DROP COLUMN IF EXISTS evidence_url;
ALTER TABLE public.buyer_shipping_destinations
    DROP COLUMN IF EXISTS destination_name,
    DROP COLUMN IF EXISTS city_region,
    DROP COLUMN IF EXISTS postal,
    DROP COLUMN IF EXISTS consignee;
ALTER TABLE public.buyer_audit_compliances
    DROP COLUMN IF EXISTS factory_id,
    DROP COLUMN IF EXISTS factory,
    DROP COLUMN IF EXISTS brand,
    DROP COLUMN IF EXISTS audit_date,
    DROP COLUMN IF EXISTS client_rating,
    DROP COLUMN IF EXISTS report_url,
    DROP COLUMN IF EXISTS open_cap,
    DROP COLUMN IF EXISTS overdue_cap;

DROP TABLE public.buyer_legacy_archive;

COMMIT;
