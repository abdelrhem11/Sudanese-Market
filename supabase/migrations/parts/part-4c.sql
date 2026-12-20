-- سوقنا: part-4c — شغّله بعد ما قبله مباشرة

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
