-- SAMPLE data for the Capacity Board: Jan 2025 - Sep 2026 (21 months),
-- 3 factories each with its own, non-overlapping set of styles, with
-- confirmed orders (Order Book/PO), pipeline (Order Projection) and Block
-- Capacity entries in EVERY one of the 21 months, not just a few.
-- Supersedes seed_capacity_aug_sep_2026.sql / seed_capacity_orders_aug_sep_2026.sql
-- (removed) -- values are made up for testing, replace with real figures.
--
--   psql -h <host> -U <user> -d <db> -f seed_capacity_2025_2026.sql
--
-- Deletes every row of the capacity-board tables first (factories, buyers,
-- buyer_brands,
-- monthly_capacity, monthly_performance, orderbook, po_orderbook,
-- order_projections), in FK-safe order, then inserts the fresh dataset --
-- this is a full replace, not a merge, unlike the two files it replaces.
--
-- ou_id is 1 on every row -- AUTH_DISABLED's fixed caller (authz/
-- middleware.go's disabledClaims, UserID 1) -- so the seeded rows show up
-- under the app's default "mine" list scope (GenericService.ListMine
-- filters WHERE ou_id = caller id; see internal/platform/dbmodel/repo.go).
-- The Capacity Board itself reads these tables directly with no such
-- scoping, so it would have summed the data regardless of ou_id -- this
-- only affects what the Order Book / Order Projection / Company / Buyer
-- list pages show.
--
-- total_monthly_capacity uses the same formula as
-- models.MonthlyCapacity.BeforeSave (migration 0027):
--   manpower_per_line * sewing_lines * working_hours_day * 60 * working_days
--     * line_efficiency_pct / 100

BEGIN;

DELETE FROM public.order_projections;
DELETE FROM public.po_orderbook;
DELETE FROM public.orderbook;
DELETE FROM public.monthly_performance;
DELETE FROM public.monthly_capacity;
DELETE FROM public.buyer_brands;
DELETE FROM public.buyers;
DELETE FROM public.factories;

-- Factories --------------------------------------------------------------
INSERT INTO public.factories (full_name, short_name, ou_id, visibility, version, created_at, updated_at) VALUES
    ('Apex Garments Ltd', 'APEX', 1, true, 1, now(), now()),
    ('Northfield Knitwear Ltd', 'NFK', 1, true, 1, now(), now()),
    ('Silverline Sweaters Ltd', 'SLS', 1, true, 1, now(), now());

-- Buyers ------------------------------------------------------------------
-- Active, but with only name/country/brand they don't meet the minimum
-- setup (models.BuyerSetup) yet, so /buyers/summary reports them as
-- selectable=false. seed_demo_masterdata.sql completes them.
INSERT INTO public.buyers (buyer_name, client_legal_name, country, status, ou_id, visibility, version, created_at, updated_at) VALUES
    ('Northwind Retail', 'Northwind Retail Ltd', 'United Kingdom', '11_buyer_add', 1, true, 1, now(), now()),
    ('Bluepeak Apparel', 'Bluepeak Apparel GmbH', 'Germany', '11_buyer_add', 1, true, 1, now(), now()),
    ('Sunrise Kids', 'Sunrise Kids Inc', 'United States', '11_buyer_add', 1, true, 1, now(), now()),
    ('Meridian Fashion', 'Meridian Fashion Corp', 'Canada', '11_buyer_add', 1, true, 1, now(), now());

-- Texora360 Buyer ID, same format as models.BuyerCodeFor.
UPDATE public.buyers SET buyer_code = 'BY-' || lpad(id::text, 4, '0');

-- Each buyer's main brand (the order book below copies it).
INSERT INTO public.buyer_brands (buyer_id, brand_name, brand_code, ou_id, visibility, version, created_at, updated_at)
SELECT b.id, v.brand, b.buyer_code || '-B01', 1, true, 1, now(), now()
FROM (VALUES
    ('Northwind Retail', 'Northwind'), ('Bluepeak Apparel', 'Bluepeak'),
    ('Sunrise Kids', 'Sunrise'), ('Meridian Fashion', 'Meridian')
) AS v(buyer_name, brand)
JOIN public.buyers b ON b.buyer_name = v.buyer_name;

-- Monthly Capacity: Jan 2025 - Sep 2026, 3 factories -----------------------
INSERT INTO public.monthly_capacity (
    factory_id, year, month, working_days, sewing_lines, machines_per_line,
    manpower_per_line, working_hours_day, line_efficiency_pct,
    total_monthly_capacity, updated_by, ou_id, visibility, version, created_at, updated_at
)
SELECT f.id, v.year, v.month, v.working_days, v.sewing_lines, v.machines_per_line,
       v.manpower_per_line, v.working_hours_day, v.line_efficiency_pct,
       v.manpower_per_line * v.sewing_lines * v.working_hours_day * 60
           * v.working_days * v.line_efficiency_pct / 100,
       1, 1, true, 1, now(), now()
FROM (VALUES
    ('APEX', 2025, 1, 26, 14, 28, 48, 10.0, 68.0),
    ('APEX', 2025, 2, 24, 14, 28, 48, 10.0, 68.6),
    ('APEX', 2025, 3, 27, 14, 28, 48, 10.0, 69.2),
    ('APEX', 2025, 4, 26, 14, 28, 48, 10.0, 69.8),
    ('APEX', 2025, 5, 26, 14, 28, 48, 10.0, 70.4),
    ('APEX', 2025, 6, 26, 14, 28, 48, 10.0, 71.0),
    ('APEX', 2025, 7, 27, 14, 28, 48, 10.0, 71.6),
    ('APEX', 2025, 8, 26, 14, 28, 48, 10.0, 72.2),
    ('APEX', 2025, 9, 26, 14, 28, 48, 10.0, 72.8),
    ('APEX', 2025, 10, 26, 14, 28, 48, 10.0, 73.4),
    ('APEX', 2025, 11, 26, 14, 28, 48, 10.0, 74.0),
    ('APEX', 2025, 12, 27, 14, 28, 48, 10.0, 74.6),
    ('APEX', 2026, 1, 26, 14, 28, 48, 10.0, 75.2),
    ('APEX', 2026, 2, 24, 14, 28, 48, 10.0, 75.8),
    ('APEX', 2026, 3, 27, 14, 28, 48, 10.0, 76.4),
    ('APEX', 2026, 4, 26, 14, 28, 48, 10.0, 77.0),
    ('APEX', 2026, 5, 26, 14, 28, 48, 10.0, 77.6),
    ('APEX', 2026, 6, 26, 14, 28, 48, 10.0, 78.2),
    ('APEX', 2026, 7, 26, 14, 28, 48, 10.0, 78.8),
    ('APEX', 2026, 8, 27, 14, 28, 48, 10.0, 79.4),
    ('APEX', 2026, 9, 26, 14, 28, 48, 10.0, 80.0),
    ('NFK', 2025, 1, 26, 10, 20, 40, 10.0, 62.0),
    ('NFK', 2025, 2, 24, 10, 20, 40, 10.0, 62.6),
    ('NFK', 2025, 3, 27, 10, 20, 40, 10.0, 63.3),
    ('NFK', 2025, 4, 26, 10, 20, 40, 10.0, 64.0),
    ('NFK', 2025, 5, 26, 10, 20, 40, 10.0, 64.6),
    ('NFK', 2025, 6, 26, 10, 20, 40, 10.0, 65.2),
    ('NFK', 2025, 7, 27, 10, 20, 40, 10.0, 65.9),
    ('NFK', 2025, 8, 26, 10, 20, 40, 10.0, 66.5),
    ('NFK', 2025, 9, 26, 10, 20, 40, 10.0, 67.2),
    ('NFK', 2025, 10, 26, 10, 20, 40, 10.0, 67.8),
    ('NFK', 2025, 11, 26, 10, 20, 40, 10.0, 68.5),
    ('NFK', 2025, 12, 27, 10, 20, 40, 10.0, 69.2),
    ('NFK', 2026, 1, 26, 10, 20, 40, 10.0, 69.8),
    ('NFK', 2026, 2, 24, 10, 20, 40, 10.0, 70.5),
    ('NFK', 2026, 3, 27, 10, 20, 40, 10.0, 71.1),
    ('NFK', 2026, 4, 26, 10, 20, 40, 10.0, 71.8),
    ('NFK', 2026, 5, 26, 10, 20, 40, 10.0, 72.4),
    ('NFK', 2026, 6, 26, 10, 20, 40, 10.0, 73.0),
    ('NFK', 2026, 7, 26, 10, 20, 40, 10.0, 73.7),
    ('NFK', 2026, 8, 27, 10, 20, 40, 10.0, 74.3),
    ('NFK', 2026, 9, 26, 10, 20, 40, 10.0, 75.0),
    ('SLS', 2025, 1, 26, 7, 14, 30, 9.0, 58.0),
    ('SLS', 2025, 2, 24, 7, 14, 30, 9.0, 58.7),
    ('SLS', 2025, 3, 27, 7, 14, 30, 9.0, 59.4),
    ('SLS', 2025, 4, 26, 7, 14, 30, 9.0, 60.1),
    ('SLS', 2025, 5, 26, 7, 14, 30, 9.0, 60.8),
    ('SLS', 2025, 6, 26, 7, 14, 30, 9.0, 61.5),
    ('SLS', 2025, 7, 27, 7, 14, 30, 9.0, 62.2),
    ('SLS', 2025, 8, 26, 7, 14, 30, 9.0, 62.9),
    ('SLS', 2025, 9, 26, 7, 14, 30, 9.0, 63.6),
    ('SLS', 2025, 10, 26, 7, 14, 30, 9.0, 64.3),
    ('SLS', 2025, 11, 26, 7, 14, 30, 9.0, 65.0),
    ('SLS', 2025, 12, 27, 7, 14, 30, 9.0, 65.7),
    ('SLS', 2026, 1, 26, 7, 14, 30, 9.0, 66.4),
    ('SLS', 2026, 2, 24, 7, 14, 30, 9.0, 67.1),
    ('SLS', 2026, 3, 27, 7, 14, 30, 9.0, 67.8),
    ('SLS', 2026, 4, 26, 7, 14, 30, 9.0, 68.5),
    ('SLS', 2026, 5, 26, 7, 14, 30, 9.0, 69.2),
    ('SLS', 2026, 6, 26, 7, 14, 30, 9.0, 69.9),
    ('SLS', 2026, 7, 26, 7, 14, 30, 9.0, 70.6),
    ('SLS', 2026, 8, 27, 7, 14, 30, 9.0, 71.3),
    ('SLS', 2026, 9, 26, 7, 14, 30, 9.0, 72.0)
) AS v(short_name, year, month, working_days, sewing_lines, machines_per_line,
       manpower_per_line, working_hours_day, line_efficiency_pct)
