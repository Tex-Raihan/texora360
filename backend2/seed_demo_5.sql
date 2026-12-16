-- SMALL SAMPLE dataset: 5 linked rows in each core table, for quick local
-- testing. A lighter alternative to seed_capacity_2025_2026.sql +
-- seed_demo_masterdata.sql (21 months of orders) — run this INSTEAD of
-- those two, not after them. Values are made up.
--
--   go run ./cmd/runsql seed_demo_5.sql
--   go run ./cmd/runsql -dry-run seed_demo_5.sql   (check without writing)
--
-- What it creates, all linked to each other:
--   * 5 factories, each with one month of capacity and performance (Nov 2026)
--   * 5 buyers with every Add Buyer red-star field filled, plus one row in
--     each buyer child grid (brand, shipping destination, size list,
--     business info, bank info, sampling requirement, audit, material,
--     and the finance, insurance, quality and inspection grids)
--   * 5 order book styles (one per buyer, each at its own factory), each
--     with one confirmed PO
--   * 5 order projections (pipeline orders, type 'projection')
--   * 5 active suppliers, each with one business config, certification and
--     buyer nomination
--   * 1 efficiency_other row (it's a single settings row, not a list)
--
-- It is a full replace of THOSE tables: their rows are deleted first, in
-- FK-safe order, so re-running gives the same 5 rows instead of 10.
--
-- ou_id is 1 on every row — the AUTH_DISABLED caller — so the rows show in
-- the app's default lists (see seed_capacity_2025_2026.sql's header).

BEGIN;

DELETE FROM public.order_projections;
DELETE FROM public.po_orderbook;
DELETE FROM public.orderbook;
DELETE FROM public.monthly_performance;
DELETE FROM public.monthly_capacity;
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
DELETE FROM public.buyers;
DELETE FROM public.factories;
DELETE FROM public.supplier_nominations;
DELETE FROM public.supplier_certifications;
DELETE FROM public.supplier_business_configs;
DELETE FROM public.suppliers;
DELETE FROM public.efficiency_other;

-- Factories --------------------------------------------------------------
INSERT INTO public.factories (full_name, short_name, ou_id, visibility, version, created_at, updated_at) VALUES
    ('Apex Garments Ltd', 'APEX', 1, true, 1, now(), now()),
    ('Northfield Knitwear Ltd', 'NFK', 1, true, 1, now(), now()),
    ('Silverline Sweaters Ltd', 'SLS', 1, true, 1, now(), now()),
    ('Riverside Denim Ltd', 'RVD', 1, true, 1, now(), now()),
    ('Harbour Outerwear Ltd', 'HBO', 1, true, 1, now(), now());

-- Monthly capacity / performance: Nov 2026, one row per factory ------------
-- total_monthly_capacity uses models.MonthlyCapacity.BeforeSave's formula.
INSERT INTO public.monthly_capacity (
    factory_id, year, month, working_days, sewing_lines, machines_per_line,
    manpower_per_line, working_hours_day, line_efficiency_pct,
    total_monthly_capacity, updated_by, ou_id, visibility, version, created_at, updated_at
)
SELECT f.id, 2026, 11, v.working_days, v.sewing_lines, v.machines_per_line,
       v.manpower_per_line, v.working_hours_day, v.line_efficiency_pct,
       v.manpower_per_line * v.sewing_lines * v.working_hours_day * 60
           * v.working_days * v.line_efficiency_pct / 100,
       1, 1, true, 1, now(), now()
FROM (VALUES
    ('APEX', 26, 14, 28, 48, 10.0, 72.0),
    ('NFK', 26, 12, 24, 40, 10.0, 70.0),
    ('SLS', 26, 8, 20, 32, 10.0, 65.0),
    ('RVD', 25, 10, 26, 44, 10.0, 68.0),
    ('HBO', 25, 9, 30, 50, 10.0, 62.0)
) AS v(factory, working_days, sewing_lines, machines_per_line, manpower_per_line,
       working_hours_day, line_efficiency_pct)
JOIN public.factories f ON f.short_name = v.factory;

INSERT INTO public.monthly_performance (
    factory_id, year, month, utilization_pct, working_hours, epm_usd, smv,
    machine_earning_usd, sales_musd, cogs_musd, expense_musd, others_musd,
    updated_by, ou_id, visibility, version, created_at, updated_at
)
SELECT f.id, 2026, 11, v.utilization, 10.0, v.epm, v.smv, v.machine_earning,
       v.sales, v.cogs, v.expense, v.others, 1, 1, true, 1, now(), now()
FROM (VALUES
    ('APEX', 74.0, 0.13, 15.0, 35.0, 2.9, 1.80, 0.34, 0.11),
    ('NFK', 72.0, 0.12, 11.0, 33.5, 2.4, 1.50, 0.29, 0.09),
    ('SLS', 68.0, 0.15, 28.5, 31.0, 1.8, 1.12, 0.22, 0.07),
    ('RVD', 70.0, 0.14, 19.0, 34.0, 2.2, 1.38, 0.27, 0.08),
    ('HBO', 66.0, 0.16, 24.0, 36.5, 2.0, 1.25, 0.25, 0.08)
) AS v(factory, utilization, epm, smv, machine_earning, sales, cogs, expense, others)
JOIN public.factories f ON f.short_name = v.factory;

-- Buyers: every Add Buyer red-star field filled, and the minimum setup
-- (models.BuyerSetup) met, so all five are Active and selectable ----------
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
     'ON-1002345', '123456789RT0001'),
    ('Coral Coast Outfitters', 'Coral Coast Outfitters Pty Ltd', 'Retailer', 'Coral Coast', 'Australia', 'Mia Nguyen',
     'buying@coralcoast.example.com', '+61291234567', 'https://coralcoast.example.com', 'Coral Coast Group', 'Oceania',
     '200 George Street, Sydney NSW 2000', 'Growth', '["BSCI","WRAP"]',
     'https://files.example.com/buyers/coral-coast', 'TT 60 days', 'Intertek', 150000, 2.5, 'CC-V-5521',
     'ACN 123 456 789', '51824753556')
) AS v(buyer_name, legal_name, client_type, brand, country, contact, email, phone, website, buyer_group, region,
       address, label, certs, doc_base, payment_terms, inspection_agency, insurance_limit, commission, vendor_code,
       registration_no, tax_id);

INSERT INTO public.buyers (buyer_name, country, status, ou_id, visibility, version, created_at, updated_at)
SELECT s.buyer_name, s.country, '11_buyer_add', 1, true, 1, now(), now()
FROM seed_buyer s;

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

-- Buyer child grids: one row per buyer in each ---------------------------
INSERT INTO public.buyer_brands (buyer_id, brand_name, brand_code, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, s.brand, b.buyer_code || '-B01', 1, true, 1, now(), now()
FROM seed_buyer s JOIN public.buyers b ON b.buyer_name = s.buyer_name;

INSERT INTO public.buyer_shipping_destinations (buyer_id, destination_country, address, port_origin, port_destination,
                                                ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.country, v.address, 'Chittagong', v.port, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'United Kingdom', 'Northwind DC, Thurrock Park Way, Tilbury RM18 7HZ', 'London Gateway'),
    ('Bluepeak Apparel', 'Germany', 'Bluepeak Logistik, Am Sandtorkai 5, 20457 Hamburg', 'Hamburg'),
    ('Sunrise Kids', 'United States', 'Sunrise US DC, 1 Harbor Road, Newark, NJ 07114', 'New York'),
    ('Meridian Fashion', 'Canada', 'Meridian DC, 2 Bloor St W, Toronto, ON M4W 3E2', 'Toronto'),
    ('Coral Coast Outfitters', 'Australia', 'Coral Coast DC, 12 Port Drive, Port Botany NSW 2036', 'Sydney')
) AS v(buyer_name, country, address, port)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Departments match the order book styles below.
INSERT INTO public.buyer_size_lists (buyer_id, department, product_category, product_type, size_type,
                                     ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.department, v.category, v.product_type, v.size_type, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Shirt', 'Woven', 'Casual Shirt', 'Alpha'),
    ('Bluepeak Apparel', 'Jacket', 'Outerwear', 'Padded Jacket', 'Alpha'),
    ('Sunrise Kids', 'Polo', 'Knit', 'Kids Polo', 'Numeric'),
    ('Meridian Fashion', 'Trouser', 'Woven', 'Chino', 'Numeric'),
    ('Coral Coast Outfitters', 'Sweater', 'Sweater', 'Crew Pullover', 'Alpha')
) AS v(buyer_name, department, category, product_type, size_type)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

