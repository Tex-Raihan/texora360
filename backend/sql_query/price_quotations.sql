//MARK: Price Quotations table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN cs_order_id IS NOT NULL AND cs_order_id <> BTRIM(cs_order_id) THEN 'cs_order_id' END,
        CASE WHEN category IS NOT NULL AND category <> BTRIM(category) THEN 'category' END,
        CASE WHEN item IS NOT NULL AND item <> BTRIM(item) THEN 'item' END,
        CASE WHEN description IS NOT NULL AND description <> BTRIM(description) THEN 'description' END,
        CASE WHEN supplier IS NOT NULL AND supplier <> BTRIM(supplier) THEN 'supplier' END,
        CASE WHEN usn IS NOT NULL AND usn <> BTRIM(usn) THEN 'usn' END,
        CASE WHEN csstyle IS NOT NULL AND csstyle <> BTRIM(csstyle) THEN 'csstyle' END,
        CASE WHEN qty IS NOT NULL AND qty <> BTRIM(qty) THEN 'qty' END,
        CASE WHEN uom IS NOT NULL AND uom <> BTRIM(uom) THEN 'uom' END,
        CASE WHEN sup_offer_price IS NOT NULL AND sup_offer_price <> BTRIM(sup_offer_price) THEN 'sup_offer_price' END,
        CASE WHEN offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price) THEN 'offer_price' END,
        CASE WHEN total_value IS NOT NULL AND total_value <> BTRIM(total_value) THEN 'total_value' END,
        CASE WHEN remarks IS NOT NULL AND remarks <> BTRIM(remarks) THEN 'remarks' END,
        CASE WHEN price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date) THEN 'price_receive_date' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN role IS NOT NULL AND role <> BTRIM(role) THEN 'role' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment) THEN 'ceo_comment' END,
        CASE WHEN quality_requi IS NOT NULL AND quality_requi <> BTRIM(quality_requi) THEN 'quality_requi' END,
        CASE WHEN test_requi IS NOT NULL AND test_requi <> BTRIM(test_requi) THEN 'test_requi' END,
        CASE WHEN certificate_requi IS NOT NULL AND certificate_requi <> BTRIM(certificate_requi) THEN 'certificate_requi' END,
        CASE WHEN nominated_status IS NOT NULL AND nominated_status <> BTRIM(nominated_status) THEN 'nominated_status' END,
        CASE WHEN buyer_req_docs IS NOT NULL AND buyer_req_docs <> BTRIM(buyer_req_docs) THEN 'buyer_req_docs' END,
        CASE WHEN traceability_docs IS NOT NULL AND traceability_docs <> BTRIM(traceability_docs) THEN 'traceability_docs' END,
        CASE WHEN repeated_items IS NOT NULL AND repeated_items <> BTRIM(repeated_items) THEN 'repeated_items' END,
        CASE WHEN repeated_style IS NOT NULL AND repeated_style <> BTRIM(repeated_style) THEN 'repeated_style' END,
        CASE WHEN user_role IS NOT NULL AND user_role <> BTRIM(user_role) THEN 'user_role' END,
        CASE WHEN user_name IS NOT NULL AND user_name <> BTRIM(user_name) THEN 'user_name' END,
        CASE WHEN delivery_date IS NOT NULL AND delivery_date <> BTRIM(delivery_date) THEN 'delivery_date' END,
        CASE WHEN audit_price IS NOT NULL AND audit_price <> BTRIM(audit_price) THEN 'audit_price' END,
        CASE WHEN audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment) THEN 'audit_comment' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN upload_material_photo IS NOT NULL AND upload_material_photo <> BTRIM(upload_material_photo) THEN 'upload_material_photo' END,
        CASE WHEN upload_buyer_com IS NOT NULL AND upload_buyer_com <> BTRIM(upload_buyer_com) THEN 'upload_buyer_com' END,
        CASE WHEN upload_data_sheet IS NOT NULL AND upload_data_sheet <> BTRIM(upload_data_sheet) THEN 'upload_data_sheet' END,
        CASE WHEN upload_dev_booking IS NOT NULL AND upload_dev_booking <> BTRIM(upload_dev_booking) THEN 'upload_dev_booking' END,
        CASE WHEN upload_items_ref IS NOT NULL AND upload_items_ref <> BTRIM(upload_items_ref) THEN 'upload_items_ref' END,
        CASE WHEN upload_quotation_image_url IS NOT NULL AND upload_quotation_image_url <> BTRIM(upload_quotation_image_url) THEN 'upload_quotation_image_url' END,
        CASE WHEN submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date) THEN 'submit_date' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END,
        CASE WHEN ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date) THEN 'ceo_approve_date' END,
        CASE WHEN audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date) THEN 'audit_send_back_date' END,
        CASE WHEN ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date) THEN 'ceo_send_back_date' END
    ], NULL) AS columns_with_extra_space
