//MARK: Group Items table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN category IS NOT NULL AND category <> BTRIM(category) THEN 'category' END,
        CASE WHEN item IS NOT NULL AND item <> BTRIM(item) THEN 'item' END,
        CASE WHEN description IS NOT NULL AND description <> BTRIM(description) THEN 'description' END,
        CASE WHEN order_no IS NOT NULL AND order_no <> BTRIM(order_no) THEN 'order_no' END,
        CASE WHEN usn IS NOT NULL AND usn <> BTRIM(usn) THEN 'usn' END,
        CASE WHEN quantity_unit IS NOT NULL AND quantity_unit <> BTRIM(quantity_unit) THEN 'quantity_unit' END,
        CASE WHEN buyer IS NOT NULL AND buyer <> BTRIM(buyer) THEN 'buyer' END,
        CASE WHEN source IS NOT NULL AND source <> BTRIM(source) THEN 'source' END,
        CASE WHEN style IS NOT NULL AND style <> BTRIM(style) THEN 'style' END,
        CASE WHEN submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate) THEN 'submitdate' END,
        CASE WHEN pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate) THEN 'pcddate' END,
        CASE WHEN shipdate IS NOT NULL AND shipdate <> BTRIM(shipdate) THEN 'shipdate' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN item_status IS NOT NULL AND item_status <> BTRIM(item_status) THEN 'item_status' END
    ], NULL) AS columns_with_extra_space
FROM group_items
WHERE deleted_at IS NULL
  AND (
        category IS NOT NULL AND category <> BTRIM(category)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR order_no IS NOT NULL AND order_no <> BTRIM(order_no)
        OR usn IS NOT NULL AND usn <> BTRIM(usn)
        OR quantity_unit IS NOT NULL AND quantity_unit <> BTRIM(quantity_unit)
        OR buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate)
        OR pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate)
        OR shipdate IS NOT NULL AND shipdate <> BTRIM(shipdate)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR item_status IS NOT NULL AND item_status <> BTRIM(item_status)
      );

// MARK: deleted trim from first and last space
UPDATE group_items
SET
    category = BTRIM(category),
    item = BTRIM(item),
    description = BTRIM(description),
    order_no = BTRIM(order_no),
    usn = BTRIM(usn),
    quantity_unit = BTRIM(quantity_unit),
    buyer = BTRIM(buyer),
    source = BTRIM(source),
    style = BTRIM(style),
    submitdate = BTRIM(submitdate),
    pcddate = BTRIM(pcddate),
    shipdate = BTRIM(shipdate),
    status = BTRIM(status),
    item_status = BTRIM(item_status)
WHERE deleted_at IS NULL
  AND (
        category IS NOT NULL AND category <> BTRIM(category)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR order_no IS NOT NULL AND order_no <> BTRIM(order_no)
        OR usn IS NOT NULL AND usn <> BTRIM(usn)
        OR quantity_unit IS NOT NULL AND quantity_unit <> BTRIM(quantity_unit)
        OR buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate)
        OR pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate)
        OR shipdate IS NOT NULL AND shipdate <> BTRIM(shipdate)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR item_status IS NOT NULL AND item_status <> BTRIM(item_status)
      );