-- سوقنا: part-3b — شغّله بعد ما قبله مباشرة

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
