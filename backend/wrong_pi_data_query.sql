-- verify rows to be soft deleted
SELECT
    pi.id           AS pi_row_id,
    pi.pi_number,
    pi.trim_id,
    t.usn           AS trim_usn,
    t.item          AS trim_item,
    pi.usn          AS pi_usn_list,
    pi.status
FROM pi_data pi
JOIN trims t ON t.id = pi.trim_id AND t.deleted_at IS NULL
WHERE pi.pi_number  = 'PI-005559/2026'
  AND pi.deleted_at IS NULL
  AND NOT (pi.usn @> to_jsonb(t.usn::text));
Then soft delete:
sql-- soft delete pi_data rows where trim usn not in pi.usn jsonb


UPDATE pi_data pi
SET
    deleted_at = NOW(),
    updated_at = NOW()
FROM trims t
WHERE t.id            = pi.trim_id
  AND t.deleted_at    IS NULL
  AND pi.pi_number    = 'PI-005559/2026'
  AND pi.deleted_at   IS NULL
  AND NOT (pi.usn @> to_jsonb(t.usn::text));



UPDATE price_quotations pq
SET 
    cs_order_id = p.order_no,
    csstyle    = p.style,
    updated_at  = NOW()
FROM products p
WHERE pq.cs_id = p.id
  AND pq.deleted_at IS NULL;

