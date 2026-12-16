-- 0005_create_uploaders_table: backs models.Uploader (models/fileuploader.go),
-- the record created by fileuploader.UploadFileToFirebase for every file
-- uploaded to Firebase Storage — including buyer document uploads (the
-- Agreement/Buyer Manual/Testing Manual/etc URL slots on Buyer.Documents,
-- see models/buyer.go), which previously had no backend upload endpoint at
-- all, only plain URL columns to PATCH a pre-hosted URL into.

CREATE TABLE public.uploaders (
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
    file_path text,
    file_name text,
    thumbnail_path text,
    thumbnail_name text,
    item_thumbnail_path text,
    item_thumbnail_name text
);

CREATE INDEX idx_uploaders_ou_id ON public.uploaders (ou_id);
CREATE INDEX idx_uploaders_deleted_at ON public.uploaders (deleted_at);
