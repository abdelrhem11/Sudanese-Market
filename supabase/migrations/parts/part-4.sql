-- سوقنا: مخطط قاعدة البيانات — الجزء 4 من 5
-- شغّل الأجزاء بالترتيب في Supabase SQL Editor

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
