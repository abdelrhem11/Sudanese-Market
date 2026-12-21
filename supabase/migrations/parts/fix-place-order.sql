-- سوقنا: إصلاح تأكيد الطلب (FOR UPDATE على جانب قابل للخلو في outer join)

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

  -- lock stock rows first (FOR UPDATE cannot be used on the nullable side of an outer join)
  perform i.id from public.inventory i
  where exists (select 1 from public.cart_items ci where ci.cart_id = v_cart
    and i.product_id = ci.product_id and i.variant_id is not distinct from ci.variant_id)
  order by i.id for update;
  -- validate availability
  for v_item in
    select ci.quantity, p.name_ar, p.status, i.id as inv_id, i.quantity as stock
    from public.cart_items ci join public.products p on p.id = ci.product_id
    left join public.inventory i on i.product_id = ci.product_id and i.variant_id is not distinct from ci.variant_id
    where ci.cart_id = v_cart order by i.id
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
