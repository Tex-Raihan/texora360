//MARK: Feasibility model table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN buyer IS NOT NULL AND buyer <> BTRIM(buyer) THEN 'buyer' END,
        CASE WHEN style IS NOT NULL AND style <> BTRIM(style) THEN 'style' END,
        CASE WHEN item_des IS NOT NULL AND item_des <> BTRIM(item_des) THEN 'item_des' END,
        CASE WHEN plan_prod_factory IS NOT NULL AND plan_prod_factory <> BTRIM(plan_prod_factory) THEN 'plan_prod_factory' END,
        CASE WHEN season IS NOT NULL AND season <> BTRIM(season) THEN 'season' END
    ], NULL) AS columns_with_extra_space
FROM feasibility_models
WHERE deleted_at IS NULL
  AND (
        buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR item_des IS NOT NULL AND item_des <> BTRIM(item_des)
        OR plan_prod_factory IS NOT NULL AND plan_prod_factory <> BTRIM(plan_prod_factory)
        OR season IS NOT NULL AND season <> BTRIM(season)
      );




//MAARK: deleted trim from first and last space
UPDATE feasibility_models
SET
    buyer = BTRIM(buyer),
    style = BTRIM(style),
    item_des = BTRIM(item_des),
    plan_prod_factory = BTRIM(plan_prod_factory),
    season = BTRIM(season)
WHERE deleted_at IS NULL
  AND (
        buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR item_des IS NOT NULL AND item_des <> BTRIM(item_des)
        OR plan_prod_factory IS NOT NULL AND plan_prod_factory <> BTRIM(plan_prod_factory)
        OR season IS NOT NULL AND season <> BTRIM(season)
      );