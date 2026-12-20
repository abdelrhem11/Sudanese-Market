-- سوقنا: part-4a — شغّله بعد ما قبله مباشرة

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
