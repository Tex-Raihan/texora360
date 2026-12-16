//MARK: Fabrics table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN usn IS NOT NULL AND usn <> BTRIM(usn) THEN 'usn' END,
        CASE WHEN fabric_name IS NOT NULL AND fabric_name <> BTRIM(fabric_name) THEN 'fabric_name' END,
        CASE WHEN source IS NOT NULL AND source <> BTRIM(source) THEN 'source' END,
        CASE WHEN gsm IS NOT NULL AND gsm <> BTRIM(gsm) THEN 'gsm' END,
        CASE WHEN fabric_type_option IS NOT NULL AND fabric_type_option <> BTRIM(fabric_type_option) THEN 'fabric_type_option' END,
        CASE WHEN count IS NOT NULL AND count <> BTRIM(count) THEN 'count' END,
        CASE WHEN construction IS NOT NULL AND construction <> BTRIM(construction) THEN 'construction' END,
        CASE WHEN solid_aop IS NOT NULL AND solid_aop <> BTRIM(solid_aop) THEN 'solid_aop' END,
        CASE WHEN um IS NOT NULL AND um <> BTRIM(um) THEN 'um' END,
        CASE WHEN approved_yy IS NOT NULL AND approved_yy <> BTRIM(approved_yy) THEN 'approved_yy' END,
        CASE WHEN action IS NOT NULL AND action <> BTRIM(action) THEN 'action' END,
        CASE WHEN finalized_supplier IS NOT NULL AND finalized_supplier <> BTRIM(finalized_supplier) THEN 'finalized_supplier' END,
        CASE WHEN financial IS NOT NULL AND financial <> BTRIM(financial) THEN 'financial' END,
        CASE WHEN approval IS NOT NULL AND approval <> BTRIM(approval) THEN 'approval' END,
        CASE WHEN po_download IS NOT NULL AND po_download <> BTRIM(po_download) THEN 'po_download' END,
        CASE WHEN lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number) THEN 'lc_number' END,
        CASE WHEN in_house IS NOT NULL AND in_house <> BTRIM(in_house) THEN 'in_house' END,
        CASE WHEN image_path IS NOT NULL AND image_path <> BTRIM(image_path) THEN 'image_path' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment) THEN 'ceo_comment' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value) THEN 'total_material_value' END,
        CASE WHEN pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item) THEN 'pi_item' END,
        CASE WHEN pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um) THEN 'pi_um' END,
        CASE WHEN itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate) THEN 'itemsubmitdate' END,
        CASE WHEN earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown) THEN 'earlier_size_breakdown' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END,
        CASE WHEN ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date) THEN 'ceo_approve_date' END,
        CASE WHEN audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date) THEN 'audit_send_back_date' END,
        CASE WHEN ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date) THEN 'ceo_send_back_date' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END
    ], NULL) AS columns_with_extra_space
FROM fabrics
WHERE deleted_at IS NULL
  AND (
        usn IS NOT NULL AND usn <> BTRIM(usn)
        OR fabric_name IS NOT NULL AND fabric_name <> BTRIM(fabric_name)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR gsm IS NOT NULL AND gsm <> BTRIM(gsm)
        OR fabric_type_option IS NOT NULL AND fabric_type_option <> BTRIM(fabric_type_option)
        OR count IS NOT NULL AND count <> BTRIM(count)
        OR construction IS NOT NULL AND construction <> BTRIM(construction)
        OR solid_aop IS NOT NULL AND solid_aop <> BTRIM(solid_aop)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR approved_yy IS NOT NULL AND approved_yy <> BTRIM(approved_yy)
        OR action IS NOT NULL AND action <> BTRIM(action)
        OR finalized_supplier IS NOT NULL AND finalized_supplier <> BTRIM(finalized_supplier)
        OR financial IS NOT NULL AND financial <> BTRIM(financial)
        OR approval IS NOT NULL AND approval <> BTRIM(approval)
        OR po_download IS NOT NULL AND po_download <> BTRIM(po_download)
        OR lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number)
        OR in_house IS NOT NULL AND in_house <> BTRIM(in_house)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
      );


//MARK: deleted trim from first and last space
UPDATE fabrics
SET
    usn = BTRIM(usn),
    fabric_name = BTRIM(fabric_name),
    source = BTRIM(source),
    gsm = BTRIM(gsm),
    fabric_type_option = BTRIM(fabric_type_option),
    count = BTRIM(count),
    construction = BTRIM(construction),
    solid_aop = BTRIM(solid_aop),
    um = BTRIM(um),
    approved_yy = BTRIM(approved_yy),
    action = BTRIM(action),
    finalized_supplier = BTRIM(finalized_supplier),
    financial = BTRIM(financial),
    approval = BTRIM(approval),
    po_download = BTRIM(po_download),
    lc_number = BTRIM(lc_number),
    in_house = BTRIM(in_house),
    image_path = BTRIM(image_path),
    target = BTRIM(target),
    ceo_comment = BTRIM(ceo_comment),
    status = BTRIM(status),
    comment = BTRIM(comment),
    total_material_value = BTRIM(total_material_value),
    pi_item = BTRIM(pi_item),
    pi_um = BTRIM(pi_um),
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
        OR fabric_name IS NOT NULL AND fabric_name <> BTRIM(fabric_name)
        OR source IS NOT NULL AND source <> BTRIM(source)
        OR gsm IS NOT NULL AND gsm <> BTRIM(gsm)
        OR fabric_type_option IS NOT NULL AND fabric_type_option <> BTRIM(fabric_type_option)
        OR count IS NOT NULL AND count <> BTRIM(count)
        OR construction IS NOT NULL AND construction <> BTRIM(construction)
        OR solid_aop IS NOT NULL AND solid_aop <> BTRIM(solid_aop)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR approved_yy IS NOT NULL AND approved_yy <> BTRIM(approved_yy)
        OR action IS NOT NULL AND action <> BTRIM(action)
        OR finalized_supplier IS NOT NULL AND finalized_supplier <> BTRIM(finalized_supplier)
        OR financial IS NOT NULL AND financial <> BTRIM(financial)
        OR approval IS NOT NULL AND approval <> BTRIM(approval)
        OR po_download IS NOT NULL AND po_download <> BTRIM(po_download)
        OR lc_number IS NOT NULL AND lc_number <> BTRIM(lc_number)
        OR in_house IS NOT NULL AND in_house <> BTRIM(in_house)
        OR image_path IS NOT NULL AND image_path <> BTRIM(image_path)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR total_material_value IS NOT NULL AND total_material_value <> BTRIM(total_material_value)
        OR pi_item IS NOT NULL AND pi_item <> BTRIM(pi_item)
        OR pi_um IS NOT NULL AND pi_um <> BTRIM(pi_um)
        OR itemsubmitdate IS NOT NULL AND itemsubmitdate <> BTRIM(itemsubmitdate)
        OR earlier_size_breakdown IS NOT NULL AND earlier_size_breakdown <> BTRIM(earlier_size_breakdown)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
      );