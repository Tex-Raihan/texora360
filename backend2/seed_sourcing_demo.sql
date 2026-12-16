-- SOURCING DEMO dataset: CEO-approved cost sheets whose lines fill the USN
-- Pool, Item's Groups and the Draft / Schedule bidding lists, so the whole
-- sourcing flow can be walked locally. Values are made up.
--
--   psql -h localhost -U postgres -d postgres -f seed_sourcing_demo.sql
--
-- What it creates, all linked to each other:
--   * 5 order book styles, SRC-1001..SRC-1005 (one per demo buyer, each at
--     its own factory — run seed_demo_5.sql first for those)
--   * 1 PO per style (Navy + White), whose quantity is the style's order qty
--   * 5 cost sheets at 400_cs_ceo_approved, one per style, with PCD dates
--     from overdue to six weeks out (the pool's Due column)
--   * each line's quantity is what Cost Details works out from the PO: its
--     consumption (yy) is set so yy × order qty is the line's qty, and
--     total / cost / per_pcs_value are stored as the Cost Details save
--     stores them — so the backend's PO-driven refresh (internal/costing)
--     finds nothing to change
--   * 23 cost sheet lines (USNs) that between them hit every pool rule:
--       Cotton Sewing Thread 40/2  trim, non-nominated, 5 sheets: open group
--                                  BG-TRM with 2; the other 3 are in the pool
--                                  with that group suggested
--       100% Cotton Twill 3/1      fabric, nominated (Square Textiles):
--                                  open nominated group BG-FAB with both
--       Polyester Lining 210T      fabric, non-nominated, 3 sheets: in the
--                                  pool, groupable, no group yet
--       YKK #5 Vislon Zipper       trim, nominated (YKK Bangladesh), 2
--                                  sheets: in the pool, groupable
--       Woven Main Label           trim, nominated (Avery Dennison), 1 sheet:
--                                  single nominated, never grouped
--       Metal Shank Button 20L     trim, nominated with no supplier: single
--                                  nominated, out to bid in draft BE (pool)
--       Drawcord 6mm               other: out to bid in draft BE (pool)
--       Export Carton 5-ply        packing: group BG-PCK, out to bid in draft
--                                  BE (groups)
--       Poly Bag 12x16             packing, 4 sheets: 2 in group BG-PCK, out
--                                  to bid in scheduled BE (groups); 2 in pool
--       Elastic 25mm               trim: out to bid in scheduled BE (pool)
--   * 4 item groups (2 open, 2 bidding) and 4 bidding events: 2 draft, 2
--     scheduled (starting in 2 and 5 days, so they don't go live yet)
--
-- Re-runnable: it first removes what an earlier run made — every row tied
-- to an SRC-% style, plus any group or bidding event that holds one of
-- their lines (including ones made by hand while testing; a group such an
-- event held that isn't itself removed goes back to open). Nothing else is
-- touched.
--
-- ou_id is 1 and ou_gid the Default group on every row, so ADMIN, Source,
-- IE, Audit and CEO all see them.

-- psql on Windows otherwise reads this file as WIN1252.
SET client_encoding = 'UTF8';

BEGIN;

-- Earlier run -----------------------------------------------------------------
CREATE TEMP TABLE _old_orders ON COMMIT DROP AS
    SELECT id FROM public.orderbook WHERE style_num LIKE 'SRC-%';
CREATE TEMP TABLE _old_sheets ON COMMIT DROP AS
    SELECT id FROM public.cost_sheets WHERE order_book_id IN (SELECT id FROM _old_orders);
CREATE TEMP TABLE _old_items ON COMMIT DROP AS
    SELECT id FROM public.items WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
CREATE TEMP TABLE _old_events ON COMMIT DROP AS
    SELECT bidding_event_id AS id FROM public.bidding_event_items WHERE item_id IN (SELECT id FROM _old_items)
    UNION
    SELECT bidding_event_id FROM public.bidding_offers WHERE item_id IN (SELECT id FROM _old_items);
CREATE TEMP TABLE _old_groups ON COMMIT DROP AS
    SELECT DISTINCT item_group_id AS id FROM public.item_group_members WHERE item_id IN (SELECT id FROM _old_items);

-- A group one of those events held, that has no demo line itself, is open
-- again once the event goes — unless an open twin already took its place.
UPDATE public.item_groups g SET status = 'open', updated_at = now()
WHERE g.id IN (SELECT item_group_id FROM public.bidding_event_items
               WHERE bidding_event_id IN (SELECT id FROM _old_events) AND item_group_id IS NOT NULL)
  AND g.id NOT IN (SELECT id FROM _old_groups)
  AND g.status <> 'open'
  AND NOT EXISTS (SELECT 1 FROM public.item_groups o
                  WHERE o.status = 'open' AND o.deleted_at IS NULL AND o.id <> g.id
                    AND o.category = g.category AND o.item_name_key = g.item_name_key
                    AND o.supplier_key = g.supplier_key);

DELETE FROM public.bidding_offers      WHERE bidding_event_id IN (SELECT id FROM _old_events);
DELETE FROM public.bidding_event_items WHERE bidding_event_id IN (SELECT id FROM _old_events);
DELETE FROM public.bidding_events      WHERE id IN (SELECT id FROM _old_events);
DELETE FROM public.item_group_members  WHERE item_group_id IN (SELECT id FROM _old_groups);
DELETE FROM public.item_groups         WHERE id IN (SELECT id FROM _old_groups);

DELETE FROM public.pi                  WHERE item_id IN (SELECT id FROM _old_items);
DELETE FROM public.price_quotations    WHERE item_id IN (SELECT id FROM _old_items);
DELETE FROM public.review_informations WHERE item_id IN (SELECT id FROM _old_items);
DELETE FROM public.items               WHERE id IN (SELECT id FROM _old_items);
DELETE FROM public.item_sets              WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.order_breaks           WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.feasibility_sub_models WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.feasibility_models     WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.file_approvals         WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.user_cost_sheets       WHERE cost_sheet_id IN (SELECT id FROM _old_sheets);
DELETE FROM public.cost_sheets         WHERE id IN (SELECT id FROM _old_sheets);
DELETE FROM public.po_orderbook        WHERE order_book_id IN (SELECT id FROM _old_orders);
DELETE FROM public.orderbook           WHERE id IN (SELECT id FROM _old_orders);

-- The group every row goes in ----------------------------------------------
CREATE TEMP TABLE _gid ON COMMIT DROP AS
    SELECT id FROM public.groups WHERE parent_group_id = 0 AND name = 'Default' LIMIT 1;

-- Order Book: one style per demo buyer --------------------------------------
CREATE TEMP TABLE _sheet ON COMMIT DROP AS
SELECT * FROM (VALUES
    ('S1', 'SRC-1001', 'APEX', 'Shirt',   'Northwind Retail',       15.0,  6.2, 1.9,  5, 2400, -5),
    ('S2', 'SRC-1002', 'HBO',  'Jacket',  'Bluepeak Apparel',       24.0, 10.5, 3.1,  4, 1400,  3),
    ('S3', 'SRC-1003', 'NFK',  'Polo',    'Sunrise Kids',           11.0,  5.1, 1.55, 3, 2200, 10),
    ('S4', 'SRC-1004', 'RVD',  'Trouser', 'Meridian Fashion',       19.0,  8.4, 2.4,  4, 1800, 20),
    ('S5', 'SRC-1005', 'SLS',  'Sweater', 'Coral Coast Outfitters', 28.5, 13.5, 4.1,  2, 3000, 45)
) AS v(sheet, style_num, factory_short, department, buyer, smv, fob, cm, planed_line, qty, pcd_in_days);

INSERT INTO public.orderbook (buyer_id, buyer_name, brand, style_num, factory, planed_line,
                              fob, smv, cm, department, status, size, colour, fob_currency, cm_currency,
                              ou_id, ou_gid, visibility, version, created_at, updated_at)
SELECT b.id, b.buyer_name, (SELECT bb.brand_name FROM public.buyer_brands bb WHERE bb.buyer_id = b.id AND bb.deleted_at IS NULL ORDER BY bb.id LIMIT 1),
       s.style_num, f.short_name, s.planed_line,
       s.fob, s.smv, s.cm, s.department, '21_order_create',
       '["S","M","L","XL"]'::jsonb, '["Navy","White"]'::jsonb, 'USD', 'USD',
       1, (SELECT id FROM _gid), true, 1, now(), now()
FROM _sheet s
JOIN public.factories f ON f.short_name = s.factory_short
JOIN public.buyers b ON b.buyer_name = s.buyer
ORDER BY s.sheet;

-- One PO per style: Navy and White, half the order qty each. A colour's
-- orderQty repeats on each of its size rows and counts once
-- (models.PoOrderBookMatrixEntry), so the PO's quantity is the style's qty.
INSERT INTO public.po_orderbook (order_book_id, buyer_id, po_number, pcd, ship_date, matrix,
                                 ou_id, ou_gid, visibility, version,
                                 created_by_name, created_by_role, created_at, updated_at)
SELECT o.id, o.buyer_id, 'PO-' || s.style_num,
       to_char(current_date + s.pcd_in_days, 'YYYY-MM-DD'),
       to_char(current_date + s.pcd_in_days + 30, 'YYYY-MM-DD'),
       jsonb_build_array(
           jsonb_build_object('colour', 'Navy',  'size', 'M', 'qty', s.qty / 4, 'orderQty', s.qty / 2),
           jsonb_build_object('colour', 'Navy',  'size', 'L', 'qty', s.qty / 4, 'orderQty', s.qty / 2),
           jsonb_build_object('colour', 'White', 'size', 'M', 'qty', s.qty - s.qty / 2, 'orderQty', s.qty - s.qty / 2)),
       1, (SELECT id FROM _gid), true, 1,
       'Dev Admin', 'ADMIN', now() - interval '8 days', now() - interval '8 days'
FROM _sheet s
JOIN public.orderbook o ON o.style_num = s.style_num
ORDER BY s.sheet;

-- Cost sheets, all CEO-approved ---------------------------------------------
INSERT INTO public.cost_sheets (order_no, buyer, style, item, status, qty, plannedline, smv, no_of_color,
                                podate, pcddate, shipment, submitdate, approved_date, financials,
                                public_id, order_book_id, child_id,
                                ou_id, ou_name, ou_gid, visibility, version,
                                created_by_name, created_by_role, updated_by_name, updated_by_role,
                                created_at, updated_at)
SELECT 'G26-' || o.id, o.buyer_name, o.style_num, o.department, '400_cs_ceo_approved', s.qty, s.planed_line,
       s.smv, '2',
       to_char(current_date - 40, 'YYYY-MM-DD'),
       to_char(current_date + s.pcd_in_days, 'YYYY-MM-DD'),
       to_char(current_date + s.pcd_in_days + 30, 'YYYY-MM-DD'),
       to_char((now() - interval '6 days') AT TIME ZONE 'Asia/Dhaka', 'YYYY-MM-DD"T"HH24:MI:SS') || '+06:00',
       to_char((now() - interval '1 day') AT TIME ZONE 'Asia/Dhaka', 'YYYY-MM-DD"T"HH24:MI:SS') || '+06:00',
       jsonb_build_object('fob', s.fob, 'cm', s.cm, 'perPcsCm', s.cm, 'perDznCm', s.cm * 12,
                          'cmPercent', round((s.cm / s.fob * 100)::numeric, 2), 'totalCmValue', s.cm * s.qty),
       uuid_generate_v4(), o.id, '[]'::jsonb,
       1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
       'Dev Admin', 'ADMIN', 'Dev Admin', 'ADMIN',
       now() - interval '7 days', now() - interval '1 day'
FROM _sheet s
JOIN public.orderbook o ON o.style_num = s.style_num
ORDER BY s.sheet;

-- Lines (USNs) ----------------------------------------------------------------
CREATE TEMP TABLE _line ON COMMIT DROP AS
SELECT * FROM (VALUES
    -- line,        sheet, category,  item_name,                   item_type,       source,          supplier,          um,     qty,  price
    ('thread-S1',   'S1', 'trim',    'Cotton Sewing Thread 40/2', 'Sewing Thread', 'Non-Nominated', '',                'CONE',  120, 1.85),
    ('thread-S2',   'S2', 'trim',    'Cotton Sewing Thread 40/2', 'Sewing Thread', 'Non-Nominated', '',                'CONE',   80, 1.85),
    ('thread-S3',   'S3', 'trim',    'Cotton Sewing Thread 40/2', 'Sewing Thread', 'Non-Nominated', '',                'CONE',  150, 1.85),
    ('thread-S4',   'S4', 'trim',    'Cotton Sewing Thread 40/2', 'Sewing Thread', 'Non-Nominated', '',                'CONE',   60, 1.85),
    ('thread-S5',   'S5', 'trim',    'Cotton Sewing Thread 40/2', 'Sewing Thread', 'Non-Nominated', '',                'CONE',   90, 1.85),
    ('twill-S1',    'S1', 'fabric',  '100% Cotton Twill 3/1',     'Woven',         'Nominated',     'Square Textiles', 'YDS',  2400, 3.10),
    ('twill-S4',    'S4', 'fabric',  '100% Cotton Twill 3/1',     'Woven',         'Nominated',     'Square Textiles', 'YDS',  1800, 3.10),
    ('lining-S1',   'S1', 'fabric',  'Polyester Lining 210T',     'Woven',         'Non-Nominated', '',                'YDS',   900, 1.25),
    ('lining-S2',   'S2', 'fabric',  'Polyester Lining 210T',     'Woven',         'Non-Nominated', '',                'YDS',  1100, 1.25),
    ('lining-S3',   'S3', 'fabric',  'Polyester Lining 210T',     'Woven',         'Non-Nominated', '',                'YDS',   700, 1.30),
    ('zipper-S2',   'S2', 'trim',    'YKK #5 Vislon Zipper',      'Zipper',        'Nominated',     'YKK Bangladesh',  'PCS',  1400, 0.38),
    ('zipper-S3',   'S3', 'trim',    'YKK #5 Vislon Zipper',      'Zipper',        'Nominated',     'YKK Bangladesh',  'PCS',  2200, 0.40),
    ('label-S4',    'S4', 'trim',    'Woven Main Label',          'Label',         'Nominated',     'Avery Dennison',  'PCS',  3000, 0.06),
    ('button-S5',   'S5', 'trim',    'Metal Shank Button 20L',    'Button',        'Nominated',     '',                'PCS',  6000, 0.09),
    ('drawcord-S1', 'S1', 'other',   'Drawcord 6mm',              'Cord',          'Non-Nominated', '',                'MTR',  1500, 0.12),
    ('carton-S3',   'S3', 'packing', 'Export Carton 5-ply',       'Carton',        'Non-Nominated', '',                'PCS',   120, 1.10),
    ('carton-S5',   'S5', 'packing', 'Export Carton 5-ply',       'Carton',        'Non-Nominated', '',                'PCS',    90, 1.10),
    ('polybag-S1',  'S1', 'packing', 'Poly Bag 12x16',            'Poly Bag',      'Non-Nominated', '',                'PCS',  2400, 0.03),
    ('polybag-S2',  'S2', 'packing', 'Poly Bag 12x16',            'Poly Bag',      'Non-Nominated', '',                'PCS',  1400, 0.03),
    ('polybag-S3',  'S3', 'packing', 'Poly Bag 12x16',            'Poly Bag',      'Non-Nominated', '',                'PCS',  2200, 0.03),
    ('polybag-S4',  'S4', 'packing', 'Poly Bag 12x16',            'Poly Bag',      'Non-Nominated', '',                'PCS',  1800, 0.03),
    ('elastic-S2',  'S2', 'trim',    'Elastic 25mm',              'Elastic',       'Non-Nominated', '',                'MTR',   800, 0.15),
    ('elastic-S4',  'S4', 'trim',    'Elastic 25mm',              'Elastic',       'Non-Nominated', '',                'MTR',  1200, 0.15)
) AS v(line, sheet, category, item_name, item_type, source, supplier, um, qty, price);

-- usn is the app's format (models.newUsn): category letter, the number of
-- the sheet's CS number (G26-44 -> 44), dash, 8 characters without 0/O/1/I.
CREATE TEMP TABLE _item (line text, item_id bigint) ON COMMIT DROP;
WITH ins AS (
    INSERT INTO public.items (cost_sheet_id, category, usn, item_name, item_type, description, source,
                              develop_supplier, um, yy, wastage, total_req, price, total, cost, per_pcs_value,
                              status, extra, materials_list,
                              ou_id, ou_name, ou_gid, visibility, version,
                              created_by_name, created_by_role, created_at, updated_at)
    SELECT cs.id, l.category,
           CASE l.category WHEN 'fabric' THEN 'F' WHEN 'trim' THEN 'T' WHEN 'packing' THEN 'P' ELSE 'O' END
               || substring(cs.order_no FROM '-([0-9]+)$') || '-' || suffix.s,
           l.item_name, l.item_type, l.item_name || ' - ' || s.style_num, l.source,
           -- yy × order qty = the line's qty; total is that qty (Cost
           -- Details' Total Required Quantity), cost = total × price.
           l.supplier, l.um, l.qty::numeric / s.qty, 0, l.qty, l.price, l.qty, l.qty * l.price,
           l.qty * l.price / s.qty, 'pending', '{}'::jsonb, true,
           1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
           'Dev Admin', 'ADMIN', now() - interval '7 days', now() - interval '7 days'
    FROM _line l
    JOIN _sheet s ON s.sheet = l.sheet
    JOIN public.orderbook o ON o.style_num = s.style_num
    JOIN public.cost_sheets cs ON cs.order_book_id = o.id
    CROSS JOIN LATERAL (
        SELECT string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '') AS s
        FROM generate_series(1, 8) WHERE l.line IS NOT NULL
    ) suffix
    RETURNING id, cost_sheet_id, item_name
)
INSERT INTO _item (line, item_id)
SELECT l.line, ins.id
FROM ins
JOIN public.cost_sheets cs ON cs.id = ins.cost_sheet_id
JOIN public.orderbook o ON o.id = cs.order_book_id
JOIN _sheet s ON s.style_num = o.style_num
JOIN _line l ON l.sheet = s.sheet AND l.item_name = ins.item_name;

-- Item's Groups -----------------------------------------------------------------
CREATE TEMP TABLE _grp ON COMMIT DROP AS
SELECT * FROM (VALUES
    ('thread',  'trim',    'Cotton Sewing Thread 40/2', false, '',                'open',    'TRM'),
    ('twill',   'fabric',  '100% Cotton Twill 3/1',     true,  'Square Textiles', 'open',    'FAB'),
    ('polybag', 'packing', 'Poly Bag 12x16',            false, '',                'bidding', 'PCK'),
    ('carton',  'packing', 'Export Carton 5-ply',       false, '',                'bidding', 'PCK')
) AS v(grp, category, item_name, nominated, supplier, status, prefix);

CREATE TEMP TABLE _group (grp text, group_id bigint) ON COMMIT DROP;
WITH ins AS (
    INSERT INTO public.item_groups (category, item_name, item_name_key, nominated, supplier_name, supplier_key,
                                    subtitle, status, ou_id, ou_name, ou_gid, visibility, version,
                                    created_by_name, created_by_role, created_at, updated_at)
    SELECT g.category, g.item_name, lower(trim(g.item_name)), g.nominated, g.supplier,
           CASE WHEN g.nominated THEN lower(trim(g.supplier)) ELSE '' END,
           '', g.status, 1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
           'Dev Admin', 'ADMIN', now() - interval '3 days', now() - interval '3 days'
    FROM _grp g
    RETURNING id, item_name
)
INSERT INTO _group (grp, group_id)
SELECT g.grp, ins.id FROM ins JOIN _grp g ON g.item_name = ins.item_name;

-- Codes as models.ItemGroupCode: BG-<prefix>-<id, at least 3 digits>.
UPDATE public.item_groups ig
SET code = 'BG-' || g.prefix || '-' || CASE WHEN ig.id < 1000 THEN lpad(ig.id::text, 3, '0') ELSE ig.id::text END
FROM _group x JOIN _grp g ON g.grp = x.grp
WHERE ig.id = x.group_id;

INSERT INTO public.item_group_members (item_group_id, item_id, ou_id, ou_name, ou_gid, visibility, version,
                                       created_by_name, created_by_role, created_at, updated_at)
SELECT x.group_id, i.item_id, 1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
       'Dev Admin', 'ADMIN', now() - interval '3 days', now() - interval '3 days'
FROM (VALUES
    ('thread', 'thread-S1'), ('thread', 'thread-S2'),
    ('twill', 'twill-S1'), ('twill', 'twill-S4'),
    ('polybag', 'polybag-S1'), ('polybag', 'polybag-S2'),
    ('carton', 'carton-S3'), ('carton', 'carton-S5')
) AS m(grp, line)
JOIN _group x ON x.grp = m.grp
JOIN _item i ON i.line = m.line;

-- Bidding events: 2 draft, 2 scheduled ------------------------------------------
CREATE TEMP TABLE _evt ON COMMIT DROP AS
SELECT * FROM (VALUES
    ('draft-pool',      'uns_pool',    'draft',     950.00,  7, NULL::int),
    ('draft-groups',    'item_groups', 'draft',     230.00,  5, NULL::int),
    ('scheduled-groups','item_groups', 'scheduled', 110.00,  7, 2),
    ('scheduled-pool',  'uns_pool',    'scheduled', 290.00, 10, 5)
) AS v(evt, source, status, target_price, bidding_days, start_in_days);

CREATE TEMP TABLE _event (evt text, event_id bigint) ON COMMIT DROP;
WITH ins AS (
    INSERT INTO public.bidding_events (source, status, target_price, currency, bidding_days, start_at, end_at,
                                       ou_id, ou_name, ou_gid, visibility, version,
                                       created_by_name, created_by_role, created_at, updated_at)
    SELECT e.source, e.status, e.target_price, 'USD', e.bidding_days,
           date_trunc('hour', now()) + make_interval(days => e.start_in_days),
           date_trunc('hour', now()) + make_interval(days => e.start_in_days + e.bidding_days),
           1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
           'Dev Admin', 'ADMIN', now() - interval '1 day', now() - interval '1 day'
    FROM _evt e
    RETURNING id, source, status, target_price
)
INSERT INTO _event (evt, event_id)
SELECT e.evt, ins.id FROM ins
JOIN _evt e ON e.source = ins.source AND e.status = ins.status AND e.target_price = ins.target_price;

-- Codes as models.BiddingEventCode: BE-<id, at least 4 digits>.
UPDATE public.bidding_events be
SET code = 'BE-' || CASE WHEN be.id < 10000 THEN lpad(be.id::text, 4, '0') ELSE be.id::text END
WHERE be.id IN (SELECT event_id FROM _event);

-- Reserve the lines as sourcing.Reserve does: a group's members carry its id,
-- picked pool lines none. (The two groups above are already 'bidding'.)
INSERT INTO public.bidding_event_items (bidding_event_id, item_id, item_group_id,
                                        ou_id, ou_name, ou_gid, visibility, version,
                                        created_by_name, created_by_role, created_at, updated_at)
SELECT x.event_id, i.item_id, NULL, 1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
       'Dev Admin', 'ADMIN', now() - interval '1 day', now() - interval '1 day'
FROM (VALUES
    ('draft-pool', 'drawcord-S1'), ('draft-pool', 'button-S5'),
    ('scheduled-pool', 'elastic-S2'), ('scheduled-pool', 'elastic-S4')
) AS r(evt, line)
JOIN _event x ON x.evt = r.evt
JOIN _item i ON i.line = r.line
UNION ALL
SELECT x.event_id, m.item_id, m.item_group_id, 1, 'Dev Admin', (SELECT id FROM _gid), true, 1,
       'Dev Admin', 'ADMIN', now() - interval '1 day', now() - interval '1 day'
FROM (VALUES ('draft-groups', 'carton'), ('scheduled-groups', 'polybag')) AS r(evt, grp)
JOIN _event x ON x.evt = r.evt
JOIN _group g ON g.grp = r.grp
JOIN public.item_group_members m ON m.item_group_id = g.group_id;

-- What it made ------------------------------------------------------------------
SELECT 'orders' AS what, count(*) FROM public.orderbook WHERE style_num LIKE 'SRC-%'
UNION ALL SELECT 'approved cost sheets', count(*) FROM public.cost_sheets cs
          JOIN public.orderbook o ON o.id = cs.order_book_id
          WHERE o.style_num LIKE 'SRC-%' AND cs.status = '400_cs_ceo_approved'
UNION ALL SELECT 'lines', count(*) FROM _item
UNION ALL SELECT 'groups (open)', count(*) FROM public.item_groups WHERE id IN (SELECT group_id FROM _group) AND status = 'open'
UNION ALL SELECT 'groups (bidding)', count(*) FROM public.item_groups WHERE id IN (SELECT group_id FROM _group) AND status = 'bidding'
UNION ALL SELECT 'bidding events (draft)', count(*) FROM public.bidding_events WHERE id IN (SELECT event_id FROM _event) AND status = 'draft'
UNION ALL SELECT 'bidding events (scheduled)', count(*) FROM public.bidding_events WHERE id IN (SELECT event_id FROM _event) AND status = 'scheduled';

COMMIT;