FROM price_quotations
WHERE deleted_at IS NULL
  AND (
        cs_order_id IS NOT NULL AND cs_order_id <> BTRIM(cs_order_id)
        OR category IS NOT NULL AND category <> BTRIM(category)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR supplier IS NOT NULL AND supplier <> BTRIM(supplier)
        OR usn IS NOT NULL AND usn <> BTRIM(usn)
        OR csstyle IS NOT NULL AND csstyle <> BTRIM(csstyle)
        OR qty IS NOT NULL AND qty <> BTRIM(qty)
        OR uom IS NOT NULL AND uom <> BTRIM(uom)
        OR sup_offer_price IS NOT NULL AND sup_offer_price <> BTRIM(sup_offer_price)
        OR offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price)
        OR total_value IS NOT NULL AND total_value <> BTRIM(total_value)
        OR remarks IS NOT NULL AND remarks <> BTRIM(remarks)
        OR price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR role IS NOT NULL AND role <> BTRIM(role)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR quality_requi IS NOT NULL AND quality_requi <> BTRIM(quality_requi)
        OR test_requi IS NOT NULL AND test_requi <> BTRIM(test_requi)
        OR certificate_requi IS NOT NULL AND certificate_requi <> BTRIM(certificate_requi)
        OR nominated_status IS NOT NULL AND nominated_status <> BTRIM(nominated_status)
        OR buyer_req_docs IS NOT NULL AND buyer_req_docs <> BTRIM(buyer_req_docs)
        OR traceability_docs IS NOT NULL AND traceability_docs <> BTRIM(traceability_docs)
        OR repeated_items IS NOT NULL AND repeated_items <> BTRIM(repeated_items)
        OR repeated_style IS NOT NULL AND repeated_style <> BTRIM(repeated_style)
        OR user_role IS NOT NULL AND user_role <> BTRIM(user_role)
        OR user_name IS NOT NULL AND user_name <> BTRIM(user_name)
        OR delivery_date IS NOT NULL AND delivery_date <> BTRIM(delivery_date)
        OR audit_price IS NOT NULL AND audit_price <> BTRIM(audit_price)
        OR audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR upload_material_photo IS NOT NULL AND upload_material_photo <> BTRIM(upload_material_photo)
        OR upload_buyer_com IS NOT NULL AND upload_buyer_com <> BTRIM(upload_buyer_com)
        OR upload_data_sheet IS NOT NULL AND upload_data_sheet <> BTRIM(upload_data_sheet)
        OR upload_dev_booking IS NOT NULL AND upload_dev_booking <> BTRIM(upload_dev_booking)
        OR upload_items_ref IS NOT NULL AND upload_items_ref <> BTRIM(upload_items_ref)
        OR upload_quotation_image_url IS NOT NULL AND upload_quotation_image_url <> BTRIM(upload_quotation_image_url)
        OR submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );


//MARK: Price Quotations table space deleting query with specific columns

UPDATE price_quotations
SET
    cs_order_id = BTRIM(cs_order_id),
    category = BTRIM(category),
    item = BTRIM(item),
    description = BTRIM(description),
    supplier = BTRIM(supplier),
    usn = BTRIM(usn),
    csstyle = BTRIM(csstyle),
    qty = BTRIM(qty),
    uom = BTRIM(uom),
    sup_offer_price = BTRIM(sup_offer_price),
    offer_price = BTRIM(offer_price),
    total_value = BTRIM(total_value),
    remarks = BTRIM(remarks),
    price_receive_date = BTRIM(price_receive_date),
    comment = BTRIM(comment),
    role = BTRIM(role),
    target = BTRIM(target),
    ceo_comment = BTRIM(ceo_comment),
    quality_requi = BTRIM(quality_requi),
    test_requi = BTRIM(test_requi),
    certificate_requi = BTRIM(certificate_requi),
    nominated_status = BTRIM(nominated_status),
    buyer_req_docs = BTRIM(buyer_req_docs),
    traceability_docs = BTRIM(traceability_docs),
    repeated_items = BTRIM(repeated_items),
    repeated_style = BTRIM(repeated_style),
    user_role = BTRIM(user_role),
    user_name = BTRIM(user_name),
    delivery_date = BTRIM(delivery_date),
    audit_price = BTRIM(audit_price),
    audit_comment = BTRIM(audit_comment),
    status = BTRIM(status),
    upload_material_photo = BTRIM(upload_material_photo),
    upload_buyer_com = BTRIM(upload_buyer_com),
    upload_data_sheet = BTRIM(upload_data_sheet),
    upload_dev_booking = BTRIM(upload_dev_booking),
    upload_items_ref = BTRIM(upload_items_ref),
    upload_quotation_image_url = BTRIM(upload_quotation_image_url),
    submit_date = BTRIM(submit_date),
    audit_submit_date = BTRIM(audit_submit_date),
    ceo_approve_date = BTRIM(ceo_approve_date),
    audit_send_back_date = BTRIM(audit_send_back_date),
    ceo_send_back_date = BTRIM(ceo_send_back_date)
