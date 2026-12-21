import type { ReactNode } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { rpc, productImage, productStock } from '../lib/api';
import { formatPrice, errorMessage } from '../lib/utils';
import type { Product } from '../lib/types';
import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';

export const btnPrimary =
  'inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-600 px-5 py-2.5 font-bold text-white transition hover:bg-emerald-700 disabled:cursor-not-allowed disabled:opacity-50';
export const btnSecondary =
  'inline-flex items-center justify-center gap-2 rounded-xl border border-stone-300 bg-white px-5 py-2.5 font-bold text-stone-700 transition hover:bg-stone-100 disabled:opacity-50 dark:border-stone-700 dark:bg-stone-900 dark:text-stone-200 dark:hover:bg-stone-800';
export const btnDanger =
  'inline-flex items-center justify-center gap-2 rounded-xl bg-red-600 px-4 py-2 font-bold text-white transition hover:bg-red-700 disabled:opacity-50';
export const inputCls =
  'w-full rounded-xl border border-stone-300 bg-white px-3.5 py-2.5 text-stone-900 outline-none transition focus:border-emerald-500 focus:ring-2 focus:ring-emerald-200 dark:border-stone-700 dark:bg-stone-900 dark:text-stone-100 dark:focus:ring-emerald-900';
export const cardCls =
  'rounded-2xl border border-stone-200 bg-white shadow-sm dark:border-stone-800 dark:bg-stone-900';

export function Spinner({ label = 'جارٍ التحميل…' }: { label?: string }) {
  return (
    <div className="flex flex-col items-center gap-3 py-16 text-stone-500 dark:text-stone-400">
      <div className="h-10 w-10 animate-spin rounded-full border-4 border-emerald-200 border-t-emerald-600" />
      <p className="font-medium">{label}</p>
    </div>
  );
}

export function EmptyState({ title, body, action }: { title: string; body?: string; action?: ReactNode }) {
  return (
    <div className="fade-up mx-auto max-w-md py-14 text-center">
      <div className="mx-auto mb-4 flex h-16 w-16 items-center justify-center rounded-full bg-emerald-50 text-3xl dark:bg-emerald-950">🛒</div>
      <h3 className="text-lg font-extrabold text-stone-800 dark:text-stone-100">{title}</h3>
      {body && <p className="mt-2 leading-relaxed text-stone-500 dark:text-stone-400">{body}</p>}
      {action && <div className="mt-5">{action}</div>}
    </div>
  );
}

export function ErrorBox({ message }: { message: string }) {
  return (
    <div className="rounded-xl border border-red-200 bg-red-50 px-4 py-3 font-medium text-red-700 dark:border-red-900 dark:bg-red-950 dark:text-red-300">
      {message}
    </div>
  );
}

export function SuccessBox({ message }: { message: string }) {
  return (
    <div className="rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 font-medium text-emerald-800 dark:border-emerald-900 dark:bg-emerald-950 dark:text-emerald-300">
      {message}
    </div>
  );
}

export function Field({ label, children, hint }: { label: string; children: ReactNode; hint?: string }) {
  return (
    <label className="block">
      <span className="mb-1.5 block font-bold text-stone-700 dark:text-stone-200">{label}</span>
      {children}
      {hint && <span className="mt-1 block text-sm text-stone-500 dark:text-stone-400">{hint}</span>}
    </label>
  );
}

export function Stars({ value, count }: { value: number; count?: number }) {
  const full = Math.round(Number(value) || 0);
  return (
    <span className="inline-flex items-center gap-1 text-sm" title={`${value} من 5`}>
      <span className="text-amber-500">{'★'.repeat(full)}{'☆'.repeat(5 - full)}</span>
      {count != null && <span className="text-stone-500 dark:text-stone-400">({count})</span>}
    </span>
  );
}

export function StatusBadge({ label, tone = 'stone' }: { label: string; tone?: 'stone' | 'emerald' | 'amber' | 'red' | 'blue' }) {
  const tones: Record<string, string> = {
    stone: 'bg-stone-100 text-stone-700 dark:bg-stone-800 dark:text-stone-200',
    emerald: 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300',
    amber: 'bg-amber-100 text-amber-800 dark:bg-amber-950 dark:text-amber-300',
    red: 'bg-red-100 text-red-700 dark:bg-red-950 dark:text-red-300',
    blue: 'bg-sky-100 text-sky-800 dark:bg-sky-950 dark:text-sky-300',
  };
  return <span className={`inline-block rounded-full px-2.5 py-0.5 text-sm font-bold ${tones[tone]}`}>{label}</span>;
}

