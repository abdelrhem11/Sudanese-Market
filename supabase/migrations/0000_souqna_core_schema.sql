
-- ============ ENUMS ============
create type public.app_role as enum ('super_admin','admin','store_manager','product_manager','order_manager','customer_support','accountant','seller','customer');
create type public.order_status as enum ('pending','awaiting_payment','paid','processing','shipped','delivered','cancelled','refunded');
create type public.payment_status as enum ('pending','awaiting_review','paid','rejected','refunded');
create type public.payment_method as enum ('cod','bank_transfer');
create type public.seller_status as enum ('pending','approved','suspended','rejected');
create type public.product_status as enum ('draft','pending_review','active','archived');
create type public.discount_type as enum ('percent','fixed');
create type public.payout_status as enum ('held','released','refunded');

create or replace function public.set_updated_at() returns trigger language plpgsql set search_path = public as $$
begin new.updated_at = now(); return new; end $$;

-- ============ RBAC ============
create table public.roles (
  id uuid primary key default gen_random_uuid(),
  key public.app_role not null unique,
  name_ar text not null,
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.permissions (
  id uuid primary key default gen_random_uuid(),
  key text not null unique,
  name_ar text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.role_permissions (
  id uuid primary key default gen_random_uuid(),
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (role_id, permission_id)
);
create index role_permissions_permission_idx on public.role_permissions(permission_id);
create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

create or replace function public.has_role(_user_id uuid, _role public.app_role) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role = _role)
$$;
create or replace function public.has_permission(_user_id uuid, _perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.user_roles ur
    join public.roles r on r.key = ur.role
    join public.role_permissions rp on rp.role_id = r.id
    join public.permissions p on p.id = rp.permission_id
    where ur.user_id = _user_id and p.key = _perm)
$$;
create or replace function public.is_staff(_user_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role not in ('customer','seller'))
$$;
create or replace function public.my_permissions() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct p.key), '{}') from public.user_roles ur
  join public.roles r on r.key = ur.role
  join public.role_permissions rp on rp.role_id = r.id
  join public.permissions p on p.id = rp.permission_id
  where ur.user_id = auth.uid()
$$;

-- ============ PROFILES / ADDRESSES ============
create table public.profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique,
  full_name text,
  email text,
  phone text,
  avatar_url text,
  locale text not null default 'ar',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  label text,
  recipient_name text not null,
  phone text not null,
  state text not null,
  city text not null,
  area text,
  street text,
  notes text,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index addresses_user_idx on public.addresses(user_id);