WHERE deleted_at IS NULL
  AND (
        cs_order_id IS NOT NULL AND cs_order_id <> BTRIM(cs_order_id)
        OR category IS NOT NULL AND category <> BTRIM(category)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR description IS NOT NULL AND description <> BTRIM(description)
        OR supplier IS NOT NULL AND supplier <> BTRIM(supplier)
        OR usn IS NOT NULL AND usn <> BTRIM(usn)
        OR csstyle IS NOT NULL AND csstyle <> BTRIM(csstyle)
        OR qty IS NOT NULL AND qty <> BTRIM(qty)
        OR uom IS NOT NULL AND uom <> BTRIM(uom)
        OR sup_offer_price IS NOT NULL AND sup_offer_price <> BTRIM(sup_offer_price)
        OR offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price)
        OR total_value IS NOT NULL AND total_value <> BTRIM(total_value)
        OR remarks IS NOT NULL AND remarks <> BTRIM(remarks)
        OR price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR role IS NOT NULL AND role <> BTRIM(role)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR ceo_comment IS NOT NULL AND ceo_comment <> BTRIM(ceo_comment)
        OR quality_requi IS NOT NULL AND quality_requi <> BTRIM(quality_requi)
        OR test_requi IS NOT NULL AND test_requi <> BTRIM(test_requi)
        OR certificate_requi IS NOT NULL AND certificate_requi <> BTRIM(certificate_requi)
        OR nominated_status IS NOT NULL AND nominated_status <> BTRIM(nominated_status)
        OR buyer_req_docs IS NOT NULL AND buyer_req_docs <> BTRIM(buyer_req_docs)
        OR traceability_docs IS NOT NULL AND traceability_docs <> BTRIM(traceability_docs)
        OR repeated_items IS NOT NULL AND repeated_items <> BTRIM(repeated_items)
        OR repeated_style IS NOT NULL AND repeated_style <> BTRIM(repeated_style)
        OR user_role IS NOT NULL AND user_role <> BTRIM(user_role)
        OR user_name IS NOT NULL AND user_name <> BTRIM(user_name)
        OR delivery_date IS NOT NULL AND delivery_date <> BTRIM(delivery_date)
        OR audit_price IS NOT NULL AND audit_price <> BTRIM(audit_price)
        OR audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR upload_material_photo IS NOT NULL AND upload_material_photo <> BTRIM(upload_material_photo)
        OR upload_buyer_com IS NOT NULL AND upload_buyer_com <> BTRIM(upload_buyer_com)
        OR upload_data_sheet IS NOT NULL AND upload_data_sheet <> BTRIM(upload_data_sheet)
        OR upload_dev_booking IS NOT NULL AND upload_dev_booking <> BTRIM(upload_dev_booking)
        OR upload_items_ref IS NOT NULL AND upload_items_ref <> BTRIM(upload_items_ref)
        OR upload_quotation_image_url IS NOT NULL AND upload_quotation_image_url <> BTRIM(upload_quotation_image_url)
        OR submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
        OR ceo_approve_date IS NOT NULL AND ceo_approve_date <> BTRIM(ceo_approve_date)
        OR audit_send_back_date IS NOT NULL AND audit_send_back_date <> BTRIM(audit_send_back_date)
        OR ceo_send_back_date IS NOT NULL AND ceo_send_back_date <> BTRIM(ceo_send_back_date)
      );