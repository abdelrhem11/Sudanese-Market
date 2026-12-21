import { useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { PRODUCT_SELECT, fetchProducts, rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ErrorBox, ProductGrid, SectionTitle, Spinner, Stars, SuccessBox, btnPrimary, btnSecondary, cardCls, inputCls } from '../components/ui';
import { errorMessage, formatDate, formatPrice } from '../lib/utils';
import type { Product, Review } from '../lib/types';

async function fetchProduct(slug: string): Promise<Product | null> {
  if (!supabase) return null;
  const { data, error } = await supabase
    .from('products')
    .select(`${PRODUCT_SELECT}, product_variants(id, product_id, title, options, sku, barcode, price, is_active)`)
    .eq('slug', slug)
    .maybeSingle();
  if (error) throw error;
  return data as unknown as Product | null;
}

export default function ProductDetail() {
  const { slug = '' } = useParams();
  const { user, configured } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const queryClient = useQueryClient();
  const [variantId, setVariantId] = useState<string>('');
  const [quantity, setQuantity] = useState(1);
  const [imageIdx, setImageIdx] = useState(0);
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const product = useQuery({ queryKey: ['product', slug], queryFn: () => fetchProduct(slug), enabled: configured });
  const p = product.data;

  const reviews = useQuery({
    queryKey: ['reviews', p?.id],
    enabled: configured && Boolean(p?.id),
    queryFn: async () => {
      const { data, error } = await supabase!.from('reviews').select('*')
        .eq('product_id', p!.id).eq('is_approved', true).order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Review[];
    },
  });

  const related = useQuery({
    queryKey: ['related', p?.category_id, p?.id],
    enabled: configured && Boolean(p?.category_id),
    queryFn: async () => {
      const cat = p!.categories?.slug;
      const res = await fetchProducts({ categorySlug: cat, pageSize: 5, sort: 'sales' });
      return res.items.filter((i) => i.id !== p!.id).slice(0, 4);
    },
  });

  const addToCart = useMutation({
    mutationFn: () => rpc('add_to_cart', { p_product_id: p!.id, p_variant_id: variantId || null, p_quantity: quantity }),
    onSuccess: () => { setMsg('أُضيف المنتج إلى سلتك بنجاح ✓'); setErr(''); queryClient.invalidateQueries({ queryKey: ['cart-items'] }); queryClient.invalidateQueries({ queryKey: ['cart-summary'] }); },
    onError: (e) => { setErr(errorMessage(e)); setMsg(''); },
  });

  const toggleWishlist = useMutation({
    mutationFn: () => rpc<boolean>('toggle_wishlist', { p_product_id: p!.id }),
    onSuccess: (added) => {
      setMsg(added ? 'أُضيف إلى المفضلة ♥' : 'أُزيل من المفضلة');
      setErr('');
      queryClient.invalidateQueries({ queryKey: ['wishlist'] });
    },
    onError: (e) => setErr(errorMessage(e)),
  });

  function requireLogin(): boolean {
    if (!configured) { setErr('المتجر غير مرتبط بقاعدة البيانات بعد.'); return false; }
    if (!user) { navigate(`/login?next=${encodeURIComponent(location.pathname)}`); return false; }
    return true;
  }

  if (!configured) return <EmptyState title="وضع المعاينة" body="اربط قاعدة بيانات Supabase لعرض تفاصيل المنتجات الحقيقية." />;
  if (product.isLoading) return <Spinner label="جارٍ تحميل المنتج…" />;
  if (product.isError) return <ErrorBox message={errorMessage(product.error)} />;
  if (!p) return <EmptyState title="المنتج غير موجود" body="ربما حُذف المنتج أو تغيّر رابطه." action={<Link to="/products" className={btnSecondary}>تصفح المنتجات</Link>} />;

  const images = [...(p.product_images ?? [])].sort((a, b) => a.sort_order - b.sort_order);
  const variants = (p.product_variants ?? []).filter((v) => v.is_active);
  const selectedVariant = variants.find((v) => v.id === variantId);
  const price = selectedVariant?.price ?? p.price;
  const stockFor = (vid: string | null) =>
    (p.inventory ?? []).filter((i) => (i.variant_id ?? null) === vid).reduce((s, i) => s + i.quantity, 0);
  const stock = variants.length > 0 ? (variantId ? stockFor(variantId) : 0) : stockFor(null);
  const discount = p.compare_at_price && p.compare_at_price > price
    ? Math.round((1 - price / p.compare_at_price) * 100) : 0;

  return (
    <div className="fade-up space-y-12">
      <nav className="text-sm font-medium text-stone-500 dark:text-stone-400">
        <Link to="/" className="hover:underline">الرئيسية</Link> /{' '}
        <Link to="/products" className="hover:underline">المنتجات</Link>
        {p.categories && <> / <Link to={`/products?category=${p.categories.slug}`} className="hover:underline">{p.categories.name_ar}</Link></>}
        {' / '}<span className="text-stone-800 dark:text-stone-100">{p.name_ar}</span>
      </nav>

      <div className="grid gap-8 lg:grid-cols-2">
        {/* الصور */}
        <div>
          <div className="relative aspect-[4/3] overflow-hidden rounded-3xl bg-stone-100 dark:bg-stone-800">
            {images[imageIdx]
              ? <img src={images[imageIdx].url} alt={images[imageIdx].alt ?? p.name_ar} className="h-full w-full object-cover" />
              : <div className="flex h-full items-center justify-center text-8xl">📦</div>}
            {discount > 0 && <span className="absolute top-3 right-3 rounded-full bg-red-600 px-3 py-1 font-black text-white">خصم {discount}%</span>}
          </div>
          {images.length > 1 && (
            <div className="mt-3 flex gap-2">
              {images.map((img, i) => (
                <button key={i} onClick={() => setImageIdx(i)}
                  className={`h-16 w-20 overflow-hidden rounded-xl border-2 ${i === imageIdx ? 'border-emerald-600' : 'border-transparent'}`}>
                  <img src={img.url} alt="" className="h-full w-full object-cover" loading="lazy" />
                </button>
              ))}
            </div>
          )}
        </div>

        {/* التفاصيل */}
        <div>
          {p.categories && <Link to={`/products?category=${p.categories.slug}`} className="font-bold text-emerald-700 hover:underline dark:text-emerald-400">{p.categories.name_ar}</Link>}
          <h1 className="mt-1 text-3xl font-black">{p.name_ar}</h1>
          <div className="mt-2 flex flex-wrap items-center gap-3">
            <Stars value={Number(p.rating_avg)} count={p.rating_count} />
            <span className="text-stone-500 dark:text-stone-400">بِيع {p.sales_count} مرة</span>
            {p.sku && <span className="text-stone-500 dark:text-stone-400">SKU: <span dir="ltr">{p.sku}</span></span>}
          </div>
          {p.seller_stores && (
            <p className="mt-2 text-stone-600 dark:text-stone-300">
              البائع:{' '}
              <Link to={`/store/${p.seller_stores.slug}`} className="font-extrabold text-emerald-700 hover:underline dark:text-emerald-400">{p.seller_stores.name}</Link>
              {p.seller_stores.city && <span> — {p.seller_stores.city}</span>}
              {' '}<Stars value={Number(p.seller_stores.rating_avg)} count={p.seller_stores.rating_count} />
            </p>
          )}
          {p.short_description && <p className="mt-4 leading-relaxed text-stone-600 dark:text-stone-300">{p.short_description}</p>}

          <div className="mt-5 flex items-baseline gap-3">
            <span className="text-3xl font-black text-emerald-700 dark:text-emerald-400">{formatPrice(price)}</span>
            {discount > 0 && <span className="text-lg text-stone-400 line-through">{formatPrice(p.compare_at_price)}</span>}
            {p.unit && <span className="text-stone-500">/ {p.unit}</span>}
          </div>
          <p className={`mt-1 font-bold ${stock > 0 ? 'text-emerald-700 dark:text-emerald-400' : 'text-red-600'}`}>
            {variants.length > 0 && !variantId
              ? 'اختر أحد الخيارات لعرض التوفر'
              : stock > 0 ? `متوفر (${stock} قطعة)` : 'غير متوفر حالياً'}
          </p>

          {variants.length > 0 && (
            <div className="mt-5">
              <span className="mb-2 block font-bold">الخيارات</span>
              <div className="flex flex-wrap gap-2">
                {variants.map((v) => {
                  const vStock = stockFor(v.id);
                  return (
                    <button key={v.id} disabled={vStock <= 0} onClick={() => setVariantId(v.id)}
                      className={`rounded-xl border px-4 py-2 font-bold transition disabled:cursor-not-allowed disabled:opacity-40 ${
                        variantId === v.id
                          ? 'border-emerald-600 bg-emerald-50 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300'
                          : 'border-stone-300 hover:border-emerald-400 dark:border-stone-700'}`}>
                      {v.title}{v.price != null && ` — ${formatPrice(v.price)}`}{vStock <= 0 && ' (نفد)'}
                    </button>
                  );
                })}
              </div>
            </div>
          )}

          <div className="mt-6 flex flex-wrap items-center gap-3">
            <div className="flex items-center rounded-xl border border-stone-300 dark:border-stone-700">
              <button onClick={() => setQuantity((q) => Math.max(1, q - 1))} className="px-3 py-2.5 text-lg font-black">−</button>
              <input type="number" min={1} value={quantity} onChange={(e) => setQuantity(Math.max(1, Number(e.target.value) || 1))}
                className="w-14 bg-transparent text-center font-black outline-none" aria-label="الكمية" />
              <button onClick={() => setQuantity((q) => q + 1)} className="px-3 py-2.5 text-lg font-black">+</button>
            </div>
            <button
              onClick={() => { if (requireLogin()) addToCart.mutate(); }}
              disabled={addToCart.isPending || stock <= 0}
              className={`${btnPrimary} flex-1 px-8 py-3 text-lg`}>
              {addToCart.isPending ? 'جارٍ الإضافة…' : '🛒 أضف إلى السلة'}
            </button>
            <button
              onClick={() => { if (requireLogin()) toggleWishlist.mutate(); }}
              disabled={toggleWishlist.isPending}
              className={`${btnSecondary} px-4 py-3`} title="المفضلة">♥</button>
          </div>
          {msg && <div className="mt-4"><SuccessBox message={msg} /></div>}
          {err && <div className="mt-4"><ErrorBox message={err} /></div>}

          <div className="mt-6 grid grid-cols-3 gap-3 text-center text-sm font-bold">
            <div className={`${cardCls} p-3`}>💵<br />دفع عند الاستلام</div>
            <div className={`${cardCls} p-3`}>🏦<br />تحويل بنكي</div>
            <div className={`${cardCls} p-3`}>🛡️<br />حماية المشتري</div>
          </div>
        </div>
      </div>

      {p.description && (
        <section className={`${cardCls} p-6`}>
          <h2 className="mb-3 text-xl font-black">وصف المنتج</h2>
          <p className="leading-loose whitespace-pre-line text-stone-700 dark:text-stone-200">{p.description}</p>
          {(p.weight_kg || p.barcode || p.brands) && (
            <dl className="mt-4 grid gap-2 sm:grid-cols-3">
              {p.brands && <div><dt className="font-bold text-stone-500">العلامة</dt><dd>{p.brands.name_ar}</dd></div>}
              {p.weight_kg != null && <div><dt className="font-bold text-stone-500">الوزن</dt><dd>{p.weight_kg} كجم</dd></div>}
              {p.barcode && <div><dt className="font-bold text-stone-500">الباركود</dt><dd dir="ltr" className="text-right">{p.barcode}</dd></div>}
            </dl>
          )}
        </section>
      )}

      {/* التقييمات */}
      <section>
        <SectionTitle title="⭐ تقييمات العملاء" subtitle="تقييمات حقيقية من مشترين استلموا المنتج" />
        {reviews.isLoading ? <Spinner /> : reviews.data && reviews.data.length > 0 ? (
          <div className="grid gap-4 md:grid-cols-2">
            {reviews.data.map((r) => (
              <article key={r.id} className={`${cardCls} p-5`}>
                <div className="flex items-center justify-between">
                  <span className="font-extrabold">{r.author_name ?? 'عميل'}</span>
                  <Stars value={r.rating} />
                </div>
                {r.title && <h3 className="mt-2 font-bold">{r.title}</h3>}
                {r.body && <p className="mt-1 leading-relaxed text-stone-600 dark:text-stone-300">{r.body}</p>}
                <p className="mt-2 text-sm text-stone-400">{formatDate(r.created_at)}</p>
              </article>
            ))}
          </div>
        ) : (
          <EmptyState title="لا توجد تقييمات بعد" body="كن أول من يقيّم هذا المنتج بعد استلام طلبك." />
        )}
        <ReviewForm productId={p.id} />
      </section>

      {related.data && related.data.length > 0 && (
        <section>
          <SectionTitle title="منتجات ذات صلة" />
          <ProductGrid products={related.data} />
        </section>
      )}
    </div>
  );
}

function ReviewForm({ productId }: { productId: string }) {
  const { user } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const queryClient = useQueryClient();
  const [rating, setRating] = useState(5);
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const submit = useMutation({
    mutationFn: async () => {
      const { error } = await supabase!.from('reviews').insert({
        product_id: productId, user_id: user!.id, rating,
        title: title.trim() || null, body: body.trim() || null,
      });
      if (error) throw error;
    },
    onSuccess: () => {
      setMsg('شكراً! نُشر تقييمك.');
      setErr(''); setTitle(''); setBody('');
      queryClient.invalidateQueries({ queryKey: ['reviews', productId] });
    },
    onError: (e) => { setErr(errorMessage(e)); setMsg(''); },
  });

  if (!user) {
    return (
      <div className="mt-6 text-center">
        <button onClick={() => navigate(`/login?next=${encodeURIComponent(location.pathname)}`)} className={btnSecondary}>
          سجّل دخولك لكتابة تقييم
        </button>
      </div>
    );
  }

  return (
    <form
      onSubmit={(e) => { e.preventDefault(); submit.mutate(); }}
      className={`${cardCls} mx-auto mt-8 max-w-2xl space-y-4 p-6`}>
      <h3 className="font-black">قيّم هذا المنتج</h3>
      <div className="flex items-center gap-1" dir="ltr">
        {[1, 2, 3, 4, 5].map((n) => (
          <button type="button" key={n} onClick={() => setRating(n)} aria-label={`${n} نجوم`}
            className={`text-3xl transition ${n <= rating ? 'text-amber-500' : 'text-stone-300 dark:text-stone-600'}`}>★</button>
        ))}
      </div>
      <input value={title} onChange={(e) => setTitle(e.target.value)} placeholder="عنوان التقييم (اختياري)" className={inputCls} maxLength={120} />
      <textarea value={body} onChange={(e) => setBody(e.target.value)} placeholder="شاركنا تجربتك مع المنتج…" rows={3} className={inputCls} maxLength={1000} />
      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}
      <button disabled={submit.isPending} className={btnPrimary}>{submit.isPending ? 'جارٍ النشر…' : 'نشر التقييم'}</button>
      <p className="text-sm text-stone-500">يُتاح التقييم للمشترين الذين استلموا المنتج فقط، حفاظاً على مصداقية التقييمات.</p>
    </form>
  );
}