-- ============ SELLERS ============
create table public.sellers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique,
  legal_name text not null,
  phone text,
  email text,
  bank_account_info text,
  status public.seller_status not null default 'pending',
  commission_rate numeric(5,2) check (commission_rate is null or (commission_rate >= 0 and commission_rate <= 100)),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.seller_stores (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null unique references public.sellers(id) on delete cascade,
  slug text not null unique,
  name text not null,
  description text,
  logo_url text,
  banner_url text,
  city text,
  is_active boolean not null default false,
  rating_avg numeric(3,2) not null default 0,
  rating_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create or replace function public.my_store_ids() returns setof uuid
language sql stable security definer set search_path = public as $$
  select st.id from public.seller_stores st join public.sellers s on s.id = st.seller_id where s.user_id = auth.uid()
$$;

-- ============ CATALOG ============
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete set null,
  slug text not null unique,
  name_ar text not null,
  name_en text,
  description text,
  image_url text,
  icon text,
  is_featured boolean not null default false,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  seo_title text,
  seo_description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index categories_parent_idx on public.categories(parent_id);
create table public.brands (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name_ar text not null,
  name_en text,
  logo_url text,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.seller_stores(id) on delete restrict,
  category_id uuid references public.categories(id) on delete set null,
  brand_id uuid references public.brands(id) on delete set null,
  slug text not null unique,
  name_ar text not null,
  name_en text,
  short_description text,
  description text,
  price numeric(14,2) not null check (price >= 0),
  compare_at_price numeric(14,2) check (compare_at_price is null or compare_at_price >= 0),
  sku text,
  barcode text,
  unit text,
  weight_kg numeric(10,3),
  length_cm numeric(10,2),
  width_cm numeric(10,2),
  height_cm numeric(10,2),
  status public.product_status not null default 'draft',
  is_featured boolean not null default false,
  is_seasonal boolean not null default false,
  rating_avg numeric(3,2) not null default 0,
  rating_count integer not null default 0,
  sales_count integer not null default 0,
  seo_title text,
  seo_description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index products_store_idx on public.products(store_id);
create index products_category_idx on public.products(category_id);
create index products_brand_idx on public.products(brand_id);
create index products_status_created_idx on public.products(status, created_at desc);
create index products_status_sales_idx on public.products(status, sales_count desc);
create index products_price_idx on public.products(price);
create unique index products_sku_idx on public.products(sku) where sku is not null and sku <> '';

create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  url text not null,
  alt text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index product_images_product_idx on public.product_images(product_id, sort_order);
create table public.product_attributes (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  name text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index product_attributes_product_idx on public.product_attributes(product_id);
create table public.product_attribute_values (
  id uuid primary key default gen_random_uuid(),
  attribute_id uuid not null references public.product_attributes(id) on delete cascade,
  value text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index product_attribute_values_attr_idx on public.product_attribute_values(attribute_id);
create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  title text not null,
  options jsonb not null default '{}'::jsonb,
  sku text,
  barcode text,
  price numeric(14,2) check (price is null or price >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index product_variants_product_idx on public.product_variants(product_id);
create table public.inventory (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete cascade,
  quantity integer not null default 0 check (quantity >= 0),
  low_stock_threshold integer not null default 5 check (low_stock_threshold >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index inventory_unique_idx on public.inventory(product_id, coalesce(variant_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index inventory_variant_idx on public.inventory(variant_id);
create table public.inventory_movements (
  id uuid primary key default gen_random_uuid(),
  inventory_id uuid not null references public.inventory(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid,
  change integer not null,
  quantity_after integer not null,
  reason text not null default 'manual_adjustment',
  created_by uuid,
  created_at timestamptz not null default now()
);
create index inventory_movements_product_idx on public.inventory_movements(product_id, created_at desc);
create index inventory_movements_inventory_idx on public.inventory_movements(inventory_id);

create or replace function public.can_manage_product(_product_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.has_permission(auth.uid(), 'products.manage')
      or exists (select 1 from public.products p where p.id = _product_id and p.store_id in (select public.my_store_ids()))
$$;

-- ============ CART / WISHLIST ============
create table public.carts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique,
  coupon_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid not null references public.carts(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete cascade,
  quantity integer not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index cart_items_unique_idx on public.cart_items(cart_id, product_id, coalesce(variant_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index cart_items_product_idx on public.cart_items(product_id);
create index cart_items_variant_idx on public.cart_items(variant_id);
create table public.wishlists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.wishlist_items (
  id uuid primary key default gen_random_uuid(),
  wishlist_id uuid not null references public.wishlists(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (wishlist_id, product_id)
);
create index wishlist_items_product_idx on public.wishlist_items(product_id);

-- ============ MARKETING ============
create table public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  description text,
  type public.discount_type not null default 'percent',
  value numeric(14,2) not null check (value > 0),
  min_order_total numeric(14,2) not null default 0,
  max_discount numeric(14,2),
  usage_limit integer,
  per_user_limit integer,
  used_count integer not null default 0,
  starts_at timestamptz,
  ends_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.discounts (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type public.discount_type not null default 'percent',
  value numeric(14,2) not null check (value > 0),
  product_id uuid references public.products(id) on delete cascade,
  category_id uuid references public.categories(id) on delete cascade,
  starts_at timestamptz,
  ends_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index discounts_product_idx on public.discounts(product_id);
create index discounts_category_idx on public.discounts(category_id);
create table public.banners (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subtitle text,
  image_url text,
  link_url text,
  placement text not null default 'hero',
  sort_order integer not null default 0,
  is_active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.shipping_methods (
  id uuid primary key default gen_random_uuid(),
  name_ar text not null,
  description text,
  base_fee numeric(14,2) not null default 0 check (base_fee >= 0),
  free_threshold numeric(14,2),
  estimated_days text,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============ ORDERS ============
create sequence public.order_number_seq start 1000;
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  user_id uuid not null,
  status public.order_status not null default 'pending',
  payment_method public.payment_method not null,
  payment_status public.payment_status not null default 'pending',
  shipping_method_id uuid references public.shipping_methods(id) on delete set null,
  shipping_method_name text,
  subtotal numeric(14,2) not null,
  discount_total numeric(14,2) not null default 0,
  shipping_total numeric(14,2) not null default 0,
  tax_total numeric(14,2) not null default 0,
  grand_total numeric(14,2) not null,
  currency text not null default 'SDG',
  coupon_id uuid references public.coupons(id) on delete set null,
  coupon_code text,
  customer_name text not null,
  customer_email text,
  customer_phone text not null,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index orders_user_idx on public.orders(user_id, created_at desc);
create index orders_status_idx on public.orders(status, created_at desc);
create index orders_created_idx on public.orders(created_at desc);
create index orders_shipping_method_idx on public.orders(shipping_method_id);
create index orders_coupon_idx on public.orders(coupon_id);
create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  variant_id uuid references public.product_variants(id) on delete set null,
  store_id uuid references public.seller_stores(id) on delete set null,
  product_name text not null,
  variant_title text,
  sku text,
  image_url text,
  unit_price numeric(14,2) not null,
  quantity integer not null check (quantity > 0),
  line_total numeric(14,2) not null,
  commission_rate numeric(5,2) not null default 0,
  commission_amount numeric(14,2) not null default 0,
  seller_net numeric(14,2) not null default 0,
  payout_status public.payout_status not null default 'held',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index order_items_order_idx on public.order_items(order_id);
create index order_items_product_idx on public.order_items(product_id);
create index order_items_variant_idx on public.order_items(variant_id);
create index order_items_store_idx on public.order_items(store_id, created_at desc);
create table public.order_addresses (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  recipient_name text not null,
  phone text not null,
  state text not null,
  city text not null,
  area text,
  street text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  status public.order_status not null,
  note text,
  changed_by uuid,
  created_at timestamptz not null default now()
);
create index order_status_history_order_idx on public.order_status_history(order_id, created_at);
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  method public.payment_method not null,
  status public.payment_status not null default 'pending',
  amount numeric(14,2) not null,
  currency text not null default 'SDG',
  proof_path text,
  reference text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index payments_status_idx on public.payments(status, created_at desc);
create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  type text not null,
  amount numeric(14,2),
  provider text,
  provider_reference text,
  raw jsonb,
  created_by uuid,
  created_at timestamptz not null default now()
);
create index payment_transactions_payment_idx on public.payment_transactions(payment_id, created_at);
create table public.shipments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  shipping_method_id uuid references public.shipping_methods(id) on delete set null,
  carrier text,
  tracking_number text,
  status text not null default 'shipped',
  shipped_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index shipments_order_idx on public.shipments(order_id);
create index shipments_method_idx on public.shipments(shipping_method_id);
create table public.shipment_tracking (
  id uuid primary key default gen_random_uuid(),
  shipment_id uuid not null references public.shipments(id) on delete cascade,
  status text not null,
  location text,
  note text,
  created_at timestamptz not null default now()
);
create index shipment_tracking_shipment_idx on public.shipment_tracking(shipment_id, created_at);
create table public.coupon_usages (
  id uuid primary key default gen_random_uuid(),
  coupon_id uuid not null references public.coupons(id) on delete cascade,
  user_id uuid not null,
  order_id uuid references public.orders(id) on delete set null,
  discount_amount numeric(14,2) not null default 0,
  created_at timestamptz not null default now()
);
create index coupon_usages_coupon_idx on public.coupon_usages(coupon_id, user_id);
create index coupon_usages_user_idx on public.coupon_usages(user_id);
create index coupon_usages_order_idx on public.coupon_usages(order_id);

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

-- ============ DASHBOARD ============
create or replace function public.admin_dashboard_stats(p_days integer default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_from timestamptz := now() - make_interval(days => greatest(least(coalesce(p_days, 30), 365), 1)); v jsonb;
begin
  if auth.uid() is null or not public.has_permission(auth.uid(), 'dashboard.view') then raise exception 'غير مصرح'; end if;
  select jsonb_build_object(
    'sales', coalesce((select sum(grand_total) from public.orders where created_at >= v_from and status not in ('cancelled', 'refunded')), 0),
    'paid_revenue', coalesce((select sum(grand_total) from public.orders where created_at >= v_from and payment_status = 'paid' and status <> 'refunded'), 0),
    'commission', coalesce((select sum(oi.commission_amount) from public.order_items oi join public.orders o on o.id = oi.order_id where o.created_at >= v_from and o.status not in ('cancelled', 'refunded')), 0),
    'refunds', coalesce((select sum(grand_total) from public.orders where created_at >= v_from and status = 'refunded'), 0),
    'discounts', coalesce((select sum(discount_total) from public.orders where created_at >= v_from and status not in ('cancelled', 'refunded')), 0),
    'orders', (select count(*) from public.orders where created_at >= v_from),
    'avg_order', coalesce((select round(avg(grand_total), 2) from public.orders where created_at >= v_from and status not in ('cancelled', 'refunded')), 0),
    'customers', (select count(*) from public.profiles),
    'products', (select count(*) from public.products),
    'active_products', (select count(*) from public.products where status = 'active'),
    'pending_products', (select count(*) from public.products where status = 'pending_review'),
    'sellers', (select count(*) from public.sellers where user_id is not null),
    'pending_sellers', (select count(*) from public.sellers where status = 'pending'),
    'pending_payments', (select count(*) from public.payments where status = 'awaiting_review'),
    'low_stock', (select count(*) from public.inventory where quantity <= low_stock_threshold),
    'by_status', coalesce((select jsonb_object_agg(status, c) from (select status, count(*) c from public.orders where created_at >= v_from group by status) s), '{}'::jsonb),
    'daily', coalesce((select jsonb_agg(jsonb_build_object('day', d, 'sales', sales, 'orders', orders) order by d) from (
        select to_char(g.d, 'YYYY-MM-DD') d,
          coalesce(sum(o.grand_total) filter (where o.status not in ('cancelled', 'refunded')), 0) sales, count(o.id) orders
        from generate_series(date_trunc('day', v_from), date_trunc('day', now()), interval '1 day') g(d)
        left join public.orders o on date_trunc('day', o.created_at) = g.d group by g.d) x), '[]'::jsonb),
    'top_products', coalesce((select jsonb_agg(t) from (
        select oi.product_name as name, sum(oi.quantity) as quantity, sum(oi.line_total) as total
        from public.order_items oi join public.orders o on o.id = oi.order_id
        where o.created_at >= v_from and o.status not in ('cancelled', 'refunded')
        group by oi.product_name order by sum(oi.quantity) desc limit 8) t), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ============ FUNCTION PRIVILEGES ============
revoke execute on all functions in schema public from public, anon;
revoke execute on function public._notify(uuid, text, text, text, text), public._notify_staff(text, text, text, text, text), public._setting_numeric(text, numeric),
  public._cart_calc(uuid, uuid), public._apply_order_status(uuid, public.order_status, text, uuid, text, text) from authenticated;
grant execute on function public.has_role(uuid, public.app_role), public.has_permission(uuid, text), public.is_staff(uuid), public.my_permissions(), public.my_store_ids(),
  public.can_manage_product(uuid), public.can_view_order(uuid), public.add_to_cart(uuid, uuid, integer), public.toggle_wishlist(uuid), public.cart_summary(uuid),
  public.set_cart_coupon(text), public.place_order(text, text, text, jsonb, uuid, public.payment_method, text),
  public.admin_update_order_status(uuid, public.order_status, text, text, text), public.cancel_my_order(uuid), public.confirm_order_received(uuid),
  public.submit_payment_proof(uuid, text, text), public.review_payment(uuid, boolean, text), public.apply_as_seller(text, text, text, text, text, text),
  public.admin_set_seller(uuid, public.seller_status, numeric), public.admin_dashboard_stats(integer) to authenticated;
grant execute on all functions in schema public to service_role;

-- ============ GRANTS ============
grant all on all tables in schema public to service_role;
grant usage, select on sequence public.order_number_seq to service_role;
grant select on public.categories, public.brands, public.products, public.product_images, public.product_variants, public.product_attributes,
  public.product_attribute_values, public.inventory, public.seller_stores, public.shipping_methods, public.banners, public.reviews, public.pages,
  public.store_settings, public.discounts to anon;
grant insert on public.newsletter_subscribers to anon;

grant select on public.roles, public.permissions, public.inventory_movements, public.carts, public.wishlists, public.orders, public.order_items, public.order_addresses,
  public.order_status_history, public.payments, public.payment_transactions, public.shipments, public.shipment_tracking, public.coupon_usages, public.audit_logs,
  public.sellers, public.seller_stores to authenticated;
grant select, insert, delete on public.role_permissions, public.user_roles to authenticated;
grant select, insert, update on public.profiles, public.store_settings to authenticated;
grant update (legal_name, phone, email, bank_account_info) on public.sellers to authenticated;
grant update (name, description, logo_url, banner_url, city) on public.seller_stores to authenticated;
grant select, insert, update, delete on public.addresses, public.categories, public.brands, public.products, public.product_images, public.product_attributes,
  public.product_attribute_values, public.product_variants, public.inventory, public.coupons, public.discounts, public.banners, public.shipping_methods,
  public.reviews, public.pages, public.newsletter_subscribers to authenticated;
grant select, delete on public.cart_items, public.wishlist_items to authenticated;
grant update (quantity) on public.cart_items to authenticated;
grant select on public.notifications to authenticated;
grant update (is_read) on public.notifications to authenticated;

-- ============ RLS ============
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- RBAC tables
create policy "roles read" on public.roles for select to authenticated using (true);
create policy "permissions read" on public.permissions for select to authenticated using (true);
create policy "role_permissions read" on public.role_permissions for select to authenticated using (true);
create policy "role_permissions insert" on public.role_permissions for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'roles.manage')));
create policy "role_permissions delete" on public.role_permissions for delete to authenticated using ((select public.has_permission((select auth.uid()), 'roles.manage')));
create policy "user_roles read" on public.user_roles for select to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'roles.manage')) or (select public.has_permission((select auth.uid()), 'customers.view')));
create policy "user_roles insert" on public.user_roles for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'roles.manage')));
create policy "user_roles delete" on public.user_roles for delete to authenticated using ((select public.has_permission((select auth.uid()), 'roles.manage')) and not (user_id = (select auth.uid()) and role = 'super_admin'));

-- profiles / addresses
create policy "profiles read" on public.profiles for select to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'customers.view')));
create policy "profiles insert" on public.profiles for insert to authenticated with check (user_id = (select auth.uid()));
create policy "profiles update" on public.profiles for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "addresses read" on public.addresses for select to authenticated using (user_id = (select auth.uid()));
create policy "addresses insert" on public.addresses for insert to authenticated with check (user_id = (select auth.uid()));
create policy "addresses update" on public.addresses for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "addresses delete" on public.addresses for delete to authenticated using (user_id = (select auth.uid()));

-- sellers / stores
create policy "sellers read" on public.sellers for select to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'sellers.manage')));
create policy "sellers update" on public.sellers for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "stores public read" on public.seller_stores for select to anon using (is_active);
create policy "stores read" on public.seller_stores for select to authenticated using (is_active or id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'sellers.manage')) or (select public.has_permission((select auth.uid()), 'products.manage')));
create policy "stores update" on public.seller_stores for update to authenticated using (id in (select public.my_store_ids())) with check (id in (select public.my_store_ids()));

-- catalog
create policy "categories public read" on public.categories for select to anon using (is_active);
create policy "categories read" on public.categories for select to authenticated using (is_active or (select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "categories insert" on public.categories for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "categories update" on public.categories for update to authenticated using ((select public.has_permission((select auth.uid()), 'catalog.manage'))) with check ((select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "categories delete" on public.categories for delete to authenticated using ((select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "brands public read" on public.brands for select to anon using (is_active);
create policy "brands read" on public.brands for select to authenticated using (is_active or (select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "brands insert" on public.brands for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "brands update" on public.brands for update to authenticated using ((select public.has_permission((select auth.uid()), 'catalog.manage'))) with check ((select public.has_permission((select auth.uid()), 'catalog.manage')));
create policy "brands delete" on public.brands for delete to authenticated using ((select public.has_permission((select auth.uid()), 'catalog.manage')));

create policy "products public read" on public.products for select to anon using (status = 'active');
create policy "products read" on public.products for select to authenticated using (status = 'active' or store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'products.manage')));
create policy "products insert" on public.products for insert to authenticated with check (store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'products.manage')));
create policy "products update" on public.products for update to authenticated using (store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'products.manage'))) with check (store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'products.manage')));
create policy "products delete" on public.products for delete to authenticated using (store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'products.manage')));

create policy "product_images public read" on public.product_images for select to anon using (true);
create policy "product_images read" on public.product_images for select to authenticated using (true);
create policy "product_images insert" on public.product_images for insert to authenticated with check (public.can_manage_product(product_id));
create policy "product_images update" on public.product_images for update to authenticated using (public.can_manage_product(product_id)) with check (public.can_manage_product(product_id));
create policy "product_images delete" on public.product_images for delete to authenticated using (public.can_manage_product(product_id));
create policy "product_attributes public read" on public.product_attributes for select to anon using (true);
create policy "product_attributes read" on public.product_attributes for select to authenticated using (true);
create policy "product_attributes insert" on public.product_attributes for insert to authenticated with check (public.can_manage_product(product_id));
create policy "product_attributes update" on public.product_attributes for update to authenticated using (public.can_manage_product(product_id)) with check (public.can_manage_product(product_id));
create policy "product_attributes delete" on public.product_attributes for delete to authenticated using (public.can_manage_product(product_id));
create policy "attr_values public read" on public.product_attribute_values for select to anon using (true);
create policy "attr_values read" on public.product_attribute_values for select to authenticated using (true);
create policy "attr_values insert" on public.product_attribute_values for insert to authenticated with check (exists (select 1 from public.product_attributes a where a.id = attribute_id and public.can_manage_product(a.product_id)));
create policy "attr_values update" on public.product_attribute_values for update to authenticated using (exists (select 1 from public.product_attributes a where a.id = attribute_id and public.can_manage_product(a.product_id))) with check (exists (select 1 from public.product_attributes a where a.id = attribute_id and public.can_manage_product(a.product_id)));
create policy "attr_values delete" on public.product_attribute_values for delete to authenticated using (exists (select 1 from public.product_attributes a where a.id = attribute_id and public.can_manage_product(a.product_id)));
create policy "variants public read" on public.product_variants for select to anon using (true);
create policy "variants read" on public.product_variants for select to authenticated using (true);
create policy "variants insert" on public.product_variants for insert to authenticated with check (public.can_manage_product(product_id));
create policy "variants update" on public.product_variants for update to authenticated using (public.can_manage_product(product_id)) with check (public.can_manage_product(product_id));
create policy "variants delete" on public.product_variants for delete to authenticated using (public.can_manage_product(product_id));
create policy "inventory public read" on public.inventory for select to anon using (true);
create policy "inventory read" on public.inventory for select to authenticated using (true);
create policy "inventory insert" on public.inventory for insert to authenticated with check (public.can_manage_product(product_id) or (select public.has_permission((select auth.uid()), 'inventory.manage')));
create policy "inventory update" on public.inventory for update to authenticated using (public.can_manage_product(product_id) or (select public.has_permission((select auth.uid()), 'inventory.manage'))) with check (public.can_manage_product(product_id) or (select public.has_permission((select auth.uid()), 'inventory.manage')));
create policy "inventory delete" on public.inventory for delete to authenticated using (public.can_manage_product(product_id) or (select public.has_permission((select auth.uid()), 'inventory.manage')));
create policy "inventory_movements read" on public.inventory_movements for select to authenticated using (public.can_manage_product(product_id) or (select public.has_permission((select auth.uid()), 'inventory.manage')));

-- cart / wishlist
create policy "carts read" on public.carts for select to authenticated using (user_id = (select auth.uid()));
create policy "cart_items read" on public.cart_items for select to authenticated using (cart_id in (select id from public.carts where user_id = (select auth.uid())));
create policy "cart_items update" on public.cart_items for update to authenticated using (cart_id in (select id from public.carts where user_id = (select auth.uid()))) with check (cart_id in (select id from public.carts where user_id = (select auth.uid())));
create policy "cart_items delete" on public.cart_items for delete to authenticated using (cart_id in (select id from public.carts where user_id = (select auth.uid())));
create policy "wishlists read" on public.wishlists for select to authenticated using (user_id = (select auth.uid()));
create policy "wishlist_items read" on public.wishlist_items for select to authenticated using (wishlist_id in (select id from public.wishlists where user_id = (select auth.uid())));
create policy "wishlist_items delete" on public.wishlist_items for delete to authenticated using (wishlist_id in (select id from public.wishlists where user_id = (select auth.uid())));

-- orders (read only for clients; all writes go through server functions)
create policy "orders read" on public.orders for select to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'orders.view')) or public.can_view_order(id));
create policy "order_items read" on public.order_items for select to authenticated using (store_id in (select public.my_store_ids()) or (select public.has_permission((select auth.uid()), 'orders.view')) or order_id in (select id from public.orders where user_id = (select auth.uid())));
create policy "order_addresses read" on public.order_addresses for select to authenticated using (public.can_view_order(order_id));
create policy "order_status_history read" on public.order_status_history for select to authenticated using (public.can_view_order(order_id));
create policy "payments read" on public.payments for select to authenticated using ((select public.has_permission((select auth.uid()), 'orders.view')) or (select public.has_permission((select auth.uid()), 'payments.manage')) or order_id in (select id from public.orders where user_id = (select auth.uid())));
create policy "payment_transactions read" on public.payment_transactions for select to authenticated using ((select public.has_permission((select auth.uid()), 'payments.manage')));
create policy "shipments read" on public.shipments for select to authenticated using (public.can_view_order(order_id));
create policy "shipment_tracking read" on public.shipment_tracking for select to authenticated using (exists (select 1 from public.shipments s where s.id = shipment_id and public.can_view_order(s.order_id)));

