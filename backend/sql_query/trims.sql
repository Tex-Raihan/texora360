//MARK: Trims table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN usn IS NOT NULL AND usn <> BTRIM(usn) THEN 'usn' END,
        CASE WHEN image_path IS NOT NULL AND image_path <> BTRIM(image_path) THEN 'image_path' END,
        CASE WHEN item IS NOT NULL AND item <> BTRIM(item) THEN 'item' END,
        CASE WHEN description IS NOT NULL AND description <> BTRIM(description) THEN 'description' END,
        CASE WHEN source IS NOT NULL AND source <> BTRIM(source) THEN 'source' END,
        CASE WHEN gsm IS NOT NULL AND gsm <> BTRIM(gsm) THEN 'gsm' END,
        CASE WHEN um IS NOT NULL AND um <> BTRIM(um) THEN 'um' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment) THEN 'ceo_comment' END,
        CASE WHEN total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value) THEN 'total_material_value' END,
        CASE WHEN pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item) THEN 'pi_item' END,
        CASE WHEN pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um) THEN 'pi_um' END,
        CASE WHEN itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate) THEN 'itemsubmitdate' END,
        CASE WHEN earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown) THEN 'earlier_size_breakdown' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END,
        CASE WHEN ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date) THEN 'ceo_approve_date' END,
        CASE WHEN audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date) THEN 'audit_send_back_date' END,
        CASE WHEN ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date) THEN 'ceo_send_back_date' END
    ], NULL) AS columns_with_extra_space
FROM trims
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR gsm IS NOT NULL AND gsm <> BTRIM(gsm)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );

// MARK: deleted trim from first and last space
UPDATE trims
SET
    usn = BTRIM(usn),
    image_path = BTRIM(image_path),
    item = BTRIM(item),
    description = BTRIM(description),
    source = BTRIM(source),
    gsm = BTRIM(gsm),
    um = BTRIM(um),
    status = BTRIM(status),
    comment = BTRIM(comment),
    ceo_user_name = BTRIM(ceo_user_name),
    target = BTRIM(target),
    ceo_comment = BTRIM(ceo_comment),
    total_material_value = BTRIM(total_material_value),
    pi_item = BTRIM(pi_item),
    pi_um = BTRIM(pi_um),
    itemsubmitdate = BTRIM(itemsubmitdate),
    earlier_size_breakdown = BTRIM(earlier_size_breakdown),
    audit_submit_date = BTRIM(audit_submit_date),
    ceo_approve_date = BTRIM(ceo_approve_date),
    audit_send_back_date = BTRIM(audit_send_back_date),
    ceo_send_back_date = BTRIM(ceo_send_back_date)
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR gsm IS NOT NULL AND gsm <> BTRIM(gsm)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );
