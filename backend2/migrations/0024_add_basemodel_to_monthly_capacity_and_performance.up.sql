-- 0020_add_basemodel_to_monthly_capacity_and_performance: adds
-- models.BaseModel's standard audit/ownership columns (models/base.go) to
-- monthly_capacity/monthly_performance, matching every other backend2
-- domain model. Both models now embed BaseModel (models/
-- monthly_capacity.go, monthly_performance.go) instead of the earlier
-- lean created_at/updated_at-only shape from 0018/0019 — the user
-- explicitly asked for BaseModel on these two tables.
--
-- The existing (factory_id, year, month) unique constraint from 0019 is
-- dropped and replaced with a partial unique index scoped to
-- deleted_at IS NULL, same convention as order_projections'
-- ux_order_projection_number (0017) — otherwise soft-deleting a row could
-- never be replaced by a new one for the same (factory_id, year, month).
--
-- Both tables are still empty in every environment this has run in, so
-- this is a plain ALTER, not a backfill.

ALTER TABLE public.monthly_capacity
    ADD COLUMN ou_id bigint DEFAULT 0 NOT NULL,
    ADD COLUMN ou_name text,
    ADD COLUMN ou_gid bigint,
    ADD COLUMN deleted_at timestamp with time zone,
    ADD COLUMN visibility boolean,
    ADD COLUMN created_by_name text,
    ADD COLUMN created_by_role text,
    ADD COLUMN updated_by_name text,
    ADD COLUMN updated_by_role text,
    ADD COLUMN version bigint DEFAULT 1,
    ADD COLUMN change_reason text;

ALTER TABLE public.monthly_capacity DROP CONSTRAINT ux_monthly_capacity_factory_year_month;
CREATE UNIQUE INDEX ux_monthly_capacity_factory_year_month ON public.monthly_capacity (factory_id, year, month) WHERE deleted_at IS NULL;
CREATE INDEX idx_monthly_capacity_ou_id ON public.monthly_capacity (ou_id);
CREATE INDEX idx_monthly_capacity_deleted_at ON public.monthly_capacity (deleted_at);

ALTER TABLE public.monthly_performance
    ADD COLUMN ou_id bigint DEFAULT 0 NOT NULL,
    ADD COLUMN ou_name text,
    ADD COLUMN ou_gid bigint,
    ADD COLUMN deleted_at timestamp with time zone,
    ADD COLUMN visibility boolean,
    ADD COLUMN created_by_name text,
    ADD COLUMN created_by_role text,
    ADD COLUMN updated_by_name text,
    ADD COLUMN updated_by_role text,
    ADD COLUMN version bigint DEFAULT 1,
    ADD COLUMN change_reason text;

ALTER TABLE public.monthly_performance DROP CONSTRAINT ux_monthly_performance_factory_year_month;
CREATE UNIQUE INDEX ux_monthly_performance_factory_year_month ON public.monthly_performance (factory_id, year, month) WHERE deleted_at IS NULL;
CREATE INDEX idx_monthly_performance_ou_id ON public.monthly_performance (ou_id);
CREATE INDEX idx_monthly_performance_deleted_at ON public.monthly_performance (deleted_at);
