-- سوقنا: part-3c — شغّله بعد ما قبله مباشرة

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
