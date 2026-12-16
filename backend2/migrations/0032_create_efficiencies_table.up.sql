-- 0032_create_efficiencies_table: backs models.Efficiency
-- (models/efficiency.go), the Assemble Range (minSMV/maxSMV) x Day 1..10
-- target-efficiency table behind the frontend's Efficiency page
-- (lib/pages/dev/efficiency). Seeded with the same rows the cost sheet's
-- feasibility page has been using as mock data
-- (lib/data/mock_assemble_efficiency.dart).

CREATE TABLE public.efficiencies (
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
    min_smv numeric DEFAULT 0 NOT NULL,
    max_smv numeric DEFAULT 0 NOT NULL,
    first_day bigint DEFAULT 0 NOT NULL,
    second_day bigint DEFAULT 0 NOT NULL,
    third_day bigint DEFAULT 0 NOT NULL,
    fourth_day bigint DEFAULT 0 NOT NULL,
    fifth_day bigint DEFAULT 0 NOT NULL,
    sixth_day bigint DEFAULT 0 NOT NULL,
    seventh_day bigint DEFAULT 0 NOT NULL,
    eighth_day bigint DEFAULT 0 NOT NULL,
    ninth_day bigint DEFAULT 0 NOT NULL,
    tenth_day bigint DEFAULT 0 NOT NULL
);

CREATE INDEX idx_efficiencies_ou_id ON public.efficiencies (ou_id);
CREATE INDEX idx_efficiencies_deleted_at ON public.efficiencies (deleted_at);

INSERT INTO public.efficiencies
    (created_at, updated_at, visibility, version, min_smv, max_smv,
     first_day, second_day, third_day, fourth_day, fifth_day,
     sixth_day, seventh_day, eighth_day, ninth_day, tenth_day)
VALUES
    (now(), now(), true, 1, 0,     4.5,  60, 65, 70, 75, 75, 75, 75, 80, 80, 85),
    (now(), now(), true, 1, 4.51,  7.5,  50, 55, 60, 70, 75, 75, 75, 75, 80, 80),
    (now(), now(), true, 1, 7.51,  11.5, 45, 50, 60, 70, 75, 75, 75, 75, 75, 75),
    (now(), now(), true, 1, 11.51, 15.0, 45, 50, 60, 65, 70, 70, 75, 75, 75, 75),
    (now(), now(), true, 1, 15.01, 18.5, 40, 45, 55, 65, 65, 70, 70, 70, 70, 70),
    (now(), now(), true, 1, 18.51, 22,   35, 40, 55, 60, 60, 60, 65, 65, 65, 65),
    (now(), now(), true, 1, 22.01, 25,   35, 40, 50, 55, 55, 60, 65, 65, 65, 65),
    (now(), now(), true, 1, 25.01, 100,  30, 40, 50, 55, 55, 55, 60, 60, 65, 65);
