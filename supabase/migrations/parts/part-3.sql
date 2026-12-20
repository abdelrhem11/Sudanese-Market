-- سوقنا: مخطط قاعدة البيانات — الجزء 3 من 5
-- شغّل الأجزاء بالترتيب في Supabase SQL Editor

-- ============ ORDER FUNCTIONS ============
create or replace function public.place_order(
  p_customer_name text, p_customer_phone text, p_customer_email text,
  p_address jsonb, p_shipping_method_id uuid, p_payment_method public.payment_method, p_notes text
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_cart uuid; v_calc jsonb; v_order uuid; v_number text;
  v_item record; v_avail integer; v_rate numeric; v_default_rate numeric; v_line numeric; v_comm numeric;
  v_status public.order_status; v_currency text; v_methods jsonb;
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  if coalesce(trim(p_customer_name), '') = '' or length(p_customer_name) > 120 then raise exception 'الاسم مطلوب'; end if;
  if coalesce(trim(p_customer_phone), '') !~ '^\+?[0-9]{9,15}$' then raise exception 'رقم الهاتف غير صحيح'; end if;
  if coalesce(trim(p_address->>'state'), '') = '' or coalesce(trim(p_address->>'city'), '') = '' then raise exception 'الولاية والمدينة مطلوبتان'; end if;
  if not exists (select 1 from public.shipping_methods where id = p_shipping_method_id and is_active) then raise exception 'طريقة الشحن غير متاحة'; end if;
  select value into v_methods from public.store_settings where key = 'payment_methods';
  if coalesce((v_methods ->> p_payment_method::text)::boolean, false) is not true then raise exception 'طريقة الدفع غير متاحة'; end if;

  select id into v_cart from public.carts where user_id = v_uid;
  if v_cart is null or not exists (select 1 from public.cart_items where cart_id = v_cart) then raise exception 'السلة فارغة'; end if;

  perform set_config('app.internal', '1', true);
  perform set_config('app.inv_reason', 'order', true);

  -- lock stock rows and validate availability
  for v_item in
    select ci.quantity, p.name_ar, p.status, i.id as inv_id, i.quantity as stock
    from public.cart_items ci join public.products p on p.id = ci.product_id
    left join public.inventory i on i.product_id = ci.product_id and i.variant_id is not distinct from ci.variant_id
    where ci.cart_id = v_cart order by i.id for update of i
  loop
    if v_item.status <> 'active' then raise exception 'المنتج «%» لم يعد متاحاً', v_item.name_ar; end if;
    if v_item.inv_id is null or v_item.stock < v_item.quantity then
      raise exception 'الكمية المطلوبة من «%» غير متوفرة. المتاح: %', v_item.name_ar, coalesce(v_item.stock, 0);
    end if;
  end loop;

  v_calc := public._cart_calc(v_uid, p_shipping_method_id);
  if v_calc->>'coupon_error' is not null then raise exception '%', v_calc->>'coupon_error'; end if;

  select coalesce(value->>'code', 'SDG') into v_currency from public.store_settings where key = 'currency';
  v_default_rate := public._setting_numeric('commission_rate', 0);
  v_number := 'SQ-' || to_char(now(), 'YYMMDD') || '-' || lpad(nextval('public.order_number_seq')::text, 6, '0');
  v_status := case when p_payment_method = 'bank_transfer' then 'awaiting_payment'::public.order_status else 'pending'::public.order_status end;

  insert into public.orders(order_number, user_id, status, payment_method, payment_status, shipping_method_id, shipping_method_name,
    subtotal, discount_total, shipping_total, tax_total, grand_total, currency, coupon_id, coupon_code,
    customer_name, customer_email, customer_phone, notes)
  values (v_number, v_uid, v_status, p_payment_method, 'pending', p_shipping_method_id, v_calc->>'shipping_method_name',
    (v_calc->>'subtotal')::numeric, (v_calc->>'discount')::numeric, (v_calc->>'shipping')::numeric, (v_calc->>'tax')::numeric, (v_calc->>'total')::numeric,
    coalesce(v_currency, 'SDG'), (v_calc->>'coupon_id')::uuid, case when v_calc->>'coupon_id' is not null then v_calc->>'coupon_code' end,
    trim(p_customer_name), nullif(trim(coalesce(p_customer_email, '')), ''), trim(p_customer_phone), nullif(left(trim(coalesce(p_notes, '')), 1000), ''))
  returning id into v_order;

  for v_item in
    select ci.product_id, ci.variant_id, ci.quantity, p.name_ar, p.store_id, coalesce(v.sku, p.sku) as sku, v.title as variant_title,
           coalesce(v.price, p.price) as unit_price, s.commission_rate, s.user_id as seller_user,
           (select url from public.product_images pi where pi.product_id = p.id order by sort_order limit 1) as image_url
    from public.cart_items ci join public.products p on p.id = ci.product_id
    join public.seller_stores st on st.id = p.store_id join public.sellers s on s.id = st.seller_id
    left join public.product_variants v on v.id = ci.variant_id where ci.cart_id = v_cart
  loop
    v_line := v_item.unit_price * v_item.quantity;
    v_rate := coalesce(v_item.commission_rate, v_default_rate);
    v_comm := round(v_line * v_rate / 100, 2);
    insert into public.order_items(order_id, product_id, variant_id, store_id, product_name, variant_title, sku, image_url,
      unit_price, quantity, line_total, commission_rate, commission_amount, seller_net)
    values (v_order, v_item.product_id, v_item.variant_id, v_item.store_id, v_item.name_ar, v_item.variant_title, v_item.sku, v_item.image_url,
      v_item.unit_price, v_item.quantity, v_line, v_rate, v_comm, v_line - v_comm);
    update public.inventory set quantity = quantity - v_item.quantity where product_id = v_item.product_id and variant_id is not distinct from v_item.variant_id;
    update public.products set sales_count = sales_count + v_item.quantity where id = v_item.product_id;
    if v_item.seller_user is not null then
      perform public._notify(v_item.seller_user, 'new_order', 'طلب جديد', 'طلب جديد رقم ' || v_number || ' يتضمن «' || v_item.name_ar || '»', '/seller');
    end if;
  end loop;

  insert into public.order_addresses(order_id, recipient_name, phone, state, city, area, street, notes)
  values (v_order, coalesce(nullif(trim(p_address->>'recipient_name'), ''), trim(p_customer_name)), coalesce(nullif(trim(p_address->>'phone'), ''), trim(p_customer_phone)),
    trim(p_address->>'state'), trim(p_address->>'city'), nullif(trim(coalesce(p_address->>'area', '')), ''), nullif(trim(coalesce(p_address->>'street', '')), ''), nullif(trim(coalesce(p_address->>'notes', '')), ''));
  insert into public.order_status_history(order_id, status, note, changed_by) values (v_order, v_status, 'تم إنشاء الطلب', v_uid);
  insert into public.payments(order_id, method, status, amount, currency) values (v_order, p_payment_method, 'pending', (v_calc->>'total')::numeric, coalesce(v_currency, 'SDG'));

  if v_calc->>'coupon_id' is not null then
    insert into public.coupon_usages(coupon_id, user_id, order_id, discount_amount) values ((v_calc->>'coupon_id')::uuid, v_uid, v_order, (v_calc->>'discount')::numeric);
    update public.coupons set used_count = used_count + 1 where id = (v_calc->>'coupon_id')::uuid;
  end if;

  delete from public.cart_items where cart_id = v_cart;
  update public.carts set coupon_code = null where id = v_cart;

  perform public._notify(v_uid, 'order_created', 'تم استلام طلبك', 'رقم طلبك ' || v_number, '/account/orders/' || v_order);
  perform public._notify_staff('orders.view', 'new_order', 'طلب جديد', 'طلب جديد رقم ' || v_number, '/admin/orders/' || v_order);

  perform set_config('app.internal', '', true);
  perform set_config('app.inv_reason', '', true);
  return jsonb_build_object('order_id', v_order, 'order_number', v_number);
end $$;

create or replace function public._apply_order_status(_order_id uuid, _status public.order_status, _note text, _actor uuid, _carrier text, _tracking text) returns void
language plpgsql security definer set search_path = public as $$
declare v_order public.orders%rowtype; v_payment public.payments%rowtype; v_shipment uuid; v_item record; v_label text;
begin
  select * into v_order from public.orders where id = _order_id for update;
  if v_order.id is null then raise exception 'الطلب غير موجود'; end if;
  if v_order.status = _status then raise exception 'الطلب في هذه الحالة بالفعل'; end if;
  if v_order.status in ('cancelled', 'refunded') then raise exception 'لا يمكن تغيير حالة طلب ملغي أو مسترد'; end if;
  if _status = 'refunded' and v_order.payment_status <> 'paid' then raise exception 'لا يمكن استرداد طلب غير مدفوع'; end if;
  if _status = 'cancelled' and v_order.status = 'delivered' then raise exception 'لا يمكن إلغاء طلب تم تسليمه؛ استخدم الاسترداد'; end if;

  perform set_config('app.internal', '1', true);
  select * into v_payment from public.payments where order_id = _order_id;

  if _status = 'shipped' then
    insert into public.shipments(order_id, shipping_method_id, carrier, tracking_number, status, shipped_at)
    values (_order_id, v_order.shipping_method_id, nullif(trim(coalesce(_carrier, '')), ''), nullif(trim(coalesce(_tracking, '')), ''), 'shipped', now()) returning id into v_shipment;
    insert into public.shipment_tracking(shipment_id, status, note) values (v_shipment, 'shipped', _note);
  elsif _status = 'delivered' then
    update public.shipments set status = 'delivered', delivered_at = now() where order_id = _order_id returning id into v_shipment;
    if v_shipment is not null then insert into public.shipment_tracking(shipment_id, status, note) values (v_shipment, 'delivered', _note); end if;
    if v_order.payment_method = 'cod' and v_order.payment_status <> 'paid' then
      update public.payments set status = 'paid', paid_at = now() where id = v_payment.id;
      insert into public.payment_transactions(payment_id, type, amount, created_by) values (v_payment.id, 'cod_collected', v_payment.amount, _actor);
      update public.orders set payment_status = 'paid' where id = _order_id;
    end if;
    update public.order_items set payout_status = 'released' where order_id = _order_id;
  elsif _status in ('cancelled', 'refunded') then
    perform set_config('app.inv_reason', case when _status = 'cancelled' then 'order_cancelled' else 'order_refunded' end, true);
    for v_item in select product_id, variant_id, quantity from public.order_items where order_id = _order_id and product_id is not null loop
      update public.inventory set quantity = quantity + v_item.quantity where product_id = v_item.product_id and variant_id is not distinct from v_item.variant_id;
      update public.products set sales_count = greatest(sales_count - v_item.quantity, 0) where id = v_item.product_id;
    end loop;
    perform set_config('app.inv_reason', '', true);
    update public.order_items set payout_status = 'refunded' where order_id = _order_id;
    if _status = 'refunded' then
      update public.payments set status = 'refunded' where id = v_payment.id;
      insert into public.payment_transactions(payment_id, type, amount, created_by) values (v_payment.id, 'refund', v_payment.amount, _actor);
      update public.orders set payment_status = 'refunded' where id = _order_id;
    end if;
  end if;

  update public.orders set status = _status where id = _order_id;
  insert into public.order_status_history(order_id, status, note, changed_by) values (_order_id, _status, nullif(trim(coalesce(_note, '')), ''), _actor);
  v_label := case _status when 'pending' then 'قيد الانتظار' when 'awaiting_payment' then 'بانتظار الدفع' when 'paid' then 'مدفوع' when 'processing' then 'قيد التجهيز'
    when 'shipped' then 'تم الشحن' when 'delivered' then 'تم التسليم' when 'cancelled' then 'ملغي' else 'مسترد' end;
  perform public._notify(v_order.user_id, 'order_status', 'تحديث حالة الطلب', 'طلبك ' || v_order.order_number || ' أصبح: ' || v_label, '/account/orders/' || _order_id);
  if _actor is not null and public.is_staff(_actor) then
    insert into public.audit_logs(actor_id, action, entity, entity_id, details) values (_actor, 'status_change', 'orders', _order_id::text, jsonb_build_object('from', v_order.status, 'to', _status, 'note', _note));
  end if;
  perform set_config('app.internal', '', true);
end $$;

create or replace function public.admin_update_order_status(p_order_id uuid, p_status public.order_status, p_note text default null, p_carrier text default null, p_tracking text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.has_permission(auth.uid(), 'orders.manage') then raise exception 'غير مصرح'; end if;
  if p_status = 'paid' then raise exception 'اعتماد الدفع يتم من مراجعة الدفع فقط'; end if;
  perform public._apply_order_status(p_order_id, p_status, p_note, auth.uid(), p_carrier, p_tracking);
end $$;

create or replace function public.cancel_my_order(p_order_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.orders where id = p_order_id and user_id = auth.uid() and status in ('pending', 'awaiting_payment') and payment_status <> 'paid') then
    raise exception 'لا يمكن إلغاء هذا الطلب في حالته الحالية';
  end if;
  perform public._apply_order_status(p_order_id, 'cancelled', 'ألغاه العميل', auth.uid(), null, null);
end $$;

create or replace function public.confirm_order_received(p_order_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.orders where id = p_order_id and user_id = auth.uid() and status = 'shipped') then
    raise exception 'يمكن تأكيد الاستلام بعد شحن الطلب فقط';
  end if;
  perform public._apply_order_status(p_order_id, 'delivered', 'أكّد العميل الاستلام', auth.uid(), null, null);
end $$;

create or replace function public.submit_payment_proof(p_order_id uuid, p_proof_path text, p_reference text) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_payment public.payments%rowtype; v_number text;
begin
  select p.* into v_payment from public.payments p join public.orders o on o.id = p.order_id
  where o.id = p_order_id and o.user_id = v_uid and o.status = 'awaiting_payment' for update of p;
  if v_payment.id is null then raise exception 'لا يمكن رفع إثبات لهذا الطلب'; end if;
  if v_payment.method <> 'bank_transfer' or v_payment.status not in ('pending', 'rejected') then raise exception 'تم إرسال إثبات الدفع مسبقاً وهو قيد المراجعة'; end if;
  if coalesce(p_proof_path, '') = '' or split_part(p_proof_path, '/', 1) <> v_uid::text then raise exception 'ملف الإثبات غير صالح'; end if;
  update public.payments set status = 'awaiting_review', proof_path = p_proof_path, reference = nullif(left(trim(coalesce(p_reference, '')), 100), ''), review_note = null where id = v_payment.id;
  update public.orders set payment_status = 'awaiting_review' where id = p_order_id returning order_number into v_number;
  insert into public.payment_transactions(payment_id, type, amount, provider_reference, created_by) values (v_payment.id, 'proof_submitted', v_payment.amount, p_reference, v_uid);
  perform public._notify_staff('payments.manage', 'payment_proof', 'إثبات تحويل بانتظار المراجعة', 'الطلب ' || v_number, '/admin/orders/' || p_order_id);
end $$;

create or replace function public.review_payment(p_order_id uuid, p_approve boolean, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_payment public.payments%rowtype; v_order public.orders%rowtype;
begin
  if v_uid is null or not public.has_permission(v_uid, 'payments.manage') then raise exception 'غير مصرح'; end if;
  select * into v_order from public.orders where id = p_order_id for update;
  select * into v_payment from public.payments where order_id = p_order_id for update;
  if v_payment.id is null then raise exception 'لا توجد دفعة لهذا الطلب'; end if;
  if v_payment.method <> 'bank_transfer' then raise exception 'الدفع عند الاستلام يُعتمد عند التسليم'; end if;
  if v_payment.status <> 'awaiting_review' then raise exception 'لا يوجد إثبات بانتظار المراجعة'; end if;
  if v_order.status in ('cancelled', 'refunded') then raise exception 'الطلب ملغي'; end if;
  if p_approve then
    update public.payments set status = 'paid', paid_at = now(), reviewed_by = v_uid, reviewed_at = now(), review_note = p_note where id = v_payment.id;
    update public.orders set payment_status = 'paid' where id = p_order_id;
    insert into public.payment_transactions(payment_id, type, amount, created_by) values (v_payment.id, 'approved', v_payment.amount, v_uid);
    if v_order.status = 'awaiting_payment' then
      perform public._apply_order_status(p_order_id, 'paid', 'تم اعتماد الدفع', v_uid, null, null);
    end if;
  else
    update public.payments set status = 'rejected', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note where id = v_payment.id;
    update public.orders set payment_status = 'rejected' where id = p_order_id;
    insert into public.payment_transactions(payment_id, type, amount, created_by) values (v_payment.id, 'rejected', v_payment.amount, v_uid);
    perform public._notify(v_order.user_id, 'payment_rejected', 'تعذّر اعتماد الدفع', 'الطلب ' || v_order.order_number || coalesce(': ' || p_note, '') || '. يمكنك رفع إثبات جديد.', '/account/orders/' || p_order_id);
  end if;
  insert into public.audit_logs(actor_id, action, entity, entity_id, details) values (v_uid, case when p_approve then 'payment_approved' else 'payment_rejected' end, 'payments', v_payment.id::text, jsonb_build_object('order', v_order.order_number, 'note', p_note));
end $$;

-- ============ SELLER FUNCTIONS ============
create or replace function public.apply_as_seller(p_legal_name text, p_phone text, p_store_name text, p_store_slug text, p_city text, p_description text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_seller uuid; v_store uuid; v_slug text := lower(trim(coalesce(p_store_slug, '')));
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  if exists (select 1 from public.sellers where user_id = v_uid) then raise exception 'لديك طلب تاجر مسجل بالفعل'; end if;
  if length(trim(coalesce(p_legal_name, ''))) < 2 or length(trim(coalesce(p_store_name, ''))) < 2 then raise exception 'الاسم واسم المتجر مطلوبان'; end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{2,40}$' then raise exception 'رابط المتجر يجب أن يكون بحروف إنجليزية صغيرة وأرقام وشرطات (3 أحرف على الأقل)'; end if;
  if exists (select 1 from public.seller_stores where slug = v_slug) then raise exception 'رابط المتجر مستخدم، اختر رابطاً آخر'; end if;
  insert into public.sellers(user_id, legal_name, phone) values (v_uid, trim(p_legal_name), nullif(trim(coalesce(p_phone, '')), '')) returning id into v_seller;
  insert into public.seller_stores(seller_id, slug, name, city, description) values (v_seller, v_slug, trim(p_store_name), nullif(trim(coalesce(p_city, '')), ''), nullif(trim(coalesce(p_description, '')), '')) returning id into v_store;
  perform public._notify_staff('sellers.manage', 'seller_application', 'طلب تاجر جديد', trim(p_store_name), '/admin/sellers');
  return v_store;
end $$;

create or replace function public.admin_set_seller(p_seller_id uuid, p_status public.seller_status, p_commission_rate numeric default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_user uuid;
begin
  if auth.uid() is null or not public.has_permission(auth.uid(), 'sellers.manage') then raise exception 'غير مصرح'; end if;
  if p_commission_rate is not null and (p_commission_rate < 0 or p_commission_rate > 100) then raise exception 'نسبة العمولة غير صحيحة'; end if;
  update public.sellers set status = p_status, commission_rate = p_commission_rate where id = p_seller_id returning user_id into v_user;
  update public.seller_stores set is_active = (p_status = 'approved') where seller_id = p_seller_id;
  if v_user is not null then
    if p_status = 'approved' then
      insert into public.user_roles(user_id, role) values (v_user, 'seller') on conflict do nothing;
      perform public._notify(v_user, 'seller_status', 'تم اعتماد متجرك', 'يمكنك الآن إضافة منتجاتك', '/seller');
    else
      perform public._notify(v_user, 'seller_status', 'تحديث حالة متجرك', case p_status when 'suspended' then 'تم إيقاف المتجر مؤقتاً' when 'rejected' then 'لم يتم قبول الطلب' else 'الطلب قيد المراجعة' end, '/seller');
    end if;
  end if;
end $$;