JOIN public.factories f ON f.short_name = v.short_name;

-- Monthly Performance: same 21 months -----------------------------------
INSERT INTO public.monthly_performance (
    factory_id, year, month, utilization_pct, working_hours, epm_usd, smv,
    machine_earning_usd, sales_musd, cogs_musd, expense_musd, others_musd,
    updated_by, ou_id, visibility, version, created_at, updated_at
)
SELECT f.id, v.year, v.month, v.utilization_pct, v.working_hours, v.epm_usd, v.smv,
       v.machine_earning_usd, v.sales_musd, v.cogs_musd, v.expense_musd, v.others_musd,
       1, 1, true, 1, now(), now()
FROM (VALUES
    ('APEX', 2025, 1, 64.0, 10.0, 0.11, 15.5, 30.0, 2.0, 1.24, 0.24, 0.08),
    ('APEX', 2025, 2, 64.6, 10.0, 0.11, 15.46, 30.4, 2.06, 1.28, 0.25, 0.08),
    ('APEX', 2025, 3, 65.2, 10.0, 0.11, 15.43, 30.8, 2.12, 1.31, 0.25, 0.08),
    ('APEX', 2025, 4, 65.8, 10.0, 0.11, 15.39, 31.2, 2.18, 1.35, 0.26, 0.09),
    ('APEX', 2025, 5, 66.4, 10.0, 0.12, 15.36, 31.6, 2.24, 1.39, 0.27, 0.09),
    ('APEX', 2025, 6, 67.0, 10.0, 0.12, 15.32, 32.0, 2.3, 1.43, 0.28, 0.09),
    ('APEX', 2025, 7, 67.6, 10.0, 0.12, 15.29, 32.4, 2.36, 1.46, 0.28, 0.09),
    ('APEX', 2025, 8, 68.2, 10.0, 0.12, 15.26, 32.8, 2.42, 1.5, 0.29, 0.1),
    ('APEX', 2025, 9, 68.8, 10.0, 0.12, 15.22, 33.2, 2.48, 1.54, 0.3, 0.1),
    ('APEX', 2025, 10, 69.4, 10.0, 0.12, 15.19, 33.6, 2.54, 1.57, 0.3, 0.1),
    ('APEX', 2025, 11, 70.0, 10.0, 0.12, 15.15, 34.0, 2.6, 1.61, 0.31, 0.1),
    ('APEX', 2025, 12, 70.6, 10.0, 0.13, 15.12, 34.4, 2.66, 1.65, 0.32, 0.11),
    ('APEX', 2026, 1, 71.2, 10.0, 0.13, 15.08, 34.8, 2.72, 1.69, 0.33, 0.11),
    ('APEX', 2026, 2, 71.8, 10.0, 0.13, 15.04, 35.2, 2.78, 1.72, 0.33, 0.11),
    ('APEX', 2026, 3, 72.4, 10.0, 0.13, 15.01, 35.6, 2.84, 1.76, 0.34, 0.11),
    ('APEX', 2026, 4, 73.0, 10.0, 0.13, 14.98, 36.0, 2.9, 1.8, 0.35, 0.12),
    ('APEX', 2026, 5, 73.6, 10.0, 0.13, 14.94, 36.4, 2.96, 1.84, 0.36, 0.12),
    ('APEX', 2026, 6, 74.2, 10.0, 0.14, 14.91, 36.8, 3.02, 1.87, 0.36, 0.12),
    ('APEX', 2026, 7, 74.8, 10.0, 0.14, 14.87, 37.2, 3.08, 1.91, 0.37, 0.12),
    ('APEX', 2026, 8, 75.4, 10.0, 0.14, 14.84, 37.6, 3.14, 1.95, 0.38, 0.13),
    ('APEX', 2026, 9, 76.0, 10.0, 0.14, 14.8, 38.0, 3.2, 1.98, 0.38, 0.13),
    ('NFK', 2025, 1, 58.0, 10.0, 0.09, 12.5, 26.0, 1.3, 0.78, 0.14, 0.04),
    ('NFK', 2025, 2, 58.6, 10.0, 0.09, 12.47, 26.35, 1.34, 0.8, 0.15, 0.04),
    ('NFK', 2025, 3, 59.3, 10.0, 0.09, 12.44, 26.7, 1.38, 0.83, 0.15, 0.04),
    ('NFK', 2025, 4, 60.0, 10.0, 0.09, 12.41, 27.05, 1.42, 0.85, 0.16, 0.04),
    ('NFK', 2025, 5, 60.6, 10.0, 0.1, 12.38, 27.4, 1.46, 0.88, 0.16, 0.04),
    ('NFK', 2025, 6, 61.2, 10.0, 0.1, 12.35, 27.75, 1.5, 0.9, 0.17, 0.04),
    ('NFK', 2025, 7, 61.9, 10.0, 0.1, 12.32, 28.1, 1.54, 0.92, 0.17, 0.05),
    ('NFK', 2025, 8, 62.5, 10.0, 0.1, 12.29, 28.45, 1.58, 0.95, 0.17, 0.05),
    ('NFK', 2025, 9, 63.2, 10.0, 0.1, 12.26, 28.8, 1.62, 0.97, 0.18, 0.05),
    ('NFK', 2025, 10, 63.8, 10.0, 0.1, 12.23, 29.15, 1.66, 1.0, 0.18, 0.05),
    ('NFK', 2025, 11, 64.5, 10.0, 0.1, 12.2, 29.5, 1.7, 1.02, 0.19, 0.05),
    ('NFK', 2025, 12, 65.2, 10.0, 0.11, 12.17, 29.85, 1.74, 1.04, 0.19, 0.05),
    ('NFK', 2026, 1, 65.8, 10.0, 0.11, 12.14, 30.2, 1.78, 1.07, 0.2, 0.05),
    ('NFK', 2026, 2, 66.5, 10.0, 0.11, 12.11, 30.55, 1.82, 1.09, 0.2, 0.05),
    ('NFK', 2026, 3, 67.1, 10.0, 0.11, 12.08, 30.9, 1.86, 1.12, 0.2, 0.06),
    ('NFK', 2026, 4, 67.8, 10.0, 0.11, 12.05, 31.25, 1.9, 1.14, 0.21, 0.06),
    ('NFK', 2026, 5, 68.4, 10.0, 0.11, 12.02, 31.6, 1.94, 1.16, 0.21, 0.06),
    ('NFK', 2026, 6, 69.0, 10.0, 0.12, 11.99, 31.95, 1.98, 1.19, 0.22, 0.06),
    ('NFK', 2026, 7, 69.7, 10.0, 0.12, 11.96, 32.3, 2.02, 1.21, 0.22, 0.06),
    ('NFK', 2026, 8, 70.3, 10.0, 0.12, 11.93, 32.65, 2.06, 1.24, 0.23, 0.06),
    ('NFK', 2026, 9, 71.0, 10.0, 0.12, 11.9, 33.0, 2.1, 1.26, 0.23, 0.06),
    ('SLS', 2025, 1, 54.0, 9.0, 0.15, 27.0, 34.0, 0.9, 0.59, 0.12, 0.05),
    ('SLS', 2025, 2, 54.7, 9.0, 0.15, 26.93, 34.4, 0.93, 0.6, 0.12, 0.05),
    ('SLS', 2025, 3, 55.4, 9.0, 0.15, 26.85, 34.8, 0.96, 0.62, 0.12, 0.05),
    ('SLS', 2025, 4, 56.1, 9.0, 0.15, 26.77, 35.2, 0.99, 0.64, 0.13, 0.05),
    ('SLS', 2025, 5, 56.8, 9.0, 0.16, 26.7, 35.6, 1.02, 0.66, 0.13, 0.05),
    ('SLS', 2025, 6, 57.5, 9.0, 0.16, 26.62, 36.0, 1.05, 0.68, 0.14, 0.05),
    ('SLS', 2025, 7, 58.2, 9.0, 0.16, 26.55, 36.4, 1.08, 0.7, 0.14, 0.05),
    ('SLS', 2025, 8, 58.9, 9.0, 0.16, 26.48, 36.8, 1.11, 0.72, 0.14, 0.06),
    ('SLS', 2025, 9, 59.6, 9.0, 0.16, 26.4, 37.2, 1.14, 0.74, 0.15, 0.06),
    ('SLS', 2025, 10, 60.3, 9.0, 0.16, 26.32, 37.6, 1.17, 0.76, 0.15, 0.06),
    ('SLS', 2025, 11, 61.0, 9.0, 0.16, 26.25, 38.0, 1.2, 0.78, 0.16, 0.06),
    ('SLS', 2025, 12, 61.7, 9.0, 0.17, 26.18, 38.4, 1.23, 0.8, 0.16, 0.06),
    ('SLS', 2026, 1, 62.4, 9.0, 0.17, 26.1, 38.8, 1.26, 0.82, 0.16, 0.06),
    ('SLS', 2026, 2, 63.1, 9.0, 0.17, 26.02, 39.2, 1.29, 0.84, 0.17, 0.06),
    ('SLS', 2026, 3, 63.8, 9.0, 0.17, 25.95, 39.6, 1.32, 0.86, 0.17, 0.07),
    ('SLS', 2026, 4, 64.5, 9.0, 0.17, 25.88, 40.0, 1.35, 0.88, 0.18, 0.07),
    ('SLS', 2026, 5, 65.2, 9.0, 0.17, 25.8, 40.4, 1.38, 0.9, 0.18, 0.07),
    ('SLS', 2026, 6, 65.9, 9.0, 0.18, 25.73, 40.8, 1.41, 0.92, 0.18, 0.07),
    ('SLS', 2026, 7, 66.6, 9.0, 0.18, 25.65, 41.2, 1.44, 0.94, 0.19, 0.07),
    ('SLS', 2026, 8, 67.3, 9.0, 0.18, 25.57, 41.6, 1.47, 0.96, 0.19, 0.07),
    ('SLS', 2026, 9, 68.0, 9.0, 0.18, 25.5, 42.0, 1.5, 0.98, 0.2, 0.08)
) AS v(short_name, year, month, utilization_pct, working_hours, epm_usd, smv,
       machine_earning_usd, sales_musd, cogs_musd, expense_musd, others_musd)
