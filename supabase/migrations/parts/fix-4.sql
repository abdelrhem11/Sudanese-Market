-- سوقنا: إصلاح 4 — صلاحيات الوصول وBuckets التخزين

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

-- ============ STORAGE BUCKETS ============
insert into storage.buckets (id, name, public) values
  ('product-images','product-images',true),
  ('category-images','category-images',true),
  ('brand-images','brand-images',true),
  ('banners','banners',true),
  ('user-avatars','user-avatars',true),
  ('invoices','invoices',false),
  ('payment-proofs','payment-proofs',false)
on conflict (id) do nothing;

drop policy if exists "public read" on storage.objects;
create policy "public read" on storage.objects for select
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
drop policy if exists "authenticated upload public images" on storage.objects;
create policy "authenticated upload public images" on storage.objects for insert to authenticated
  with check (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
drop policy if exists "authenticated update public images" on storage.objects;
create policy "authenticated update public images" on storage.objects for update to authenticated
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
drop policy if exists "authenticated delete public images" on storage.objects;
create policy "authenticated delete public images" on storage.objects for delete to authenticated
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
drop policy if exists "own payment proof upload" on storage.objects;
create policy "own payment proof upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "own payment proof read" on storage.objects;
create policy "own payment proof read" on storage.objects for select to authenticated
  using (bucket_id = 'payment-proofs' and ((storage.foldername(name))[1] = auth.uid()::text
         or public.has_permission(auth.uid(), 'payments.manage')));

notify pgrst, 'reload schema';