INSERT INTO public.buyer_business_infos (buyer_id, business_category, product_category, annual_business_turnover,
                                         annual_order_quantity, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.business_category, v.product_category, v.turnover, v.qty, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Retail', 'Woven', 'USD 12M', '480,000 pcs'),
    ('Bluepeak Apparel', 'Brand', 'Outerwear', 'USD 15M', '220,000 pcs'),
    ('Sunrise Kids', 'Brand', 'Kidswear', 'USD 6M', '540,000 pcs'),
    ('Meridian Fashion', 'Retail', 'Woven', 'USD 10M', '400,000 pcs'),
    ('Coral Coast Outfitters', 'Retail', 'Sweater', 'USD 7M', '260,000 pcs')
) AS v(buyer_name, business_category, product_category, turnover, qty)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

INSERT INTO public.buyer_bank_infos (buyer_id, bank_name, branch_name, account_holder_name, account_number,
                                     swift_code, currency, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.bank_name, v.branch, v.holder, v.account, v.swift, v.currency, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Barclays Bank', 'Canary Wharf', 'Northwind Retail Ltd', 'GB29NWBK60161331926819', 'BARCGB22', 'GBP'),
    ('Bluepeak Apparel', 'Deutsche Bank', 'Hamburg Mitte', 'Bluepeak Apparel GmbH', 'DE89370400440532013000', 'DEUTDEFF', 'EUR'),
    ('Sunrise Kids', 'Citibank', 'Fifth Avenue', 'Sunrise Kids Inc', '4802211873', 'CITIUS33', 'USD'),
    ('Meridian Fashion', 'Royal Bank of Canada', 'King Street', 'Meridian Fashion Corp', '0031234567', 'ROYCCAT2', 'CAD'),
    ('Coral Coast Outfitters', 'Westpac', 'George Street', 'Coral Coast Outfitters Pty Ltd', '032000123456', 'WPACAU2S', 'AUD')
) AS v(buyer_name, bank_name, branch, holder, account, swift, currency)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

INSERT INTO public.buyer_sampling_requirements (buyer_id, sample_stage, qty, uom, color_wise, needed_before_bulk, position,
                                                ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.sample_type, v.qty, 'pcs', false, true, 1, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Proto', 2),
    ('Bluepeak Apparel', 'SMS', 6),
    ('Sunrise Kids', 'Fit', 3),
    ('Meridian Fashion', 'Size Set', 5),
    ('Coral Coast Outfitters', 'PP', 4)
) AS v(buyer_name, sample_type, qty)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

INSERT INTO public.buyer_audit_compliances (buyer_id, audit_name, expiry_date, annual_cost,
                                            ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.audit_name, v.expiry, v.cost, 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'BSCI', '2027-11-30', 2500),
    ('Bluepeak Apparel', 'GRS', '2027-12-31', 3200),
    ('Sunrise Kids', 'WRAP', '2027-10-31', 2000),
    ('Meridian Fashion', 'GOTS', '2027-09-30', 3500),
    ('Coral Coast Outfitters', 'SEDEX SMETA', '2027-06-30', 1800)
) AS v(buyer_name, audit_name, expiry, cost)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Materials (free-text rows, the way the buyer form saves them today).
INSERT INTO public.buyer_materials (buyer_id, material_id, default_price, currency, notes, is_active,
                                    material_name, department, item_category, sub_category, supplier_name, item_name,
                                    ou_id, visibility, version, created_at, updated_at)
SELECT b.id, 0, v.price, 'USD', v.notes, true,
       v.material, v.department, v.category, v.sub_category, v.supplier, v.material,
       1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', '100% Cotton Poplin 40s', 'Shirt', 'Fabric', 'Woven', 'Delta Fabrics Ltd', 2.85, 'Nominated for all shirts'),
    ('Bluepeak Apparel', 'YKK #5 Vislon Zipper', 'Jacket', 'Trims', 'Zipper', 'Prime Trims Co', 0.38, ''),
    ('Sunrise Kids', 'Cotton Pique 220 GSM', 'Polo', 'Fabric', 'Knit', 'Rainbow Knit Composite', 3.10, 'OEKO-TEX required'),
    ('Meridian Fashion', '10.5 oz Stretch Denim', 'Trouser', 'Fabric', 'Denim', 'Coastal Denim Mills', 3.25, ''),
    ('Coral Coast Outfitters', 'Merino Blend Yarn 2/28', 'Sweater', 'Yarn', 'Wool Blend', 'Golden Thread Sweaters', 6.40, 'Mulesing-free wool only')
) AS v(buyer_name, material, department, category, sub_category, supplier, price, notes)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Order Book: one style per buyer, each at its own factory -----------------
INSERT INTO public.orderbook (buyer_id, buyer_name, brand, style_num, factory, planed_line,
                              fob, smv, cm, department, status, size, colour,
                              ou_id, visibility, version, created_at, updated_at)
SELECT b.id, b.buyer_name, (SELECT bb.brand_name FROM public.buyer_brands bb WHERE bb.buyer_id = b.id ORDER BY bb.id LIMIT 1),
       v.style_num, f.short_name, v.planed_line,
       v.fob, v.smv, v.cm, v.department, '21_order_create',
       '["S","M","L","XL"]'::jsonb, '["Navy","White"]'::jsonb,
       1, true, 1, now(), now()
FROM (VALUES
    ('APX-1001', 'APEX', 'Shirt', 'Northwind Retail', 15.0, 6.2, 1.9, 5),
    ('HBO-5001', 'HBO', 'Jacket', 'Bluepeak Apparel', 24.0, 10.5, 3.1, 4),
    ('NFK-2001', 'NFK', 'Polo', 'Sunrise Kids', 11.0, 5.1, 1.55, 3),
    ('RVD-4001', 'RVD', 'Trouser', 'Meridian Fashion', 19.0, 8.4, 2.4, 4),
    ('SLS-3001', 'SLS', 'Sweater', 'Coral Coast Outfitters', 28.5, 13.5, 4.1, 2)
) AS v(style_num, factory_short, department, buyer, smv, fob, cm, planed_line)
JOIN public.factories f ON f.short_name = v.factory_short
JOIN public.buyers b ON b.buyer_name = v.buyer;

-- PO Order Book: one confirmed PO per style ---------------------------------
INSERT INTO public.po_orderbook (order_book_id, buyer_id, buyer_name, po_number, destination,
                                 pcd, ship_date, matrix, ou_id, visibility, version, created_at, updated_at)
SELECT o.id, o.buyer_id, o.buyer_name, v.po_number, v.destination, v.pcd, v.ship_date,
       jsonb_build_array(
           jsonb_build_object('colour', 'Navy',  'size', 'Assorted', 'qty', v.qty_a, 'orderQty', v.qty_a),
           jsonb_build_object('colour', 'White', 'size', 'Assorted', 'qty', v.qty_b, 'orderQty', v.qty_b)),
       1, true, 1, now(), now()
FROM (VALUES
    ('APX-1001', 'PO-APX-1001-202611', 'London', '2026-11-10', '2026-11-28', 1200, 900),
    ('HBO-5001', 'PO-HBO-5001-202611', 'Hamburg', '2026-11-12', '2026-12-02', 800, 600),
    ('NFK-2001', 'PO-NFK-2001-202611', 'New York', '2026-11-15', '2026-12-05', 1500, 1100),
    ('RVD-4001', 'PO-RVD-4001-202612', 'Toronto', '2026-12-01', '2026-12-20', 1000, 800),
    ('SLS-3001', 'PO-SLS-3001-202612', 'Sydney', '2026-12-05', '2026-12-28', 600, 450)
) AS v(style_num, po_number, destination, pcd, ship_date, qty_a, qty_b)
JOIN public.orderbook o ON o.style_num = v.style_num;

