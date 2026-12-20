import { useEffect, useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { fetchSettings, fetchShippingMethods, rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { EmptyState, ErrorBox, Field, Spinner, btnPrimary, cardCls, inputCls } from '../components/ui';
import { PageShell } from '../components/Layout';
import { errorMessage, formatPrice } from '../lib/utils';
import { SUDAN_STATES, type Address, type CartSummary, type PaymentMethod } from '../lib/types';
import { fetchCartItems } from './Cart';

export default function Checkout() {
  const { user } = useAuth();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [state, setState] = useState('');
  const [city, setCity] = useState('');
  const [area, setArea] = useState('');
  const [street, setStreet] = useState('');
  const [notes, setNotes] = useState('');
  const [shippingId, setShippingId] = useState('');
  const [payment, setPayment] = useState<PaymentMethod>('cod');
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [reference, setReference] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  const items = useQuery({ queryKey: ['cart-items', user?.id], enabled: Boolean(user), queryFn: () => fetchCartItems(user!.id) });
  const shipping = useQuery({ queryKey: ['shipping-methods'], queryFn: fetchShippingMethods });
  const settings = useQuery({ queryKey: ['settings'], queryFn: fetchSettings });
  const addresses = useQuery({
    queryKey: ['addresses', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data, error } = await supabase!.from('addresses').select('*').eq('user_id', user!.id).order('is_default', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Address[];
    },
  });
  const summary = useQuery({
    queryKey: ['cart-summary', shippingId],
    enabled: Boolean(user),
    queryFn: () => rpc<CartSummary>('cart_summary', { p_shipping_method_id: shippingId || null }),
  });

  useEffect(() => {
    if (user) {
      setEmail(user.email ?? '');
      setName((user.user_metadata?.full_name as string) ?? '');
      setPhone((user.user_metadata?.phone as string) ?? '');
    }
  }, [user]);

  useEffect(() => {
    if (!shippingId && shipping.data && shipping.data.length > 0) setShippingId(shipping.data[0].id);
  }, [shipping.data, shippingId]);

  const paymentMethods = (settings.data?.payment_methods ?? { cod: true, bank_transfer: true }) as Record<string, boolean>;
  const bank = (settings.data?.bank_transfer ?? {}) as Record<string, string>;

  function applyAddress(a: Address) {
    setName(a.recipient_name); setPhone(a.phone); setState(a.state); setCity(a.city);
    setArea(a.area ?? ''); setStreet(a.street ?? '');
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!user) return;
    if (!shippingId) { setErr('اختر طريقة الشحن.'); return; }
    setBusy(true); setErr('');
    try {
      const result = await rpc<{ order_id: string; order_number: string }>('place_order', {
        p_customer_name: name.trim(),
        p_customer_phone: phone.trim(),
        p_customer_email: email.trim() || null,
        p_address: {
          recipient_name: name.trim(), phone: phone.trim(), state, city: city.trim(),
          area: area.trim() || null, street: street.trim() || null, notes: notes.trim() || null,
        },
        p_shipping_method_id: shippingId,
        p_payment_method: payment,
        p_notes: notes.trim() || null,
      });
      queryClient.invalidateQueries({ queryKey: ['cart-items'] });
      queryClient.invalidateQueries({ queryKey: ['cart-summary'] });
      queryClient.invalidateQueries({ queryKey: ['orders'] });

      if (payment === 'bank_transfer' && proofFile) {
        try {
          const ext = proofFile.name.split('.').pop() ?? 'jpg';
          const path = `${user.id}/${result.order_id}-${Date.now()}.${ext}`;
          const { error: upErr } = await supabase!.storage.from('payment-proofs').upload(path, proofFile);
          if (upErr) throw upErr;
          await rpc('submit_payment_proof', {
            p_order_id: result.order_id, p_proof_path: path, p_reference: reference.trim() || null,
          });
        } catch {
          // الطلب أُنشئ بنجاح؛ يمكن رفع الإثبات من صفحة تفاصيل الطلب
        }
      }
      navigate(`/account/orders/${result.order_id}?placed=1`);
    } catch (e2) {
      setErr(errorMessage(e2));
    } finally {
      setBusy(false);
    }
  }

  if (items.isLoading) return <Spinner label="جارٍ تجهيز إتمام الطلب…" />;
  if (!items.data || items.data.length === 0) {
    return (
      <PageShell title="إتمام الطلب">
        <EmptyState title="سلتك فارغة" body="أضف منتجات إلى السلة أولاً ثم عد لإتمام الطلب."
          action={<Link to="/products" className={btnPrimary}>تصفح المنتجات</Link>} />
      </PageShell>
    );
  }

  const s = summary.data;
  return (
    <PageShell title="إتمام الطلب" subtitle="أدخل عنوان التوصيل واختر طريقة الدفع">
      <form onSubmit={onSubmit} className="grid gap-6 lg:grid-cols-[1fr_360px]">
        <div className="space-y-6">
          {addresses.data && addresses.data.length > 0 && (
            <section className={`${cardCls} p-6`}>
              <h3 className="mb-3 font-black">عناويني المحفوظة</h3>
              <div className="flex flex-wrap gap-2">
                {addresses.data.map((a) => (
                  <button type="button" key={a.id} onClick={() => applyAddress(a)}
                    className="rounded-xl border border-stone-300 px-4 py-2 font-bold hover:border-emerald-500 dark:border-stone-700">
                    {a.label || a.city} — {a.state}، {a.city}{a.is_default ? ' (الافتراضي)' : ''}
                  </button>
                ))}
              </div>
            </section>
          )}

          <section className={`${cardCls} p-6`}>
            <h3 className="mb-4 font-black">بيانات المستلم والعنوان</h3>
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="الاسم الكامل"><input required value={name} onChange={(e) => setName(e.target.value)} className={inputCls} /></Field>
              <Field label="رقم الهاتف" hint="مثال: +249912345678">
                <input required dir="ltr" className={`${inputCls} text-left`} value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="+2499xxxxxxxx" />
              </Field>
              <Field label="البريد الإلكتروني"><input type="email" dir="ltr" className={`${inputCls} text-left`} value={email} onChange={(e) => setEmail(e.target.value)} /></Field>
              <Field label="الولاية">
                <select required value={state} onChange={(e) => setState(e.target.value)} className={inputCls}>
                  <option value="">اختر الولاية…</option>
                  {SUDAN_STATES.map((st) => <option key={st} value={st}>{st}</option>)}
                </select>
              </Field>
              <Field label="المدينة"><input required value={city} onChange={(e) => setCity(e.target.value)} placeholder="مثال: أم درمان" className={inputCls} /></Field>
              <Field label="الحي / المنطقة"><input value={area} onChange={(e) => setArea(e.target.value)} className={inputCls} /></Field>
              <Field label="الشارع / علامة مميزة"><input value={street} onChange={(e) => setStreet(e.target.value)} className={inputCls} /></Field>
              <Field label="ملاحظات الطلب"><input value={notes} onChange={(e) => setNotes(e.target.value)} placeholder="أي تعليمات للتوصيل…" className={inputCls} /></Field>
            </div>
          </section>

          <section className={`${cardCls} p-6`}>
            <h3 className="mb-4 font-black">طريقة الشحن</h3>
            {shipping.isLoading ? <Spinner /> : shipping.data && shipping.data.length > 0 ? (
              <div className="space-y-3">
                {shipping.data.map((m) => (
                  <label key={m.id} className={`flex cursor-pointer items-center gap-3 rounded-xl border p-4 transition ${shippingId === m.id ? 'border-emerald-600 bg-emerald-50 dark:bg-emerald-950' : 'border-stone-200 dark:border-stone-800'}`}>
                    <input type="radio" name="shipping" checked={shippingId === m.id} onChange={() => setShippingId(m.id)} className="h-5 w-5 accent-emerald-600" />
                    <span className="flex-1">
                      <span className="block font-extrabold">{m.name_ar}</span>
                      {m.description && <span className="block text-sm text-stone-500">{m.description}</span>}
                      {m.estimated_days && <span className="block text-sm text-stone-500">المدة المتوقعة: {m.estimated_days}</span>}
                    </span>
                    <span className="font-black text-emerald-700 dark:text-emerald-400">
                      {Number(m.base_fee) === 0 ? 'مجاني' : formatPrice(m.base_fee)}
                    </span>
                  </label>
                ))}
              </div>
            ) : (
              <p className="font-medium text-stone-500">لا توجد طرق شحن مفعلة حالياً، تواصل مع إدارة المنصة.</p>
            )}
          </section>

          <section className={`${cardCls} p-6`}>
            <h3 className="mb-4 font-black">طريقة الدفع</h3>
            <div className="space-y-3">
              {paymentMethods.cod !== false && (
                <label className={`flex cursor-pointer items-center gap-3 rounded-xl border p-4 ${payment === 'cod' ? 'border-emerald-600 bg-emerald-50 dark:bg-emerald-950' : 'border-stone-200 dark:border-stone-800'}`}>
                  <input type="radio" name="payment" checked={payment === 'cod'} onChange={() => setPayment('cod')} className="h-5 w-5 accent-emerald-600" />
                  <span><span className="block font-extrabold">💵 الدفع عند الاستلام</span>
                  <span className="block text-sm text-stone-500">ادفع نقداً عند وصول طلبك</span></span>
                </label>
              )}
              {paymentMethods.bank_transfer !== false && (
                <label className={`flex cursor-pointer items-center gap-3 rounded-xl border p-4 ${payment === 'bank_transfer' ? 'border-emerald-600 bg-emerald-50 dark:bg-emerald-950' : 'border-stone-200 dark:border-stone-800'}`}>
                  <input type="radio" name="payment" checked={payment === 'bank_transfer'} onChange={() => setPayment('bank_transfer')} className="h-5 w-5 accent-emerald-600" />
                  <span><span className="block font-extrabold">🏦 تحويل بنكي / بنكيك</span>
                  <span className="block text-sm text-stone-500">حوّل المبلغ وارفع إثبات التحويل ليراجعه فريق المنصة</span></span>
                </label>
              )}
            </div>

            {payment === 'bank_transfer' && (
              <div className="mt-4 space-y-4 rounded-xl bg-stone-50 p-4 dark:bg-stone-800/60">
                {(bank.bank_name || bank.account_number) ? (
                  <dl className="space-y-1 font-medium">
                    {bank.bank_name && <div className="flex gap-2"><dt className="font-bold">البنك:</dt><dd>{bank.bank_name}</dd></div>}
                    {bank.account_name && <div className="flex gap-2"><dt className="font-bold">اسم الحساب:</dt><dd>{bank.account_name}</dd></div>}
                    {bank.account_number && <div className="flex gap-2"><dt className="font-bold">رقم الحساب:</dt><dd dir="ltr">{bank.account_number}</dd></div>}
                    {bank.instructions && <p className="text-stone-600 dark:text-stone-300">{bank.instructions}</p>}
                  </dl>
                ) : (
                  <p className="font-medium text-stone-600 dark:text-stone-300">
                    بيانات الحساب البنكي ستظهر هنا بعد ضبطها من لوحة الإدارة. يمكنك إتمام الطلب الآن ورفع إثبات التحويل لاحقاً من صفحة الطلب.
                  </p>
                )}
                <Field label="إثبات التحويل (صورة أو PDF)" hint="يمكنك رفعه الآن أو لاحقاً من صفحة تفاصيل الطلب">
                  <input type="file" accept="image/*,.pdf" onChange={(e) => setProofFile(e.target.files?.[0] ?? null)} className={inputCls} />
                </Field>
                <Field label="رقم العملية / المرجع (اختياري)">
                  <input value={reference} onChange={(e) => setReference(e.target.value)} className={inputCls} dir="ltr" />
                </Field>
              </div>
            )}
          </section>
        </div>

        <aside className={`${cardCls} h-fit p-6`}>
          <h3 className="mb-4 text-lg font-black">مراجعة الطلب</h3>
          <ul className="mb-4 space-y-2.5">
            {items.data.map((item) => (
              <li key={item.id} className="flex justify-between gap-2 font-medium">
                <span className="min-w-0">
                  {item.products?.name_ar ?? 'منتج'}
                  {item.product_variants && <span className="text-stone-500"> ({item.product_variants.title})</span>}
                  <span className="text-stone-500"> × {item.quantity}</span>
                </span>
                <span className="shrink-0 font-bold">{formatPrice((item.product_variants?.price ?? item.products?.price ?? 0) * item.quantity)}</span>
              </li>
            ))}
          </ul>
          {s && (
            <dl className="space-y-2.5 border-t border-stone-200 pt-4 font-medium dark:border-stone-800">
              <div className="flex justify-between"><dt>المجموع الفرعي</dt><dd>{formatPrice(s.subtotal)}</dd></div>
              {Number(s.discount) > 0 && <div className="flex justify-between text-emerald-700 dark:text-emerald-400"><dt>الخصم{s.coupon_code ? ` (${s.coupon_code})` : ''}</dt><dd>−{formatPrice(s.discount)}</dd></div>}
              <div className="flex justify-between"><dt>الشحن{s.shipping_method_name ? ` — ${s.shipping_method_name}` : ''}</dt><dd>{Number(s.shipping) === 0 ? 'مجاني' : formatPrice(s.shipping)}</dd></div>
              {Number(s.tax) > 0 && <div className="flex justify-between"><dt>الضريبة</dt><dd>{formatPrice(s.tax)}</dd></div>}
              <div className="flex justify-between border-t border-stone-200 pt-3 text-lg font-black dark:border-stone-800">
                <dt>الإجمالي</dt><dd className="text-emerald-700 dark:text-emerald-400">{formatPrice(s.total)}</dd>
              </div>
            </dl>
          )}
          {s?.coupon_error && <div className="mt-3"><ErrorBox message={s.coupon_error} /></div>}
          {err && <div className="mt-3"><ErrorBox message={err} /></div>}
          <button type="submit" disabled={busy} className={`${btnPrimary} mt-6 w-full py-3.5 text-lg`}>
            {busy ? 'جارٍ تأكيد الطلب…' : 'تأكيد الطلب ✓'}
          </button>
          <p className="mt-3 text-center text-sm text-stone-500">
            بتأكيد الطلب أنت توافق على <Link to="/page/terms" className="font-bold text-emerald-700 hover:underline dark:text-emerald-400">الشروط والأحكام</Link>
          </p>
        </aside>
      </form>
    </PageShell>
  );
}
