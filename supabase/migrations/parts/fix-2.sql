-- سوقنا: إصلاح 2 من 3 — دوال الطلبات والدفع والتجار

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