-- Order Projections: pipeline orders, one per buyer --------------------------
-- projection_number is 'PN-<id>' (migration 0018's convention), so the id is
-- drawn first.
WITH rows AS (
    SELECT v.*, nextval(pg_get_serial_sequence('order_projections', 'id')) AS new_id
    FROM (VALUES
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1002', 'Shirt', 'repeat_order', 'awaiting_po', 1800, '2027-01-10', '2027-01-30', 6.4, 1.95, 15.2, 0.13, 35.0),
        ('HBO', 'Bluepeak Apparel', 'Bluepeak', 'HBO-5002', 'Jacket', 'new_order', 'in_discussion', 900, '2027-01-15', '2027-02-05', 10.8, 3.2, 24.5, 0.16, 36.5),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2002', 'Polo', 'dev_to_convert_costing', 'in_discussion', 2400, '2027-01-20', '2027-02-10', 5.2, 1.6, 11.2, 0.12, 33.5),
        ('RVD', 'Meridian Fashion', 'Meridian', 'RVD-4002', 'Trouser', 'repeat_order', 'awaiting_po', 1600, '2027-02-01', '2027-02-20', 8.6, 2.5, 19.4, 0.14, 34.0),
        ('SLS', 'Coral Coast Outfitters', 'Coral Coast', 'SLS-3002', 'Cardigan', 'new_order', 'awaiting_po', 700, '2027-02-10', '2027-03-05', 15.2, 4.6, 30.0, 0.15, 31.0)
    ) AS v(factory, buyer, brand, style, product, order_type, order_status, qty, pcd, delivery,
           fob, cm, smv, epm, machine_earning)
)
INSERT INTO public.order_projections (id, projection_number, type, buyer_id, buyer_name, brand, style, product,
                                      factory, order_type, order_status, is_cancelled, action_status,
                                      order_qty, pcd_date, delivery_date, fob, cm, smv, epm, productivity,
                                      machine_earning, ou_id, visibility, version, created_at, updated_at)
SELECT r.new_id, 'PN-' || r.new_id, 'projection', b.id, b.buyer_name, r.brand, r.style, r.product,
       f.short_name, r.order_type, r.order_status, false, '',
       r.qty, r.pcd, r.delivery, r.fob, r.cm, r.smv, r.epm, 0,
       r.machine_earning, 1, true, 1, now(), now()
FROM rows r
JOIN public.factories f ON f.short_name = r.factory
JOIN public.buyers b ON b.buyer_name = r.buyer;

-- Suppliers: all active, with every red-star field and document -----------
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
       v.factory_type, v.year, v.address, '12_supplier_active',
       v.terms, v.credit_days, v.credit_limit, 'USD',
       v.bank, v.branch, v.name, v.account, v.swift, v.country, 'USD',
       v.doc_base || '/trade-license.pdf', v.doc_base || '/tin-certificate.pdf',
       v.doc_base || '/bin-vat-certificate.pdf', v.doc_base || '/irc-certificate.pdf',
       v.doc_base || '/general-bond-license.pdf', v.doc_base || '/item-catalog.pdf',
       v.doc_base || '/bank-certificate.pdf', v.doc_base || '/agreement.pdf',
       v.doc_base || '/factory-audit.pdf', v.doc_base || '/business-profile.pdf',
       1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'sales@deltafabrics.example.com', 'BD', '+880 1711-234567', 'https://deltafabrics.example.com',
     850, 'Bangladesh', 'Gazipur', 'Woven', 1996, 'Plot 12, BSCIC Industrial Area, Gazipur 1700',
     'Net 45', 45, 150000, 'City Bank PLC', 'Gulshan Avenue', '1101234567001', 'CIBLBDDH',
     'https://files.example.com/suppliers/delta'),
    ('Rainbow Knit Composite', 'info@rainbowknit.example.com', 'BD', '+880 1819-456789', 'https://rainbowknit.example.com',
     1200, 'Bangladesh', 'Narayanganj', 'Knit', 2004, 'Kanchpur, Sonargaon, Narayanganj 1430',
     'Net 30', 30, 120000, 'Dutch-Bangla Bank PLC', 'Motijheel', '1051109876543', 'DBBLBDDH',
     'https://files.example.com/suppliers/rainbow'),
    ('Prime Trims Co', 'orders@primetrims.example.com', 'CN', '+86 755 2345 6789', 'https://primetrims.example.com',
     320, 'China', 'Shenzhen', 'Trims & Accessories', 2009, '88 Bao''an Avenue, Bao''an District, Shenzhen',
     'Net 60', 60, 60000, 'Bank of China', 'Shenzhen Branch', '7458 2201 3344', 'BKCHCNBJ',
     'https://files.example.com/suppliers/prime-trims'),
    ('Coastal Denim Mills', 'export@coastaldenim.example.com', 'IN', '+91 22 4012 3456', 'https://coastaldenim.example.com',
     640, 'India', 'Ahmedabad', 'Denim', 2001, 'Naroda GIDC, Phase 2, Ahmedabad 382330',
     'Net 45', 45, 90000, 'HDFC Bank', 'Ashram Road', '50200012345678', 'HDFCINBB',
     'https://files.example.com/suppliers/coastal-denim'),
    ('Golden Thread Sweaters', 'hello@goldenthread.example.com', 'BD', '+880 1912-345678', 'https://goldenthread.example.com',
     400, 'Bangladesh', 'Dhaka', 'Sweater', 2012, 'Ashulia, Savar, Dhaka 1341',
     'Net 30', 30, 70000, 'BRAC Bank PLC', 'Savar', '1501202345678001', 'BRAKBDDH',
     'https://files.example.com/suppliers/golden-thread')
) AS v(name, email, cc, phone, website, employees, country, city, factory_type, year, address,
       terms, credit_days, credit_limit, bank, branch, account, swift, doc_base);

