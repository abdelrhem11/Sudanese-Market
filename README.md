# سوقنا — منصة سوق إلكتروني سودانية متعددة التجار

منصة تجارة إلكترونية عربية (RTL) على غرار نون وأمازون داخل السودان، مع قسم مميز للمحاصيل السودانية
(كركديه، تبلدي، عرديب، قضيم، صمغ عربي، صمغ لبان). واجهة React + TypeScript + Vite + Tailwind CSS،
وقاعدة بيانات Supabase (PostgreSQL + Auth + Storage + RLS) بـ40 جدولاً ودوال RPC للسلة والطلبات والدفع والصلاحيات.

## ما تحتويه المنصة

- **المتجر:** صفحة رئيسية (بانرات، تصنيفات، محاصيل سودانية، منتجات مميزة وجديدة، علامات)،
  بحث وفلترة وترتيب وPagination، صفحة منتج (صور، متغيرات، مخزون، تقييمات، منتجات ذات صلة)،
  صفحة متجر عامة لكل تاجر.
- **الشراء:** سلة مرتبطة بالمستخدم مع كوبونات، إتمام شراء بعنوان سوداني (ولاية/مدينة/منطقة)،
  شحن من قاعدة البيانات، دفع عند الاستلام أو تحويل بنكي/بنكيك مع رفع إثبات ومراجعة الإدارة.
- **الحساب:** تسجيل ودخول واستعادة كلمة مرور، ملف شخصي، عناوين، طلبات وتفاصيلها وحالاتها، مفضلة.
- **لوحة الإدارة** (محمية بالأدوار والصلاحيات): إحصائيات ورسوم، منتجات وتصنيفات وعلامات،
  طلبات وتحديث حالات ومراجعة إثباتات الدفع، اعتماد التجار وعمولاتهم، بانرات وكوبونات، إعدادات المتجر والدفع.
- **لوحة التاجر:** التقديم كتاجر، منتجاته ومخزونها، طلبات منتجاته وصافي مستحقاته، إعدادات متجره.
- **صفحات ثابتة:** من نحن، اتصل بنا، الخصوصية، الشروط، الاستبدال والاسترجاع، الشحن، الأسئلة الشائعة
  (تقرأ من جدول `pages` إن وُجد محتوى، وإلا نص افتراضي).
- وضع فاتح/داكن، خط Tajawal، تصميم Responsive، وEmpty States عربية عند غياب البيانات.
  لا توجد أي بيانات وهمية للمنتجات أو الأسعار أو التقييمات.

## الإعداد خطوة بخطوة

### 1) إنشاء مشروع Supabase

