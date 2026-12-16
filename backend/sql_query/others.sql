//MARK: Trims table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN usn IS NOT NULL AND usn <> BTRIM(usn) THEN 'usn' END,
        CASE WHEN image_path IS NOT NULL AND image_path <> BTRIM(image_path) THEN 'image_path' END,
        CASE WHEN item_type IS NOT NULL AND item_type <> BTRIM(item_type) THEN 'item_type' END,
        CASE WHEN description IS NOT NULL AND description <> BTRIM(description) THEN 'description' END,
        CASE WHEN source IS NOT NULL AND source <> BTRIM(source) THEN 'source' END,
        CASE WHEN um IS NOT NULL AND um <> BTRIM(um) THEN 'um' END,
        CASE WHEN field7 IS NOT NULL AND field7 <> BTRIM(field7) THEN 'field7' END,
        CASE WHEN field8 IS NOT NULL AND field8 <> BTRIM(field8) THEN 'field8' END,
        CASE WHEN field9 IS NOT NULL AND field9 <> BTRIM(field9) THEN 'field9' END,
        CASE WHEN field10 IS NOT NULL AND field10 <> BTRIM(field10) THEN 'field10' END,
        CASE WHEN field11 IS NOT NULL AND field11 <> BTRIM(field11) THEN 'field11' END,
        CASE WHEN field12 IS NOT NULL AND field12 <> BTRIM(field12) THEN 'field12' END,
        CASE WHEN field13 IS NOT NULL AND field13 <> BTRIM(field13) THEN 'field13' END,
        CASE WHEN field14 IS NOT NULL AND field14 <> BTRIM(field14) THEN 'field14' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item) THEN 'pi_item' END,
        CASE WHEN pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um) THEN 'pi_um' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment) THEN 'ceo_comment' END,
        CASE WHEN total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value) THEN 'total_material_value' END,
        CASE WHEN itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate) THEN 'itemsubmitdate' END,
        CASE WHEN earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown) THEN 'earlier_size_breakdown' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END,
        CASE WHEN ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date) THEN 'ceo_approve_date' END,
        CASE WHEN audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date) THEN 'audit_send_back_date' END,
        CASE WHEN ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date) THEN 'ceo_send_back_date' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END
    ], NULL) AS columns_with_extra_space
FROM others
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR item_type IS NOT NULL AND item_type <> BTRIM(item_type)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR field7 IS NOT NULL AND field7 <> BTRIM(field7)
        OR field8 IS NOT NULL AND field8 <> BTRIM(field8)
        OR field9 IS NOT NULL AND field9 <> BTRIM(field9)
        OR field10 IS NOT NULL AND field10 <> BTRIM(field10)
        OR field11 IS NOT NULL AND field11 <> BTRIM(field11)
        OR field12 IS NOT NULL AND field12 <> BTRIM(field12)
        OR field13 IS NOT NULL AND field13 <> BTRIM(field13)
        OR field14 IS NOT NULL AND field14 <> BTRIM(field14)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
      );



//MAARK: deleted trim from first and last space

UPDATE others
SET
    usn = BTRIM(usn),
    image_path = BTRIM(image_path),
    item_type = BTRIM(item_type),
    description = BTRIM(description),
    source = BTRIM(source),
    um = BTRIM(um),
    field7 = BTRIM(field7),
    field8 = BTRIM(field8),
    field9 = BTRIM(field9),
    field10 = BTRIM(field10),
    field11 = BTRIM(field11),
    field12 = BTRIM(field12),
    field13 = BTRIM(field13),
    field14 = BTRIM(field14),
    status = BTRIM(status),
    pi_item = BTRIM(pi_item),
    pi_um = BTRIM(pi_um),
    target = BTRIM(target),
    ceo_comment = BTRIM(ceo_comment),
    total_material_value = BTRIM(total_material_value),
    itemsubmitdate = BTRIM(itemsubmitdate),
    earlier_size_breakdown = BTRIM(earlier_size_breakdown),
    audit_submit_date = BTRIM(audit_submit_date),
    ceo_approve_date = BTRIM(ceo_approve_date),
    audit_send_back_date = BTRIM(audit_send_back_date),
    ceo_send_back_date = BTRIM(ceo_send_back_date),
    ceo_user_name = BTRIM(ceo_user_name)
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR item_type IS NOT NULL AND item_type <> BTRIM(item_type)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR field7 IS NOT NULL AND field7 <> BTRIM(field7)
        OR field8 IS NOT NULL AND field8 <> BTRIM(field8)
        OR field9 IS NOT NULL AND field9 <> BTRIM(field9)
        OR field10 IS NOT NULL AND field10 <> BTRIM(field10)
        OR field11 IS NOT NULL AND field11 <> BTRIM(field11)
        OR field12 IS NOT NULL AND field12 <> BTRIM(field12)
        OR field13 IS NOT NULL AND field13 <> BTRIM(field13)
        OR field14 IS NOT NULL AND field14 <> BTRIM(field14)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
      );