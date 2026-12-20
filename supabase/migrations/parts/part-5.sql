-- سوقنا: مخطط قاعدة البيانات — الجزء 5 من 5
-- شغّل الأجزاء بالترتيب في Supabase SQL Editor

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
