-- سوقنا: إدخال المنتجات الأولى من ملف الإكسل مع صور توضيحية
-- المنتجات بلا سعر تُدخل كمسودة (draft) بسعر 0 حتى يُدخل سعرها من لوحة الإدارة

insert into public.sellers(user_id, legal_name, email, status, commission_rate)
values ('f8d8541a-68c0-4de2-a5b1-fb3b9afa7941','سوقنا','abdmmd2024@gmail.com','approved',0)
on conflict (user_id) do update set status='approved';

insert into public.seller_stores(seller_id, slug, name, description, is_active)
select id,'souqna-store','متجر سوقنا','منتجات ومحاصيل سودانية أصلية',true from public.sellers
where user_id='f8d8541a-68c0-4de2-a5b1-fb3b9afa7941'
on conflict (seller_id) do update set is_active=true;

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='karkade'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'karkade-dried','كركديه سوداني مجفف','زهور كركديه سودانية مجففة، مناسبة لتحضير مشروب الكركديه الساخن أو البارد.','زهور كركديه سودانية مجففة، مناسبة لتحضير مشروب الكركديه الساخن أو البارد.',32000,'عبوة 450 جم','active',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://www.paharihaat.in/cdn/shop/articles/dried-hibiscus-sabdariffa-flower-petals-in-red-color.png?v=1770480074&width=1024','كركديه سوداني مجفف',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='karkade-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='tabaldi'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'tabaldi-white','تبلدي سوداني أبيض','ثمار التبلدي السودانية المجففة، تُستخدم في تحضير مشروب التبلدي التقليدي.','ثمار التبلدي السودانية المجففة، تُستخدم في تحضير مشروب التبلدي التقليدي.',20000,'عبوة 500 جم','active',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://www.meredithplays.com/wp-content/uploads/2025/03/Baobab.jpeg.webp','تبلدي سوداني أبيض',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='tabaldi-white'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='aradeib'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'aradeib-dried','عرديب سوداني مجفف (تمر هندي)','ثمار العرديب المجففة ذات الطعم الحامض، تُنقع وتُصفّى لتحضير مشروب العرديب.','ثمار العرديب المجففة ذات الطعم الحامض، تُنقع وتُصفّى لتحضير مشروب العرديب.',20000,'عبوة 450 جم','active',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://twosleevers.com/wp-content/uploads/2020/05/TAMARIND-PODS-1200X680.jpg','عرديب سوداني مجفف (تمر هندي)',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='aradeib-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='gum-arabic'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'gum-arabic-hashab','صمغ عربي هشاب','قطع صمغ عربي طبيعي من نوع الهشاب، يُستخدم غذائياً وصناعياً وفق درجة النقاوة والمواصفات.','قطع صمغ عربي طبيعي من نوع الهشاب، يُستخدم غذائياً وصناعياً وفق درجة النقاوة والمواصفات.',36000,'عبوة 450 جم','active',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://www.prime-gum.com/wp-content/uploads/2026/08/products-page-introimg1-arabic-acaciagum.jpg','صمغ عربي هشاب',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='gum-arabic-hashab'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='gudeim'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'gudeim-dried','قضيم سوداني مجفف','ثمار القضيم السودانية المجففة، تُستخدم تقليدياً في إعداد المشروبات والعصائر.','ثمار القضيم السودانية المجففة، تُستخدم تقليدياً في إعداد المشروبات والعصائر.',0,'عبوة 250 جم','draft',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://tropical.theferns.info/plantimages/G/r/GrewiaTenaxFruitCup.jpg','قضيم سوداني مجفف',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='gudeim-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='frankincense'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'frankincense-sudanese','صمغ لبان سوداني','راتنج اللبان الطبيعي، يُباع كقطع أو حبيبات بحسب النوع ودرجة الفرز.','راتنج اللبان الطبيعي، يُباع كقطع أو حبيبات بحسب النوع ودرجة الفرز.',0,'عبوة 250 جم','draft',true from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://i.etsystatic.com/11515007/r/il/afb539/1766712820/il_1588xN.1766712820_l9vb.jpg','صمغ لبان سوداني',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='frankincense-sudanese'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'doum-madroush','دوم مدروش','ثمار دوم سودانية مجففة ومدروشة، مناسبة لتحضير مشروب الدوم التقليدي.','ثمار دوم سودانية مجففة ومدروشة، مناسبة لتحضير مشروب الدوم التقليدي.',9500,'عبوة 450 جم','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjZLjvzZbqiMfZGxbNaVppkuUjfGkOe__VcN_tl16uoz12Wo2s5dhexZJfIuLdgnZh9-5U1sHKdaU6XMU9x8xKKdSm3fJcy1aAi_CLDw-B0jpAZfT0qiMbfRFliE3mfof2GkERyAl5yWUYAsIoasa1L1wpO5D5V6NwOU6zKd0Wblb0wa9RYm_OyMFLzTA/w1600/Screenshot_20230521-074506__01.jpg','دوم مدروش',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='doum-madroush'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'doum-daqqa','دوم دقة','دوم مطحون أو مدقوق للاستخدام في المشروبات والتحضيرات التقليدية.','دوم مطحون أو مدقوق للاستخدام في المشروبات والتحضيرات التقليدية.',12000,'عبوة 450 جم','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjZLjvzZbqiMfZGxbNaVppkuUjfGkOe__VcN_tl16uoz12Wo2s5dhexZJfIuLdgnZh9-5U1sHKdaU6XMU9x8xKKdSm3fJcy1aAi_CLDw-B0jpAZfT0qiMbfRFliE3mfof2GkERyAl5yWUYAsIoasa1L1wpO5D5V6NwOU6zKd0Wblb0wa9RYm_OyMFLzTA/w1600/Screenshot_20230521-074506__01.jpg','دوم دقة',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='doum-daqqa'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'lalob-dried','لالوب مجفف','ثمار اللالوب السودانية المجففة، تُستخدم في بعض المشروبات والوصفات الشعبية.','ثمار اللالوب السودانية المجففة، تُستخدم في بعض المشروبات والوصفات الشعبية.',0,'عبوة 250 جم','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEgo_vc-8Mmyz8qi0bb0jyEG5VwVxWOreHmm8fam4i11jG88xPS9FUC_LPamybsGVtDu8UOSYZK4DEjbNFYvleJ6j2fD8JQyKJBRius5VdLr-7Jjg1dhZGmb7XKh_9DYQpVZQJbCvNNB1dOOmy8B11tp4mJv3zh4e-BRS4bHM_TpYo7nRgmAp79NJpT0XNfh/s1168/desert_food.jpg','لالوب مجفف',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='lalob-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'nabq-dried','نبق سوداني مجفف','ثمار النبق المجففة، منتج تقليدي يمكن بيعه بالعبوة أو الوزن.','ثمار النبق المجففة، منتج تقليدي يمكن بيعه بالعبوة أو الوزن.',0,'عبوة 250 جم','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://ameenfoods.ca/cdn/shop/files/Jujubes.jpg?v=1775166473&width=600','نبق سوداني مجفف',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='nabq-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'sesame-white','سمسم أبيض سوداني','حبوب سمسم أبيض سوداني، مناسبة للاستخدام الغذائي والعصر والتصنيع.','حبوب سمسم أبيض سوداني، مناسبة للاستخدام الغذائي والعصر والتصنيع.',3984,'كيلو','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://livingnatural.co.za/images/catalogue/ln-nsb-0031.webp','سمسم أبيض سوداني',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='sesame-white'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'sesame-red','سمسم أحمر سوداني','حبوب سمسم أحمر سوداني للاستخدام الغذائي والتجاري.','حبوب سمسم أحمر سوداني للاستخدام الغذائي والتجاري.',3312,'كيلو','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://test.oryza.ch/wp-content/uploads/sesame-prune-e1476559227191.jpg','سمسم أحمر سوداني',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='sesame-red'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'peanut-sudanese','فول سوداني سوداني','فول سوداني خام، مناسب للتحميص أو الطحن وإنتاج الدكوة والزيوت.','فول سوداني خام، مناسب للتحميص أو الطحن وإنتاج الدكوة والزيوت.',0,'كيلو','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://www.tastingtable.com/img/gallery/the-4-primary-types-of-peanuts-explained/runner-peanuts-1676566494.jpg','فول سوداني سوداني',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='peanut-sudanese'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'watermelon-seeds','حب بطيخ (تسالي)','حب بطيخ سوداني يُباع للتسالي أو للاستخدام الغذائي بحسب درجة التنظيف والفرز.','حب بطيخ سوداني يُباع للتسالي أو للاستخدام الغذائي بحسب درجة التنظيف والفرز.',0,'كيلو','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://picn.huitu.com/pic/20230314/20230314180000148907_0.jpg','حب بطيخ (تسالي)',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='watermelon-seeds'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'weika-dried','ويكة سودانية مجففة','بامية سودانية مجففة أو مطحونة، تُستخدم في إعداد الأطعمة السودانية التقليدية.','بامية سودانية مجففة أو مطحونة، تُستخدم في إعداد الأطعمة السودانية التقليدية.',0,'عبوة 250 جم','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://www.oasismarket.co.uk/storage/ground-okra-powder-400x400.webp','ويكة سودانية مجففة',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='weika-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='sudanese-crops'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'henna-sudanese','حنّة سودانية','مسحوق حناء سوداني مجفف، يُستخدم لأغراض الزينة والعناية التقليدية.','مسحوق حناء سوداني مجفف، يُستخدم لأغراض الزينة والعناية التقليدية.',0,'عبوة 250 جم','draft',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://5.imimg.com/data5/SELLER/Default/2025/8/533914967/HO/UD/KJ/250282953/herbal-henna-powder-500x500.jpg','حنّة سودانية',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='henna-sudanese'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'shamar-sudanese','شمار سوداني','بذور الشمار المجففة، تُستخدم في المشروبات وبعض وصفات الطعام.','بذور الشمار المجففة، تُستخدم في المشروبات وبعض وصفات الطعام.',6000,'عبوة 100 جم','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://spicenest.in/cdn/shop/files/e234b5d6-bf23-4f10-b3f7-a7d599f2ee02.png?v=1786710057&width=990','شمار سوداني',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='shamar-sudanese'
and not exists (select 1 from public.inventory i where i.product_id=products.id);

with s as (select id from public.seller_stores where slug='souqna-store'),
c as (select id from public.categories where slug='grocery'),
p as (insert into public.products(store_id,category_id,slug,name_ar,short_description,description,price,unit,status,is_featured)
  select s.id,c.id,'ginger-dried','زنجبيل مجفف','زنجبيل مجفف للاستخدام في المشروبات والطبخ.','زنجبيل مجفف للاستخدام في المشروبات والطبخ.',6000,'عبوة 100 جم','active',false from s,c
  on conflict (slug) do update set name_ar=excluded.name_ar, price=excluded.price, unit=excluded.unit, status=excluded.status, is_featured=excluded.is_featured
  returning id)
insert into public.product_images(product_id,url,alt,sort_order)
select id,'https://kajabi-storefronts-production.kajabi-cdn.com/kajabi-storefronts-production/file-uploads/themes/2157486038/settings_images/f847d2-ae8d-86f0-4c4c-161bbbcc7a08_ginger.png','زنجبيل مجفف',0 from p
where not exists (select 1 from public.product_images pi where pi.product_id=p.id);
insert into public.inventory(product_id,quantity)
select id,100 from public.products where slug='ginger-dried'
and not exists (select 1 from public.inventory i where i.product_id=products.id);
