import { useParams, Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { fetchProducts } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ErrorBox, ProductGrid, Spinner, Stars, btnSecondary } from '../components/ui';
import { errorMessage } from '../lib/utils';
import type { Store } from '../lib/types';

export default function StorePage() {
  const { slug = '' } = useParams();
  const { configured } = useAuth();

  const store = useQuery({
    queryKey: ['store', slug],
    enabled: configured,
    queryFn: async () => {
      const { data, error } = await supabase!.from('seller_stores').select('*').eq('slug', slug).maybeSingle();
      if (error) throw error;
      return data as Store | null;
    },
  });

  const products = useQuery({
    queryKey: ['store-products', store.data?.id],
    enabled: configured && Boolean(store.data?.id),
    queryFn: () => fetchProducts({ storeId: store.data!.id, pageSize: 24, sort: 'sales' }),
  });

  if (!configured) return <EmptyState title="وضع المعاينة" body="اربط قاعدة بيانات Supabase لعرض متاجر التجار." />;
  if (store.isLoading) return <Spinner label="جارٍ تحميل المتجر…" />;
  if (store.isError) return <ErrorBox message={errorMessage(store.error)} />;
  if (!store.data) return <EmptyState title="المتجر غير موجود" body="ربما أُغلق هذا المتجر أو تغيّر رابطه." action={<Link to="/products" className={btnSecondary}>تصفح المنتجات</Link>} />;

  const s = store.data;
  return (
    <div className="fade-up space-y-10">
      <section className="relative overflow-hidden rounded-3xl bg-gradient-to-l from-emerald-700 to-stone-900 text-white">
        {s.banner_url && <img src={s.banner_url} alt="" className="absolute inset-0 h-full w-full object-cover opacity-40" />}
        <div className="relative flex flex-wrap items-center gap-5 px-6 py-10 md:px-10">
          {s.logo_url
            ? <img src={s.logo_url} alt={s.name} className="h-20 w-20 rounded-2xl bg-white object-cover" />
            : <span className="flex h-20 w-20 items-center justify-center rounded-2xl bg-white/15 text-4xl">🏪</span>}
          <div>
            <h1 className="text-3xl font-black">{s.name}</h1>
            <div className="mt-1 flex flex-wrap items-center gap-3 text-emerald-50">
              <Stars value={Number(s.rating_avg)} count={s.rating_count} />
              {s.city && <span>📍 {s.city}</span>}
              {!s.is_active && <span className="rounded-full bg-red-600 px-2 py-0.5 text-sm font-bold">متجر موقوف مؤقتاً</span>}
            </div>
            {s.description && <p className="mt-2 max-w-2xl leading-relaxed text-emerald-50">{s.description}</p>}
          </div>
        </div>
      </section>

      <section>
        <h2 className="mb-5 text-2xl font-black">منتجات المتجر</h2>
        {products.isLoading ? <Spinner /> : products.data && products.data.items.length > 0 ? (
          <ProductGrid products={products.data.items} />
        ) : (
          <EmptyState title="لا منتجات منشورة بعد" body="لم ينشر هذا التاجر منتجاته بعد، تابعنا قريباً." />
        )}
      </section>
    </div>
  );
}
