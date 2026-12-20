-- سوقنا: إصلاح 5 — دالة إحصائيات لوحة الإدارة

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
