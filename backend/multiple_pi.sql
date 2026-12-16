//MARK: Multiple PI deleted query from the database
/* if client want to delete multiple pi but for only one cost sheet then this query need to use. 
it will delete the desire pi data from pi_data table (need to pass id) and also update the others data for that 
pi to remove the data of that deleted item and also update calculation for that pi. */

BEGIN;

WITH target_pi AS (
    SELECT
        id,
        pi_id,
        packing_id,
        pi_number,
        usn_value
    FROM public.pi_data
    WHERE id IN (684, 685)
      AND pi_number = 'MBD/01505/2026'
      AND deleted_at IS NULL
),
target_pi_group AS (
    SELECT DISTINCT pi_id
    FROM target_pi
),
target_usn AS (
    SELECT DISTINCT usn_value
    FROM target_pi
),
target_order_no AS (
    SELECT DISTINCT item.value->>'csNumber' AS order_no
    FROM public.pi_data p
    CROSS JOIN LATERAL jsonb_array_elements(COALESCE(p.associated_items::jsonb, '[]'::jsonb)) AS item(value)
    WHERE p.pi_id IN (SELECT pi_id FROM target_pi_group)
      AND item.value->>'usn' IN (SELECT usn_value FROM target_usn)
      AND COALESCE(item.value->>'csNumber', '') <> ''
),
update_packings AS (
    UPDATE public.packings p
    SET
        total_pi_qty_arr = COALESCE((
            SELECT jsonb_agg(x.value)
            FROM jsonb_array_elements(COALESCE(p.total_pi_qty_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), '[]'::jsonb),

        total_pi_price_arr = COALESCE((
            SELECT jsonb_agg(x.value)
            FROM jsonb_array_elements(COALESCE(p.total_pi_price_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), '[]'::jsonb),

        total_pi_value_arr = COALESCE((
            SELECT jsonb_agg(x.value)
            FROM jsonb_array_elements(COALESCE(p.total_pi_value_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), '[]'::jsonb),

        total_pi_qty = COALESCE((
            SELECT SUM((x.value->>'value')::numeric)
            FROM jsonb_array_elements(COALESCE(p.total_pi_qty_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), 0),

        total_pi_price = COALESCE((
            SELECT SUM((x.value->>'value')::numeric)
            FROM jsonb_array_elements(COALESCE(p.total_pi_price_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), 0),

        total_pi_value = COALESCE((
            SELECT SUM((x.value->>'value')::numeric)
            FROM jsonb_array_elements(COALESCE(p.total_pi_value_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), 0),

        total_multi_pi_value = COALESCE((
            SELECT SUM((x.value->>'value')::numeric)
            FROM jsonb_array_elements(COALESCE(p.total_pi_value_arr::jsonb, '[]'::jsonb)) AS x(value)
            WHERE x.value->>'piNumber' <> 'MBD/01505/2026'
        ), 0),

        earlier_pi_qty = GREATEST(
            COALESCE(p.earlier_pi_qty, 0) - COALESCE((
                SELECT SUM((x.value->>'value')::numeric)
                FROM jsonb_array_elements(COALESCE(p.total_pi_qty_arr::jsonb, '[]'::jsonb)) AS x(value)
                WHERE x.value->>'piNumber' = 'MBD/01505/2026'
            ), 0),
            0
        ),

        earlier_pi_value = GREATEST(
            COALESCE(p.earlier_pi_value, 0) - COALESCE((
                SELECT SUM((x.value->>'value')::numeric)
                FROM jsonb_array_elements(COALESCE(p.total_pi_value_arr::jsonb, '[]'::jsonb)) AS x(value)
                WHERE x.value->>'piNumber' = 'MBD/01505/2026'
            ), 0),
            0
        ),

        status = '600_pq_fixing',
        updated_at = NOW()
    WHERE (p.id, p.usn) IN (
        SELECT packing_id, usn_value
        FROM target_pi
    )
),
rebuild_pi AS (
    SELECT
        p.id,
        COALESCE(
            jsonb_agg(item.value) FILTER (
                WHERE item.value->>'usn' NOT IN (SELECT usn_value FROM target_usn)
            ),
            '[]'::jsonb
        ) AS new_associated_items,
        COALESCE(
            SUM((item.value->>'piQty')::numeric) FILTER (
                WHERE item.value->>'usn' NOT IN (SELECT usn_value FROM target_usn)
            ),
            0
        ) AS new_all_pi_qty,
        COALESCE(
            SUM((item.value->>'piValue')::numeric) FILTER (
                WHERE item.value->>'usn' NOT IN (SELECT usn_value FROM target_usn)
            ),
            0
        ) AS new_all_pi_value
    FROM public.pi_data p
    LEFT JOIN LATERAL jsonb_array_elements(COALESCE(p.associated_items::jsonb, '[]'::jsonb)) AS item(value) ON TRUE
    WHERE p.pi_id IN (SELECT pi_id FROM target_pi_group)
      AND p.deleted_at IS NULL
    GROUP BY p.id
),
update_pi_siblings AS (
    UPDATE public.pi_data pd
    SET
        associated_items = r.new_associated_items,
        usn = COALESCE((
            SELECT jsonb_agg(u.value)
            FROM jsonb_array_elements(COALESCE(pd.usn::jsonb, '[]'::jsonb)) AS u(value)
            WHERE trim(both '"' from u.value::text) NOT IN (
                SELECT usn_value FROM target_usn
            )
        ), '[]'::jsonb),
        order_no = COALESCE((
            SELECT jsonb_agg(o.value)
            FROM jsonb_array_elements(COALESCE(pd.order_no::jsonb, '[]'::jsonb)) AS o(value)
            WHERE trim(both '"' from o.value::text) NOT IN (
                SELECT order_no FROM target_order_no
            )
        ), '[]'::jsonb),
        all_pi_qty = r.new_all_pi_qty,
        all_pi_value = r.new_all_pi_value,
        updated_at = NOW()
    FROM rebuild_pi r
    WHERE pd.id = r.id
)

UPDATE public.pi_data
SET
    deleted_at = NOW(),
    updated_at = NOW()
WHERE id IN (SELECT id FROM target_pi)
  AND deleted_at IS NULL;

COMMIT;



/* this is the query to update total_pi_qty_arr, 
total_pi_price_arr, total_pi_value_arr with all others related data
from [] to [{value, piNumber}] with overall calculations format*/

--for packing only (need to update table name and id name as per item table)
UPDATE packings p -- fabrics, trims, mis, others
SET
    total_pi_qty_arr   = sub.qty_arr,
    total_pi_value_arr = sub.value_arr,
    total_pi_price_arr = sub.price_arr,
    pi_item            = sub.pi_item_val,
    total_pi_qty       = sub.total_qty,
    total_pi_value     = sub.total_value,
    total_pi_price     = sub.total_price,       
    earlier_pi_qty     = sub.earlier_qty,
    earlier_pi_value   = sub.earlier_value,
    excess_short_value = sub.excess_short_val
FROM (
    SELECT
        p2.id AS packing_id, -- fabric_id, trim_id, mis_id, other_id
        (array_agg(pi_match.pi_item_val ORDER BY pi_match.max_id DESC))[1]  AS pi_item_val,
        jsonb_agg(
            jsonb_build_object('piNumber', pi_match.pi_number, 'value', pi_match.pi_qty)
            ORDER BY pi_match.pi_number
        ) AS qty_arr,
        jsonb_agg(
            jsonb_build_object('piNumber', pi_match.pi_number, 'value', pi_match.pi_value)
            ORDER BY pi_match.pi_number
        ) AS value_arr,
        jsonb_agg(
            jsonb_build_object('piNumber', pi_match.pi_number, 'value', pi_match.pi_price)
            ORDER BY pi_match.pi_number
        ) AS price_arr,
        COALESCE(SUM(pi_match.pi_qty), 0)                                    AS total_qty,
        COALESCE(SUM(pi_match.pi_value), 0)                                  AS total_value,
        -- price is a unit rate, not accumulated — take from latest PI
        (array_agg(pi_match.pi_price ORDER BY pi_match.max_id DESC))[1]      AS total_price,
        COALESCE(SUM(pi_match.earlier_pi_qty), 0)                            AS earlier_qty,
        COALESCE(SUM(pi_match.earlier_pi_value), 0)                          AS earlier_value,
        (array_agg(pi_match.excess_short_val ORDER BY pi_match.max_id DESC))[1] AS excess_short_val
    FROM packings p2  -- fabrics, trims, mis, others
    CROSS JOIN LATERAL (
        SELECT DISTINCT ON (pd.pi_number)
            pd.pi_number,
            pd.id                                    AS max_id,
            (elem->>'piQty')::numeric                AS pi_qty,
            (elem->>'piValue')::numeric              AS pi_value,
            (elem->>'piPrice')::numeric              AS pi_price,
            elem->>'itemNameAsPerPI'                 AS pi_item_val,
            (elem->>'earlierPIQty')::numeric         AS earlier_pi_qty,
            (elem->>'earlierPIValue')::numeric       AS earlier_pi_value,
            (elem->>'excessShortvalue')::numeric     AS excess_short_val
        FROM pi_data pd
        CROSS JOIN LATERAL (
            SELECT elem
            FROM jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(pd.associated_items) = 'array'
                    THEN pd.associated_items
                    ELSE '[]'::jsonb
                END
            ) AS elem
            WHERE elem->>'usn' = p2.usn
            LIMIT 1
        ) AS inner_match
        WHERE pd.deleted_at IS NULL
          AND pd.packing_id IS NOT NULL  -- fabric_id, trim_id, mis_id, other_id
          AND jsonb_typeof(pd.associated_items) = 'array'
        ORDER BY pd.pi_number, pd.id DESC
    ) AS pi_match
    WHERE p2.deleted_at IS NULL
      AND p2.status LIKE '5%'
    GROUP BY p2.id
) AS sub
WHERE p.id = sub.packing_id -- fabric_id, trim_id, mis_id, other_id
  AND p.deleted_at IS NULL;