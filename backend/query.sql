-- fabrics_query.sql

-- Find products with non-empty fabrics JSONB array that do not have corresponding entries in the fabrics table (most probably deleted products)
SELECT p.id, p.fabrics, p.deleted_at  FROM public.products p where 
p.fabrics <> '[]'
and id not in (SELECT product_id FROM public.fabrics);


-- select p.fabrics from products as p
-- where p.fabrics <> '[]' and p.deleted_at is null;

-- Get total count of ALL fabric items across all products
SELECT 
    COUNT(*) as total_products_with_fabrics,
    SUM(jsonb_array_length(p.fabrics)) as total_fabric_items
FROM products AS p
WHERE p.fabrics <> '[]' 
    AND p.fabrics IS NOT NULL
    AND p.deleted_at IS NULL



    -- Find products with missing trims
SELECT 
    p.id as product_id,
    p.style,
    jsonb_array_length(p.trims) as trims_in_json,
    COUNT(t.id) as trims_in_table,
    jsonb_array_length(p.trims) - COUNT(t.id) as missing_count
FROM products p
LEFT JOIN trims t ON t.product_id = p.id AND t.deleted_at IS NULL
WHERE p.trims <> '[]' 
    AND p.trims IS NOT NULL 
    AND p.deleted_at IS NULL
GROUP BY p.id, p.style, p.trims
HAVING jsonb_array_length(p.trims) > COUNT(t.id)
ORDER BY missing_count DESC;


-- Find products with missing packings
SELECT 
    p.id as product_id,
    p.style,
    jsonb_array_length(p.packing) as packing_in_json,
    COUNT(pk.id) as packing_in_table,
    jsonb_array_length(p.packing) - COUNT(pk.id) as missing_count
FROM products p
LEFT JOIN packings pk ON pk.product_id = p.id AND pk.deleted_at IS NULL
WHERE p.packing <> '[]' 
    AND p.packing IS NOT NULL 
    AND p.deleted_at IS NULL
GROUP BY p.id, p.style, p.packing
HAVING jsonb_array_length(p.packing) > COUNT(pk.id)
ORDER BY product_id DESC;


-- Get total count of ALL packing items across all products
SELECT 
    'JSON Count' as source,
    COALESCE(SUM(jsonb_array_length(packing)), 0) as count
FROM products 
WHERE packing <> '[]' AND packing IS NOT NULL AND deleted_at IS NULL

UNION ALL

SELECT 
    'Table Count' as source,
    COUNT(*) as count
FROM packings
WHERE deleted_at IS NULL;




---------------------------   Update Supplier Usn    ----------------------------
---- (Fabric, trim, packing, mis and other)

--- FABRICS
update supplier_data_models s
set usn = f.usn
from fabrics f
where s.fabric_id = f.id;

--- TRIMS
update supplier_data_models s
set usn = t.usn
from trims t
where s.trim_id = t.id;

--- PACKINGS
update supplier_data_models s
set usn = p.usn
from packings p
where s.packing_id = p.id;

--- MIS
update supplier_data_models s
set usn = m.usn
from mis m
where s.mis_id = m.id;

--- OTHERS
update supplier_data_models s
set usn = o.usn
from others o
where s.other_id = o.id;


