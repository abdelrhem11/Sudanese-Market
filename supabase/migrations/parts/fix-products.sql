-- سوقنا: إصلاح المنتجات الناقصة وصفر السعر (آمن لإعادة التشغيل)

-- صمغ اللبان: إخفاؤه كمسودة ما دام بلا سعر
update public.products
set status = 'draft'
where slug = 'frankincense-sudanese' and price = 0;

-- الكركديه والتبلدي: إعادة تفعيلهما كمنتجين مميزين بأسعارهما الأصلية إن كانت صفراً
update public.products
set status = 'active', is_featured = true,
    price = case when price = 0 then 32000 else price end
where slug = 'karkade-dried';

update public.products
set status = 'active', is_featured = true,
    price = case when price = 0 then 20000 else price end
where slug = 'tabaldi-white';

-- السمسم الأحمر: تفعيله بسعره من ملف المنتجات إن كان مسودة أو بلا سعر
update public.products
set status = 'active',
    price = case when price = 0 then 3312 else price end
where slug = 'sesame-red';

-- استعلام تحقق
select slug, name_ar, price, status, is_featured
from public.products
where slug in ('frankincense-sudanese','karkade-dried','tabaldi-white','sesame-red')
order by slug;
