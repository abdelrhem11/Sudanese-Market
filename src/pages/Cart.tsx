import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ErrorBox, Spinner, SuccessBox, btnPrimary, btnSecondary, cardCls, inputCls } from '../components/ui';
import { PageShell } from '../components/Layout';
import { errorMessage, formatPrice } from '../lib/utils';
import type { CartItem, CartSummary } from '../lib/types';

export async function fetchCartItems(userId: string): Promise<CartItem[]> {
  const { data: cart } = await supabase!.from('carts').select('id').eq('user_id', userId).maybeSingle();
  if (!cart) return [];
  const { data, error } = await supabase!.from('cart_items')
    .select('*, products(*, product_images(url, sort_order), seller_stores(id, slug, name)), product_variants(*)')
    .eq('cart_id', cart.id)
    .order('created_at');
  if (error) throw error;
  return (data ?? []) as unknown as CartItem[];
}

export default function Cart() {
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const [coupon, setCoupon] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const items = useQuery({
    queryKey: ['cart-items', user?.id],
    enabled: Boolean(user),
    queryFn: () => fetchCartItems(user!.id),
  });
  const summary = useQuery({
    queryKey: ['cart-summary'],
    enabled: Boolean(user),
    queryFn: () => rpc<CartSummary>('cart_summary', { p_shipping_method_id: null }),
  });

  function refresh() {
    queryClient.invalidateQueries({ queryKey: ['cart-items'] });
    queryClient.invalidateQueries({ queryKey: ['cart-summary'] });
  }

  const updateQty = useMutation({
    mutationFn: async ({ id, quantity }: { id: string; quantity: number }) => {
      const { error } = await supabase!.from('cart_items').update({ quantity }).eq('id', id);
      if (error) throw error;
    },
    onSuccess: refresh,
    onError: (e) => setErr(errorMessage(e)),
  });

  const removeItem = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase!.from('cart_items').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: refresh,
    onError: (e) => setErr(errorMessage(e)),
  });

  const applyCoupon = useMutation({
    mutationFn: (code: string) => rpc<CartSummary>('set_cart_coupon', { p_code: code }),
    onSuccess: (s) => {
      refresh();
      if (s.coupon_error) { setErr(s.coupon_error); setMsg(''); }
      else { setMsg(s.coupon_code ? `طُبّق الكوبون ${s.coupon_code} بنجاح` : 'أُزيل الكوبون'); setErr(''); }
    },
    onError: (e) => setErr(errorMessage(e)),
  });

  if (items.isLoading || summary.isLoading) return <Spinner label="جارٍ تحميل السلة…" />;
  const list = items.data ?? [];
  const s = summary.data;

  return (
    <PageShell title="🛒 سلة المشتريات" subtitle="راجع منتجاتك قبل إتمام الطلب">
      {err && <div className="mb-4"><ErrorBox message={err} /></div>}
      {msg && <div className="mb-4"><SuccessBox message={msg} /></div>}
      {list.length === 0 ? (
        <EmptyState title="سلتك فارغة" body="لم تضف أي منتج بعد. تصفح منتجات التجار والمحاصيل السودانية وابدأ التسوق."
          action={<Link to="/products" className={btnPrimary}>تصفح المنتجات</Link>} />
      ) : (
        <div className="grid gap-6 lg:grid-cols-[1fr_360px]">
          <div className="space-y-4">
            {list.map((item) => {
              const p = item.products;
              const unitPrice = item.product_variants?.price ?? p?.price ?? 0;
              const img = [...(p?.product_images ?? [])].sort((a, b) => a.sort_order - b.sort_order)[0]?.url;
              return (
                <div key={item.id} className={`${cardCls} flex gap-4 p-4`}>
                  <Link to={p ? `/products/${p.slug}` : '#'} className="h-24 w-24 shrink-0 overflow-hidden rounded-xl bg-stone-100 dark:bg-stone-800">
                    {img ? <img src={img} alt={p?.name_ar} className="h-full w-full object-cover" /> : <span className="flex h-full items-center justify-center text-4xl">📦</span>}
                  </Link>
                  <div className="min-w-0 flex-1">
                    <Link to={p ? `/products/${p.slug}` : '#'} className="font-extrabold hover:text-emerald-700 dark:hover:text-emerald-400">{p?.name_ar ?? 'منتج'}</Link>
                    {item.product_variants && <p className="text-sm text-stone-500">{item.product_variants.title}</p>}
                    {p?.seller_stores && <p className="text-sm text-stone-500">{p.seller_stores.name}</p>}
                    <div className="mt-2 flex flex-wrap items-center gap-3">
                      <div className="flex items-center rounded-lg border border-stone-300 dark:border-stone-700">
                        <button disabled={updateQty.isPending || item.quantity <= 1}
                          onClick={() => updateQty.mutate({ id: item.id, quantity: item.quantity - 1 })} className="px-2.5 py-1 font-black disabled:opacity-40">−</button>
                        <span className="w-10 text-center font-black">{item.quantity}</span>
                        <button disabled={updateQty.isPending}
                          onClick={() => updateQty.mutate({ id: item.id, quantity: item.quantity + 1 })} className="px-2.5 py-1 font-black">+</button>
                      </div>
                      <span className="font-black text-emerald-700 dark:text-emerald-400">{formatPrice(unitPrice * item.quantity)}</span>
                      <span className="text-sm text-stone-500">({formatPrice(unitPrice)} للقطعة)</span>
                      <button disabled={removeItem.isPending} onClick={() => removeItem.mutate(item.id)}
                        className="mr-auto font-bold text-red-600 hover:underline">حذف</button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>

          <aside className={`${cardCls} h-fit p-6`}>
            <h3 className="mb-4 text-lg font-black">ملخص الطلب</h3>
            <form onSubmit={(e) => { e.preventDefault(); applyCoupon.mutate(coupon.trim()); }} className="mb-5 flex gap-2">
              <input value={coupon} onChange={(e) => setCoupon(e.target.value)} placeholder="كود الخصم" className={inputCls} dir="ltr" />
              <button disabled={applyCoupon.isPending} className={`${btnSecondary} shrink-0`}>تطبيق</button>
            </form>
            {s?.coupon_code && !s.coupon_error && (
              <p className="mb-3 text-sm font-bold text-emerald-700 dark:text-emerald-400">
                الكوبون المطبق: <span dir="ltr">{s.coupon_code}</span>{' '}
                <button onClick={() => { setCoupon(''); applyCoupon.mutate(''); }} className="text-red-600 hover:underline">إزالة</button>
              </p>
            )}
            {s && (
              <dl className="space-y-2.5 font-medium">
                <div className="flex justify-between"><dt>عدد المنتجات</dt><dd>{s.item_count}</dd></div>
                <div className="flex justify-between"><dt>المجموع الفرعي</dt><dd>{formatPrice(s.subtotal)}</dd></div>
                {Number(s.discount) > 0 && <div className="flex justify-between text-emerald-700 dark:text-emerald-400"><dt>الخصم</dt><dd>−{formatPrice(s.discount)}</dd></div>}
                <div className="flex justify-between text-stone-500"><dt>الشحن</dt><dd>يُحسب عند إتمام الطلب</dd></div>
                {Number(s.tax) > 0 && <div className="flex justify-between"><dt>الضريبة</dt><dd>{formatPrice(s.tax)}</dd></div>}
                <div className="flex justify-between border-t border-stone-200 pt-3 text-lg font-black dark:border-stone-800">
                  <dt>الإجمالي التقريبي</dt><dd className="text-emerald-700 dark:text-emerald-400">{formatPrice(s.total)}</dd>
                </div>
              </dl>
            )}
            <Link to="/checkout" className={`${btnPrimary} mt-6 w-full py-3 text-lg`}>إتمام الطلب ←</Link>
            <Link to="/products" className="mt-3 block text-center font-bold text-emerald-700 hover:underline dark:text-emerald-400">متابعة التسوق</Link>
          </aside>
        </div>
      )}
    </PageShell>
  );
}
