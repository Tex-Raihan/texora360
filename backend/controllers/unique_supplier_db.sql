-- create a mapping table: old_id → keep_id
WITH canonical AS (
    SELECT
        MIN(id)                 AS keep_id,
        TRIM(LOWER(name))       AS normalized_name
    FROM suppliers
    WHERE deleted_at IS NULL
    GROUP BY TRIM(LOWER(name))
),
duplicates AS (
    SELECT
        s.id                    AS old_id,
        c.keep_id,
        s.name                  AS old_name
    FROM suppliers s
    JOIN canonical c 
        ON TRIM(LOWER(s.name)) = c.normalized_name
    WHERE s.id != c.keep_id
      AND s.deleted_at IS NULL
)
SELECT * FROM duplicates
ORDER BY keep_id, old_id;



WITH canonical AS (
    SELECT MIN(id) AS keep_id, TRIM(LOWER(name)) AS normalized_name
    FROM suppliers
    WHERE deleted_at IS NULL
    GROUP BY TRIM(LOWER(name))
),
duplicates AS (
    SELECT s.id AS old_id, c.keep_id
    FROM suppliers s
    JOIN canonical c ON TRIM(LOWER(s.name)) = c.normalized_name
    WHERE s.id != c.keep_id
      AND s.deleted_at IS NULL
)
UPDATE price_quotations pq
SET 
    supplier_id = d.keep_id,
    updated_at  = NOW()
FROM duplicates d
WHERE pq.supplier_id = d.old_id
  AND pq.deleted_at IS NULL;


WITH canonical AS (
    SELECT 
        MIN(id)           AS keep_id,
        TRIM(LOWER(name)) AS normalized_name
    FROM suppliers
    WHERE deleted_at IS NULL
    GROUP BY TRIM(LOWER(name))
),
canonical_with_name AS (
    SELECT 
        c.keep_id,
        s.name AS keep_name,
        c.normalized_name
    FROM canonical c
    JOIN suppliers s ON s.id = c.keep_id
)
UPDATE price_quotations pq
SET
    supplier   = c.keep_name,
    updated_at = NOW()
FROM canonical_with_name c
WHERE pq.supplier_id = c.keep_id
  AND TRIM(LOWER(pq.supplier)) != TRIM(LOWER(c.keep_name))
  AND pq.deleted_at IS NULL;


WITH manual_map(old_name_pattern, canonical_id) AS (
    VALUES
        ('%etacol%',            55),
        ('%nantong maibu%',     50),
        ('%p.n. composite%',   190),
        ('%p.n.composite%',    190),
        ('%rotex bangladesh%', 126),
        ('%mainetti%',         204),
        ('%utah group%',       191),
        ('%impress accessories%', 105),
        ('%nova accessories%',  146),
        ('%clotex%',            100),
        ('%atelier%j%hk%',       40),
        ('%khan emb%',           76),
        ('%barakah%',            77),
        ('%global miles%',       80),
        ('%chtc dayao%',         65),
        ('%jiangsu guotai%guohua%', 38),
        ('%wintry engineering%', 39),
        ('%changzhou dahua%',    43),
        ('%shaoxing zhanrun%',   51),
        ('%jiangsu lianfa%',     42),
        ('%packman%',           116),
        ('%tropical washing%',   70),
        ('%r-pac%hong kong%',   119),
        ('%etafil%',             32),
        ('%alam button%',        13)
)
SELECT 
    s.id,
    s.name,
    m.canonical_id,
    m.old_name_pattern
FROM suppliers s
JOIN manual_map m ON TRIM(LOWER(s.name)) LIKE m.old_name_pattern
WHERE s.id != m.canonical_id
  AND s.deleted_at IS NULL
ORDER BY m.canonical_id, s.id;