-- Performance Data entry from activity Query
INSERT INTO performances (
    user_id,
    role,
    entity_type,
    entity_id,
    date,
    assigned_time,
    completed_time,
    status,
    is_on_time,
    percentage,
    notes,
    created_at,
    updated_at,
    visibility
)
SELECT 
    a.user_id,
    a.role,
    a.entity_type,
    a.entity_id,
    a.created_at::date as date,
    
    -- Calculate assigned_time based on role and status
    CASE 
        -- Merchandiser role mappings
        WHEN a.role = 'Merchandiser' AND a.activity ~ 'from ''(120_cs_snd_back_IEToMar|250_cs_snd_back_audit|350_cs_ceo_snd_back)'' to ''(101_cs_ie|200_cs_posted)''' 
            THEN a.created_at + INTERVAL '1 day'
        WHEN a.role = 'Merchandiser' AND a.activity ~ 'from ''400_cs_ceo_approved'' to ''520_pi_add_cs''' 
            THEN a.created_at + INTERVAL '2 days'
            
        -- IE role mappings
        WHEN a.role = 'IE' AND a.activity ~ 'from ''101_cs_ie'' to ''201_cs_smv_ie_check''' 
            THEN a.created_at + INTERVAL '1 day'
        WHEN a.role = 'IE' AND a.activity ~ 'from ''201_cs_smv_ie_check'' to ''200_cs_posted''' 
            THEN a.created_at + INTERVAL '1 day'
            
        -- Audit role mapping
        WHEN a.role = 'Audit' AND a.activity ~ 'from ''200_cs_posted'' to ''300_cs_audit_rv''' 
            THEN a.created_at + INTERVAL '1 day'
            
        -- CEO role mapping
        WHEN a.role = 'CEO' AND a.activity ~ 'from ''300_cs_audit_rv'' to ''400_cs_ceo_approved''' 
            THEN a.created_at + INTERVAL '1 day'
            
        ELSE a.created_at + INTERVAL '1 day' -- default
    END as assigned_time,
    
    a.created_at as completed_time,
    
    -- Calculate status
    CASE 
        WHEN a.created_at <= (
            CASE 
                WHEN a.role = 'Merchandiser' AND a.activity ~ 'from ''(120_cs_snd_back_IEToMar|250_cs_snd_back_audit|350_cs_ceo_snd_back)'' to ''(101_cs_ie|200_cs_posted)''' 
                    THEN a.created_at + INTERVAL '1 day'
                WHEN a.role = 'Merchandiser' AND a.activity ~ 'from ''400_cs_ceo_approved'' to ''520_pi_add_cs''' 
                    THEN a.created_at + INTERVAL '2 days'
                WHEN a.role IN ('IE', 'Audit', 'CEO') 
                    THEN a.created_at + INTERVAL '1 day'
                ELSE a.created_at + INTERVAL '1 day'
            END
        ) THEN 'completed'
        ELSE 'delayed'
    END as status,
    
    -- Calculate is_on_time
    a.created_at <= (a.created_at + INTERVAL '1 day') as is_on_time,
    
    -- Calculate percentage
    CASE 
        WHEN a.created_at <= (a.created_at + INTERVAL '1 day') THEN 100.00
        ELSE GREATEST(0, 100 - (EXTRACT(EPOCH FROM (a.created_at - (a.created_at + INTERVAL '1 day'))) / 86400 * 100))
    END as percentage,
    
    a.activity as notes,
    NOW() as created_at,
    NOW() as updated_at,
    true as visibility
    
FROM activities a
WHERE 
    a.type = 'update' 
    AND a.status = 'success'
    AND a.activity LIKE '%updated status from%to%'
    AND a.deleted_at IS NULL;



-------------------------------------------------------------------------------------
----------------------------- Index Drop and Create Start --------------------------
--------<<<<<<<<<<<<<<<<<<<<-------- duplicate usn error -------------->>>>>>>>>>>>>------
-------------------------------------------------------------------------------------


SELECT * FROM public.fabrics
ORDER BY id ASC 

DROP INDEX IF EXISTS idx_fabrics_usn;

CREATE UNIQUE INDEX idx_fabrics_usn 
ON fabrics (product_id, usn) 
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS idx_trims_usn;

CREATE UNIQUE INDEX idx_trims_usn 
ON trims (product_id, usn) 
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS idx_packings_usn;

CREATE UNIQUE INDEX idx_packings_usn 
ON packings (product_id, usn) 
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS idx_mis_usn;

CREATE UNIQUE INDEX idx_mis_usn 
ON mis (product_id, usn) 
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS idx_others_usn;

CREATE UNIQUE INDEX idx_others_usn 
ON others (product_id, usn) 
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS ux_itemsets_product_item;

CREATE UNIQUE INDEX ux_itemsets_product_item 
ON item_sets (product_id, item_name)
WHERE deleted_at IS NULL;

DROP INDEX IF EXISTS idx_feasibility_models_product_id;

CREATE UNIQUE INDEX idx_feasibility_models_product_id 
ON feasibility_models (product_id)
WHERE deleted_at IS NULL;


