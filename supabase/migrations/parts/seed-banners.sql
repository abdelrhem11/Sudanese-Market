-- سوقنا: بانرات الصفحة الرئيسية
insert into public.banners(title, subtitle, image_url, link_url, placement, sort_order, is_active)
select 'محاصيل سودانية أصيلة، من أرض السودان إلى بابك',
       'كركديه وتبلدي وعرديب وقضيم وصمغ عربي وصمغ لبان، مع الدفع عند الاستلام أو بالتحويل البنكي وحماية المشتري حتى الاستلام.',
       'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/hero-crops.webp', '/products?category=sudanese-crops', 'hero', 1, true
where not exists (select 1 from public.banners where image_url = 'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/hero-crops.webp');

insert into public.banners(title, subtitle, image_url, link_url, placement, sort_order, is_active)
select 'كركديه سوداني مجفف',
       'زهور كركديه مختارة لمشروبك الساخن أو البارد، بجودة تليق بضيوفك.',
       'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/karkade.webp', '/products?category=karkade', 'hero', 2, true
where not exists (select 1 from public.banners where image_url = 'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/karkade.webp');

insert into public.banners(title, subtitle, image_url, link_url, placement, sort_order, is_active)
select 'صمغ عربي هشاب من كردفان',
       'قطع صمغ عربي طبيعي من أشجار الهشاب، للبيع المحلي والتصدير.',
       'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/gum-arabic.webp', '/products?category=gum-arabic', 'hero', 3, true
where not exists (select 1 from public.banners where image_url = 'https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/banners/gum-arabic.webp');