INSERT INTO public.supplier_business_configs (supplier_id, item_category, item_sub_category, item_name,
                                              monthly_capacity_qty, ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.category, v.sub_category, v.item_name, v.capacity, 1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'Woven', 'Shirting', 'Cotton Poplin 40s', 450000),
    ('Rainbow Knit Composite', 'Knit', 'Pique', 'Cotton Pique 220 GSM', 600000),
    ('Prime Trims Co', 'Trims', 'Zipper', 'YKK #5 Vislon Zipper', 800000),
    ('Coastal Denim Mills', 'Denim', 'Stretch', '10.5 oz Stretch Denim', 280000),
    ('Golden Thread Sweaters', 'Yarn', 'Wool Blend', 'Merino Blend Yarn 2/28', 90000)
) AS v(supplier, category, sub_category, item_name, capacity)
JOIN public.suppliers s ON s.supplier_name = v.supplier;

INSERT INTO public.supplier_certifications (supplier_id, certificate_name, expiry_date, certificate_file_url,
                                            ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.certificate, v.expiry, 'https://files.example.com/suppliers/' || v.slug || '/certificate.pdf',
       1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'delta', 'OEKO-TEX Standard 100', '2027-03-31'),
    ('Rainbow Knit Composite', 'rainbow', 'GOTS', '2027-01-31'),
    ('Prime Trims Co', 'prime-trims', 'OEKO-TEX Standard 100', '2027-05-31'),
    ('Coastal Denim Mills', 'coastal-denim', 'GRS', '2027-05-31'),
    ('Golden Thread Sweaters', 'golden-thread', 'Responsible Wool Standard', '2027-08-31')
) AS v(supplier, slug, certificate, expiry)
JOIN public.suppliers s ON s.supplier_name = v.supplier;

-- Each supplier is nominated by the buyer whose material it supplies.
INSERT INTO public.supplier_nominations (supplier_id, product_category, product_sub_category, buyer_name, brand,
                                         nomination_letter_url, nomination_validity_date,
                                         ou_id, visibility, version, created_at, updated_at)
SELECT s.id, v.category, v.sub_category, b.buyer_name, (SELECT bb.brand_name FROM public.buyer_brands bb WHERE bb.buyer_id = b.id ORDER BY bb.id LIMIT 1),
       'https://files.example.com/suppliers/nominations/' || replace(lower(s.supplier_name), ' ', '-') || '.pdf',
       '2027-12-31', 1, true, 1, now(), now()
FROM (VALUES
    ('Delta Fabrics Ltd', 'Northwind Retail', 'Woven', 'Shirt'),
    ('Prime Trims Co', 'Bluepeak Apparel', 'Trims', 'Jacket'),
    ('Rainbow Knit Composite', 'Sunrise Kids', 'Knit', 'Polo'),
    ('Coastal Denim Mills', 'Meridian Fashion', 'Denim', 'Trouser'),
    ('Golden Thread Sweaters', 'Coral Coast Outfitters', 'Sweater', 'Sweater')
) AS v(supplier, buyer, category, sub_category)
JOIN public.suppliers s ON s.supplier_name = v.supplier
JOIN public.buyers b ON b.buyer_name = v.buyer;

-- Efficiency Report — Other Data (a single settings row) ---------------------
INSERT INTO public.efficiency_other (dollar_rate, prod_cost_machine_per_month, work_day_month, work_hrs_day,
                                     ou_id, visibility, version, created_at, updated_at)
VALUES (122.0, 3800.0, 26, 10, 1, true, 1, now(), now());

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
