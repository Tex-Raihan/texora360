-- 0046_item_groups: Sourcing's item groups (models/item_group.go) — USNs
-- of CEO-approved cost sheets gathered from the USN Pool by category and
-- item name. The pool itself is a query (internal/sourcing), not a table.

CREATE TABLE IF NOT EXISTS public.item_groups (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1 NOT NULL,
    change_reason text,
    code varchar(40),
    category varchar(40) NOT NULL,
    item_name varchar(255),
    item_name_key varchar(255) NOT NULL,
    subtitle varchar(255)
);

CREATE INDEX IF NOT EXISTS idx_item_groups_ou_id ON public.item_groups (ou_id);
CREATE INDEX IF NOT EXISTS idx_item_groups_ou_gid ON public.item_groups (ou_gid);
CREATE INDEX IF NOT EXISTS idx_item_groups_deleted_at ON public.item_groups (deleted_at);
CREATE INDEX IF NOT EXISTS idx_item_groups_code ON public.item_groups (code);
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_match
    ON public.item_groups (category, item_name_key) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS public.item_group_members (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1 NOT NULL,
    change_reason text,
    item_group_id bigint NOT NULL,
    item_id bigint NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_item_group_members_ou_id ON public.item_group_members (ou_id);
CREATE INDEX IF NOT EXISTS idx_item_group_members_ou_gid ON public.item_group_members (ou_gid);
CREATE INDEX IF NOT EXISTS idx_item_group_members_deleted_at ON public.item_group_members (deleted_at);
CREATE INDEX IF NOT EXISTS idx_item_group_members_item_group_id ON public.item_group_members (item_group_id);
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_group_members_item
    ON public.item_group_members (item_id) WHERE deleted_at IS NULL;
