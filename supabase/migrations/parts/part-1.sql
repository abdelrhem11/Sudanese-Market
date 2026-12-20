-- سوقنا: مخطط قاعدة البيانات — الجزء 1 من 5
-- شغّل الأجزاء بالترتيب في Supabase SQL Editor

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