JOIN public.factories f ON f.short_name = v.short_name;

-- Order Book: one style master per style -----------------------------------
INSERT INTO public.orderbook (buyer_id, buyer_name, brand, style_num, factory, planed_line,
                              fob, smv, cm, department, status, size, colour,
                              ou_id, visibility, version, created_at, updated_at)
SELECT b.id, b.buyer_name, (SELECT bb.brand_name FROM public.buyer_brands bb WHERE bb.buyer_id = b.id ORDER BY bb.id LIMIT 1),
       v.style_num, f.short_name, v.planed_line,
       v.fob, v.smv, v.cm, v.department, '21_order_create',
       '["S","M","L","XL"]'::jsonb, '["Assorted"]'::jsonb,
       1, true, 1, now(), now()
FROM (VALUES
    ('APX-1001', 'APEX', 'Shirt', 'Northwind Retail', 15.0, 6.2, 1.9, 5),
    ('APX-1002', 'APEX', 'Jacket', 'Bluepeak Apparel', 22.0, 9.5, 2.8, 4),
    ('APX-1003', 'APEX', 'Trouser', 'Meridian Fashion', 18.0, 7.4, 2.2, 5),
    ('NFK-2001', 'NFK', 'T-Shirt', 'Northwind Retail', 10.0, 4.2, 1.3, 4),
    ('NFK-2002', 'NFK', 'Polo', 'Sunrise Kids', 12.5, 5.1, 1.55, 3),
    ('NFK-2003', 'NFK', 'Hoodie', 'Meridian Fashion', 16.0, 6.8, 2.05, 3),
    ('SLS-3001', 'SLS', 'Sweater', 'Bluepeak Apparel', 28.0, 13.5, 4.1, 3),
    ('SLS-3002', 'SLS', 'Cardigan', 'Sunrise Kids', 30.0, 15.0, 4.6, 2),
    ('SLS-3003', 'SLS', 'Pullover', 'Northwind Retail', 26.0, 12.2, 3.7, 2)
) AS v(style_num, factory_short, department, buyer, smv, fob, cm, planed_line)
JOIN public.factories f ON f.short_name = v.factory_short
JOIN public.buyers b ON b.buyer_name = v.buyer;

-- PO Order Book: one PO per style, every month (Confirmed) -----------------
INSERT INTO public.po_orderbook (order_book_id, buyer_id, buyer_name, po_number, destination,
                                 pcd, ship_date, matrix, ou_id, visibility, version, created_at, updated_at)
SELECT o.id, o.buyer_id, o.buyer_name, v.po_number, v.destination, v.pcd, v.ship_date,
       jsonb_build_array(
           jsonb_build_object('colour', 'Navy',  'size', 'Assorted', 'qty', v.qty_a, 'orderQty', v.qty_a),
           jsonb_build_object('colour', 'White', 'size', 'Assorted', 'qty', v.qty_b, 'orderQty', v.qty_b)),
       1, true, 1, now(), now()
