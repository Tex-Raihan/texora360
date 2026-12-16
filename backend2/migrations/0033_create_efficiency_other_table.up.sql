-- 0033_create_efficiency_other_table: backs models.EfficiencyOther
-- (models/efficiency_other.go), the Efficiency page's "Other Data" row (dollar rate,
-- monthly production cost, working days/month, working hours/day) that the
-- frontend's feasibility calculation reads (lib/pages/dev/efficiency).

CREATE TABLE public.efficiency_other (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean DEFAULT true,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text,
    dollar_rate numeric DEFAULT 0 NOT NULL,
    prod_cost_machine_per_month numeric DEFAULT 0 NOT NULL,
    work_day_month numeric DEFAULT 0 NOT NULL,
    work_hrs_day numeric DEFAULT 0 NOT NULL
);

CREATE INDEX idx_efficiency_other_ou_id ON public.efficiency_other (ou_id);
CREATE INDEX idx_efficiency_other_ou_gid ON public.efficiency_other (ou_gid);
CREATE INDEX idx_efficiency_other_deleted_at ON public.efficiency_other (deleted_at);
