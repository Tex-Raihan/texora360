-- 0015_create_factories_table: backs models.Factory (models/factory.go),
-- the minimal full-name/short-name master record behind the frontend's
-- Company List page (lib/pages/dev/Company_list).

CREATE TABLE public.factories (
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
    version bigint DEFAULT 1,
    change_reason text,
    full_name text,
    short_name text
);

CREATE INDEX idx_factories_ou_id ON public.factories (ou_id);
CREATE INDEX idx_factories_deleted_at ON public.factories (deleted_at);
CREATE INDEX idx_factories_full_name ON public.factories (full_name);
