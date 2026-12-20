-- سوقنا: مخطط قاعدة البيانات — الجزء 2 من 5
-- شغّل الأجزاء بالترتيب في Supabase SQL Editor

create or replace function public.can_view_order(_order_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.orders o where o.id = _order_id and o.user_id = auth.uid())
      or public.has_permission(auth.uid(), 'orders.view')
      or exists (select 1 from public.order_items oi where oi.order_id = _order_id and oi.store_id in (select public.my_store_ids()))
$$;

-- ============ REVIEWS / CONTENT / SYSTEM ============
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  user_id uuid not null,
  rating integer not null check (rating between 1 and 5),
  title text,
  body text,
  author_name text,
  is_approved boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, user_id)
);
create index reviews_user_idx on public.reviews(user_id);
create index reviews_created_idx on public.reviews(created_at desc);
create table public.pages (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  body text,
  type text not null default 'page',
  is_published boolean not null default true,
  sort_order integer not null default 0,
  seo_title text,
  seo_description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.store_settings (
  key text primary key,
  value jsonb not null,
  is_public boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.newsletter_subscribers (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid,
  audience_permission text,
  type text not null,
  title text not null,
  body text,
  link text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);
create index notifications_audience_idx on public.notifications(audience_permission, created_at desc);
create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid,
  action text not null,
  entity text not null,
  entity_id text,
  details jsonb,
  created_at timestamptz not null default now()
);
create index audit_logs_created_idx on public.audit_logs(created_at desc);
create index audit_logs_entity_idx on public.audit_logs(entity, entity_id);

-- updated_at triggers
do $$
declare t text;
begin
  foreach t in array array['roles','permissions','profiles','addresses','sellers','seller_stores','categories','brands','products','product_images','product_attributes','product_attribute_values','product_variants','inventory','carts','cart_items','wishlists','coupons','discounts','banners','shipping_methods','orders','order_items','order_addresses','payments','shipments','reviews','pages','store_settings','newsletter_subscribers']
  loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', t || '_set_updated_at', t);
  end loop;
end $$;

-- ============ INTERNAL HELPERS ============
create or replace function public._notify(_user_id uuid, _type text, _title text, _body text, _link text) returns void
language sql security definer set search_path = public as $$
  insert into public.notifications(user_id, type, title, body, link) values (_user_id, _type, _title, _body, _link)
$$;
create or replace function public._notify_staff(_perm text, _type text, _title text, _body text, _link text) returns void
language sql security definer set search_path = public as $$
  insert into public.notifications(audience_permission, type, title, body, link) values (_perm, _type, _title, _body, _link)
$$;
create or replace function public._setting_numeric(_key text, _default numeric) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare v numeric;
begin
  select (value #>> '{}')::numeric into v from public.store_settings where key = _key;
  return coalesce(v, _default);
exception when others then return _default;
end $$;

-- ============ TRIGGERS: products / inventory / reviews / cart ============
create or replace function public.products_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if current_setting('app.internal', true) = '1' or auth.uid() is null or public.has_permission(auth.uid(), 'products.manage') then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.is_featured := false; new.is_seasonal := false;
    new.rating_avg := 0; new.rating_count := 0; new.sales_count := 0;
    if new.status = 'active' then new.status := 'pending_review'; end if;
  else
    new.store_id := old.store_id;
    new.is_featured := old.is_featured; new.is_seasonal := old.is_seasonal;
    new.rating_avg := old.rating_avg; new.rating_count := old.rating_count; new.sales_count := old.sales_count;
    if new.status = 'active' and old.status <> 'active' then new.status := 'pending_review'; end if;
  end if;
  return new;
end $$;
create trigger products_guard_trg before insert or update on public.products for each row execute function public.products_guard();

create or replace function public.products_after_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.inventory(product_id, variant_id, quantity) values (new.id, null, 0);
  return new;
end $$;
create trigger products_after_insert_trg after insert on public.products for each row execute function public.products_after_insert();

create or replace function public.variants_after_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.inventory(product_id, variant_id, quantity) values (new.product_id, new.id, 0);
  return new;
end $$;
create trigger variants_after_insert_trg after insert on public.product_variants for each row execute function public.variants_after_insert();

create or replace function public.inventory_after_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_old integer := 0; v_owner uuid; v_name text;
begin
  if tg_op = 'UPDATE' then v_old := old.quantity; end if;
  if tg_op = 'INSERT' and new.quantity = 0 then return new; end if;
  if new.quantity = v_old then return new; end if;
  insert into public.inventory_movements(inventory_id, product_id, variant_id, change, quantity_after, reason, created_by)
  values (new.id, new.product_id, new.variant_id, new.quantity - v_old, new.quantity,
          coalesce(nullif(current_setting('app.inv_reason', true), ''), 'manual_adjustment'), auth.uid());
  if new.quantity <= new.low_stock_threshold and v_old > new.low_stock_threshold then
    select p.name_ar, s.user_id into v_name, v_owner from public.products p
      join public.seller_stores st on st.id = p.store_id join public.sellers s on s.id = st.seller_id where p.id = new.product_id;
    perform public._notify_staff('inventory.manage', 'low_stock', 'مخزون منخفض', 'المنتج «' || v_name || '» وصل إلى ' || new.quantity || ' قطعة', '/admin/products/' || new.product_id);
    if v_owner is not null then
      perform public._notify(v_owner, 'low_stock', 'مخزون منخفض', 'المنتج «' || v_name || '» وصل إلى ' || new.quantity || ' قطعة', '/seller');
    end if;
  end if;
  return new;
end $$;
create trigger inventory_after_change_trg after insert or update on public.inventory for each row execute function public.inventory_after_change();

create or replace function public.cart_items_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_avail integer; v_status public.product_status;
begin
  select status into v_status from public.products where id = new.product_id;
  if v_status is distinct from 'active' then raise exception 'هذا المنتج غير متاح حالياً'; end if;
  if new.variant_id is null and exists (select 1 from public.product_variants where product_id = new.product_id and is_active) then
    raise exception 'يرجى اختيار أحد خيارات المنتج';
  end if;
  if new.variant_id is not null and not exists (select 1 from public.product_variants where id = new.variant_id and product_id = new.product_id and is_active) then
    raise exception 'الخيار المحدد غير متاح';
  end if;
  select quantity into v_avail from public.inventory where product_id = new.product_id and variant_id is not distinct from new.variant_id;
  if new.quantity > coalesce(v_avail, 0) then
    raise exception 'الكمية المطلوبة غير متوفرة. المتاح: %', coalesce(v_avail, 0);
  end if;
  return new;
end $$;
create trigger cart_items_check_trg before insert or update on public.cart_items for each row execute function public.cart_items_check();

create or replace function public.reviews_before_write() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null then
      if not exists (select 1 from public.order_items oi join public.orders o on o.id = oi.order_id
                     where o.user_id = new.user_id and oi.product_id = new.product_id and o.status = 'delivered') then
        raise exception 'يمكن تقييم المنتج بعد استلامه فقط';
      end if;
      new.is_approved := true;
    end if;
    select coalesce(nullif(full_name, ''), 'عميل') into new.author_name from public.profiles where user_id = new.user_id;
    new.author_name := coalesce(new.author_name, 'عميل');
  else
    new.product_id := old.product_id; new.user_id := old.user_id; new.author_name := old.author_name;
    if auth.uid() is not null and not public.has_permission(auth.uid(), 'reviews.manage') then new.is_approved := old.is_approved; end if;
  end if;
  return new;
end $$;
create trigger reviews_before_write_trg before insert or update on public.reviews for each row execute function public.reviews_before_write();

create or replace function public.reviews_refresh_rating() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_product uuid := coalesce(new.product_id, old.product_id); v_store uuid;
begin
  perform set_config('app.internal', '1', true);
  update public.products p set
    rating_avg = coalesce((select round(avg(rating)::numeric, 2) from public.reviews where product_id = v_product and is_approved), 0),
    rating_count = (select count(*) from public.reviews where product_id = v_product and is_approved)
  where p.id = v_product returning store_id into v_store;
  update public.seller_stores st set
    rating_avg = coalesce((select round(avg(r.rating)::numeric, 2) from public.reviews r join public.products p on p.id = r.product_id where p.store_id = v_store and r.is_approved), 0),
    rating_count = (select count(*) from public.reviews r join public.products p on p.id = r.product_id where p.store_id = v_store and r.is_approved)
  where st.id = v_store;
  perform set_config('app.internal', '', true);
  return null;
end $$;
create trigger reviews_refresh_rating_trg after insert or update or delete on public.reviews for each row execute function public.reviews_refresh_rating();

create or replace function public.audit_row() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_row jsonb;
begin
  if auth.uid() is null or not public.is_staff(auth.uid()) then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then v_row := to_jsonb(old); else v_row := to_jsonb(new); end if;
  insert into public.audit_logs(actor_id, action, entity, entity_id, details)
  values (auth.uid(), lower(tg_op), tg_table_name, coalesce(v_row->>'id', v_row->>'key'), v_row - 'description' - 'body');
  return coalesce(new, old);
end $$;
do $$
declare t text;
begin
  foreach t in array array['products','categories','brands','coupons','discounts','banners','pages','store_settings','user_roles','shipping_methods','sellers','role_permissions']
  loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end $$;

-- ============ CART FUNCTIONS ============
create or replace function public.add_to_cart(p_product_id uuid, p_variant_id uuid, p_quantity integer) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_cart uuid; v_item uuid;
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  if p_quantity is null or p_quantity < 1 then raise exception 'كمية غير صحيحة'; end if;
  insert into public.carts(user_id) values (v_uid) on conflict (user_id) do update set updated_at = now() returning id into v_cart;
  select id into v_item from public.cart_items where cart_id = v_cart and product_id = p_product_id and variant_id is not distinct from p_variant_id;
  if v_item is not null then
    update public.cart_items set quantity = quantity + p_quantity where id = v_item;
  else
    insert into public.cart_items(cart_id, product_id, variant_id, quantity) values (v_cart, p_product_id, p_variant_id, p_quantity) returning id into v_item;
  end if;
  return v_item;
end $$;

create or replace function public.toggle_wishlist(p_product_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_list uuid; v_deleted integer;
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  insert into public.wishlists(user_id) values (v_uid) on conflict (user_id) do update set updated_at = now() returning id into v_list;
  delete from public.wishlist_items where wishlist_id = v_list and product_id = p_product_id;
  get diagnostics v_deleted = row_count;
  if v_deleted > 0 then return false; end if;
  insert into public.wishlist_items(wishlist_id, product_id) values (v_list, p_product_id);
  return true;
end $$;

-- Single source of truth for cart totals (used by the cart page, checkout and place_order)
create or replace function public._cart_calc(_uid uuid, _shipping_method_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_cart public.carts%rowtype; v_subtotal numeric := 0; v_count integer := 0;
  v_coupon public.coupons%rowtype; v_discount numeric := 0; v_coupon_error text; v_coupon_id uuid;
  v_ship public.shipping_methods%rowtype; v_shipping numeric := 0; v_tax numeric := 0; v_rate numeric; v_used integer;
begin
  select * into v_cart from public.carts where user_id = _uid;
  if v_cart.id is not null then
    select coalesce(sum(ci.quantity * coalesce(v.price, p.price)), 0), coalesce(sum(ci.quantity), 0) into v_subtotal, v_count
    from public.cart_items ci join public.products p on p.id = ci.product_id
    left join public.product_variants v on v.id = ci.variant_id where ci.cart_id = v_cart.id;
  end if;
  if v_cart.coupon_code is not null and v_cart.coupon_code <> '' then
    select * into v_coupon from public.coupons where code = upper(v_cart.coupon_code);
    if v_coupon.id is null or not v_coupon.is_active then v_coupon_error := 'الكوبون غير صالح';
    elsif v_coupon.starts_at is not null and v_coupon.starts_at > now() then v_coupon_error := 'الكوبون لم يبدأ بعد';
    elsif v_coupon.ends_at is not null and v_coupon.ends_at <= now() then v_coupon_error := 'انتهت صلاحية الكوبون';
    elsif v_subtotal < v_coupon.min_order_total then v_coupon_error := 'الحد الأدنى للطلب لاستخدام الكوبون هو ' || v_coupon.min_order_total;
    elsif v_coupon.usage_limit is not null and v_coupon.used_count >= v_coupon.usage_limit then v_coupon_error := 'تم استنفاد هذا الكوبون';
    else
      if v_coupon.per_user_limit is not null then
        select count(*) into v_used from public.coupon_usages where coupon_id = v_coupon.id and user_id = _uid;
        if v_used >= v_coupon.per_user_limit then v_coupon_error := 'لقد استخدمت هذا الكوبون من قبل'; end if;
      end if;
      if v_coupon_error is null then
        if v_coupon.type = 'percent' then v_discount := round(v_subtotal * least(v_coupon.value, 100) / 100, 2); else v_discount := v_coupon.value; end if;
        if v_coupon.max_discount is not null then v_discount := least(v_discount, v_coupon.max_discount); end if;
        v_discount := least(v_discount, v_subtotal);
        v_coupon_id := v_coupon.id;
      end if;
    end if;
  end if;
  if _shipping_method_id is not null then
    select * into v_ship from public.shipping_methods where id = _shipping_method_id and is_active;
    if v_ship.id is not null then
      v_shipping := v_ship.base_fee;
      if v_ship.free_threshold is not null and (v_subtotal - v_discount) >= v_ship.free_threshold then v_shipping := 0; end if;
    end if;
  end if;
  v_rate := public._setting_numeric('tax_rate', 0);
  v_tax := round((v_subtotal - v_discount) * v_rate / 100, 2);
  return jsonb_build_object(
    'item_count', v_count, 'subtotal', v_subtotal, 'discount', v_discount, 'shipping', v_shipping, 'tax', v_tax,
    'total', v_subtotal - v_discount + v_shipping + v_tax,
    'coupon_code', v_cart.coupon_code, 'coupon_id', v_coupon_id, 'coupon_error', v_coupon_error,
    'shipping_method_id', v_ship.id, 'shipping_method_name', v_ship.name_ar);
end $$;

create or replace function public.cart_summary(p_shipping_method_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  return public._cart_calc(auth.uid(), p_shipping_method_id);
end $$;

create or replace function public.set_cart_coupon(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولاً'; end if;
  insert into public.carts(user_id, coupon_code) values (v_uid, nullif(upper(trim(coalesce(p_code, ''))), ''))
  on conflict (user_id) do update set coupon_code = excluded.coupon_code;
  return public._cart_calc(v_uid, null);
end $$;
