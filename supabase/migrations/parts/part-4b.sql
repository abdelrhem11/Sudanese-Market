-- سوقنا: part-4b — شغّله بعد ما قبله مباشرة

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
