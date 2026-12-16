-- 0019_fix_monthly_capacity_and_performance_schema: repairs
-- monthly_capacity/monthly_performance, which were originally created by
-- an earlier draft of 0018 (a BaseModel-shaped table keyed only on
-- (year, month), no factory_id) before 0018's SQL was rewritten to match
-- the final spec. golang-migrate had already recorded version 18 as
-- applied against that earlier draft, so simply editing 0018's file left
-- the live schema stuck on the stale shape (missing factory_id/
-- updated_by/the unique constraint, causing PutMonthlyCapacity's
-- ON CONFLICT (factory_id, year, month) to fail with "ON CONFLICT clause
-- does not match any PRIMARY KEY or UNIQUE constraint").
--
-- Both tables are empty in every environment this has been deployed to,
-- so this drops and recreates them from 0018's current (correct) SQL
-- rather than attempting an in-place ALTER of a shape nothing has ever
-- stored real data under.

DROP TABLE IF EXISTS public.monthly_performance;
DROP TABLE IF EXISTS public.monthly_capacity;

CREATE TABLE public.monthly_capacity (
    id bigserial PRIMARY KEY,
    factory_id bigint NOT NULL REFERENCES public.factories(id),
    year int NOT NULL,
    month smallint NOT NULL CHECK (month BETWEEN 1 AND 12),
    working_days int NOT NULL DEFAULT 0,
    sewing_lines int NOT NULL DEFAULT 0,
    machines_per_line int NOT NULL DEFAULT 0,
    manpower_per_line int NOT NULL DEFAULT 0,
    working_hours_day numeric(5,2) NOT NULL DEFAULT 0,
    line_efficiency_pct numeric(5,2) NOT NULL DEFAULT 0,
    updated_by bigint REFERENCES public.users(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ux_monthly_capacity_factory_year_month UNIQUE (factory_id, year, month)
);

CREATE INDEX idx_monthly_capacity_factory_year ON public.monthly_capacity (factory_id, year);

CREATE TABLE public.monthly_performance (
    id bigserial PRIMARY KEY,
    factory_id bigint NOT NULL REFERENCES public.factories(id),
    year int NOT NULL,
    month smallint NOT NULL CHECK (month BETWEEN 1 AND 12),
    utilization_pct numeric(5,2) NOT NULL DEFAULT 0,
    working_hours numeric(6,2) NOT NULL DEFAULT 0,
    epm_usd numeric(12,2) NOT NULL DEFAULT 0,
    smv numeric(8,2) NOT NULL DEFAULT 0,
    machine_earning_usd numeric(14,2) NOT NULL DEFAULT 0,
    sales_musd numeric(14,2) NOT NULL DEFAULT 0,
    cogs_musd numeric(14,2) NOT NULL DEFAULT 0,
    expense_musd numeric(14,2) NOT NULL DEFAULT 0,
    others_musd numeric(14,2) NOT NULL DEFAULT 0,
    updated_by bigint REFERENCES public.users(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ux_monthly_performance_factory_year_month UNIQUE (factory_id, year, month)
);

CREATE INDEX idx_monthly_performance_factory_year ON public.monthly_performance (factory_id, year);