export function SectionTitle({ title, subtitle, linkTo, linkLabel }: { title: string; subtitle?: string; linkTo?: string; linkLabel?: string }) {
  return (
    <div className="mb-5 flex items-end justify-between gap-4">
      <div>
        <h2 className="text-2xl font-black text-stone-900 dark:text-white">{title}</h2>
        {subtitle && <p className="mt-1 text-stone-500 dark:text-stone-400">{subtitle}</p>}
      </div>
      {linkTo && (
        <Link to={linkTo} className="shrink-0 font-bold text-emerald-700 hover:underline dark:text-emerald-400">
          {linkLabel ?? 'عرض الكل'} ←
        </Link>
      )}
    </div>
  );
}

export function ProductCard({ product }: { product: Product }) {
  const { user, configured } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const queryClient = useQueryClient();
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  const img = productImage(product);
  const stock = productStock(product);
  const discount = product.compare_at_price && product.compare_at_price > product.price
    ? Math.round((1 - product.price / product.compare_at_price) * 100)
    : 0;

  async function addToCart() {
    if (!configured) { setMsg('المتجر غير مرتبط بقاعدة البيانات بعد'); return; }
    if (!user) { navigate(`/login?next=${encodeURIComponent(location.pathname)}`); return; }
    setBusy(true); setMsg('');
    try {
      await rpc('add_to_cart', { p_product_id: product.id, p_variant_id: null, p_quantity: 1 });
      await queryClient.invalidateQueries({ queryKey: ['cart-items'] });
      await queryClient.invalidateQueries({ queryKey: ['cart-summary'] });
      setMsg('أُضيف إلى السلة ✓');
    } catch (e) {
      const m = errorMessage(e);
      if (m.includes('خيارات')) navigate(`/products/${product.slug}`);
      else setMsg(m);
    } finally { setBusy(false); }
  }

  return (
    <div className={`${cardCls} fade-up flex flex-col overflow-hidden transition hover:shadow-md`}>
      <Link to={`/products/${product.slug}`} className="relative block aspect-[4/3] bg-stone-100 dark:bg-stone-800">
        {img ? (
          <img src={img} alt={product.name_ar} className="h-full w-full object-cover" loading="lazy" />
        ) : (
          <div className="flex h-full items-center justify-center text-5xl">📦</div>
        )}
        {discount > 0 && (
          <span className="absolute top-2 right-2 rounded-full bg-red-600 px-2 py-0.5 text-sm font-black text-white">خصم {discount}%</span>
        )}
        {stock <= 0 && (
          <span className="absolute inset-x-0 bottom-0 bg-stone-900/70 py-1 text-center font-bold text-white">غير متوفر حالياً</span>
        )}
      </Link>
      <div className="flex flex-1 flex-col gap-1.5 p-4">
        {product.categories && <span className="text-sm font-medium text-emerald-700 dark:text-emerald-400">{product.categories.name_ar}</span>}
        <Link to={`/products/${product.slug}`} className="line-clamp-2 font-extrabold text-stone-900 hover:text-emerald-700 dark:text-white dark:hover:text-emerald-400">
          {product.name_ar}
        </Link>
        {product.seller_stores && (
          <Link to={`/store/${product.seller_stores.slug}`} className="text-sm text-stone-500 hover:underline dark:text-stone-400">
            {product.seller_stores.name}
          </Link>
        )}
        <Stars value={Number(product.rating_avg)} count={product.rating_count} />
        <div className="mt-auto flex items-baseline gap-2 pt-1">
          <span className="text-lg font-black text-emerald-700 dark:text-emerald-400">{formatPrice(product.price)}</span>
          {discount > 0 && <span className="text-sm text-stone-400 line-through">{formatPrice(product.compare_at_price)}</span>}
          {product.unit && <span className="text-sm text-stone-500">/ {product.unit}</span>}
        </div>
        <button onClick={addToCart} disabled={busy || stock <= 0} className={`${btnPrimary} mt-2 w-full`}>
          {busy ? 'جارٍ الإضافة…' : stock <= 0 ? 'غير متوفر' : 'أضف إلى السلة'}
        </button>
        {msg && <p className="text-center text-sm font-medium text-stone-600 dark:text-stone-300">{msg}</p>}
      </div>
    </div>
  );
}

export function ProductGrid({ products }: { products: Product[] }) {
  return (
    <div className="grid grid-cols-2 gap-4 md:grid-cols-3 xl:grid-cols-4">
      {products.map((p) => <ProductCard key={p.id} product={p} />)}
    </div>
  );
}