FROM (VALUES
    ('APX-1001', 'PO-APX-1001-202501', 'London', '2025-01-10', '2025-01-25', 990, 810),
    ('APX-1001', 'PO-APX-1001-202502', 'London', '2025-02-10', '2025-02-25', 1012, 828),
    ('APX-1001', 'PO-APX-1001-202503', 'London', '2025-03-10', '2025-03-25', 1034, 846),
    ('APX-1001', 'PO-APX-1001-202504', 'London', '2025-04-10', '2025-04-25', 1056, 864),
    ('APX-1001', 'PO-APX-1001-202505', 'London', '2025-05-10', '2025-05-25', 1078, 882),
    ('APX-1001', 'PO-APX-1001-202506', 'London', '2025-06-10', '2025-06-25', 1100, 900),
    ('APX-1001', 'PO-APX-1001-202507', 'London', '2025-07-10', '2025-07-25', 1122, 918),
    ('APX-1001', 'PO-APX-1001-202508', 'London', '2025-08-10', '2025-08-25', 1144, 936),
    ('APX-1001', 'PO-APX-1001-202509', 'London', '2025-09-10', '2025-09-25', 1166, 954),
    ('APX-1001', 'PO-APX-1001-202510', 'London', '2025-10-10', '2025-10-25', 1188, 972),
    ('APX-1001', 'PO-APX-1001-202511', 'London', '2025-11-10', '2025-11-25', 1210, 990),
    ('APX-1001', 'PO-APX-1001-202512', 'London', '2025-12-10', '2025-12-25', 1232, 1008),
    ('APX-1001', 'PO-APX-1001-202601', 'London', '2026-01-10', '2026-01-25', 1254, 1026),
    ('APX-1001', 'PO-APX-1001-202602', 'London', '2026-02-10', '2026-02-25', 1276, 1044),
    ('APX-1001', 'PO-APX-1001-202603', 'London', '2026-03-10', '2026-03-25', 1298, 1062),
    ('APX-1001', 'PO-APX-1001-202604', 'London', '2026-04-10', '2026-04-25', 1320, 1080),
    ('APX-1001', 'PO-APX-1001-202605', 'London', '2026-05-10', '2026-05-25', 1342, 1098),
    ('APX-1001', 'PO-APX-1001-202606', 'London', '2026-06-10', '2026-06-25', 1364, 1116),
    ('APX-1001', 'PO-APX-1001-202607', 'London', '2026-07-10', '2026-07-25', 1386, 1134),
    ('APX-1001', 'PO-APX-1001-202608', 'London', '2026-08-10', '2026-08-25', 1408, 1152),
    ('APX-1001', 'PO-APX-1001-202609', 'London', '2026-09-10', '2026-09-25', 1430, 1170),
    ('APX-1002', 'PO-APX-1002-202501', 'London', '2025-01-10', '2025-01-25', 495, 405),
    ('APX-1002', 'PO-APX-1002-202502', 'London', '2025-02-10', '2025-02-25', 506, 414),
    ('APX-1002', 'PO-APX-1002-202503', 'London', '2025-03-10', '2025-03-25', 517, 423),
    ('APX-1002', 'PO-APX-1002-202504', 'London', '2025-04-10', '2025-04-25', 528, 432),
    ('APX-1002', 'PO-APX-1002-202505', 'London', '2025-05-10', '2025-05-25', 539, 441),
    ('APX-1002', 'PO-APX-1002-202506', 'London', '2025-06-10', '2025-06-25', 550, 450),
    ('APX-1002', 'PO-APX-1002-202507', 'London', '2025-07-10', '2025-07-25', 561, 459),
    ('APX-1002', 'PO-APX-1002-202508', 'London', '2025-08-10', '2025-08-25', 572, 468),
    ('APX-1002', 'PO-APX-1002-202509', 'London', '2025-09-10', '2025-09-25', 583, 477),
    ('APX-1002', 'PO-APX-1002-202510', 'London', '2025-10-10', '2025-10-25', 594, 486),
    ('APX-1002', 'PO-APX-1002-202511', 'London', '2025-11-10', '2025-11-25', 605, 495),
    ('APX-1002', 'PO-APX-1002-202512', 'London', '2025-12-10', '2025-12-25', 616, 504),
    ('APX-1002', 'PO-APX-1002-202601', 'London', '2026-01-10', '2026-01-25', 627, 513),
    ('APX-1002', 'PO-APX-1002-202602', 'London', '2026-02-10', '2026-02-25', 638, 522),
    ('APX-1002', 'PO-APX-1002-202603', 'London', '2026-03-10', '2026-03-25', 649, 531),
    ('APX-1002', 'PO-APX-1002-202604', 'London', '2026-04-10', '2026-04-25', 660, 540),
    ('APX-1002', 'PO-APX-1002-202605', 'London', '2026-05-10', '2026-05-25', 671, 549),
    ('APX-1002', 'PO-APX-1002-202606', 'London', '2026-06-10', '2026-06-25', 682, 558),
    ('APX-1002', 'PO-APX-1002-202607', 'London', '2026-07-10', '2026-07-25', 693, 567),
    ('APX-1002', 'PO-APX-1002-202608', 'London', '2026-08-10', '2026-08-25', 704, 576),
    ('APX-1002', 'PO-APX-1002-202609', 'London', '2026-09-10', '2026-09-25', 715, 585),
    ('APX-1003', 'PO-APX-1003-202501', 'New York', '2025-01-10', '2025-01-25', 605, 495),
    ('APX-1003', 'PO-APX-1003-202502', 'New York', '2025-02-10', '2025-02-25', 619, 506),
    ('APX-1003', 'PO-APX-1003-202503', 'New York', '2025-03-10', '2025-03-25', 632, 518),
    ('APX-1003', 'PO-APX-1003-202504', 'New York', '2025-04-10', '2025-04-25', 646, 529),
    ('APX-1003', 'PO-APX-1003-202505', 'New York', '2025-05-10', '2025-05-25', 660, 540),
    ('APX-1003', 'PO-APX-1003-202506', 'New York', '2025-06-10', '2025-06-25', 674, 551),
    ('APX-1003', 'PO-APX-1003-202507', 'New York', '2025-07-10', '2025-07-25', 688, 562),
    ('APX-1003', 'PO-APX-1003-202508', 'New York', '2025-08-10', '2025-08-25', 701, 574),
    ('APX-1003', 'PO-APX-1003-202509', 'New York', '2025-09-10', '2025-09-25', 715, 585),
    ('APX-1003', 'PO-APX-1003-202510', 'New York', '2025-10-10', '2025-10-25', 729, 596),
    ('APX-1003', 'PO-APX-1003-202511', 'New York', '2025-11-10', '2025-11-25', 743, 607),
    ('APX-1003', 'PO-APX-1003-202512', 'New York', '2025-12-10', '2025-12-25', 756, 619),
    ('APX-1003', 'PO-APX-1003-202601', 'New York', '2026-01-10', '2026-01-25', 770, 630),
    ('APX-1003', 'PO-APX-1003-202602', 'New York', '2026-02-10', '2026-02-25', 784, 641),
    ('APX-1003', 'PO-APX-1003-202603', 'New York', '2026-03-10', '2026-03-25', 798, 652),
    ('APX-1003', 'PO-APX-1003-202604', 'New York', '2026-04-10', '2026-04-25', 811, 664),
    ('APX-1003', 'PO-APX-1003-202605', 'New York', '2026-05-10', '2026-05-25', 825, 675),
    ('APX-1003', 'PO-APX-1003-202606', 'New York', '2026-06-10', '2026-06-25', 839, 686),
    ('APX-1003', 'PO-APX-1003-202607', 'New York', '2026-07-10', '2026-07-25', 853, 697),
    ('APX-1003', 'PO-APX-1003-202608', 'New York', '2026-08-10', '2026-08-25', 866, 709),
    ('APX-1003', 'PO-APX-1003-202609', 'New York', '2026-09-10', '2026-09-25', 880, 720),
    ('NFK-2001', 'PO-NFK-2001-202501', 'Hamburg', '2025-01-10', '2025-01-25', 1210, 990),
    ('NFK-2001', 'PO-NFK-2001-202502', 'Hamburg', '2025-02-10', '2025-02-25', 1235, 1010),
    ('NFK-2001', 'PO-NFK-2001-202503', 'Hamburg', '2025-03-10', '2025-03-25', 1260, 1030),
    ('NFK-2001', 'PO-NFK-2001-202504', 'Hamburg', '2025-04-10', '2025-04-25', 1284, 1051),
    ('NFK-2001', 'PO-NFK-2001-202505', 'Hamburg', '2025-05-10', '2025-05-25', 1309, 1071),
    ('NFK-2001', 'PO-NFK-2001-202506', 'Hamburg', '2025-06-10', '2025-06-25', 1334, 1091),
    ('NFK-2001', 'PO-NFK-2001-202507', 'Hamburg', '2025-07-10', '2025-07-25', 1358, 1112),
    ('NFK-2001', 'PO-NFK-2001-202508', 'Hamburg', '2025-08-10', '2025-08-25', 1383, 1132),
    ('NFK-2001', 'PO-NFK-2001-202509', 'Hamburg', '2025-09-10', '2025-09-25', 1408, 1152),
    ('NFK-2001', 'PO-NFK-2001-202510', 'Hamburg', '2025-10-10', '2025-10-25', 1433, 1172),
    ('NFK-2001', 'PO-NFK-2001-202511', 'Hamburg', '2025-11-10', '2025-11-25', 1458, 1192),
    ('NFK-2001', 'PO-NFK-2001-202512', 'Hamburg', '2025-12-10', '2025-12-25', 1482, 1213),
    ('NFK-2001', 'PO-NFK-2001-202601', 'Hamburg', '2026-01-10', '2026-01-25', 1507, 1233),
    ('NFK-2001', 'PO-NFK-2001-202602', 'Hamburg', '2026-02-10', '2026-02-25', 1532, 1253),
    ('NFK-2001', 'PO-NFK-2001-202603', 'Hamburg', '2026-03-10', '2026-03-25', 1557, 1273),
    ('NFK-2001', 'PO-NFK-2001-202604', 'Hamburg', '2026-04-10', '2026-04-25', 1581, 1294),
    ('NFK-2001', 'PO-NFK-2001-202605', 'Hamburg', '2026-05-10', '2026-05-25', 1606, 1314),
    ('NFK-2001', 'PO-NFK-2001-202606', 'Hamburg', '2026-06-10', '2026-06-25', 1631, 1334),
    ('NFK-2001', 'PO-NFK-2001-202607', 'Hamburg', '2026-07-10', '2026-07-25', 1656, 1354),
    ('NFK-2001', 'PO-NFK-2001-202608', 'Hamburg', '2026-08-10', '2026-08-25', 1680, 1375),
    ('NFK-2001', 'PO-NFK-2001-202609', 'Hamburg', '2026-09-10', '2026-09-25', 1705, 1395),
    ('NFK-2002', 'PO-NFK-2002-202501', 'Hamburg', '2025-01-10', '2025-01-25', 770, 630),
    ('NFK-2002', 'PO-NFK-2002-202502', 'Hamburg', '2025-02-10', '2025-02-25', 787, 643),
    ('NFK-2002', 'PO-NFK-2002-202503', 'Hamburg', '2025-03-10', '2025-03-25', 803, 657),
    ('NFK-2002', 'PO-NFK-2002-202504', 'Hamburg', '2025-04-10', '2025-04-25', 820, 670),
    ('NFK-2002', 'PO-NFK-2002-202505', 'Hamburg', '2025-05-10', '2025-05-25', 836, 684),
    ('NFK-2002', 'PO-NFK-2002-202506', 'Hamburg', '2025-06-10', '2025-06-25', 853, 697),
    ('NFK-2002', 'PO-NFK-2002-202507', 'Hamburg', '2025-07-10', '2025-07-25', 869, 711),
    ('NFK-2002', 'PO-NFK-2002-202508', 'Hamburg', '2025-08-10', '2025-08-25', 886, 724),
    ('NFK-2002', 'PO-NFK-2002-202509', 'Hamburg', '2025-09-10', '2025-09-25', 902, 738),
    ('NFK-2002', 'PO-NFK-2002-202510', 'Hamburg', '2025-10-10', '2025-10-25', 919, 751),
    ('NFK-2002', 'PO-NFK-2002-202511', 'Hamburg', '2025-11-10', '2025-11-25', 935, 765),
    ('NFK-2002', 'PO-NFK-2002-202512', 'Hamburg', '2025-12-10', '2025-12-25', 952, 778),
    ('NFK-2002', 'PO-NFK-2002-202601', 'Hamburg', '2026-01-10', '2026-01-25', 968, 792),
    ('NFK-2002', 'PO-NFK-2002-202602', 'Hamburg', '2026-02-10', '2026-02-25', 985, 805),
    ('NFK-2002', 'PO-NFK-2002-202603', 'Hamburg', '2026-03-10', '2026-03-25', 1001, 819),
    ('NFK-2002', 'PO-NFK-2002-202604', 'Hamburg', '2026-04-10', '2026-04-25', 1018, 832),
    ('NFK-2002', 'PO-NFK-2002-202605', 'Hamburg', '2026-05-10', '2026-05-25', 1034, 846),
    ('NFK-2002', 'PO-NFK-2002-202606', 'Hamburg', '2026-06-10', '2026-06-25', 1050, 860),
    ('NFK-2002', 'PO-NFK-2002-202607', 'Hamburg', '2026-07-10', '2026-07-25', 1067, 873),
    ('NFK-2002', 'PO-NFK-2002-202608', 'Hamburg', '2026-08-10', '2026-08-25', 1084, 886),
    ('NFK-2002', 'PO-NFK-2002-202609', 'Hamburg', '2026-09-10', '2026-09-25', 1100, 900),
    ('NFK-2003', 'PO-NFK-2003-202501', 'Toronto', '2025-01-10', '2025-01-25', 550, 450),
    ('NFK-2003', 'PO-NFK-2003-202502', 'Toronto', '2025-02-10', '2025-02-25', 562, 460),
    ('NFK-2003', 'PO-NFK-2003-202503', 'Toronto', '2025-03-10', '2025-03-25', 574, 470),
    ('NFK-2003', 'PO-NFK-2003-202504', 'Toronto', '2025-04-10', '2025-04-25', 586, 480),
    ('NFK-2003', 'PO-NFK-2003-202505', 'Toronto', '2025-05-10', '2025-05-25', 598, 490),
    ('NFK-2003', 'PO-NFK-2003-202506', 'Toronto', '2025-06-10', '2025-06-25', 610, 500),
    ('NFK-2003', 'PO-NFK-2003-202507', 'Toronto', '2025-07-10', '2025-07-25', 623, 509),
    ('NFK-2003', 'PO-NFK-2003-202508', 'Toronto', '2025-08-10', '2025-08-25', 635, 519),
    ('NFK-2003', 'PO-NFK-2003-202509', 'Toronto', '2025-09-10', '2025-09-25', 647, 529),
    ('NFK-2003', 'PO-NFK-2003-202510', 'Toronto', '2025-10-10', '2025-10-25', 659, 539),
    ('NFK-2003', 'PO-NFK-2003-202511', 'Toronto', '2025-11-10', '2025-11-25', 671, 549),
    ('NFK-2003', 'PO-NFK-2003-202512', 'Toronto', '2025-12-10', '2025-12-25', 683, 559),
    ('NFK-2003', 'PO-NFK-2003-202601', 'Toronto', '2026-01-10', '2026-01-25', 695, 569),
    ('NFK-2003', 'PO-NFK-2003-202602', 'Toronto', '2026-02-10', '2026-02-25', 707, 579),
    ('NFK-2003', 'PO-NFK-2003-202603', 'Toronto', '2026-03-10', '2026-03-25', 719, 589),
    ('NFK-2003', 'PO-NFK-2003-202604', 'Toronto', '2026-04-10', '2026-04-25', 732, 598),
    ('NFK-2003', 'PO-NFK-2003-202605', 'Toronto', '2026-05-10', '2026-05-25', 744, 608),
    ('NFK-2003', 'PO-NFK-2003-202606', 'Toronto', '2026-06-10', '2026-06-25', 756, 618),
    ('NFK-2003', 'PO-NFK-2003-202607', 'Toronto', '2026-07-10', '2026-07-25', 768, 628),
    ('NFK-2003', 'PO-NFK-2003-202608', 'Toronto', '2026-08-10', '2026-08-25', 780, 638),
    ('NFK-2003', 'PO-NFK-2003-202609', 'Toronto', '2026-09-10', '2026-09-25', 792, 648),
    ('SLS-3001', 'PO-SLS-3001-202501', 'London', '2025-01-10', '2025-01-25', 385, 315),
    ('SLS-3001', 'PO-SLS-3001-202502', 'London', '2025-02-10', '2025-02-25', 393, 322),
    ('SLS-3001', 'PO-SLS-3001-202503', 'London', '2025-03-10', '2025-03-25', 402, 328),
    ('SLS-3001', 'PO-SLS-3001-202504', 'London', '2025-04-10', '2025-04-25', 410, 335),
    ('SLS-3001', 'PO-SLS-3001-202505', 'London', '2025-05-10', '2025-05-25', 418, 342),
    ('SLS-3001', 'PO-SLS-3001-202506', 'London', '2025-06-10', '2025-06-25', 426, 349),
    ('SLS-3001', 'PO-SLS-3001-202507', 'London', '2025-07-10', '2025-07-25', 435, 355),
    ('SLS-3001', 'PO-SLS-3001-202508', 'London', '2025-08-10', '2025-08-25', 443, 362),
    ('SLS-3001', 'PO-SLS-3001-202509', 'London', '2025-09-10', '2025-09-25', 451, 369),
    ('SLS-3001', 'PO-SLS-3001-202510', 'London', '2025-10-10', '2025-10-25', 459, 376),
    ('SLS-3001', 'PO-SLS-3001-202511', 'London', '2025-11-10', '2025-11-25', 468, 382),
    ('SLS-3001', 'PO-SLS-3001-202512', 'London', '2025-12-10', '2025-12-25', 476, 389),
    ('SLS-3001', 'PO-SLS-3001-202601', 'London', '2026-01-10', '2026-01-25', 484, 396),
    ('SLS-3001', 'PO-SLS-3001-202602', 'London', '2026-02-10', '2026-02-25', 492, 403),
    ('SLS-3001', 'PO-SLS-3001-202603', 'London', '2026-03-10', '2026-03-25', 501, 409),
    ('SLS-3001', 'PO-SLS-3001-202604', 'London', '2026-04-10', '2026-04-25', 509, 416),
    ('SLS-3001', 'PO-SLS-3001-202605', 'London', '2026-05-10', '2026-05-25', 517, 423),
    ('SLS-3001', 'PO-SLS-3001-202606', 'London', '2026-06-10', '2026-06-25', 525, 430),
    ('SLS-3001', 'PO-SLS-3001-202607', 'London', '2026-07-10', '2026-07-25', 534, 436),
    ('SLS-3001', 'PO-SLS-3001-202608', 'London', '2026-08-10', '2026-08-25', 542, 443),
    ('SLS-3001', 'PO-SLS-3001-202609', 'London', '2026-09-10', '2026-09-25', 550, 450),
    ('SLS-3002', 'PO-SLS-3002-202501', 'Toronto', '2025-01-10', '2025-01-25', 319, 261),
    ('SLS-3002', 'PO-SLS-3002-202502', 'Toronto', '2025-02-10', '2025-02-25', 326, 266),
    ('SLS-3002', 'PO-SLS-3002-202503', 'Toronto', '2025-03-10', '2025-03-25', 332, 272),
    ('SLS-3002', 'PO-SLS-3002-202504', 'Toronto', '2025-04-10', '2025-04-25', 339, 277),
    ('SLS-3002', 'PO-SLS-3002-202505', 'Toronto', '2025-05-10', '2025-05-25', 345, 283),
    ('SLS-3002', 'PO-SLS-3002-202506', 'Toronto', '2025-06-10', '2025-06-25', 352, 288),
    ('SLS-3002', 'PO-SLS-3002-202507', 'Toronto', '2025-07-10', '2025-07-25', 359, 293),
    ('SLS-3002', 'PO-SLS-3002-202508', 'Toronto', '2025-08-10', '2025-08-25', 365, 299),
    ('SLS-3002', 'PO-SLS-3002-202509', 'Toronto', '2025-09-10', '2025-09-25', 372, 304),
    ('SLS-3002', 'PO-SLS-3002-202510', 'Toronto', '2025-10-10', '2025-10-25', 378, 310),
    ('SLS-3002', 'PO-SLS-3002-202511', 'Toronto', '2025-11-10', '2025-11-25', 385, 315),
    ('SLS-3002', 'PO-SLS-3002-202512', 'Toronto', '2025-12-10', '2025-12-25', 392, 320),
    ('SLS-3002', 'PO-SLS-3002-202601', 'Toronto', '2026-01-10', '2026-01-25', 398, 326),
    ('SLS-3002', 'PO-SLS-3002-202602', 'Toronto', '2026-02-10', '2026-02-25', 405, 331),
    ('SLS-3002', 'PO-SLS-3002-202603', 'Toronto', '2026-03-10', '2026-03-25', 411, 337),
    ('SLS-3002', 'PO-SLS-3002-202604', 'Toronto', '2026-04-10', '2026-04-25', 418, 342),
    ('SLS-3002', 'PO-SLS-3002-202605', 'Toronto', '2026-05-10', '2026-05-25', 425, 347),
    ('SLS-3002', 'PO-SLS-3002-202606', 'Toronto', '2026-06-10', '2026-06-25', 431, 353),
    ('SLS-3002', 'PO-SLS-3002-202607', 'Toronto', '2026-07-10', '2026-07-25', 438, 358),
    ('SLS-3002', 'PO-SLS-3002-202608', 'Toronto', '2026-08-10', '2026-08-25', 444, 364),
    ('SLS-3002', 'PO-SLS-3002-202609', 'Toronto', '2026-09-10', '2026-09-25', 451, 369),
    ('SLS-3003', 'PO-SLS-3003-202501', 'New York', '2025-01-10', '2025-01-25', 352, 288),
    ('SLS-3003', 'PO-SLS-3003-202502', 'New York', '2025-02-10', '2025-02-25', 359, 294),
    ('SLS-3003', 'PO-SLS-3003-202503', 'New York', '2025-03-10', '2025-03-25', 366, 300),
    ('SLS-3003', 'PO-SLS-3003-202504', 'New York', '2025-04-10', '2025-04-25', 373, 306),
    ('SLS-3003', 'PO-SLS-3003-202505', 'New York', '2025-05-10', '2025-05-25', 381, 311),
    ('SLS-3003', 'PO-SLS-3003-202506', 'New York', '2025-06-10', '2025-06-25', 388, 317),
    ('SLS-3003', 'PO-SLS-3003-202507', 'New York', '2025-07-10', '2025-07-25', 395, 323),
    ('SLS-3003', 'PO-SLS-3003-202508', 'New York', '2025-08-10', '2025-08-25', 402, 329),
    ('SLS-3003', 'PO-SLS-3003-202509', 'New York', '2025-09-10', '2025-09-25', 409, 335),
    ('SLS-3003', 'PO-SLS-3003-202510', 'New York', '2025-10-10', '2025-10-25', 416, 341),
    ('SLS-3003', 'PO-SLS-3003-202511', 'New York', '2025-11-10', '2025-11-25', 424, 346),
    ('SLS-3003', 'PO-SLS-3003-202512', 'New York', '2025-12-10', '2025-12-25', 431, 352),
    ('SLS-3003', 'PO-SLS-3003-202601', 'New York', '2026-01-10', '2026-01-25', 438, 358),
    ('SLS-3003', 'PO-SLS-3003-202602', 'New York', '2026-02-10', '2026-02-25', 445, 364),
    ('SLS-3003', 'PO-SLS-3003-202603', 'New York', '2026-03-10', '2026-03-25', 452, 370),
    ('SLS-3003', 'PO-SLS-3003-202604', 'New York', '2026-04-10', '2026-04-25', 459, 376),
    ('SLS-3003', 'PO-SLS-3003-202605', 'New York', '2026-05-10', '2026-05-25', 466, 382),
    ('SLS-3003', 'PO-SLS-3003-202606', 'New York', '2026-06-10', '2026-06-25', 474, 387),
    ('SLS-3003', 'PO-SLS-3003-202607', 'New York', '2026-07-10', '2026-07-25', 481, 393),
    ('SLS-3003', 'PO-SLS-3003-202608', 'New York', '2026-08-10', '2026-08-25', 488, 399),
    ('SLS-3003', 'PO-SLS-3003-202609', 'New York', '2026-09-10', '2026-09-25', 495, 405)
) AS v(style_num, po_number, destination, pcd, ship_date, qty_a, qty_b)
JOIN public.orderbook o ON o.style_num = v.style_num;

