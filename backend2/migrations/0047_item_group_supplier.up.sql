-- 0047_item_group_supplier: item groups follow nomination
-- (internal/sourcing/rule.go). Nominated lines group only with lines of
-- the same nominated supplier, so a group now also has a supplier, and the
-- one-open-group-per-match index includes it.

ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS nominated boolean DEFAULT false NOT NULL;
ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS supplier_name varchar(255);
ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS supplier_key varchar(255) DEFAULT '' NOT NULL;

DROP INDEX IF EXISTS public.ux_item_groups_match;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_match_supplier
    ON public.item_groups (category, item_name_key, supplier_key) WHERE deleted_at IS NULL;