1. أنشئ حساباً في [supabase.com](https://supabase.com) ثم مشروعاً جديداً (اختر أقرب منطقة متاحة).
2. من **Project Settings → API** انسخ:
   - **Project URL**
   - **anon public key**

### 2) تشغيل قاعدة البيانات (Migration)

1. في لوحة Supabase افتح **SQL Editor**.
2. انسخ محتوى الملف `supabase/migrations/0000_souqna_core_schema.sql` كاملاً والصقه ثم اضغط **Run**.
   ينشئ هذا: 40 جدولاً، سياسات RLS، دوال RPC (السلة، الطلبات، الدفع، التجار، الإحصائيات)،
   والأدوار والصلاحيات والتصنيفات الأساسية (ومنها المحاصيل الستة) وطرق شحن وإعدادات أولية
   ومتجراً رسمياً للمنصة.
   > ملاحظة: أُصلح في هذه النسخة خطآن نحويان كانا في المخطط الأصلي (فاصلة مفقودة في جدول `payments`
   > وتعبير مقطوع في دالة `_cart_calc`)، وحُوّل سطر منح المدير العام إلى تعليق إرشادي (انظر الخطوة 5).

### 3) إنشاء Storage Buckets

من **Storage** أنشئ الـBuckets التالية:

| Bucket | النوع | الغرض |
|---|---|---|
| `product-images` | Public | صور المنتجات |
| `category-images` | Public | صور التصنيفات |
| `brand-images` | Public | شعارات العلامات |
| `banners` | Public | صور البانرات |
| `user-avatars` | Public | صور المستخدمين |
| `invoices` | Private | الفواتير |
| `payment-proofs` | Private | إثباتات التحويل البنكي |

ثم أضف سياسات الوصول (Policies) من SQL Editor:

```sql
-- قراءة عامة للصور العامة
create policy "public read" on storage.objects for select
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));

-- رفع الصور العامة للمستخدمين المسجلين (الإدارة والتجار عبر RLS الجداول)
create policy "authenticated upload public images" on storage.objects for insert to authenticated
  with check (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
create policy "authenticated update public images" on storage.objects for update to authenticated
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));
create policy "authenticated delete public images" on storage.objects for delete to authenticated
  using (bucket_id in ('product-images','category-images','brand-images','banners','user-avatars'));

-- إثباتات الدفع: كل عميل يرفع ويقرأ ملفاته فقط (المسار يبدأ بمعرّف المستخدم)،
-- وفريق الإدارة يقرأ عبر روابط موقعة بعد التحقق من صلاحياته في التطبيق
create policy "own payment proof upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own payment proof read" on storage.objects for select to authenticated
  using (bucket_id = 'payment-proofs' and ((storage.foldername(name))[1] = auth.uid()::text
         or public.has_permission(auth.uid(), 'payments.manage')));
```

### 4) متغيرات البيئة والتشغيل

```bash
cp .env.example .env   # ثم ضع قيم مشروعك
npm install
npm run dev            # http://localhost:5173
```

محتوى `.env`:

```
VITE_SUPABASE_URL=https://your-project-ref.supabase.co
VITE_SUPABASE_ANON_KEY=your-anon-public-key
```

> بدون هذين المتغيرين يعمل التطبيق في «وضع المعاينة»: تظهر الواجهة والصفحات الثابتة مع رسائل
> توضح أن قاعدة البيانات غير مرتبطة، ولا تظهر أي منتجات وهمية.
> مفتاح `anon` آمن للواجهة لأن الحماية الفعلية بسياسات RLS؛ لا تضع `service_role` في الواجهة أبداً.

### 5) منح أول مستخدم دور المدير العام (super_admin)

1. شغّل التطبيق وسجّل حساباً جديداً من صفحة «إنشاء حساب» (وأكّد البريد إن كان التأكيد مفعّلاً
   في Supabase → Authentication → Providers → Email).
2. في Supabase افتح **Authentication → Users** وانسخ **UUID** الخاص بحسابك.
3. في **SQL Editor** نفّذ (مع استبدال المعرّف):

```sql
insert into public.user_roles(user_id, role)
values ('PUT-YOUR-USER-UUID-HERE', 'super_admin');
```

4. سجّل الخروج والدخول مجدداً، وستظهر لك «لوحة الإدارة» في الشريط العلوي.

من لوحة الإدارة بعدها: اضبط بيانات الحساب البنكي ورسوم الشحن من الإعدادات وقاعدة البيانات،
واعتمد التجار من تبويب «التجار»، وأضف المنتجات أو اعتمد منتجات التجار من تبويب «المنتجات».

### 6) البناء والنشر

```bash
npm run build    # يفحص الأنواع ثم يبني إلى dist/
npm run preview  # معاينة نسخة الإنتاج محلياً
```

انشر مجلد `dist/` على أي استضافة ثابتة (Vercel أو Netlify أو Cloudflare Pages)، مع ضبط
متغيري البيئة `VITE_SUPABASE_URL` و`VITE_SUPABASE_ANON_KEY` في إعدادات الاستضافة،
وإضافة نطاق موقعك إلى Supabase → Authentication → URL Configuration (Site URL وRedirect URLs)
حتى تعمل روابط تأكيد البريد واستعادة كلمة المرور.

## بنية المشروع

```
src/
  lib/         عميل Supabase، الأنواع، الاستعلامات، أدوات مساعدة
  context/     سياق المصادقة والأدوار والصلاحيات
  components/  التخطيط العام، مكونات واجهة، نموذج المنتج المشترك
  pages/       الرئيسية، المنتجات، تفاصيل المنتج، المتجر، السلة، إتمام الشراء،
               المصادقة، الحساب، التاجر، الإدارة، الصفحات الثابتة
supabase/migrations/   مخطط قاعدة البيانات الكامل
```

## ملاحظات مهمة

- **الدفع:** لا دفع إلكترونياً وهمياً. الدفع عند الاستلام يُعتمد عند التسليم، والتحويل البنكي
  يُعتمد فقط بعد مراجعة الإدارة لإثبات التحويل من لوحة الإدارة. ربط بوابة دفع إلكترونية لاحقاً
  يكون عبر الخادم وWebhooks موثقة، لا من الواجهة وحدها.
- **الأسعار والمخزون** تُحسب وتُتحقق في قاعدة البيانات (دوال `cart_summary` و`place_order`)،
  فلا يستطيع العميل تعديل سعر أو قيمة طلب من المتصفح.
- **التقييمات** متاحة فقط لمن اشترى المنتج واستلمه، حفاظاً على مصداقيتها.
- منتجات التجار الجدد تدخل «بانتظار الاعتماد» ولا تُنشر إلا بعد اعتماد الإدارة.
