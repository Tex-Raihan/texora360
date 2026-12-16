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
        CASE WHEN unique_material_id IS NOT NULL AND unique_material_id <> BTRIM(unique_material_id) THEN 'unique_material_id' END,
        CASE WHEN empty_column IS NOT NULL AND empty_column <> BTRIM(empty_column) THEN 'empty_column' END,
        CASE WHEN date1 IS NOT NULL AND date1 <> BTRIM(date1) THEN 'date1' END,
        CASE WHEN date2 IS NOT NULL AND date2 <> BTRIM(date2) THEN 'date2' END,
        CASE WHEN date3 IS NOT NULL AND date3 <> BTRIM(date3) THEN 'date3' END,
        CASE WHEN total2 IS NOT NULL AND total2 <> BTRIM(total2) THEN 'total2' END,
        CASE WHEN pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number) THEN 'pi_number' END,
        CASE WHEN pi_received_data IS NOT NULL AND pi_received_data <> BTRIM(pi_received_data) THEN 'pi_received_data' END,
        CASE WHEN pi_qty IS NOT NULL AND pi_qty <> BTRIM(pi_qty) THEN 'pi_qty' END,
        CASE WHEN del_date IS NOT NULL AND del_date <> BTRIM(del_date) THEN 'del_date' END,
        CASE WHEN po_issue IS NOT NULL AND po_issue <> BTRIM(po_issue) THEN 'po_issue' END,
        CASE WHEN lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number) THEN 'lc_number' END,
        CASE WHEN mat_inhouse IS NOT NULL AND mat_inhouse <> BTRIM(mat_inhouse) THEN 'mat_inhouse' END,
        CASE WHEN inhouse_qty IS NOT NULL AND inhouse_qty <> BTRIM(inhouse_qty) THEN 'inhouse_qty' END,
        CASE WHEN inhouse_date IS NOT NULL AND inhouse_date <> BTRIM(inhouse_date) THEN 'inhouse_date' END,
        CASE WHEN issue_to_cutting IS NOT NULL AND issue_to_cutting <> BTRIM(issue_to_cutting) THEN 'issue_to_cutting' END,
        CASE WHEN rcv_from_cutting IS NOT NULL AND rcv_from_cutting <> BTRIM(rcv_from_cutting) THEN 'rcv_from_cutting' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment) THEN 'ceo_comment' END,
        CASE WHEN total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value) THEN 'total_material_value' END,
        CASE WHEN itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate) THEN 'itemsubmitdate' END,
        CASE WHEN pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item) THEN 'pi_item' END,
        CASE WHEN pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um) THEN 'pi_um' END,
        CASE WHEN earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown) THEN 'earlier_size_breakdown' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END,
        CASE WHEN ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date) THEN 'ceo_approve_date' END,
        CASE WHEN audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date) THEN 'audit_send_back_date' END,
        CASE WHEN ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date) THEN 'ceo_send_back_date' END
    ], NULL) AS columns_with_extra_space
FROM packings
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR gsm IS NOT NULL AND gsm <> BTRIM(gsm)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR unique_material_id IS NOT NULL AND unique_material_id <> BTRIM(unique_material_id)
        OR empty_column IS NOT NULL AND empty_column <> BTRIM(empty_column)
        OR date1 IS NOT NULL AND date1 <> BTRIM(date1)
        OR date2 IS NOT NULL AND date2 <> BTRIM(date2)
        OR date3 IS NOT NULL AND date3 <> BTRIM(date3)
        OR total2 IS NOT NULL AND total2 <> BTRIM(total2)
        OR pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number)
        OR pi_received_data IS NOT NULL AND pi_received_data <> BTRIM(pi_received_data)
        OR pi_qty IS NOT NULL AND pi_qty <> BTRIM(pi_qty)
        OR del_date IS NOT NULL AND del_date <> BTRIM(del_date)
        OR po_issue IS NOT NULL AND po_issue <> BTRIM(po_issue)
        OR lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number)
        OR mat_inhouse IS NOT NULL AND mat_inhouse <> BTRIM(mat_inhouse)
        OR inhouse_qty IS NOT NULL AND inhouse_qty <> BTRIM(inhouse_qty)
        OR inhouse_date IS NOT NULL AND inhouse_date <> BTRIM(inhouse_date)
        OR issue_to_cutting IS NOT NULL AND issue_to_cutting <> BTRIM(issue_to_cutting)
        OR rcv_from_cutting IS NOT NULL AND rcv_from_cutting <> BTRIM(rcv_from_cutting)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );

//MAARK: deleted trim from first and last space
UPDATE packings
SET
    usn = BTRIM(usn),
    image_path = BTRIM(image_path),
    item = BTRIM(item),
    description = BTRIM(description),
    source = BTRIM(source),
    gsm = BTRIM(gsm),
    um = BTRIM(um),
    unique_material_id = BTRIM(unique_material_id),
    empty_column = BTRIM(empty_column),
    date1 = BTRIM(date1),
    date2 = BTRIM(date2),
    date3 = BTRIM(date3),
    total2 = BTRIM(total2),
    pi_number = BTRIM(pi_number),
    pi_received_data = BTRIM(pi_received_data),
    pi_qty = BTRIM(pi_qty),
    del_date = BTRIM(del_date),
    po_issue = BTRIM(po_issue),
    lc_number = BTRIM(lc_number),
    mat_inhouse = BTRIM(mat_inhouse),
    inhouse_qty = BTRIM(inhouse_qty),
    inhouse_date = BTRIM(inhouse_date),
    issue_to_cutting = BTRIM(issue_to_cutting),
    rcv_from_cutting = BTRIM(rcv_from_cutting),
    status = BTRIM(status),
    comment = BTRIM(comment),
    ceo_user_name = BTRIM(ceo_user_name),
    target = BTRIM(target),
    ceo_comment = BTRIM(ceo_comment),
    total_material_value = BTRIM(total_material_value),
    itemsubmitdate = BTRIM(itemsubmitdate),
    pi_item = BTRIM(pi_item),
    pi_um = BTRIM(pi_um),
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
        OR unique_material_id IS NOT NULL AND unique_material_id <> BTRIM(unique_material_id)
        OR empty_column IS NOT NULL AND empty_column <> BTRIM(empty_column)
        OR date1 IS NOT NULL AND date1 <> BTRIM(date1)
        OR date2 IS NOT NULL AND date2 <> BTRIM(date2)
        OR date3 IS NOT NULL AND date3 <> BTRIM(date3)
        OR total2 IS NOT NULL AND total2 <> BTRIM(total2)
        OR pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number)
        OR pi_received_data IS NOT NULL AND pi_received_data <> BTRIM(pi_received_data)
        OR pi_qty IS NOT NULL AND pi_qty <> BTRIM(pi_qty)
        OR del_date IS NOT NULL AND del_date <> BTRIM(del_date)
        OR po_issue IS NOT NULL AND po_issue <> BTRIM(po_issue)
        OR lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number)
        OR mat_inhouse IS NOT NULL AND mat_inhouse <> BTRIM(mat_inhouse)
        OR inhouse_qty IS NOT NULL AND inhouse_qty <> BTRIM(inhouse_qty)
        OR inhouse_date IS NOT NULL AND inhouse_date <> BTRIM(inhouse_date)
        OR issue_to_cutting IS NOT NULL AND issue_to_cutting <> BTRIM(issue_to_cutting)
        OR rcv_from_cutting IS NOT NULL AND rcv_from_cutting <> BTRIM(rcv_from_cutting)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );