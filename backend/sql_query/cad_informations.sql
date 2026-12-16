//MARK: CAD Informations table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN revise_consumption <> BTRIM(revise_consumption) THEN 'revise_consumption' END,
        CASE WHEN size_range <> BTRIM(size_range) THEN 'size_range' END,
        CASE WHEN ratio <> BTRIM(ratio) THEN 'ratio' END,
        CASE WHEN wash_type <> BTRIM(wash_type) THEN 'wash_type' END,
        CASE WHEN wash_shrinkage <> BTRIM(wash_shrinkage) THEN 'wash_shrinkage' END,
        CASE WHEN specific_comments <> BTRIM(specific_comments) THEN 'specific_comments' END,
        CASE WHEN comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN status <> BTRIM(status) THEN 'status' END,
        CASE WHEN um <> BTRIM(um) THEN 'um' END,
        CASE WHEN upload_cad_dx_ffile <> BTRIM(upload_cad_dx_ffile) THEN 'upload_cad_dx_ffile' END,
        CASE WHEN upload_mini_marker <> BTRIM(upload_mini_marker) THEN 'upload_mini_marker' END,
        CASE WHEN approved_by_name <> BTRIM(approved_by_name) THEN 'approved_by_name' END,
        CASE WHEN approved_by_role <> BTRIM(approved_by_role) THEN 'approved_by_role' END,
        CASE WHEN approved_at <> BTRIM(approved_at) THEN 'approved_at' END
    ], NULL) AS columns_with_extra_space
FROM cad_informations
WHERE
    revise_consumption <> BTRIM(revise_consumption)
    OR size_range <> BTRIM(size_range)
    OR ratio <> BTRIM(ratio)
    OR wash_type <> BTRIM(wash_type)
    OR wash_shrinkage <> BTRIM(wash_shrinkage)
    OR specific_comments <> BTRIM(specific_comments)
    OR comment <> BTRIM(comment)
    OR status <> BTRIM(status)
    OR um <> BTRIM(um)
    OR upload_cad_dx_ffile <> BTRIM(upload_cad_dx_ffile)
    OR upload_mini_marker <> BTRIM(upload_mini_marker)
    OR approved_by_name <> BTRIM(approved_by_name)
    OR approved_by_role <> BTRIM(approved_by_role)
    OR approved_at <> BTRIM(approved_at);


//MAARK: deleted trim from first and last space 
UPDATE cad_informations
SET
    revise_consumption = BTRIM(revise_consumption),
    size_range = BTRIM(size_range),
    ratio = BTRIM(ratio),
    wash_type = BTRIM(wash_type),
    wash_shrinkage = BTRIM(wash_shrinkage),
    specific_comments = BTRIM(specific_comments),
    comment = BTRIM(comment),
    status = BTRIM(status),
    um = BTRIM(um),
    upload_cad_dx_ffile = BTRIM(upload_cad_dx_ffile),
    upload_mini_marker = BTRIM(upload_mini_marker),
    approved_by_name = BTRIM(approved_by_name),
    approved_by_role = BTRIM(approved_by_role),
    approved_at = BTRIM(approved_at)
WHERE
    revise_consumption <> BTRIM(revise_consumption)
    OR size_range <> BTRIM(size_range)
    OR ratio <> BTRIM(ratio)
    OR wash_type <> BTRIM(wash_type)
    OR wash_shrinkage <> BTRIM(wash_shrinkage)
    OR specific_comments <> BTRIM(specific_comments)
    OR comment <> BTRIM(comment)
    OR status <> BTRIM(status)
    OR um <> BTRIM(um)
    OR upload_cad_dx_ffile <> BTRIM(upload_cad_dx_ffile)
    OR upload_mini_marker <> BTRIM(upload_mini_marker)
    OR approved_by_name <> BTRIM(approved_by_name)
    OR approved_by_role <> BTRIM(approved_by_role)
    OR approved_at <> BTRIM(approved_at);