-- STEP 1: preview conflicts before doing anything
WITH manual_map(old_name_pattern, canonical_id) AS (
    VALUES
        ('%etacol%',                55),
        ('%nantong maibu%',         50),
        ('%p.n. composite%',       190),
        ('%p.n.composite%',        190),
        ('%rotex bangladesh%',     126),
        ('%mainetti%',             204),
        ('%impress accessories%',  105),
        ('%nova accessories%',     146),
        ('%clotex%',               100),
        ('%utah group%',           191),
        ('%atelier%j%hk%',          40),
        ('%khan emb%',              76),
        ('%barakah%',               77),
        ('%global miles%',          80),
        ('%chtc dayao%',            65),
        ('%jiangsu guotai%guohua%', 38),
        ('%wintry engineering%',    39),
        ('%changzhou dahua%',       43),
        ('%shaoxing zhanrun%',      51),
        ('%jiangsu lianfa%',        42),
        ('%packman%',              116),
        ('%tropical washing%',      70),
        ('%r-pac%hong kong%',      119),
        ('%etafil%',                32),
        ('%alam button%',           13)
)
SELECT
    pq.id           AS pq_id,
    pq.supplier_id  AS old_supplier_id,
    s.name          AS old_supplier_name,
    m.canonical_id  AS new_supplier_id,
    pq.cs_id,
    pq.group_id,
    pq.item_id,
    pq.category,
    pq.item,
    CASE WHEN EXISTS (
        SELECT 1 FROM price_quotations pq2
        WHERE pq2.cs_id        = pq.cs_id
          AND pq2.group_id     = pq.group_id
          AND pq2.item_id      = pq.item_id
          AND pq2.category     = pq.category
          AND pq2.item         = pq.item
          AND pq2.description  = pq.description
          AND pq2.supplier_id  = m.canonical_id
          AND pq2.deleted_at   IS NULL
          AND pq2.id          != pq.id
    ) THEN 'WILL BE SOFT DELETED (conflict)'
      ELSE 'WILL BE UPDATED'
    END AS action
FROM price_quotations pq
JOIN suppliers s ON s.id = pq.supplier_id
JOIN manual_map m ON TRIM(LOWER(s.name)) LIKE m.old_name_pattern
WHERE s.id != m.canonical_id
  AND pq.deleted_at IS NULL
ORDER BY action, pq.cs_id


The issue is that one supplier can match multiple patterns in manual_map, causing the JOIN to multiply rows and the EXISTS check to behave unexpectedly. Fix by using DISTINCT ON to ensure each PQ row matches only one canonical ID:
sql-- STEP 2 fixed: soft delete conflicts
WITH manual_map(old_name_pattern, canonical_id) AS (
    VALUES
        ('%etacol%',                55),
        ('%nantong maibu%',         50),
        ('%p.n. composite%',       190),
        ('%p.n.composite%',        190),
        ('%rotex bangladesh%',     126),
        ('%mainetti%',             204),
        ('%impress accessories%',  105),
        ('%nova accessories%',     146),
        ('%clotex%',               100),
        ('%utah group%',           191),
        ('%atelier%j%hk%',          40),
        ('%khan emb%',              76),
        ('%barakah%',               77),
        ('%global miles%',          80),
        ('%chtc dayao%',            65),
        ('%jiangsu guotai%guohua%', 38),
        ('%wintry engineering%',    39),
        ('%changzhou dahua%',       43),
        ('%shaoxing zhanrun%',      51),
        ('%jiangsu lianfa%',        42),
        ('%packman%',              116),
        ('%tropical washing%',      70),
        ('%r-pac%hong kong%',      119),
        ('%etafil%',                32),
        ('%alam button%',           13)
),
-- get one canonical_id per supplier (avoid multi-pattern duplicate matches)
supplier_canonical AS (
    SELECT DISTINCT ON (s.id)
        s.id       AS supplier_id,
        m.canonical_id
    FROM suppliers s
    JOIN manual_map m ON TRIM(LOWER(s.name)) LIKE m.old_name_pattern
    WHERE s.id != m.canonical_id
      AND s.deleted_at IS NULL
    ORDER BY s.id, m.canonical_id
),
-- get one match per pq row (avoid row multiplication)
pq_to_action AS (
    SELECT DISTINCT ON (pq.id)
        pq.id          AS pq_id,
        sc.canonical_id
    FROM price_quotations pq
    JOIN supplier_canonical sc ON pq.supplier_id = sc.supplier_id
    WHERE pq.deleted_at IS NULL
    ORDER BY pq.id, sc.canonical_id
)
UPDATE price_quotations pq
SET deleted_at = NOW(),
    updated_at = NOW()
FROM pq_to_action pa
WHERE pq.id = pa.pq_id
  AND pq.deleted_at IS NULL
  AND EXISTS (
        SELECT 1 FROM price_quotations pq2
        WHERE pq2.cs_id       = pq.cs_id
          AND pq2.group_id    = pq.group_id
          AND pq2.item_id     = pq.item_id
          AND pq2.category    = pq.category
          AND pq2.item        = pq.item
          AND pq2.description = pq.description
          AND pq2.supplier_id = pa.canonical_id
          AND pq2.deleted_at  IS NULL
          AND pq2.id         != pq.id
  );

