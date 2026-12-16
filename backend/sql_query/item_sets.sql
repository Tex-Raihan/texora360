//MARK: Item Sets table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN item_name IS NOT NULL AND item_name <> BTRIM(item_name) THEN 'item_name' END
    ], NULL) AS columns_with_extra_space
FROM item_sets
WHERE deleted_at IS NULL
  AND (
        item_name IS NOT NULL AND item_name <> BTRIM(item_name)
      );

// MARK: deleted trim from first and last space
UPDATE item_sets
SET
    item_name = BTRIM(item_name)
WHERE deleted_at IS NULL
  AND (
        item_name IS NOT NULL AND item_name <> BTRIM(item_name)
      );