-- Order Projection: one pipeline entry per factory, every month -------------
WITH rows AS (
    SELECT v.*, nextval(pg_get_serial_sequence('order_projections', 'id')) AS new_id
    FROM (VALUES
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'new_order', 'in_discussion', 500, '2025-01-20', '2025-02-04', 6.3, 1.95, 15.2, 0.13, 30.0),
        ('APEX', 'Bluepeak Apparel', 'Bluepeak', 'APX-1005', 'Jacket', 'repeat_order', 'awaiting_po', 525, '2025-02-20', '2025-03-07', 9.7, 2.9, 22.5, 0.13, 30.3),
        ('APEX', 'Sunrise Kids', 'Sunrise', 'APX-1004', 'Shirt', 'dev_to_convert_costing', 'in_discussion', 550, '2025-03-20', '2025-04-04', 6.3, 1.95, 15.2, 0.13, 30.6),
        ('APEX', 'Meridian Fashion', 'Meridian', 'APX-1005', 'Jacket', 'new_order', 'awaiting_po', 575, '2025-04-20', '2025-05-05', 9.7, 2.9, 22.5, 0.13, 30.9),
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'repeat_order', 'in_discussion', 600, '2025-05-20', '2025-06-04', 6.3, 1.95, 15.2, 0.13, 31.2),
        ('APEX', 'Bluepeak Apparel', 'Bluepeak', 'APX-1005', 'Jacket', 'dev_to_convert_costing', 'awaiting_po', 625, '2025-06-20', '2025-07-05', 9.7, 2.9, 22.5, 0.13, 31.5),
        ('APEX', 'Sunrise Kids', 'Sunrise', 'APX-1004', 'Shirt', 'new_order', 'in_discussion', 650, '2025-07-20', '2025-08-04', 6.3, 1.95, 15.2, 0.13, 31.8),
        ('APEX', 'Meridian Fashion', 'Meridian', 'APX-1005', 'Jacket', 'repeat_order', 'awaiting_po', 675, '2025-08-20', '2025-09-04', 9.7, 2.9, 22.5, 0.13, 32.1),
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'dev_to_convert_costing', 'in_discussion', 700, '2025-09-20', '2025-10-05', 6.3, 1.95, 15.2, 0.13, 32.4),
        ('APEX', 'Bluepeak Apparel', 'Bluepeak', 'APX-1005', 'Jacket', 'new_order', 'awaiting_po', 725, '2025-10-20', '2025-11-04', 9.7, 2.9, 22.5, 0.13, 32.7),
        ('APEX', 'Sunrise Kids', 'Sunrise', 'APX-1004', 'Shirt', 'repeat_order', 'in_discussion', 750, '2025-11-20', '2025-12-05', 6.3, 1.95, 15.2, 0.13, 33.0),
        ('APEX', 'Meridian Fashion', 'Meridian', 'APX-1005', 'Jacket', 'dev_to_convert_costing', 'awaiting_po', 775, '2025-12-20', '2026-01-04', 9.7, 2.9, 22.5, 0.13, 33.3),
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'new_order', 'in_discussion', 800, '2026-01-20', '2026-02-04', 6.3, 1.95, 15.2, 0.13, 33.6),
        ('APEX', 'Bluepeak Apparel', 'Bluepeak', 'APX-1005', 'Jacket', 'repeat_order', 'awaiting_po', 825, '2026-02-20', '2026-03-07', 9.7, 2.9, 22.5, 0.13, 33.9),
        ('APEX', 'Sunrise Kids', 'Sunrise', 'APX-1004', 'Shirt', 'dev_to_convert_costing', 'in_discussion', 850, '2026-03-20', '2026-04-04', 6.3, 1.95, 15.2, 0.13, 34.2),
        ('APEX', 'Meridian Fashion', 'Meridian', 'APX-1005', 'Jacket', 'new_order', 'awaiting_po', 875, '2026-04-20', '2026-05-05', 9.7, 2.9, 22.5, 0.13, 34.5),
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'repeat_order', 'in_discussion', 900, '2026-05-20', '2026-06-04', 6.3, 1.95, 15.2, 0.13, 34.8),
        ('APEX', 'Bluepeak Apparel', 'Bluepeak', 'APX-1005', 'Jacket', 'dev_to_convert_costing', 'awaiting_po', 925, '2026-06-20', '2026-07-05', 9.7, 2.9, 22.5, 0.13, 35.1),
        ('APEX', 'Sunrise Kids', 'Sunrise', 'APX-1004', 'Shirt', 'new_order', 'in_discussion', 950, '2026-07-20', '2026-08-04', 6.3, 1.95, 15.2, 0.13, 35.4),
        ('APEX', 'Meridian Fashion', 'Meridian', 'APX-1005', 'Jacket', 'repeat_order', 'awaiting_po', 975, '2026-08-20', '2026-09-04', 9.7, 2.9, 22.5, 0.13, 35.7),
        ('APEX', 'Northwind Retail', 'Northwind', 'APX-1004', 'Shirt', 'dev_to_convert_costing', 'in_discussion', 1000, '2026-09-20', '2026-10-05', 6.3, 1.95, 15.2, 0.13, 36.0),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'new_order', 'in_discussion', 500, '2025-01-20', '2025-02-04', 5.2, 1.6, 12.8, 0.12, 30.0),
        ('NFK', 'Bluepeak Apparel', 'Bluepeak', 'NFK-2005', 'Hoodie', 'repeat_order', 'awaiting_po', 532, '2025-02-20', '2025-03-07', 7.0, 2.1, 16.4, 0.13, 30.3),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2004', 'Polo', 'dev_to_convert_costing', 'in_discussion', 565, '2025-03-20', '2025-04-04', 5.2, 1.6, 12.8, 0.12, 30.6),
        ('NFK', 'Meridian Fashion', 'Meridian', 'NFK-2005', 'Hoodie', 'new_order', 'awaiting_po', 598, '2025-04-20', '2025-05-05', 7.0, 2.1, 16.4, 0.13, 30.9),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'repeat_order', 'in_discussion', 630, '2025-05-20', '2025-06-04', 5.2, 1.6, 12.8, 0.12, 31.2),
        ('NFK', 'Bluepeak Apparel', 'Bluepeak', 'NFK-2005', 'Hoodie', 'dev_to_convert_costing', 'awaiting_po', 662, '2025-06-20', '2025-07-05', 7.0, 2.1, 16.4, 0.13, 31.5),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2004', 'Polo', 'new_order', 'in_discussion', 695, '2025-07-20', '2025-08-04', 5.2, 1.6, 12.8, 0.12, 31.8),
        ('NFK', 'Meridian Fashion', 'Meridian', 'NFK-2005', 'Hoodie', 'repeat_order', 'awaiting_po', 728, '2025-08-20', '2025-09-04', 7.0, 2.1, 16.4, 0.13, 32.1),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'dev_to_convert_costing', 'in_discussion', 760, '2025-09-20', '2025-10-05', 5.2, 1.6, 12.8, 0.12, 32.4),
        ('NFK', 'Bluepeak Apparel', 'Bluepeak', 'NFK-2005', 'Hoodie', 'new_order', 'awaiting_po', 792, '2025-10-20', '2025-11-04', 7.0, 2.1, 16.4, 0.13, 32.7),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2004', 'Polo', 'repeat_order', 'in_discussion', 825, '2025-11-20', '2025-12-05', 5.2, 1.6, 12.8, 0.12, 33.0),
        ('NFK', 'Meridian Fashion', 'Meridian', 'NFK-2005', 'Hoodie', 'dev_to_convert_costing', 'awaiting_po', 858, '2025-12-20', '2026-01-04', 7.0, 2.1, 16.4, 0.13, 33.3),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'new_order', 'in_discussion', 890, '2026-01-20', '2026-02-04', 5.2, 1.6, 12.8, 0.12, 33.6),
        ('NFK', 'Bluepeak Apparel', 'Bluepeak', 'NFK-2005', 'Hoodie', 'repeat_order', 'awaiting_po', 922, '2026-02-20', '2026-03-07', 7.0, 2.1, 16.4, 0.13, 33.9),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2004', 'Polo', 'dev_to_convert_costing', 'in_discussion', 955, '2026-03-20', '2026-04-04', 5.2, 1.6, 12.8, 0.12, 34.2),
        ('NFK', 'Meridian Fashion', 'Meridian', 'NFK-2005', 'Hoodie', 'new_order', 'awaiting_po', 988, '2026-04-20', '2026-05-05', 7.0, 2.1, 16.4, 0.13, 34.5),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'repeat_order', 'in_discussion', 1020, '2026-05-20', '2026-06-04', 5.2, 1.6, 12.8, 0.12, 34.8),
        ('NFK', 'Bluepeak Apparel', 'Bluepeak', 'NFK-2005', 'Hoodie', 'dev_to_convert_costing', 'awaiting_po', 1052, '2026-06-20', '2026-07-05', 7.0, 2.1, 16.4, 0.13, 35.1),
        ('NFK', 'Sunrise Kids', 'Sunrise', 'NFK-2004', 'Polo', 'new_order', 'in_discussion', 1085, '2026-07-20', '2026-08-04', 5.2, 1.6, 12.8, 0.12, 35.4),
        ('NFK', 'Meridian Fashion', 'Meridian', 'NFK-2005', 'Hoodie', 'repeat_order', 'awaiting_po', 1118, '2026-08-20', '2026-09-04', 7.0, 2.1, 16.4, 0.13, 35.7),
        ('NFK', 'Northwind Retail', 'Northwind', 'NFK-2004', 'Polo', 'dev_to_convert_costing', 'in_discussion', 1150, '2026-09-20', '2026-10-05', 5.2, 1.6, 12.8, 0.12, 36.0),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'new_order', 'in_discussion', 500, '2025-01-20', '2025-02-04', 13.8, 4.2, 28.5, 0.15, 30.0),
        ('SLS', 'Bluepeak Apparel', 'Bluepeak', 'SLS-3005', 'Cardigan', 'repeat_order', 'awaiting_po', 540, '2025-02-20', '2025-03-07', 15.3, 4.7, 30.5, 0.15, 30.3),
        ('SLS', 'Sunrise Kids', 'Sunrise', 'SLS-3004', 'Sweater', 'dev_to_convert_costing', 'in_discussion', 580, '2025-03-20', '2025-04-04', 13.8, 4.2, 28.5, 0.15, 30.6),
        ('SLS', 'Meridian Fashion', 'Meridian', 'SLS-3005', 'Cardigan', 'new_order', 'awaiting_po', 620, '2025-04-20', '2025-05-05', 15.3, 4.7, 30.5, 0.15, 30.9),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'repeat_order', 'in_discussion', 660, '2025-05-20', '2025-06-04', 13.8, 4.2, 28.5, 0.15, 31.2),
        ('SLS', 'Bluepeak Apparel', 'Bluepeak', 'SLS-3005', 'Cardigan', 'dev_to_convert_costing', 'awaiting_po', 700, '2025-06-20', '2025-07-05', 15.3, 4.7, 30.5, 0.15, 31.5),
        ('SLS', 'Sunrise Kids', 'Sunrise', 'SLS-3004', 'Sweater', 'new_order', 'in_discussion', 740, '2025-07-20', '2025-08-04', 13.8, 4.2, 28.5, 0.15, 31.8),
        ('SLS', 'Meridian Fashion', 'Meridian', 'SLS-3005', 'Cardigan', 'repeat_order', 'awaiting_po', 780, '2025-08-20', '2025-09-04', 15.3, 4.7, 30.5, 0.15, 32.1),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'dev_to_convert_costing', 'in_discussion', 820, '2025-09-20', '2025-10-05', 13.8, 4.2, 28.5, 0.15, 32.4),
        ('SLS', 'Bluepeak Apparel', 'Bluepeak', 'SLS-3005', 'Cardigan', 'new_order', 'awaiting_po', 860, '2025-10-20', '2025-11-04', 15.3, 4.7, 30.5, 0.15, 32.7),
        ('SLS', 'Sunrise Kids', 'Sunrise', 'SLS-3004', 'Sweater', 'repeat_order', 'in_discussion', 900, '2025-11-20', '2025-12-05', 13.8, 4.2, 28.5, 0.15, 33.0),
        ('SLS', 'Meridian Fashion', 'Meridian', 'SLS-3005', 'Cardigan', 'dev_to_convert_costing', 'awaiting_po', 940, '2025-12-20', '2026-01-04', 15.3, 4.7, 30.5, 0.15, 33.3),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'new_order', 'in_discussion', 980, '2026-01-20', '2026-02-04', 13.8, 4.2, 28.5, 0.15, 33.6),
        ('SLS', 'Bluepeak Apparel', 'Bluepeak', 'SLS-3005', 'Cardigan', 'repeat_order', 'awaiting_po', 1020, '2026-02-20', '2026-03-07', 15.3, 4.7, 30.5, 0.15, 33.9),
        ('SLS', 'Sunrise Kids', 'Sunrise', 'SLS-3004', 'Sweater', 'dev_to_convert_costing', 'in_discussion', 1060, '2026-03-20', '2026-04-04', 13.8, 4.2, 28.5, 0.15, 34.2),
        ('SLS', 'Meridian Fashion', 'Meridian', 'SLS-3005', 'Cardigan', 'new_order', 'awaiting_po', 1100, '2026-04-20', '2026-05-05', 15.3, 4.7, 30.5, 0.15, 34.5),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'repeat_order', 'in_discussion', 1140, '2026-05-20', '2026-06-04', 13.8, 4.2, 28.5, 0.15, 34.8),
        ('SLS', 'Bluepeak Apparel', 'Bluepeak', 'SLS-3005', 'Cardigan', 'dev_to_convert_costing', 'awaiting_po', 1180, '2026-06-20', '2026-07-05', 15.3, 4.7, 30.5, 0.15, 35.1),
        ('SLS', 'Sunrise Kids', 'Sunrise', 'SLS-3004', 'Sweater', 'new_order', 'in_discussion', 1220, '2026-07-20', '2026-08-04', 13.8, 4.2, 28.5, 0.15, 35.4),
        ('SLS', 'Meridian Fashion', 'Meridian', 'SLS-3005', 'Cardigan', 'repeat_order', 'awaiting_po', 1260, '2026-08-20', '2026-09-04', 15.3, 4.7, 30.5, 0.15, 35.7),
        ('SLS', 'Northwind Retail', 'Northwind', 'SLS-3004', 'Sweater', 'dev_to_convert_costing', 'in_discussion', 1300, '2026-09-20', '2026-10-05', 13.8, 4.2, 28.5, 0.15, 36.0)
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