WITH manual_map(old_name_pattern, canonical_id) AS (
    VALUES
        ('%etacol%',                55),
        ('%nantong maibu%',         50),
        ('%p.n. composite%',       190),
        ('%p.n.composite%',        190),
        ('%rotex bangladesh%',     126),
        ('%mainetti%',             204),
        ('%impress accessories%',  105),
        ('%nova accessories%',     146),
        ('%clotex%',               100),
        ('%utah group%',           191),
        ('%atelier%j%hk%',          40),
        ('%khan emb%',              76),
        ('%barakah%',               77),
        ('%global miles%',          80),
        ('%chtc dayao%',            65),
        ('%jiangsu guotai%guohua%', 38),
        ('%wintry engineering%',    39),
        ('%changzhou dahua%',       43),
        ('%shaoxing zhanrun%',      51),
        ('%jiangsu lianfa%',        42),
        ('%packman%',              116),
        ('%tropical washing%',      70),
        ('%r-pac%hong kong%',      119),
        ('%etafil%',                32),
        ('%alam button%',           13)
),
supplier_canonical AS (
    SELECT DISTINCT ON (s.id)
        s.id       AS supplier_id,
        m.canonical_id
    FROM suppliers s
    JOIN manual_map m ON TRIM(LOWER(s.name)) LIKE m.old_name_pattern
    WHERE s.id != m.canonical_id
      AND s.deleted_at IS NULL
    ORDER BY s.id, m.canonical_id
),
pq_to_action AS (
    SELECT DISTINCT ON (pq.id)
        pq.id          AS pq_id,
        sc.canonical_id
    FROM price_quotations pq
    JOIN supplier_canonical sc ON pq.supplier_id = sc.supplier_id
    WHERE pq.deleted_at IS NULL
    ORDER BY pq.id, sc.canonical_id
)
UPDATE price_quotations pq
SET supplier_id = pa.canonical_id,
    updated_at  = NOW()
FROM pq_to_action pa
WHERE pq.id = pa.pq_id
  AND pq.deleted_at IS NULL
  AND NOT EXISTS (
        SELECT 1 FROM price_quotations pq2
        WHERE pq2.cs_id       = pq.cs_id
          AND pq2.group_id    = pq.group_id
          AND pq2.item_id     = pq.item_id
          AND pq2.category    = pq.category
          AND pq2.item        = pq.item
          AND pq2.description = pq.description
          AND pq2.supplier_id = pa.canonical_id
          AND pq2.deleted_at  IS NULL
          AND pq2.id         != pq.id
  );

-- soft delete duplicate suppliers
WITH manual_map(old_name_pattern, canonical_id) AS (
        VALUES
        ('%etacol%',                        55),  -- keep id 55 "Etacol Bangladesh Ltd"
        ('%nantong maibu%',                 50),  -- keep id 50 "NANTONG MAIBU TEXTILE  CO., LTD."
        ('%p.n. composite%',               190),  -- keep id 190 "P.N.Composite Ltd."
        ('%p.n.composite%',                190),
        ('%rotex bangladesh%',             126),  -- keep id 126 "ROTEX Bangladesh Ltd."
        ('%mainetti%',                     204),  -- keep id 204 "MAINETTI BD"
        ('%impress accessories%',          105),  -- keep id 105
        ('%nova accessories%',             146),  -- keep id 146
        ('%clotex%',                       100),  -- keep id 100
        ('%utah group%',                   191),  -- keep id 191
        ('%atelier%j%hk%',                  40),  -- keep id 40
        ('%khan emb%',                      76),  -- keep id 76 "KHAN EMBROIDERY"
        ('%barakah%',                       77),  -- keep id 77
        ('%global miles%',                  80),  -- keep id 80
        ('%chtc dayao%',                    65),  -- keep id 65
        ('%jiangsu guotai%guohua%',         38),  -- keep id 38
        ('%wintry engineering%',            39),  -- keep id 39
        ('%changzhou dahua%',               43),  -- keep id 43
        ('%shaoxing zhanrun%',              51),  -- keep id 51
        ('%jiangsu lianfa%',                42),  -- keep id 42
        ('%packman%',                      116),  -- keep id 116
        ('%tropical washing%',              70),  -- keep id 70
        ('%r-pac%hong kong%',              119),  -- keep id 119
        ('%etafil%',                        32),  -- keep id 32
        ('%alam button%',                   13)   -- keep id 13
)

UPDATE suppliers s
SET deleted_at = NOW()
FROM manual_map m
WHERE TRIM(LOWER(s.name)) LIKE m.old_name_pattern
  AND s.id != m.canonical_id
  AND s.deleted_at IS NULL;