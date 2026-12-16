-- SAMPLE master data to go with seed_capacity_2025_2026.sql — run it AFTER
-- that file (it relies on the 4 buyers it creates). Values are made up for
-- testing; replace with real figures.
--
--   go run ./cmd/runsql seed_capacity_2025_2026.sql seed_demo_masterdata.sql
--   (or psql -h <host> -U <user> -d <db> -f seed_demo_masterdata.sql)
--
-- What it does:
--   * Completes the 4 seeded buyers: legal name, client type, registration
--     and tax ID, group, region, registered/billing address, label, plus the
--     contact (primary PO + Accounts Payable), documents, certificates,
--     currency, payment terms, other charges, insurance, quality and
--     inspection grids, so they meet the minimum setup (models.BuyerSetup)
--     and are Active and selectable — the capacity seed only gives them
--     name/country/brand.
--   * Every other buyer child grid: brands (with brand codes), shipping
--     destinations (matching the seeded POs' destinations), size lists
--     (matching the seeded orders' departments), business info, bank info,
--     sampling requirements, audit & compliance, materials. These feed the
--     New Order form's dropdowns.
--   * 6 suppliers (2 draft, 2 submitted/in review, 2 active) with their
--     business configuration, certification and nomination grids.
--   * 1 efficiency_other row (dollar rate / machine cost / work days+hours).
--
-- It is a full replace of THOSE tables only: their rows are deleted first.
-- Re-running seed_capacity_2025_2026.sql afterwards deletes the buyers and
-- order book again (orphaning these grids and any cost sheets created from
-- those orders), so re-run both files together, in order.
--
-- ou_id is 1 on every row — the AUTH_DISABLED caller, same as the capacity
-- seed — so the rows show in the app's default lists.

BEGIN;

DELETE FROM public.buyer_brands;
DELETE FROM public.buyer_shipping_destinations;
DELETE FROM public.buyer_size_lists;
DELETE FROM public.buyer_business_infos;
DELETE FROM public.buyer_bank_infos;
DELETE FROM public.buyer_contacts;
DELETE FROM public.buyer_documents;
DELETE FROM public.buyer_currencies;
DELETE FROM public.buyer_payment_terms;
DELETE FROM public.buyer_other_charges;
DELETE FROM public.buyer_commercial_expenses;
DELETE FROM public.buyer_early_payment_discounts;
DELETE FROM public.buyer_default_fundings;
DELETE FROM public.buyer_facilities;
DELETE FROM public.buyer_facility_costs;
DELETE FROM public.buyer_credit_ratings;
DELETE FROM public.buyer_exposures;
DELETE FROM public.buyer_insurance_policies;
DELETE FROM public.buyer_insurance_covers;
DELETE FROM public.buyer_insurance_charges;
DELETE FROM public.buyer_certificate_requirements;
DELETE FROM public.buyer_approved_factories;
DELETE FROM public.buyer_sampling_requirements;
DELETE FROM public.buyer_testing_requirements;
DELETE FROM public.buyer_quality_assessments;
DELETE FROM public.buyer_inspection_arrangements;
DELETE FROM public.buyer_nominated_items;
DELETE FROM public.buyer_audit_compliances;
DELETE FROM public.buyer_materials;
DELETE FROM public.supplier_nominations;
DELETE FROM public.supplier_certifications;
DELETE FROM public.supplier_business_configs;
DELETE FROM public.suppliers;
DELETE FROM public.efficiency_other;

-- Buyers: fill in every Add Buyer red-star field and the minimum setup
-- (models.BuyerSetup), so the 4 buyers are Active and selectable -------
CREATE TEMP TABLE seed_buyer ON COMMIT DROP AS
SELECT * FROM (VALUES
    ('Northwind Retail', 'Northwind Retail Ltd', 'Retailer', 'Northwind', 'United Kingdom', 'Olivia Hart',
     'sourcing@northwind.example.com', '+447700900123', 'https://northwind.example.com', 'Northwind Group', 'Europe',
     '14 Market Street, London EC2A 4NE', 'Key Account', '["BSCI","SEDEX","OEKO-TEX"]',
     'https://files.example.com/buyers/northwind', 'LC at sight', 'Intertek', 250000, 3.0, 'NW-V-1042',
     '01234567', 'GB123456789'),
    ('Bluepeak Apparel', 'Bluepeak Apparel GmbH', 'Brand owner', 'Bluepeak', 'Germany', 'Lukas Weber',
     'buying@bluepeak.example.com', '+4915123456789', 'https://bluepeak.example.com', 'Bluepeak Holding', 'Europe',
     'Hafenstrasse 22, 20457 Hamburg', 'Strategic', '["BSCI","GRS"]',
     'https://files.example.com/buyers/bluepeak', 'TT 45 days', 'SGS', 180000, 2.5, 'BP-V-2210',
     'HRB 123456', 'DE123456789'),
    ('Sunrise Kids', 'Sunrise Kids Inc', 'Brand owner', 'Sunrise', 'United States', 'Emily Carter',
     'orders@sunrisekids.example.com', '+12125550173', 'https://sunrisekids.example.com', 'Sunrise Brands', 'North America',
     '350 Fifth Avenue, New York, NY 10118', 'Growth', '["WRAP","OEKO-TEX"]',
     'https://files.example.com/buyers/sunrise', 'LC 60 days', 'Bureau Veritas', 120000, 4.0, 'SK-V-3307',
     'NY-5523190', '12-3456789'),
    ('Meridian Fashion', 'Meridian Fashion Corp', 'Retailer', 'Meridian', 'Canada', 'Noah Tremblay',
     'supply@meridian.example.com', '+14165550198', 'https://meridian.example.com', 'Meridian Group', 'North America',
     '100 King Street West, Toronto, ON M5X 1A9', 'Key Account', '["SEDEX","GOTS"]',
     'https://files.example.com/buyers/meridian', 'TT 30 days', 'QIMA', 200000, 2.0, 'MF-V-4418',
     'ON-1002345', '123456789RT0001')
) AS v(buyer_name, legal_name, client_type, brand, country, contact, email, phone, website, buyer_group, region,
       address, label, certs, doc_base, payment_terms, inspection_agency, insurance_limit, commission, vendor_code,
       registration_no, tax_id);

-- Texora360 Buyer ID, same format as models.BuyerCodeFor; legal entity,
-- registration and billing; Active (no approval step).
UPDATE public.buyers b SET
    buyer_code = 'BY-' || lpad(b.id::text, 4, '0'),
    client_type = s.client_type,
    client_legal_name = s.legal_name,
    registration_no = s.registration_no,
    tax_id = s.tax_id,
    vendor_code_at_buyer = s.vendor_code,
    website = s.website,
    buyer_group = s.buyer_group,
    region = s.region,
    registered_address = s.address,
    billing_address = s.address,
    billing_same_as_registered = true,
    label = s.label,
    status = '11_buyer_add',
    updated_at = now()
FROM seed_buyer s
WHERE b.buyer_name = s.buyer_name;

-- Contacts: one primary contact for both PO and Accounts Payable (the two
-- roles the minimum setup needs).
INSERT INTO public.buyer_contacts (buyer_id, contact_name, designation, department, email, telephone,
                                   roles, is_primary, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, s.contact, 'Sourcing Manager', 'Sourcing', s.email, s.phone,
       '["PO","AccountsPayable"]'::jsonb, true, 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

-- Manuals & documents: the buyer and test manuals are shared with
-- suppliers (they become bid attachments in a later change).
INSERT INTO public.buyer_documents (buyer_id, doc_type, title, doc_version, issue_date, effective_date, source,
                                    file_url, share_with_suppliers, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, d.doc_type, s.buyer_name || ' ' || d.doc_type, 'v1', '2026-01-01', '2026-01-01', 'Buyer portal',
       s.doc_base || d.file, d.shared, 1, true, 1, now(), now()
FROM seed_buyer s
JOIN public.buyers b ON b.buyer_name = s.buyer_name
CROSS JOIN (VALUES
    ('Agreement', '/agreement.pdf', false),
    ('Buyer Manual', '/buyer-manual.pdf', true),
    ('Test Manual', '/testing-manual.pdf', true),
    ('Packaging Manual', '/packaging-manual.pdf', false),
    ('Compliance Manual', '/compliance-manual.pdf', false),
    ('Quality Manual', '/quality-manual.pdf', false)
) AS d(doc_type, file, shared);

INSERT INTO public.buyer_certificate_requirements (buyer_id, requirement, required_condition,
                                                   ou_id, visibility, version, created_at, updated_at)
SELECT b.id, c.cert, 'Mandatory', 1, true, 1, now(), now()
FROM seed_buyer s
JOIN public.buyers b ON b.buyer_name = s.buyer_name
CROSS JOIN LATERAL jsonb_array_elements_text(s.certs::jsonb) AS c(cert);

INSERT INTO public.buyer_currencies (buyer_id, currency, reporting_currency, fx_rate, rate_date, rate_source,
                                     ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 'USD', 'USD', 1, '2026-01-01', 'Bangladesh Bank', 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_payment_terms (buyer_id, payment_terms, count_days_from, incoterm, incoterm_version,
                                        named_place, shipping_mode, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, s.payment_terms, 'Bill of lading date', 'FOB', 'Incoterms 2020', 'Chittagong', 'Sea',
       1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_other_charges (buyer_id, charge_type, rate, currency, charge_basis, valid_from, valid_until,
                                        ou_id, visibility, version, created_at, updated_at)
SELECT b.id, c.charge_type, c.rate, c.currency, c.basis, '2026-01-01', '2027-12-31', 1, true, 1, now(), now()
FROM seed_buyer s
JOIN public.buyers b ON b.buyer_name = s.buyer_name
CROSS JOIN LATERAL (VALUES
    ('Buying commission', s.commission, '', '% of FOB'),
    ('Bank charge', 0.25, '', '% of FOB'),
    ('Testing', 350, 'USD', 'Amount'),
    ('Inspection', 250, 'USD', 'Amount')
) AS c(charge_type, rate, currency, basis);

INSERT INTO public.buyer_insurance_policies (buyer_id, policy_ref, insurer, limit_type, buyer_limit, currency,
                                             cover_percent, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 'POL-' || b.buyer_code, 'Sadharan Bima Corporation', 'Credit limit', s.insurance_limit, 'USD', 90,
       1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_insurance_covers (buyer_id, policy_ref, start_date, expiry_date, used_cover, available_cover,
                                           ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 'POL-' || b.buyer_code, '2026-01-01', '2027-12-31', 0, 0, 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_quality_assessments (buyer_id, aql_level, initial_rating, assessed_by, assessment_date,
                                              ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 'AQL 2.5', 'A', 'Quality Team', '2026-01-15', 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_inspection_arrangements (buyer_id, conducted_by, agency, cost_borne_by, factory_share_percent,
                                                  ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 'Third party', s.inspection_agency, 'Buyer', 0, 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;


-- Buyer brands: the buyer's own brand plus sub-brands ----------------------
INSERT INTO public.buyer_brands (buyer_id, brand_name, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.brand_name, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Northwind'), ('Northwind Retail', 'Northwind Basics'), ('Northwind Retail', 'NW Active'),
    ('Bluepeak Apparel', 'Bluepeak'), ('Bluepeak Apparel', 'Bluepeak Outdoor'),
    ('Sunrise Kids', 'Sunrise'), ('Sunrise Kids', 'Sunrise Baby'),
    ('Meridian Fashion', 'Meridian'), ('Meridian Fashion', 'Meridian Studio'), ('Meridian Fashion', 'M-Denim')
) AS v(buyer_name, brand_name)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Brand codes <buyerCode>-B01, -B02, ... in row order (as Buyer.AssignBrandCodes).
UPDATE public.buyer_brands x
SET brand_code = b.buyer_code || '-B' || lpad(r.rn::text, 2, '0')
FROM (SELECT id, row_number() OVER (PARTITION BY buyer_id ORDER BY id) AS rn FROM public.buyer_brands) r,
     public.buyers b
WHERE x.id = r.id AND b.id = x.buyer_id;

-- Shipping destinations: the cities the seeded POs ship to -----------------
INSERT INTO public.buyer_shipping_destinations (buyer_id, destination_country, address, port_origin, port_destination,
                                                ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.country, v.address, 'Chittagong', v.port, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'United Kingdom', 'Northwind DC, Thurrock Park Way, Tilbury RM18 7HZ', 'London Gateway'),
    ('Northwind Retail', 'United States', 'Northwind US DC, 1 Harbor Road, Newark, NJ 07114', 'New York'),
    ('Bluepeak Apparel', 'United Kingdom', 'Bluepeak UK DC, Coventry Road, Birmingham B26 3QR', 'London Gateway'),
    ('Bluepeak Apparel', 'Germany', 'Bluepeak Logistik, Am Sandtorkai 5, 20457 Hamburg', 'Hamburg'),
    ('Sunrise Kids', 'Germany', 'Sunrise EU Hub, Kattwykstrasse 3, 21107 Hamburg', 'Hamburg'),
    ('Sunrise Kids', 'Canada', 'Sunrise Canada DC, 7100 Woodbine Ave, Markham, ON L3R 5J2', 'Toronto'),
    ('Meridian Fashion', 'United States', 'Meridian US DC, 500 Port Ivory Rd, Staten Island, NY 10303', 'New York'),
    ('Meridian Fashion', 'Canada', 'Meridian DC, 2 Bloor St W, Toronto, ON M4W 3E2', 'Toronto')
) AS v(buyer_name, country, address, port)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Size lists: departments = the seeded orders' departments -----------------
INSERT INTO public.buyer_size_lists (buyer_id, department, product_category, product_type, size_type,
                                     ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.department, v.category, v.product_type, v.size_type, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Shirt', 'Woven', 'Casual Shirt', 'Alpha'),
    ('Northwind Retail', 'T-Shirt', 'Knit', 'Crew Neck Tee', 'Alpha'),
    ('Northwind Retail', 'Pullover', 'Sweater', 'Crew Pullover', 'Alpha'),
    ('Bluepeak Apparel', 'Jacket', 'Outerwear', 'Padded Jacket', 'Alpha'),
    ('Bluepeak Apparel', 'Sweater', 'Sweater', 'Cable Knit', 'Alpha'),
    ('Sunrise Kids', 'Polo', 'Knit', 'Kids Polo', 'Numeric'),
    ('Sunrise Kids', 'Cardigan', 'Sweater', 'Kids Cardigan', 'Numeric'),
    ('Meridian Fashion', 'Trouser', 'Woven', 'Chino', 'Numeric'),
    ('Meridian Fashion', 'Hoodie', 'Knit', 'Pullover Hoodie', 'All')
) AS v(buyer_name, department, category, product_type, size_type)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Business info --------------------------------------------------------------
INSERT INTO public.buyer_business_infos (buyer_id, business_category, product_category, annual_business_turnover,
                                         annual_order_quantity, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.business_category, v.product_category, v.turnover, v.qty, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Retail', 'Woven', 'USD 12M', '480,000 pcs'),
    ('Northwind Retail', 'Retail', 'Knit', 'USD 8M', '650,000 pcs'),
    ('Bluepeak Apparel', 'Brand', 'Outerwear', 'USD 15M', '220,000 pcs'),
    ('Sunrise Kids', 'Brand', 'Kidswear', 'USD 6M', '540,000 pcs'),
    ('Meridian Fashion', 'Retail', 'Woven', 'USD 10M', '400,000 pcs'),
    ('Meridian Fashion', 'Retail', 'Knit', 'USD 5M', '300,000 pcs')
) AS v(buyer_name, business_category, product_category, turnover, qty)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Bank info --------------------------------------------------------------------
INSERT INTO public.buyer_bank_infos (buyer_id, bank_name, branch_name, account_holder_name, account_number,
                                     swift_code, currency, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.bank_name, v.branch, v.holder, v.account, v.swift, v.currency, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Barclays Bank', 'Canary Wharf', 'Northwind Retail Ltd', 'GB29NWBK60161331926819', 'BARCGB22', 'GBP'),
    ('Bluepeak Apparel', 'Deutsche Bank', 'Hamburg Mitte', 'Bluepeak Apparel GmbH', 'DE89370400440532013000', 'DEUTDEFF', 'EUR'),
    ('Sunrise Kids', 'Citibank', 'Fifth Avenue', 'Sunrise Kids Inc', '4802211873', 'CITIUS33', 'USD'),
    ('Meridian Fashion', 'Royal Bank of Canada', 'King Street', 'Meridian Fashion Corp', '0031234567', 'ROYCCAT2', 'CAD')
) AS v(buyer_name, bank_name, branch, holder, account, swift, currency)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Sampling requirements: stages in order, each prerequisite an earlier
-- stage (Buyer.Validate checks this; the chain will seed the cost sheet's
-- TNA) ------------------------------------------------------------------------
INSERT INTO public.buyer_sampling_requirements (buyer_id, sample_stage, qty, uom, color_wise, prerequisite1,
                                                needed_before_bulk, position, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.stage, v.qty, 'pcs', false, v.prereq, true, v.pos, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 1, 'Proto', 2, ''), ('Northwind Retail', 2, 'Fit', 3, 'Proto'), ('Northwind Retail', 3, 'PP', 4, 'Fit'),
    ('Bluepeak Apparel', 1, 'Proto', 2, ''), ('Bluepeak Apparel', 2, 'SMS', 6, 'Proto'),
    ('Sunrise Kids', 1, 'Fit', 3, ''), ('Sunrise Kids', 2, 'PP', 3, 'Fit'),
    ('Meridian Fashion', 1, 'Proto', 1, ''), ('Meridian Fashion', 2, 'Size Set', 5, 'Proto')
) AS v(buyer_name, pos, stage, qty, prereq)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Audit & compliance ---------------------------------------------------------------
INSERT INTO public.buyer_audit_compliances (buyer_id, audit_name, expiry_date, annual_cost,
                                            ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.audit_name, v.expiry, v.cost, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'BSCI', '2026-11-30', 2500), ('Northwind Retail', 'SEDEX SMETA', '2026-08-15', 1800),
    ('Bluepeak Apparel', 'BSCI', '2027-02-28', 2500), ('Bluepeak Apparel', 'GRS', '2026-12-31', 3200),
    ('Sunrise Kids', 'WRAP', '2026-10-31', 2000),
    ('Meridian Fashion', 'SEDEX SMETA', '2027-01-31', 1800), ('Meridian Fashion', 'GOTS', '2026-09-30', 3500)
) AS v(buyer_name, audit_name, expiry, cost)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Materials (free-text rows, the way the buyer form saves them today) ------------
INSERT INTO public.buyer_materials (buyer_id, material_id, default_price, currency, notes, is_active,
                                    material_name, department, item_category, sub_category, supplier_name, item_name,
                                    ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 0, v.price, 'USD', v.notes, true,
       v.material, v.department, v.category, v.sub_category, v.supplier, v.material,
       1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', '100% Cotton Poplin 40s', 'Shirt', 'Fabric', 'Woven', 'Delta Fabrics Ltd', 2.85, 'Nominated for all shirts'),
    ('Northwind Retail', '4-Hole Shirt Button 18L', 'Shirt', 'Trims', 'Button', 'Prime Trims Co', 0.02, ''),
    ('Bluepeak Apparel', 'Recycled Nylon Taslan', 'Jacket', 'Fabric', 'Woven', 'Delta Fabrics Ltd', 3.40, 'GRS certified only'),
    ('Bluepeak Apparel', 'YKK #5 Vislon Zipper', 'Jacket', 'Trims', 'Zipper', 'Prime Trims Co', 0.38, ''),
    ('Sunrise Kids', 'Cotton Pique 220 GSM', 'Polo', 'Fabric', 'Knit', 'Rainbow Knit Composite', 3.10, 'OEKO-TEX required'),
    ('Meridian Fashion', 'Stretch Twill 2/1', 'Trouser', 'Fabric', 'Woven', 'Delta Fabrics Ltd', 3.05, ''),
    ('Meridian Fashion', 'Brushed Fleece 300 GSM', 'Hoodie', 'Fabric', 'Knit', 'Rainbow Knit Composite', 3.60, '')
) AS v(buyer_name, material, department, category, sub_category, supplier, price, notes)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Suppliers --------------------------------------------------------------------
-- Draft rows are deliberately incomplete (Save as Draft skips the required
-- check); every submitted/active row has all red-star fields and documents.
INSERT INTO public.suppliers (
    supplier_name, email, phone_country_code, phone_number, website, employee_count, country, city,
    factory_type, year_established, address, status,
    pay_payment_terms, pay_credit_days, pay_credit_limit, pay_currency,
    bank_bank_name, bank_branch_name, bank_account_holder_name, bank_account_number,
    bank_swift_code, bank_bank_country, bank_currency,
    doc_trade_license_url, doc_tin_certificate_url, doc_bin_vat_certificate_url, doc_irc_certificate_url,
    doc_general_bond_license_url, doc_item_catalog_url, doc_bank_certificate_url, doc_agreement_url,
    doc_factory_audit_url, doc_business_profile_url,
    ou_id, visibility, version, created_at, updated_at)
SELECT v.name, v.email, v.cc, v.phone, v.website, v.employees, v.country, v.city,
       v.factory_type, v.year, v.address, v.status,
       v.terms, v.credit_days, v.credit_limit, v.currency,
       v.bank, v.branch, v.holder, v.account, v.swift, v.bank_country, v.currency,
       CASE WHEN v.docs THEN v.doc_base || '/trade-license.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/tin-certificate.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/bin-vat-certificate.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/irc-certificate.pdf' ELSE '' END,
       CASE WHEN v.bond THEN v.doc_base || '/general-bond-license.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/item-catalog.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/bank-certificate.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/agreement.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/factory-audit.pdf' ELSE '' END,
       CASE WHEN v.docs THEN v.doc_base || '/business-profile.pdf' ELSE '' END,
       1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'sales@deltafabrics.example.com', 'BD', '+880 1711-234567', 'https://deltafabrics.example.com',
     850, 'Bangladesh', 'Gazipur', 'Woven', 1996, 'Plot 12, BSCIC Industrial Area, Gazipur 1700',
     '12_supplier_active', 'Net 45', 45, 150000, 'USD',
     'City Bank PLC', 'Gulshan Avenue', 'Delta Fabrics Ltd', '1101234567001', 'CIBLBDDH', 'Bangladesh',
     true, true, 'https://files.example.com/suppliers/delta'),
    ('Rainbow Knit Composite', 'info@rainbowknit.example.com', 'BD', '+880 1819-456789', 'https://rainbowknit.example.com',
     1200, 'Bangladesh', 'Narayanganj', 'Knit', 2004, 'Kanchpur, Sonargaon, Narayanganj 1430',
     '12_supplier_active', 'Net 30', 30, 120000, 'USD',
     'Dutch-Bangla Bank PLC', 'Motijheel', 'Rainbow Knit Composite Ltd', '1051109876543', 'DBBLBDDH', 'Bangladesh',
     true, false, 'https://files.example.com/suppliers/rainbow'),
    ('Prime Trims Co', 'orders@primetrims.example.com', 'CN', '+86 755 2345 6789', 'https://primetrims.example.com',
     320, 'China', 'Shenzhen', 'Trims & Accessories', 2009, '88 Bao''an Avenue, Bao''an District, Shenzhen',
     '11_supplier_add', 'Net 60', 60, 60000, 'USD',
     'Bank of China', 'Shenzhen Branch', 'Prime Trims Co Ltd', '7458 2201 3344', 'BKCHCNBJ', 'China',
     true, false, 'https://files.example.com/suppliers/prime-trims'),
    ('Coastal Denim Mills', 'export@coastaldenim.example.com', 'IN', '+91 22 4012 3456', 'https://coastaldenim.example.com',
     640, 'India', 'Ahmedabad', 'Denim', 2001, 'Naroda GIDC, Phase 2, Ahmedabad 382330',
     '11_supplier_add', 'Net 45', 45, 90000, 'USD',
     'HDFC Bank', 'Ashram Road', 'Coastal Denim Mills Pvt Ltd', '50200012345678', 'HDFCINBB', 'India',
     true, true, 'https://files.example.com/suppliers/coastal-denim'),
    ('Saigon Outerwear JSC', 'contact@saigonouterwear.example.com', 'VN', '+84 28 3822 1234', '',
     0, 'Vietnam', 'Ho Chi Minh City', 'Outerwear', 0, '',
     '10_supplier_draft', '', 0, 0, '',
     '', '', '', '', '', '', false, false, 'https://files.example.com/suppliers/saigon'),
    ('Golden Thread Sweaters', '', 'BD', '', '',
     400, 'Bangladesh', 'Dhaka', 'Sweater', 2012, 'Ashulia, Savar, Dhaka',
     '10_supplier_draft', 'Net 30', 30, 0, 'USD',
     '', '', '', '', '', '', false, false, 'https://files.example.com/suppliers/golden-thread')
) AS v(name, email, cc, phone, website, employees, country, city, factory_type, year, address, status,
       terms, credit_days, credit_limit, currency, bank, branch, holder, account, swift, bank_country,
       docs, bond, doc_base);

INSERT INTO public.supplier_business_configs (supplier_id, item_category, item_sub_category, item_name,
                                              monthly_capacity_qty, ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.category, v.sub_category, v.item_name, v.capacity, 1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'Woven', 'Shirting', 'Cotton Poplin 40s', 450000),
    ('Delta Fabrics Ltd', 'Woven', 'Bottom Weight', 'Stretch Twill 2/1', 300000),
    ('Rainbow Knit Composite', 'Knit', 'Single Jersey', 'Cotton Jersey 180 GSM', 600000),
    ('Rainbow Knit Composite', 'Knit', 'Fleece', 'Brushed Fleece 300 GSM', 250000),
    ('Prime Trims Co', 'Trims', 'Button', '4-Hole Shirt Button 18L', 5000000),
    ('Prime Trims Co', 'Trims', 'Zipper', 'YKK #5 Vislon Zipper', 800000),
    ('Coastal Denim Mills', 'Denim', 'Rigid', '12 oz Rigid Denim', 350000),
    ('Coastal Denim Mills', 'Denim', 'Stretch', '10.5 oz Stretch Denim', 280000),
    ('Saigon Outerwear JSC', 'Outerwear', 'Padded', 'Padded Jacket', 40000)
) AS v(supplier, category, sub_category, item_name, capacity)
JOIN public.suppliers s ON s.supplier_name = v.supplier;

INSERT INTO public.supplier_certifications (supplier_id, certificate_name, expiry_date, certificate_file_url,
                                            ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.certificate, v.expiry, v.file_url, 1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'OEKO-TEX Standard 100', '2027-03-31', 'https://files.example.com/suppliers/delta/oeko-tex.pdf'),
    ('Delta Fabrics Ltd', 'BSCI', '2026-12-31', 'https://files.example.com/suppliers/delta/bsci.pdf'),
    ('Rainbow Knit Composite', 'GOTS', '2027-01-31', 'https://files.example.com/suppliers/rainbow/gots.pdf'),
    ('Rainbow Knit Composite', 'WRAP', '2026-10-31', 'https://files.example.com/suppliers/rainbow/wrap.pdf'),
    ('Prime Trims Co', 'OEKO-TEX Standard 100', '2026-11-30', 'https://files.example.com/suppliers/prime-trims/oeko-tex.pdf'),
    ('Coastal Denim Mills', 'GRS', '2027-05-31', 'https://files.example.com/suppliers/coastal-denim/grs.pdf'),
    ('Coastal Denim Mills', 'SEDEX SMETA', '2026-09-30', 'https://files.example.com/suppliers/coastal-denim/smeta.pdf')
) AS v(supplier, certificate, expiry, file_url)
JOIN public.suppliers s ON s.supplier_name = v.supplier;

INSERT INTO public.supplier_nominations (supplier_id, product_category, product_sub_category, buyer_name, brand,
                                         nomination_letter_url, nomination_validity_date,
                                         ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.category, v.sub_category, v.buyer, v.brand, v.letter_url, v.valid_until, 1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'Woven', 'Shirt', 'Northwind Retail', 'Northwind', 'https://files.example.com/suppliers/delta/nomination-northwind.pdf', '2026-12-31'),
    ('Delta Fabrics Ltd', 'Woven', 'Trouser', 'Meridian Fashion', 'Meridian', 'https://files.example.com/suppliers/delta/nomination-meridian.pdf', '2027-06-30'),
    ('Rainbow Knit Composite', 'Knit', 'Polo', 'Sunrise Kids', 'Sunrise', 'https://files.example.com/suppliers/rainbow/nomination-sunrise.pdf', '2026-12-31'),
    ('Prime Trims Co', 'Trims', 'Zipper', 'Bluepeak Apparel', 'Bluepeak Outdoor', 'https://files.example.com/suppliers/prime-trims/nomination-bluepeak.pdf', '2027-03-31')
) AS v(supplier, category, sub_category, buyer, brand, letter_url, valid_until)
JOIN public.suppliers s ON s.supplier_name = v.supplier;

-- Efficiency Report — Other Data -------------------------------------------------
INSERT INTO public.efficiency_other (dollar_rate, prod_cost_machine_per_month, work_day_month, work_hrs_day,
                                     ou_id, visibility, version, created_at, updated_at)
VALUES (122.0, 3800.0, 26, 10, 1, true, 1, now(), now());

-- Row counts, for a quick check when run through psql.
SELECT 'buyers (completed)' AS table_name, count(*) FROM public.buyers WHERE buyer_group IS NOT NULL
UNION ALL SELECT 'buyer_brands', count(*) FROM public.buyer_brands
UNION ALL SELECT 'buyer_shipping_destinations', count(*) FROM public.buyer_shipping_destinations
UNION ALL SELECT 'buyer_size_lists', count(*) FROM public.buyer_size_lists
UNION ALL SELECT 'buyer_materials', count(*) FROM public.buyer_materials
UNION ALL SELECT 'suppliers', count(*) FROM public.suppliers
UNION ALL SELECT 'supplier_business_configs', count(*) FROM public.supplier_business_configs
UNION ALL SELECT 'efficiency_other', count(*) FROM public.efficiency_other;

-- Every row above has an owner but no group (ou_gid). Group-scoped roles —
-- IE, Audit, CEO — can't see a row outside their groups, so put each in its
-- owner's group, or the Default group (same as migration 0053).
DO $$
DECLARE
    t text;
    default_gid bigint;
BEGIN
    SELECT id INTO default_gid FROM public.groups WHERE parent_group_id = 0 AND name = 'Default' LIMIT 1;
    IF default_gid IS NULL THEN
        RETURN;
    END IF;
    FOR t IN
        SELECT c.table_name
        FROM information_schema.columns c
        JOIN information_schema.tables tb
          ON tb.table_schema = c.table_schema AND tb.table_name = c.table_name AND tb.table_type = 'BASE TABLE'
        JOIN information_schema.columns o
          ON o.table_schema = c.table_schema AND o.table_name = c.table_name AND o.column_name = 'ou_id'
        WHERE c.table_schema = 'public' AND c.column_name = 'ou_gid'
          AND c.table_name NOT IN ('groups', 'roles', 'permissions', 'assignments', 'group_members', 'resource_grants')
    LOOP
        EXECUTE format(
            'UPDATE public.%I x SET ou_gid = COALESCE(
                 (SELECT u.group_id FROM public.users u JOIN public.groups g ON g.id = u.group_id
                  WHERE u.id = x.ou_id AND u.group_id > 0), $1)
             WHERE x.ou_gid IS NULL OR x.ou_gid = 0', t) USING default_gid;
    END LOOP;
END $$;

COMMIT;
