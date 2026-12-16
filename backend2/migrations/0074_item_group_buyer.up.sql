-- 0074_item_group_buyer: item groups match on the buyer too (the client's
-- USN Pool rule, internal/sourcing/rule.go).
--
-- A nominated USN is verified when the buyer profile nominates its
-- supplier for its item, else non-verified (internal/sourcing/nomination.go).
-- Verified lines group Buyer > Item > Supplier, non-verified ones
-- Buyer > Item; non-nominated lines still group by item only. So a group
-- now has a kind, a buyer (0 for a non-nominated group) and, for a
-- verified one, the buyer profile's supplier ids as its supplier_key.
--
-- Existing groups: a nominated one becomes non_verified and takes its
-- members' buyer when they all share one. It keeps its old supplier_key (a
-- supplier name), so no new line's key matches it: it keeps its members
-- and can still go out to bid, but collects no new USNs. Clearing the key
-- instead could make two open groups collide on the new index.
--
-- buyer_id is NOT NULL DEFAULT 0 (not NULL) so the unique index below
-- covers non-nominated groups too. The index name is the one the model's
-- tags give, so AutoMigrate finds it and adds nothing.

BEGIN;

ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS kind varchar(20) DEFAULT 'non_nominated' NOT NULL;
ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS buyer_id bigint DEFAULT 0 NOT NULL;
ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS buyer_name varchar(150);

UPDATE public.item_groups SET kind = 'non_verified' WHERE nominated AND kind = 'non_nominated';

UPDATE public.item_groups g
SET buyer_id = s.buyer_id, buyer_name = LEFT(s.buyer, 150)
FROM (
    SELECT m.item_group_id, MIN(cs.buyer_id) AS buyer_id, MIN(cs.buyer) AS buyer
    FROM public.item_group_members m
    JOIN public.items i ON i.id = m.item_id
    JOIN public.cost_sheets cs ON cs.id = i.cost_sheet_id
    WHERE m.deleted_at IS NULL
    GROUP BY m.item_group_id
    HAVING COUNT(DISTINCT cs.buyer_id) = 1 AND COUNT(*) = COUNT(cs.buyer_id)
) s
WHERE g.id = s.item_group_id AND g.nominated AND g.buyer_id = 0;

DROP INDEX IF EXISTS public.ux_item_groups_open_match;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_open_key
    ON public.item_groups (category, item_name_key, kind, buyer_id, supplier_key)
    WHERE deleted_at IS NULL AND status = '6100_group_open';

COMMIT;
