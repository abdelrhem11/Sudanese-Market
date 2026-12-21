import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { fetchBanners, fetchBrands, fetchCategories, fetchProducts, fetchSettings } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ProductGrid, SectionTitle, Spinner, btnPrimary, cardCls } from '../components/ui';
import { CROP_SLUGS } from '../lib/types';

const CROP_EMOJI: Record<string, string> = {
  karkade: '🌺', tabaldi: '🌳', aradeib: '🫘', gudeim: '🍒', 'gum-arabic': '💧', frankincense: '✨',
};

export default function Home() {
  const { configured } = useAuth();
  const banners = useQuery({ queryKey: ['banners'], queryFn: fetchBanners, enabled: configured });
  const categories = useQuery({ queryKey: ['categories'], queryFn: fetchCategories, enabled: configured });
  const brands = useQuery({ queryKey: ['brands'], queryFn: fetchBrands, enabled: configured });
  const settings = useQuery({ queryKey: ['settings'], queryFn: fetchSettings, enabled: configured });
  const featured = useQuery({ queryKey: ['products', 'featured'], queryFn: () => fetchProducts({ featuredOnly: true, pageSize: 8, sort: 'sales' }), enabled: configured });
  const all = useQuery({ queryKey: ['products', 'all'], queryFn: () => fetchProducts({ pageSize: 48, sort: 'newest' }), enabled: configured });

  const storeName = typeof settings.data?.store_name === 'string' ? settings.data.store_name : 'سوقنا';
  const tagline = typeof settings.data?.store_tagline === 'string' ? settings.data.store_tagline : 'سوق السودان الإلكتروني';
  const heroList = banners.data ?? [];
  const [heroIdx, setHeroIdx] = useState(0);
  useEffect(() => {
    if (heroList.length < 2) return;
    const t = setInterval(() => setHeroIdx((i) => (i + 1) % heroList.length), 6000);
    return () => clearInterval(t);
  }, [heroList.length]);
  const hero = heroList[heroIdx % Math.max(heroList.length, 1)];
  const crops = (categories.data ?? []).filter((c) => CROP_SLUGS.includes(c.slug));
  const topCategories = (categories.data ?? []).filter((c) => !c.parent_id);

  return (
    <div className="space-y-14">
      {/* البطل */}
      <section className="relative overflow-hidden rounded-3xl bg-gradient-to-l from-emerald-700 via-emerald-800 to-stone-900 text-white">
        {heroList.map((b, i) => b.image_url && (
          <img key={b.id} src={b.image_url} alt="" className={`absolute inset-0 h-full w-full object-cover transition-opacity duration-1000 ${i === heroIdx % Math.max(heroList.length, 1) ? 'opacity-60' : 'opacity-0'}`} />
        ))}
        <div className="absolute inset-0 bg-gradient-to-l from-emerald-950/70 via-emerald-900/40 to-transparent" />
        <div className="relative px-6 py-14 md:px-12 md:py-20">
          <p className="mb-2 font-bold text-amber-300">{tagline}</p>
          <h1 className="max-w-2xl text-4xl leading-tight font-black md:text-5xl">
            {hero?.title ?? `أهلاً بك في ${storeName}، سوق السودان بين يديك`}
          </h1>
          <p className="mt-4 max-w-2xl text-lg leading-relaxed text-emerald-50">
            {hero?.subtitle ?? 'تسوّق من تجار السودان في كل الولايات: إلكترونيات وأزياء وبقالة، وقسم مميز للمحاصيل السودانية الأصيلة من الكركديه إلى الصمغ العربي. الدفع عند الاستلام أو بالتحويل البنكي، ومبلغك محفوظ حتى تستلم طلبك.'}
          </p>
          <div className="mt-7 flex flex-wrap gap-3">
            <Link to={hero?.link_url || '/products'} className="rounded-xl bg-amber-400 px-6 py-3 font-black text-stone-900 transition hover:bg-amber-300">تسوّق الآن</Link>
            <Link to="/products?category=sudanese-crops" className="rounded-xl border border-white/40 px-6 py-3 font-black text-white transition hover:bg-white/10">🌾 المحاصيل السودانية</Link>
          </div>
          <div className="mt-8 flex flex-wrap gap-x-6 gap-y-2 font-medium text-emerald-100">
            <span>✓ دفع عند الاستلام</span><span>✓ تحويل بنكي / بنكك</span><span>✓ حماية المشتري</span><span>✓ تجار موثّقون</span>
          </div>
          {heroList.length > 1 && (
            <div className="mt-8 flex gap-2">
              {heroList.map((b, i) => (
                <button key={b.id} onClick={() => setHeroIdx(i)} aria-label={`بانر ${i + 1}`}
                  className={`h-2 rounded-full transition-all ${i === heroIdx % heroList.length ? 'w-8 bg-amber-400' : 'w-2 bg-white/50 hover:bg-white'}`} />
              ))}
            </div>
          )}
        </div>
      </section>

      {/* المحاصيل السودانية */}
      <section>
        <SectionTitle title="🌾 المحاصيل السودانية" subtitle="منتجات سودانية أصيلة من أرض السودان إلى بابك" linkTo="/products?category=sudanese-crops" />
        {crops.length > 0 ? (
          <div className="grid grid-cols-2 gap-4 sm:grid-cols-3 lg:grid-cols-6">
            {crops.map((c) => (
              <Link key={c.id} to={`/products?category=${c.slug}`} className={`${cardCls} group overflow-hidden pb-5 text-center transition hover:-translate-y-0.5 hover:shadow-md`}>
                {c.image_url
                  ? <img src={c.image_url} alt={c.name_ar} className="h-32 w-full object-cover" loading="lazy" />
                  : <div className="pt-5 text-5xl">{CROP_EMOJI[c.slug] ?? '🌿'}</div>}
                <div className="mt-3 font-extrabold group-hover:text-emerald-700 dark:group-hover:text-emerald-400">{c.name_ar}</div>
                {c.name_en && <div className="text-sm text-stone-500" dir="ltr">{c.name_en}</div>}
              </Link>
            ))}
          </div>
        ) : (
          <EmptyState title="قسم المحاصيل قيد التجهيز" body="ستظهر هنا منتجات الكركديه والتبلدي والعرديب والقضيم والصمغ العربي وصمغ اللبان فور إضافتها من التجار." />
        )}
      </section>

      {/* التصنيفات */}
      {topCategories.length > 0 && (
        <section>
          <SectionTitle title="تصفح حسب التصنيف" linkTo="/products" />
          <div className="flex flex-wrap gap-3">
            {topCategories.map((c) => (
              <Link key={c.id} to={`/products?category=${c.slug}`}
                className="rounded-full border border-stone-200 bg-white px-5 py-2.5 font-bold transition hover:border-emerald-400 hover:text-emerald-700 dark:border-stone-800 dark:bg-stone-900 dark:hover:text-emerald-400">
                {c.name_ar}
              </Link>
            ))}
          </div>
        </section>
      )}

      {/* منتجات مميزة */}
      <section>
        <SectionTitle title="⭐ منتجات مميزة" subtitle="مختارات المنصة من أفضل التجار" linkTo="/products?featured=1" />
        {!configured ? (
          <EmptyState title="المتجر في وضع المعاينة" body="اربط قاعدة بيانات Supabase لتظهر المنتجات الحقيقية هنا. راجع ملف README لخطوات الإعداد." />
        ) : featured.isLoading ? <Spinner /> : featured.data && featured.data.items.length > 0 ? (
          <ProductGrid products={featured.data.items} />
        ) : (
          <EmptyState title="لا توجد منتجات مميزة بعد" body="عندما يضيف التجار منتجاتهم ويعتمدها فريق المنصة كمميزة، ستظهر هنا."
            action={<Link to="/seller" className={btnPrimary}>كن أول تاجر على سوقنا</Link>} />
        )}
      </section>

      {/* كل المنتجات */}
      <section>
        <SectionTitle title="🛍️ كل المنتجات" subtitle="كل منتجات تجار سوقنا في مكان واحد" linkTo="/products" />
        {!configured ? (
          <EmptyState title="لا منتجات لعرضها بعد" body="بعد ربط قاعدة البيانات وإضافة المنتجات من لوحة الإدارة أو بوابة التجار، ستظهر كل المنتجات هنا تلقائياً." />
        ) : all.isLoading ? <Spinner /> : all.data && all.data.items.length > 0 ? (
          <ProductGrid products={all.data.items} />
        ) : (
          <EmptyState title="الرفوف فارغة مؤقتاً" body="لم يُنشر أي منتج بعد. التجار مدعوون لفتح متاجرهم وإضافة منتجاتهم."
            action={<Link to="/seller" className={btnPrimary}>افتح متجرك مجاناً</Link>} />
        )}
      </section>

      {/* العلامات التجارية */}
      {brands.data && brands.data.length > 0 && (
        <section>
          <SectionTitle title="العلامات التجارية" />
          <div className="flex flex-wrap gap-4">
            {brands.data.map((b) => (
              <Link key={b.id} to={`/products?brand=${b.id}`} className={`${cardCls} flex items-center gap-3 px-5 py-3 font-extrabold transition hover:shadow-md`}>
                {b.logo_url && <img src={b.logo_url} alt={b.name_ar} className="h-8 w-8 rounded object-contain" loading="lazy" />}
                {b.name_ar}
              </Link>
            ))}
          </div>
        </section>
      )}

      {/* كيف يعمل */}
      <section className="rounded-3xl bg-emerald-50 px-6 py-10 dark:bg-emerald-950/40">
        <SectionTitle title="كيف تتسوق بأمان؟" />
        <div className="grid gap-6 md:grid-cols-3">
          {[
            ['١', 'اختر واطلب', 'تصفح منتجات التجار، أضف ما يعجبك إلى السلة، وأكمل الطلب بعنوانك داخل السودان.'],
            ['٢', 'ادفع بطريقتك', 'ادفع نقداً عند الاستلام، أو حوّل بنكياً وارفع إثبات التحويل ليراجعه فريق المنصة.'],
            ['٣', 'استلم وقيّم', 'يصلك الطلب عبر التوصيل المنظم، ولا يُحوَّل مبلغك للتاجر إلا بعد تأكيد استلامك.'],
          ].map(([n, t, b]) => (
            <div key={n} className="flex gap-4">
              <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-emerald-600 text-lg font-black text-white">{n}</span>
              <div>
                <h3 className="font-extrabold">{t}</h3>
                <p className="mt-1 leading-relaxed text-stone-600 dark:text-stone-300">{b}</p>
              </div>
            </div>
          ))}
        </div>
        <div className="mt-8 text-center">
          <Link to="/seller" className={btnPrimary}>عندك منتجات؟ بِع على سوقنا</Link>
        </div>
      </section>
    </div>
  );
}
