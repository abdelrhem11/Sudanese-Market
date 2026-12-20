import { useMemo } from 'react';
import { useSearchParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { fetchBrands, fetchCategories, fetchProducts, type ProductFilters } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ErrorBox, ProductGrid, Spinner, btnSecondary, inputCls } from '../components/ui';
import { PageShell } from '../components/Layout';
import { errorMessage } from '../lib/utils';

const PAGE_SIZE = 12;

export default function Products() {
  const { configured } = useAuth();
  const [params, setParams] = useSearchParams();

  const filters: ProductFilters = useMemo(() => ({
    search: params.get('q') ?? undefined,
    categorySlug: params.get('category') ?? undefined,
    brandId: params.get('brand') ?? undefined,
    minPrice: params.get('min') ? Number(params.get('min')) : undefined,
    maxPrice: params.get('max') ? Number(params.get('max')) : undefined,
    inStockOnly: params.get('stock') === '1',
    featuredOnly: params.get('featured') === '1',
    sort: (params.get('sort') as ProductFilters['sort']) ?? 'newest',
    page: Math.max(1, Number(params.get('page') ?? 1)),
    pageSize: PAGE_SIZE,
  }), [params]);

  const categories = useQuery({ queryKey: ['categories'], queryFn: fetchCategories, enabled: configured });
  const brands = useQuery({ queryKey: ['brands'], queryFn: fetchBrands, enabled: configured });
  const products = useQuery({
    queryKey: ['products', filters],
    queryFn: () => fetchProducts(filters),
    enabled: configured,
  });

  function setParam(key: string, value: string) {
    const next = new URLSearchParams(params);
    if (value) next.set(key, value); else next.delete(key);
    if (key !== 'page') next.delete('page');
    setParams(next);
  }

  const totalPages = Math.max(1, Math.ceil((products.data?.total ?? 0) / PAGE_SIZE));
  const activeCategory = categories.data?.find((c) => c.slug === filters.categorySlug);

  return (
    <PageShell
      title={activeCategory ? activeCategory.name_ar : 'كل المنتجات'}
      subtitle={filters.search ? `نتائج البحث عن «${filters.search}»` : 'تصفح منتجات تجار السودان وفلتر حسب احتياجك'}
    >
      <div className="grid gap-6 lg:grid-cols-[260px_1fr]">
        {/* الفلاتر */}
        <aside className="h-fit rounded-2xl border border-stone-200 bg-white p-5 dark:border-stone-800 dark:bg-stone-900">
          <h3 className="mb-4 font-black">تصفية النتائج</h3>
          <div className="space-y-4">
            <label className="block">
              <span className="mb-1.5 block font-bold">بحث</span>
              <input defaultValue={filters.search ?? ''} key={filters.search ?? ''}
                onKeyDown={(e) => { if (e.key === 'Enter') setParam('q', (e.target as HTMLInputElement).value); }}
                placeholder="اسم المنتج…" className={inputCls} />
            </label>
            <label className="block">
              <span className="mb-1.5 block font-bold">التصنيف</span>
              <select value={filters.categorySlug ?? ''} onChange={(e) => setParam('category', e.target.value)} className={inputCls}>
                <option value="">كل التصنيفات</option>
                {(categories.data ?? []).map((c) => (
                  <option key={c.id} value={c.slug}>{c.parent_id ? '— ' : ''}{c.name_ar}</option>
                ))}
              </select>
            </label>
            <label className="block">
              <span className="mb-1.5 block font-bold">العلامة التجارية</span>
              <select value={filters.brandId ?? ''} onChange={(e) => setParam('brand', e.target.value)} className={inputCls}>
                <option value="">كل العلامات</option>
                {(brands.data ?? []).map((b) => <option key={b.id} value={b.id}>{b.name_ar}</option>)}
              </select>
            </label>
            <div className="grid grid-cols-2 gap-2">
              <label className="block">
                <span className="mb-1.5 block font-bold">السعر من</span>
                <input type="number" min="0" defaultValue={filters.minPrice ?? ''} key={`min-${filters.minPrice ?? ''}`}
                  onBlur={(e) => setParam('min', e.target.value)} placeholder="0" className={inputCls} />
              </label>
              <label className="block">
                <span className="mb-1.5 block font-bold">إلى</span>
                <input type="number" min="0" defaultValue={filters.maxPrice ?? ''} key={`max-${filters.maxPrice ?? ''}`}
                  onBlur={(e) => setParam('max', e.target.value)} placeholder="∞" className={inputCls} />
              </label>
            </div>
            <label className="flex cursor-pointer items-center gap-2 font-medium">
              <input type="checkbox" checked={Boolean(filters.inStockOnly)} onChange={(e) => setParam('stock', e.target.checked ? '1' : '')}
                className="h-5 w-5 accent-emerald-600" />
              المتوفر فقط
            </label>
            <label className="flex cursor-pointer items-center gap-2 font-medium">
              <input type="checkbox" checked={Boolean(filters.featuredOnly)} onChange={(e) => setParam('featured', e.target.checked ? '1' : '')}
                className="h-5 w-5 accent-emerald-600" />
              المنتجات المميزة فقط
            </label>
            <button onClick={() => setParams(new URLSearchParams())} className={`${btnSecondary} w-full`}>مسح كل الفلاتر</button>
          </div>
        </aside>

        {/* النتائج */}
        <div>
          <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
            <p className="font-medium text-stone-500 dark:text-stone-400">
              {configured && products.data ? `${products.data.total} منتج` : ''}
            </p>
            <label className="flex items-center gap-2 font-bold">
              الترتيب:
              <select value={filters.sort} onChange={(e) => setParam('sort', e.target.value)}
                className="rounded-xl border border-stone-300 bg-white px-3 py-2 dark:border-stone-700 dark:bg-stone-900">
                <option value="newest">الأحدث</option>
                <option value="sales">الأكثر مبيعاً</option>
                <option value="price_asc">السعر: من الأقل</option>
                <option value="price_desc">السعر: من الأعلى</option>
                <option value="rating">الأعلى تقييماً</option>
              </select>
            </label>
          </div>

          {!configured ? (
            <EmptyState title="المتجر في وضع المعاينة" body="لم يتم ربط قاعدة بيانات Supabase بعد، لذلك لا توجد منتجات لعرضها. راجع README لإكمال الإعداد." />
          ) : products.isLoading ? (
            <Spinner label="جارٍ تحميل المنتجات…" />
          ) : products.isError ? (
            <ErrorBox message={errorMessage(products.error)} />
          ) : products.data && products.data.items.length > 0 ? (
            <>
              <ProductGrid products={products.data.items} />
              {totalPages > 1 && (
                <div className="mt-8 flex items-center justify-center gap-2">
                  <button disabled={filters.page! <= 1} onClick={() => setParam('page', String(filters.page! - 1))} className={btnSecondary}>السابق</button>
                  <span className="font-bold">صفحة {filters.page} من {totalPages}</span>
                  <button disabled={filters.page! >= totalPages} onClick={() => setParam('page', String(filters.page! + 1))} className={btnSecondary}>التالي</button>
                </div>
              )}
            </>
          ) : (
            <EmptyState title="لا توجد منتجات مطابقة" body="جرّب تغيير كلمة البحث أو تخفيف الفلاتر، أو تصفح كل المنتجات."
              action={<button onClick={() => setParams(new URLSearchParams())} className={btnSecondary}>عرض كل المنتجات</button>} />
          )}
        </div>
      </div>
    </PageShell>
  );
}