-- Block Capacity: one reservation per factory, every month -----------------
WITH rows AS (
    SELECT v.*, nextval(pg_get_serial_sequence('order_projections', 'id')) AS new_id
    FROM (VALUES
        ('APEX', 'Northwind', '2025-01-05', 900, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-02-05', 920, 15.0, 0.13),
        ('APEX', 'Northwind', '2025-03-05', 940, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-04-05', 960, 15.0, 0.13),
        ('APEX', 'Northwind', '2025-05-05', 980, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-06-05', 1000, 15.0, 0.13),
        ('APEX', 'Northwind', '2025-07-05', 1020, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-08-05', 1040, 15.0, 0.13),
        ('APEX', 'Northwind', '2025-09-05', 1060, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-10-05', 1080, 15.0, 0.13),
        ('APEX', 'Northwind', '2025-11-05', 1100, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2025-12-05', 1120, 15.0, 0.13),
        ('APEX', 'Northwind', '2026-01-05', 1140, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2026-02-05', 1160, 15.0, 0.13),
        ('APEX', 'Northwind', '2026-03-05', 1180, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2026-04-05', 1200, 15.0, 0.13),
        ('APEX', 'Northwind', '2026-05-05', 1220, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2026-06-05', 1240, 15.0, 0.13),
        ('APEX', 'Northwind', '2026-07-05', 1260, 15.0, 0.13),
        ('APEX', 'Bluepeak', '2026-08-05', 1280, 15.0, 0.13),
        ('APEX', 'Northwind', '2026-09-05', 1300, 15.0, 0.13),
        ('NFK', 'Sunrise', '2025-01-05', 700, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-02-05', 715, 12.0, 0.11),
        ('NFK', 'Sunrise', '2025-03-05', 730, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-04-05', 745, 12.0, 0.11),
        ('NFK', 'Sunrise', '2025-05-05', 760, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-06-05', 775, 12.0, 0.11),
        ('NFK', 'Sunrise', '2025-07-05', 790, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-08-05', 805, 12.0, 0.11),
        ('NFK', 'Sunrise', '2025-09-05', 820, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-10-05', 835, 12.0, 0.11),
        ('NFK', 'Sunrise', '2025-11-05', 850, 12.0, 0.11),
        ('NFK', 'Meridian', '2025-12-05', 865, 12.0, 0.11),
        ('NFK', 'Sunrise', '2026-01-05', 880, 12.0, 0.11),
        ('NFK', 'Meridian', '2026-02-05', 895, 12.0, 0.11),
        ('NFK', 'Sunrise', '2026-03-05', 910, 12.0, 0.11),
        ('NFK', 'Meridian', '2026-04-05', 925, 12.0, 0.11),
        ('NFK', 'Sunrise', '2026-05-05', 940, 12.0, 0.11),
        ('NFK', 'Meridian', '2026-06-05', 955, 12.0, 0.11),
        ('NFK', 'Sunrise', '2026-07-05', 970, 12.0, 0.11),
        ('NFK', 'Meridian', '2026-08-05', 985, 12.0, 0.11),
        ('NFK', 'Sunrise', '2026-09-05', 1000, 12.0, 0.11),
        ('SLS', 'Bluepeak', '2025-01-05', 350, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-02-05', 358, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2025-03-05', 366, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-04-05', 374, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2025-05-05', 382, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-06-05', 390, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2025-07-05', 398, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-08-05', 406, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2025-09-05', 414, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-10-05', 422, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2025-11-05', 430, 27.0, 0.16),
        ('SLS', 'Sunrise', '2025-12-05', 438, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2026-01-05', 446, 27.0, 0.16),
        ('SLS', 'Sunrise', '2026-02-05', 454, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2026-03-05', 462, 27.0, 0.16),
        ('SLS', 'Sunrise', '2026-04-05', 470, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2026-05-05', 478, 27.0, 0.16),
        ('SLS', 'Sunrise', '2026-06-05', 486, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2026-07-05', 494, 27.0, 0.16),
        ('SLS', 'Sunrise', '2026-08-05', 502, 27.0, 0.16),
        ('SLS', 'Bluepeak', '2026-09-05', 510, 27.0, 0.16)
    ) AS v(factory, brand, pcd, qty, smv, epm)
)
INSERT INTO public.order_projections (id, projection_number, type, brand, factory, order_qty, pcd_date,
                                      smv, epm, is_cancelled, action_status, ou_id, visibility, version,
                                      created_at, updated_at)
SELECT r.new_id, 'PN-' || r.new_id, 'capacity', r.brand, f.short_name, r.qty, r.pcd,
       r.smv, r.epm, false, '', 1, true, 1, now(), now()
FROM rows r
JOIN public.factories f ON f.short_name = r.factory;

-- Summary: capacity vs. confirmed/projection minutes, per factory/month --
-- every row below should have non-zero confirmed_min and projection_min.
SELECT f.short_name, c.year, c.month, c.working_days, c.total_monthly_capacity AS capacity_min,
       (SELECT COALESCE(SUM((SELECT SUM((e->>'qty')::int) FROM jsonb_array_elements(po.matrix) e) * ob.smv), 0)
          FROM public.po_orderbook po JOIN public.orderbook ob ON ob.id = po.order_book_id
         WHERE ob.factory = f.short_name AND po.deleted_at IS NULL
           AND substr(po.pcd, 1, 7) = to_char(make_date(c.year::int, c.month::int, 1), 'YYYY-MM')) AS confirmed_min,
       (SELECT COALESCE(SUM(p.order_qty * p.smv), 0) FROM public.order_projections p
         WHERE p.factory = f.short_name AND p.type IN ('projection','capacity') AND p.deleted_at IS NULL
           AND substr(p.pcd_date, 1, 7) = to_char(make_date(c.year::int, c.month::int, 1), 'YYYY-MM')) AS projection_min
FROM public.monthly_capacity c JOIN public.factories f ON f.id = c.factory_id
WHERE c.deleted_at IS NULL
ORDER BY f.short_name, c.year, c.month;

-- Sanity check: any month with zero confirmed or zero projection (should be 0 rows).
SELECT f.short_name, c.year, c.month
FROM public.monthly_capacity c JOIN public.factories f ON f.id = c.factory_id
WHERE c.deleted_at IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.po_orderbook po JOIN public.orderbook ob ON ob.id = po.order_book_id
     WHERE ob.factory = f.short_name AND po.deleted_at IS NULL
       AND substr(po.pcd, 1, 7) = to_char(make_date(c.year::int, c.month::int, 1), 'YYYY-MM'))
UNION ALL
SELECT f.short_name, c.year, c.month
FROM public.monthly_capacity c JOIN public.factories f ON f.id = c.factory_id
WHERE c.deleted_at IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.order_projections p
     WHERE p.factory = f.short_name AND p.type IN ('projection','capacity') AND p.deleted_at IS NULL
       AND substr(p.pcd_date, 1, 7) = to_char(make_date(c.year::int, c.month::int, 1), 'YYYY-MM'));

SELECT 'factories' t, count(*) FROM public.factories
UNION ALL SELECT 'buyers', count(*) FROM public.buyers
UNION ALL SELECT 'monthly_capacity', count(*) FROM public.monthly_capacity
UNION ALL SELECT 'monthly_performance', count(*) FROM public.monthly_performance
UNION ALL SELECT 'orderbook', count(*) FROM public.orderbook
UNION ALL SELECT 'po_orderbook', count(*) FROM public.po_orderbook
UNION ALL SELECT 'order_projections (projection)', count(*) FROM public.order_projections WHERE type = 'projection'
UNION ALL SELECT 'order_projections (capacity)', count(*) FROM public.order_projections WHERE type = 'capacity';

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
