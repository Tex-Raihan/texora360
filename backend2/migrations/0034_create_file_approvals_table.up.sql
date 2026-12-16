-- 0034_create_file_approvals_table: backs models.FileApproval
-- (models/file_approval.go), the File & Approvals rows on a cost sheet's
-- T&A page. New cost sheets get their rows from
-- controllers.AfterCreateCostSheet; this also backfills the same default
-- milestones (models.DefaultFileApprovalItems) onto existing cost sheets.

CREATE TABLE public.file_approvals (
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
    cost_sheet_id bigint NOT NULL,
    item_name text NOT NULL,
    sort_order bigint DEFAULT 0 NOT NULL,
    usn text,
    status text
);

CREATE INDEX idx_file_approvals_ou_id ON public.file_approvals (ou_id);
CREATE INDEX idx_file_approvals_ou_gid ON public.file_approvals (ou_gid);
CREATE INDEX idx_file_approvals_deleted_at ON public.file_approvals (deleted_at);
CREATE INDEX idx_file_approvals_cost_sheet_id ON public.file_approvals (cost_sheet_id);
CREATE UNIQUE INDEX idx_file_approvals_usn ON public.file_approvals (usn);

-- usn: FA<cost sheet id>-<8 characters>, the alphabet models.usnSuffix
-- uses (no 0/O/1/I). The subquery references the outer row so Postgres
-- re-runs random() per row.
INSERT INTO public.file_approvals (
    ou_id, ou_name, ou_gid, created_at, updated_at, visibility,
    created_by_name, created_by_role, version,
    cost_sheet_id, item_name, sort_order, usn
)
SELECT
    cs.ou_id, cs.ou_name, cs.ou_gid, now(), now(), true,
    cs.created_by_name, cs.created_by_role, 1,
    cs.id, d.item_name, d.sort_order,
    'FA' || cs.id || '-' || (
        SELECT string_agg(
            substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1),
            ''
        )
        FROM generate_series(1, 8) AS g(n)
        WHERE cs.id IS NOT NULL AND d.sort_order IS NOT NULL
    )
FROM public.cost_sheets cs
CROSS JOIN (VALUES
    ('PP Sample', 0),
    ('Production File', 1),
    ('Cutting Approval', 2),
    ('PP Meeting', 3)
) AS d(item_name, sort_order)
WHERE cs.deleted_at IS NULL;