-- marketing
create policy "coupons read" on public.coupons for select to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "coupons insert" on public.coupons for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "coupons update" on public.coupons for update to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage'))) with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "coupons delete" on public.coupons for delete to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "coupon_usages read" on public.coupon_usages for select to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'marketing.manage')) or (select public.has_permission((select auth.uid()), 'reports.view')));
create policy "discounts public read" on public.discounts for select to anon using (is_active);
create policy "discounts read" on public.discounts for select to authenticated using (is_active or (select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "discounts insert" on public.discounts for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "discounts update" on public.discounts for update to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage'))) with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "discounts delete" on public.discounts for delete to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "banners public read" on public.banners for select to anon using (is_active);
create policy "banners read" on public.banners for select to authenticated using (is_active or (select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "banners insert" on public.banners for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "banners update" on public.banners for update to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage'))) with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "banners delete" on public.banners for delete to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "shipping public read" on public.shipping_methods for select to anon using (is_active);
create policy "shipping read" on public.shipping_methods for select to authenticated using (is_active or (select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "shipping insert" on public.shipping_methods for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "shipping update" on public.shipping_methods for update to authenticated using ((select public.has_permission((select auth.uid()), 'settings.manage'))) with check ((select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "shipping delete" on public.shipping_methods for delete to authenticated using ((select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "newsletter subscribe" on public.newsletter_subscribers for insert to anon, authenticated with check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' and length(email) <= 255 and is_active);
create policy "newsletter read" on public.newsletter_subscribers for select to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "newsletter update" on public.newsletter_subscribers for update to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage'))) with check ((select public.has_permission((select auth.uid()), 'marketing.manage')));
create policy "newsletter delete" on public.newsletter_subscribers for delete to authenticated using ((select public.has_permission((select auth.uid()), 'marketing.manage')));

-- reviews / content / system
create policy "reviews public read" on public.reviews for select to anon using (is_approved);
create policy "reviews read" on public.reviews for select to authenticated using (is_approved or user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'reviews.manage')));
create policy "reviews insert" on public.reviews for insert to authenticated with check (user_id = (select auth.uid()));
create policy "reviews update" on public.reviews for update to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'reviews.manage'))) with check (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'reviews.manage')));
create policy "reviews delete" on public.reviews for delete to authenticated using (user_id = (select auth.uid()) or (select public.has_permission((select auth.uid()), 'reviews.manage')));
create policy "pages public read" on public.pages for select to anon using (is_published);
create policy "pages read" on public.pages for select to authenticated using (is_published or (select public.has_permission((select auth.uid()), 'content.manage')));
create policy "pages insert" on public.pages for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'content.manage')));
create policy "pages update" on public.pages for update to authenticated using ((select public.has_permission((select auth.uid()), 'content.manage'))) with check ((select public.has_permission((select auth.uid()), 'content.manage')));
create policy "pages delete" on public.pages for delete to authenticated using ((select public.has_permission((select auth.uid()), 'content.manage')));
create policy "settings public read" on public.store_settings for select to anon using (is_public);
create policy "settings read" on public.store_settings for select to authenticated using (is_public or (select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "settings insert" on public.store_settings for insert to authenticated with check ((select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "settings update" on public.store_settings for update to authenticated using ((select public.has_permission((select auth.uid()), 'settings.manage'))) with check ((select public.has_permission((select auth.uid()), 'settings.manage')));
create policy "notifications read" on public.notifications for select to authenticated using (user_id = (select auth.uid()) or (audience_permission is not null and public.has_permission((select auth.uid()), audience_permission)));
create policy "notifications update" on public.notifications for update to authenticated using (user_id = (select auth.uid()) or (audience_permission is not null and public.has_permission((select auth.uid()), audience_permission))) with check (true);
create policy "audit read" on public.audit_logs for select to authenticated using ((select public.has_permission((select auth.uid()), 'audit.view')));

-- ============ SEED: system data only ============
insert into public.roles(key, name_ar) values
 ('super_admin','المدير العام'),('admin','مدير'),('store_manager','مدير المتجر'),('product_manager','مدير المنتجات'),
 ('order_manager','مدير الطلبات'),('customer_support','خدمة العملاء'),('accountant','المحاسب'),('seller','تاجر'),('customer','عميل');
insert into public.permissions(key, name_ar) values
 ('dashboard.view','دخول لوحة الإدارة'),('products.manage','إدارة المنتجات'),('catalog.manage','إدارة التصنيفات والعلامات'),
 ('inventory.manage','إدارة المخزون'),('orders.view','عرض الطلبات'),('orders.manage','إدارة الطلبات والشحن'),
 ('payments.manage','مراجعة المدفوعات'),('customers.view','عرض العملاء'),('sellers.manage','إدارة التجار'),
 ('marketing.manage','الكوبونات والبانرات والنشرة'),('content.manage','الصفحات والسياسات'),('settings.manage','إعدادات المتجر'),
 ('reports.view','التقارير'),('reviews.manage','إدارة التقييمات'),('roles.manage','إدارة الأدوار والصلاحيات'),('audit.view','سجل التدقيق');
insert into public.role_permissions(role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on
  (r.key = 'super_admin')
  or (r.key = 'admin' and p.key <> 'roles.manage')
  or (r.key = 'store_manager' and p.key in ('dashboard.view','products.manage','catalog.manage','inventory.manage','orders.view','orders.manage','customers.view','sellers.manage','marketing.manage','content.manage','reports.view','reviews.manage'))
  or (r.key = 'product_manager' and p.key in ('dashboard.view','products.manage','catalog.manage','inventory.manage','reviews.manage'))
  or (r.key = 'order_manager' and p.key in ('dashboard.view','orders.view','orders.manage','customers.view'))
  or (r.key = 'customer_support' and p.key in ('dashboard.view','orders.view','customers.view','reviews.manage'))
  or (r.key = 'accountant' and p.key in ('dashboard.view','orders.view','payments.manage','reports.view'));

-- منح أول مدير عام: سجّل حسابك في التطبيق أولاً، ثم انسخ معرّف المستخدم (UUID) من
-- Supabase Dashboard → Authentication → Users، وأزل التعليق عن السطر التالي واستبدل المعرّف:
-- insert into public.user_roles(user_id, role) values ('PUT-YOUR-USER-UUID-HERE', 'super_admin');

insert into public.categories(id, slug, name_ar, name_en, icon, is_featured, sort_order) values
 ('10000000-0000-0000-0000-000000000001','sudanese-crops','المحاصيل السودانية','Sudanese Crops','Wheat',true,1);
insert into public.categories(parent_id, slug, name_ar, name_en, icon, is_featured, sort_order) values
 ('10000000-0000-0000-0000-000000000001','karkade','كركديه','Hibiscus','Flower2',true,1),
 ('10000000-0000-0000-0000-000000000001','tabaldi','تبلدي','Baobab','TreeDeciduous',true,2),
 ('10000000-0000-0000-0000-000000000001','aradeib','عرديب','Tamarind','Bean',true,3),
 ('10000000-0000-0000-0000-000000000001','gudeim','قضيم','Gudeim','Cherry',true,4),
 ('10000000-0000-0000-0000-000000000001','gum-arabic','صمغ عربي','Gum Arabic','Droplets',true,5),
 ('10000000-0000-0000-0000-000000000001','frankincense','صمغ لبان','Frankincense','Sparkles',true,6);
insert into public.categories(slug, name_ar, name_en, icon, sort_order) values
 ('electronics','إلكترونيات','Electronics','Smartphone',2),
 ('fashion','أزياء','Fashion','Shirt',3),
 ('home-kitchen','المنزل والمطبخ','Home & Kitchen','Sofa',4),
 ('beauty','الجمال والعناية','Beauty','Sparkles',5),
 ('grocery','البقالة والأغذية','Grocery','ShoppingBasket',6),
 ('kids','الأطفال والألعاب','Kids & Toys','Baby',7),
 ('health','الصحة','Health','HeartPulse',8),
 ('sports','الرياضة','Sports','Dumbbell',9);

insert into public.shipping_methods(name_ar, description, base_fee, sort_order) values
 ('توصيل داخل الولاية','توصيل إلى العنوان داخل نفس الولاية',0,1),
 ('شحن بين الولايات','شحن إلى ولاية أخرى',0,2),
 ('استلام من المتجر','استلام الطلب مباشرة دون رسوم توصيل',0,3);

insert into public.store_settings(key, value, is_public) values
 ('store_name', '"سوقنا"'::jsonb, true),
 ('store_tagline', '"سوق السودان الإلكتروني"'::jsonb, true),
 ('currency', '{"code":"SDG","symbol":"ج.س"}'::jsonb, true),
 ('tax_rate', '0'::jsonb, true),
 ('commission_rate', '10'::jsonb, false),
 ('payment_methods', '{"cod":true,"bank_transfer":true}'::jsonb, true),
 ('bank_transfer', '{"bank_name":"","account_name":"","account_number":"","instructions":""}'::jsonb, true),
 ('contact', '{"email":"","phone":"","whatsapp":"","address":"","facebook":"","instagram":"","x":""}'::jsonb, true),
 ('seo', '{"title":"سوقنا | سوق السودان الإلكتروني","description":"تسوّق من تجار السودان: منتجات متنوعة ومحاصيل سودانية أصيلة مع الدفع عند الاستلام أو التحويل البنكي."}'::jsonb, true),
 ('notifications', '{"new_order":true,"low_stock":true,"payment_proof":true}'::jsonb, false);

insert into public.pages(slug, title, type, sort_order) values
 ('about','من نحن','page',1),('privacy','سياسة الخصوصية','policy',2),('terms','الشروط والأحكام','policy',3),
 ('shipping-policy','سياسة الشحن والتوصيل','policy',4),('returns','سياسة الاسترجاع والاستبدال','policy',5);

insert into public.sellers(id, user_id, legal_name, status) values ('20000000-0000-0000-0000-000000000001', null, 'المنصة', 'approved');
insert into public.seller_stores(seller_id, slug, name, description, is_active) values ('20000000-0000-0000-0000-000000000001', 'official', 'المتجر الرسمي', 'منتجات تبيعها المنصة مباشرة', true);
