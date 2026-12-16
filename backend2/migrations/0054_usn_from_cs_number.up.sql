-- A usn now carries its cost sheet's number — the one at the end of its
-- order number — instead of the sheet's database id: G26-44's lines are
-- F44-…/T44-…/P44-…, its breakdown and file-approval rows O44-…/FA44-…
-- (models.usnNumber). The two differ for every sheet booked from an order,
-- whose number is the order's id. This renumbers the usns issued before:
-- the letters and the 8 random characters stay, only the number changes.
--
-- Built as an old -> new map from the three tables that issue usns, then
-- applied to them and to every copy: price quotations, PI rows, and a
-- revision row's Extra.changesUsn (revision rows reuse the usn of the line
-- they change, so they follow it through the map too).

CREATE TEMP TABLE usn_renumber (old_usn text PRIMARY KEY, new_usn text NOT NULL);

WITH sheets AS (
    SELECT id, substring(order_no FROM '-([0-9]+)$') AS n
    FROM public.cost_sheets
    WHERE order_no ~ '-[0-9]+$'
),
issued AS (
    SELECT cost_sheet_id, usn FROM public.items WHERE usn <> ''
    UNION
    SELECT cost_sheet_id, usn FROM public.item_sets WHERE usn <> ''
    UNION
    SELECT cost_sheet_id, usn FROM public.file_approvals WHERE usn <> ''
)
INSERT INTO usn_renumber (old_usn, new_usn)
SELECT DISTINCT ON (x.usn) x.usn,
       regexp_replace(x.usn, '^([A-Z]+)' || s.id || '-', '\1' || s.n || '-')
FROM issued x
JOIN sheets s ON s.id = x.cost_sheet_id
WHERE s.n <> s.id::text
  AND x.usn ~ ('^[A-Z]+' || s.id || '-')
ORDER BY x.usn;

UPDATE public.items t          SET usn = m.new_usn FROM usn_renumber m WHERE t.usn = m.old_usn;
UPDATE public.item_sets t      SET usn = m.new_usn FROM usn_renumber m WHERE t.usn = m.old_usn;
UPDATE public.file_approvals t SET usn = m.new_usn FROM usn_renumber m WHERE t.usn = m.old_usn;
UPDATE public.price_quotations t SET usn = m.new_usn FROM usn_renumber m WHERE t.usn = m.old_usn;
UPDATE public.pi t             SET usn_value = m.new_usn FROM usn_renumber m WHERE t.usn_value = m.old_usn;

UPDATE public.items t
SET extra = jsonb_set(t.extra, '{changesUsn}', to_jsonb(m.new_usn))
FROM usn_renumber m
WHERE t.extra ? 'changesUsn' AND t.extra->>'changesUsn' = m.old_usn;

-- pi.usn is a jsonb list of the PI's lines; swap each old usn string in it.
DO $$
DECLARE
    r record;
BEGIN
    FOR r IN SELECT old_usn, new_usn FROM usn_renumber LOOP
        UPDATE public.pi
        SET usn = replace(usn::text, to_jsonb(r.old_usn)::text, to_jsonb(r.new_usn)::text)::jsonb
        WHERE usn IS NOT NULL AND usn::text LIKE '%' || to_jsonb(r.old_usn)::text || '%';
    END LOOP;
END $$;

DROP TABLE usn_renumber;