DROP INDEX IF EXISTS ux_feasibilitysub_prod_day;
ALTER TABLE feasibility_sub_models 
DROP CONSTRAINT ux_feasibilitysub_prod_day;

CREATE UNIQUE INDEX ux_feasibilitysub_prod_day 
ON feasibility_sub_models (product_id, days)
WHERE deleted_at IS NULL;


-------------------------------------------------------------------------------------
-------------------------------  Index Drop and Create End --------------------------
-------------------------------------------------------------------------------------

SELECT indexname, indexdef 
FROM pg_indexes 
WHERE tablename = 'order_breaks';


DROP INDEX IF EXISTS ux_orderbreak_prod_po_color;
DROP INDEX IF EXISTS order_breaks_pkey1;

CREATE UNIQUE INDEX ux_orderbreak_prod_po_color 
ON order_breaks (product_id, po, color) 
WHERE deleted_at IS NULL;

SELECT conname, contype 
FROM pg_constraint 
WHERE conrelid = 'order_breaks'::regclass 
AND contype = 'p';


SELECT MAX(id) FROM order_breaks;
SELECT nextval('order_breaks_id_seq');
SELECT pg_get_serial_sequence('order_breaks', 'id');

-- Reset sequence to be safe
SELECT setval('order_breaks_id_seq', (SELECT MAX(id) FROM order_breaks) + 1);

SELECT id, product_id, po, color, deleted_at 
FROM order_breaks 
WHERE product_id = 460 AND po = '461-38129' AND color = 'Blue';
SELECT id, po, color, deleted_at 
FROM order_breaks 
WHERE product_id = 460
ORDER BY id;

SELECT last_value FROM order_breaks_id_seq;
-- Check if that ID already exists
SELECT id, product_id, po, color FROM order_breaks WHERE id = 525;
SELECT id, product_id, po, color FROM order_breaks WHERE id = 526;


SELECT setval(
    pg_get_serial_sequence('order_breaks', 'id'),
    (SELECT MAX(id) FROM order_breaks)
);

SELECT id, product_id, usn, item, created_at deleted_at, visibility 
FROM packings 
WHERE usn in ('P412-FP3QH4','P412-ZQY9SN', 'P412-LSPQY1', 'P412-AR00X7', 'P412-XV8SUV', 'P412-78601U', 'P412-HUFY9I', 'P412-RY8LLI', 'P412-4N5608') and product_id = 460;

SELECT usn, COUNT(*) 
FROM trims 
WHERE deleted_at IS NULL
GROUP BY usn
HAVING COUNT(*) > 1;


SELECT indexdef FROM pg_indexes WHERE indexname = 'idx_packings_usn';



-- See all indexes for all your app tables at once
SELECT tablename, indexname, indexdef 
FROM pg_indexes 
WHERE tablename IN ('order_breaks',  'item_sets', 'feasibility_models', 'feasibility_sub_models')
ORDER BY tablename, indexname;

--  ,

-- Check if a specific constraint exists
SELECT conname, contype, condeferrable, pg_get_constraintdef(oid) 
FROM pg_constraint 
WHERE conrelid = 'order_breaks'::regclass;


-- See supplier data with their parent item info
SELECT 
    sdm.*,
    -- Fabric info
    f.fabric_name,
    f.usn AS fabric_usn,
    f.gsm,
    f.source AS fabric_source,
    -- Product info
    p.id AS product_id

FROM supplier_data_models sdm

LEFT JOIN fabrics f        ON f.id = sdm.fabric_id
LEFT JOIN trims t          ON t.id = sdm.trim_id
LEFT JOIN packings pk      ON pk.id = sdm.packing_id
LEFT JOIN mis m            ON m.id = sdm.mis_id
LEFT JOIN others o         ON o.id = sdm.other_id

-- Join product through whichever parent exists
LEFT JOIN products p ON p.id = COALESCE(
    f.product_id,
    t.product_id,
    pk.product_id,
    m.product_id,
    o.product_id
) WHERE 
    sdm.approved_price = 0
    AND sdm.status = '6700_pq_ceo_approved'
    AND sdm.deleted_at IS NULL;
