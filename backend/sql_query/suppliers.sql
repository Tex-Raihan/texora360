//MARK: Suuplier table space finding query with specific columns
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN name IS NOT NULL AND name <> BTRIM(name) THEN 'name' END,
        CASE WHEN qty IS NOT NULL AND qty <> BTRIM(qty) THEN 'qty' END,
        CASE WHEN uom IS NOT NULL AND uom <> BTRIM(uom) THEN 'uom' END,
        CASE WHEN offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price) THEN 'offer_price' END,
        CASE WHEN total_value IS NOT NULL AND total_value <> BTRIM(total_value) THEN 'total_value' END,
        CASE WHEN remarks IS NOT NULL AND remarks <> BTRIM(remarks) THEN 'remarks' END,
        CASE WHEN price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date) THEN 'price_receive_date' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN target IS NOT NULL AND target <> BTRIM(target) THEN 'target' END,
        CASE WHEN amount IS NOT NULL AND amount <> BTRIM(amount) THEN 'amount' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN certification_achieve IS NOT NULL AND certification_achieve <> BTRIM(certification_achieve) THEN 'certification_achieve' END,
        CASE WHEN office_address IS NOT NULL AND office_address <> BTRIM(office_address) THEN 'office_address' END,
        CASE WHEN factory_address IS NOT NULL AND factory_address <> BTRIM(factory_address) THEN 'factory_address' END,
        CASE WHEN nomination_buyer_name IS NOT NULL AND nomination_buyer_name <> BTRIM(nomination_buyer_name) THEN 'nomination_buyer_name' END,
        CASE WHEN payment_method IS NOT NULL AND payment_method <> BTRIM(payment_method) THEN 'payment_method' END,
        CASE WHEN credit_limited IS NOT NULL AND credit_limited <> BTRIM(credit_limited) THEN 'credit_limited' END,
        CASE WHEN marketing_head_number IS NOT NULL AND marketing_head_number <> BTRIM(marketing_head_number) THEN 'marketing_head_number' END,
        CASE WHEN owner_mobile_number IS NOT NULL AND owner_mobile_number <> BTRIM(owner_mobile_number) THEN 'owner_mobile_number' END,
        CASE WHEN owner_mail IS NOT NULL AND owner_mail <> BTRIM(owner_mail) THEN 'owner_mail' END,
        CASE WHEN earlier_work_record IS NOT NULL AND earlier_work_record <> BTRIM(earlier_work_record) THEN 'earlier_work_record' END,
        CASE WHEN upload_profile IS NOT NULL AND upload_profile <> BTRIM(upload_profile) THEN 'upload_profile' END
    ], NULL) AS columns_with_extra_space
FROM suppliers
WHERE deleted_at IS NULL
  AND (
        name IS NOT NULL AND name <> BTRIM(name)
        OR qty IS NOT NULL AND qty <> BTRIM(qty)
        OR uom IS NOT NULL AND uom <> BTRIM(uom)
        OR offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price)
        OR total_value IS NOT NULL AND total_value <> BTRIM(total_value)
        OR remarks IS NOT NULL AND remarks <> BTRIM(remarks)
        OR price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR amount IS NOT NULL AND amount <> BTRIM(amount)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR certification_achieve IS NOT NULL AND certification_achieve <> BTRIM(certification_achieve)
        OR office_address IS NOT NULL AND office_address <> BTRIM(office_address)
        OR factory_address IS NOT NULL AND factory_address <> BTRIM(factory_address)
        OR nomination_buyer_name IS NOT NULL AND nomination_buyer_name <> BTRIM(nomination_buyer_name)
        OR payment_method IS NOT NULL AND payment_method <> BTRIM(payment_method)
        OR credit_limited IS NOT NULL AND credit_limited <> BTRIM(credit_limited)
        OR marketing_head_number IS NOT NULL AND marketing_head_number <> BTRIM(marketing_head_number)
        OR owner_mobile_number IS NOT NULL AND owner_mobile_number <> BTRIM(owner_mobile_number)
        OR owner_mail IS NOT NULL AND owner_mail <> BTRIM(owner_mail)
        OR earlier_work_record IS NOT NULL AND earlier_work_record <> BTRIM(earlier_work_record)
        OR upload_profile IS NOT NULL AND upload_profile <> BTRIM(upload_profile)
      );


//MARK: Supplier table space deleting query with specific columns
UPDATE suppliers
SET
    name = BTRIM(name),
    qty = BTRIM(qty),
    uom = BTRIM(uom),
    offer_price = BTRIM(offer_price),
    total_value = BTRIM(total_value),
    remarks = BTRIM(remarks),
    price_receive_date = BTRIM(price_receive_date),
    comment = BTRIM(comment),
    target = BTRIM(target),
    amount = BTRIM(amount),
    status = BTRIM(status),
    certification_achieve = BTRIM(certification_achieve),
    office_address = BTRIM(office_address),
    factory_address = BTRIM(factory_address),
    nomination_buyer_name = BTRIM(nomination_buyer_name),
    payment_method = BTRIM(payment_method),
    credit_limited = BTRIM(credit_limited),
    marketing_head_number = BTRIM(marketing_head_number),
    owner_mobile_number = BTRIM(owner_mobile_number),
    owner_mail = BTRIM(owner_mail),
    earlier_work_record = BTRIM(earlier_work_record),
    upload_profile = BTRIM(upload_profile)
WHERE deleted_at IS NULL
  AND (
        name IS NOT NULL AND name <> BTRIM(name)
        OR qty IS NOT NULL AND qty <> BTRIM(qty)
        OR uom IS NOT NULL AND uom <> BTRIM(uom)
        OR offer_price IS NOT NULL AND offer_price <> BTRIM(offer_price)
        OR total_value IS NOT NULL AND total_value <> BTRIM(total_value)
        OR remarks IS NOT NULL AND remarks <> BTRIM(remarks)
        OR price_receive_date IS NOT NULL AND price_receive_date <> BTRIM(price_receive_date)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR target IS NOT NULL AND target <> BTRIM(target)
        OR amount IS NOT NULL AND amount <> BTRIM(amount)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR certification_achieve IS NOT NULL AND certification_achieve <> BTRIM(certification_achieve)
        OR office_address IS NOT NULL AND office_address <> BTRIM(office_address)
        OR factory_address IS NOT NULL AND factory_address <> BTRIM(factory_address)
        OR nomination_buyer_name IS NOT NULL AND nomination_buyer_name <> BTRIM(nomination_buyer_name)
        OR payment_method IS NOT NULL AND payment_method <> BTRIM(payment_method)
        OR credit_limited IS NOT NULL AND credit_limited <> BTRIM(credit_limited)
        OR marketing_head_number IS NOT NULL AND marketing_head_number <> BTRIM(marketing_head_number)
        OR owner_mobile_number IS NOT NULL AND owner_mobile_number <> BTRIM(owner_mobile_number)
        OR owner_mail IS NOT NULL AND owner_mail <> BTRIM(owner_mail)
        OR earlier_work_record IS NOT NULL AND earlier_work_record <> BTRIM(earlier_work_record)
        OR upload_profile IS NOT NULL AND upload_profile <> BTRIM(upload_profile)
      );