import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { Link, NavLink, Outlet, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import {
  EmptyState, ErrorBox, Field, ProductGrid, Spinner, StatusBadge, SuccessBox,
  btnDanger, btnPrimary, btnSecondary, cardCls, inputCls,
} from '../components/ui';
import { PageShell } from '../components/Layout';
import { errorMessage, formatDate, formatPrice } from '../lib/utils';
import {
  ORDER_STATUS_AR, PAYMENT_STATUS_AR, SUDAN_STATES,
  type Address, type Order, type OrderAddress, type OrderItem, type OrderStatusHistory, type Payment, type Product, type Profile,
} from '../lib/types';

export function AccountLayout() {
  const { user, isStaff, roles } = useAuth();
  const linkCls = ({ isActive }: { isActive: boolean }) =>
    `block rounded-xl px-4 py-2.5 font-bold transition ${isActive ? 'bg-emerald-600 text-white' : 'hover:bg-stone-100 dark:hover:bg-stone-800'}`;
  return (
    <PageShell title="حسابي" subtitle={user?.email ?? undefined}>
      <div className="grid gap-6 lg:grid-cols-[240px_1fr]">
        <aside className={`${cardCls} h-fit p-3`}>
          <nav className="space-y-1">
            <NavLink to="/account" end className={linkCls}>👤 الملف الشخصي</NavLink>
            <NavLink to="/account/orders" className={linkCls}>📦 طلباتي</NavLink>
            <NavLink to="/account/addresses" className={linkCls}>📍 عناويني</NavLink>
            <NavLink to="/account/wishlist" className={linkCls}>♥ المفضلة</NavLink>
            <NavLink to="/seller" className={linkCls}>{roles.includes('seller') ? '🏪 متجري' : '🏪 بِع على سوقنا'}</NavLink>
            {isStaff && <NavLink to="/admin" className={linkCls}>🛠️ لوحة الإدارة</NavLink>}
          </nav>
        </aside>
        <div><Outlet /></div>
      </div>
    </PageShell>
  );
}

export function ProfilePage() {
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');
  const [newPassword, setNewPassword] = useState('');

  const profile = useQuery({
    queryKey: ['profile', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data, error } = await supabase!.from('profiles').select('*').eq('user_id', user!.id).maybeSingle();
      if (error) throw error;
      return data as Profile | null;
    },
  });

  useEffect(() => {
    if (profile.data) { setFullName(profile.data.full_name ?? ''); setPhone(profile.data.phone ?? ''); }
  }, [profile.data]);

  const save = useMutation({
    mutationFn: async () => {
      const payload = { user_id: user!.id, email: user!.email ?? null, full_name: fullName.trim() || null, phone: phone.trim() || null };
      const { error } = profile.data
        ? await supabase!.from('profiles').update(payload).eq('user_id', user!.id)
        : await supabase!.from('profiles').insert(payload);
      if (error) throw error;
    },
    onSuccess: () => { setMsg('حُفظ الملف الشخصي بنجاح.'); setErr(''); queryClient.invalidateQueries({ queryKey: ['profile'] }); },
    onError: (e) => setErr(errorMessage(e)),
  });

  const changePassword = useMutation({
    mutationFn: async () => {
      if (newPassword.length < 8) throw new Error('كلمة المرور يجب أن تكون 8 أحرف على الأقل.');
      const { error } = await supabase!.auth.updateUser({ password: newPassword });
      if (error) throw error;
    },
    onSuccess: () => { setMsg('تم تغيير كلمة المرور.'); setErr(''); setNewPassword(''); },
    onError: (e) => setErr(errorMessage(e)),
  });

  if (profile.isLoading) return <Spinner />;
  return (
    <div className="space-y-6">
      <section className={`${cardCls} p-6`}>
        <h2 className="mb-4 text-xl font-black">الملف الشخصي</h2>
        <form onSubmit={(e) => { e.preventDefault(); save.mutate(); }} className="grid gap-4 sm:grid-cols-2">
          <Field label="الاسم الكامل"><input value={fullName} onChange={(e) => setFullName(e.target.value)} className={inputCls} /></Field>
          <Field label="رقم الهاتف"><input dir="ltr" className={`${inputCls} text-left`} value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="+2499xxxxxxxx" /></Field>
          <Field label="البريد الإلكتروني"><input disabled dir="ltr" className={`${inputCls} text-left opacity-60`} value={user?.email ?? ''} /></Field>
          <div className="flex items-end"><button disabled={save.isPending} className={btnPrimary}>{save.isPending ? 'جارٍ الحفظ…' : 'حفظ التغييرات'}</button></div>
        </form>
      </section>
      <section className={`${cardCls} p-6`}>
        <h2 className="mb-4 text-xl font-black">تغيير كلمة المرور</h2>
        <form onSubmit={(e) => { e.preventDefault(); changePassword.mutate(); }} className="flex flex-wrap items-end gap-3">
          <div className="min-w-64 flex-1">
            <Field label="كلمة المرور الجديدة"><input type="password" dir="ltr" className={`${inputCls} text-left`} value={newPassword} onChange={(e) => setNewPassword(e.target.value)} placeholder="••••••••" /></Field>
          </div>
          <button disabled={changePassword.isPending} className={btnSecondary}>{changePassword.isPending ? 'جارٍ التغيير…' : 'تغيير'}</button>
        </form>
      </section>
      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}
    </div>
  );
}

const emptyAddress = { label: '', recipient_name: '', phone: '', state: '', city: '', area: '', street: '', notes: '', is_default: false };

export function AddressesPage() {
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const [form, setForm] = useState(emptyAddress);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [err, setErr] = useState('');

  const addresses = useQuery({
    queryKey: ['addresses', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data, error } = await supabase!.from('addresses').select('*').eq('user_id', user!.id).order('is_default', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Address[];
    },
  });

  function refresh() { queryClient.invalidateQueries({ queryKey: ['addresses'] }); }

  const save = useMutation({
    mutationFn: async () => {
      const payload = {
        user_id: user!.id,
        label: form.label.trim() || null,
        recipient_name: form.recipient_name.trim(),
        phone: form.phone.trim(),
        state: form.state,
        city: form.city.trim(),
        area: form.area.trim() || null,
        street: form.street.trim() || null,
        notes: form.notes.trim() || null,
        is_default: form.is_default,
      };
      if (payload.is_default) {
        await supabase!.from('addresses').update({ is_default: false }).eq('user_id', user!.id);
      }
      const { error } = editingId
        ? await supabase!.from('addresses').update(payload).eq('id', editingId)
        : await supabase!.from('addresses').insert(payload);
      if (error) throw error;
    },
    onSuccess: () => { refresh(); setForm(emptyAddress); setEditingId(null); setErr(''); },
    onError: (e) => setErr(errorMessage(e)),
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase!.from('addresses').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: refresh,
    onError: (e) => setErr(errorMessage(e)),
  });

  if (addresses.isLoading) return <Spinner />;
  return (
    <div className="space-y-6">
      <section className={`${cardCls} p-6`}>
        <h2 className="mb-4 text-xl font-black">{editingId ? 'تعديل العنوان' : 'إضافة عنوان جديد'}</h2>
        <form onSubmit={(e: FormEvent) => { e.preventDefault(); save.mutate(); }} className="grid gap-4 sm:grid-cols-2">
          <Field label="اسم العنوان (المنزل، العمل…)"><input value={form.label} onChange={(e) => setForm({ ...form, label: e.target.value })} className={inputCls} /></Field>
          <Field label="اسم المستلم"><input required value={form.recipient_name} onChange={(e) => setForm({ ...form, recipient_name: e.target.value })} className={inputCls} /></Field>
          <Field label="رقم الهاتف"><input required dir="ltr" className={`${inputCls} text-left`} value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} /></Field>
          <Field label="الولاية">
            <select required value={form.state} onChange={(e) => setForm({ ...form, state: e.target.value })} className={inputCls}>
              <option value="">اختر الولاية…</option>
              {SUDAN_STATES.map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
          </Field>
          <Field label="المدينة"><input required value={form.city} onChange={(e) => setForm({ ...form, city: e.target.value })} className={inputCls} /></Field>
          <Field label="الحي / المنطقة"><input value={form.area} onChange={(e) => setForm({ ...form, area: e.target.value })} className={inputCls} /></Field>
          <Field label="الشارع / علامة مميزة"><input value={form.street} onChange={(e) => setForm({ ...form, street: e.target.value })} className={inputCls} /></Field>
          <label className="flex cursor-pointer items-center gap-2 self-end pb-2 font-medium">
            <input type="checkbox" checked={form.is_default} onChange={(e) => setForm({ ...form, is_default: e.target.checked })} className="h-5 w-5 accent-emerald-600" />
            العنوان الافتراضي
          </label>
          <div className="flex gap-2 sm:col-span-2">
            <button disabled={save.isPending} className={btnPrimary}>{save.isPending ? 'جارٍ الحفظ…' : editingId ? 'حفظ التعديل' : 'إضافة العنوان'}</button>
            {editingId && <button type="button" onClick={() => { setEditingId(null); setForm(emptyAddress); }} className={btnSecondary}>إلغاء</button>}
          </div>
        </form>
        {err && <div className="mt-4"><ErrorBox message={err} /></div>}
      </section>

      {addresses.data && addresses.data.length > 0 ? (
        <div className="grid gap-4 sm:grid-cols-2">
          {addresses.data.map((a) => (
            <article key={a.id} className={`${cardCls} p-5`}>
              <div className="flex items-center justify-between">
                <h3 className="font-extrabold">{a.label || a.city}</h3>
                {a.is_default && <StatusBadge label="الافتراضي" tone="emerald" />}
              </div>
              <p className="mt-2 leading-relaxed text-stone-600 dark:text-stone-300">
                {a.recipient_name} — <span dir="ltr">{a.phone}</span><br />
                {a.state}، {a.city}{a.area ? `، ${a.area}` : ''}{a.street ? `، ${a.street}` : ''}
              </p>
              <div className="mt-4 flex gap-2">
                <button className={btnSecondary} onClick={() => {
                  setEditingId(a.id);
                  setForm({ label: a.label ?? '', recipient_name: a.recipient_name, phone: a.phone, state: a.state, city: a.city, area: a.area ?? '', street: a.street ?? '', notes: a.notes ?? '', is_default: a.is_default });
                  window.scrollTo({ top: 0, behavior: 'smooth' });
                }}>تعديل</button>
                <button className={btnDanger} disabled={remove.isPending} onClick={() => { if (confirm('حذف هذا العنوان؟')) remove.mutate(a.id); }}>حذف</button>
              </div>
            </article>
          ))}
        </div>
      ) : (
        <EmptyState title="لا عناوين محفوظة" body="أضف عنوان توصيلك لتسريع إتمام طلباتك القادمة." />
      )}
    </div>
  );
}

export function orderStatusTone(status: Order['status']): 'stone' | 'emerald' | 'amber' | 'red' | 'blue' {
  switch (status) {
    case 'delivered': case 'paid': return 'emerald';
    case 'cancelled': case 'refunded': return 'red';
    case 'awaiting_payment': case 'pending': return 'amber';
    case 'shipped': case 'processing': return 'blue';
    default: return 'stone';
  }
}

export function OrdersPage() {
  const { user } = useAuth();
  const orders = useQuery({
    queryKey: ['orders', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data, error } = await supabase!.from('orders').select('*').eq('user_id', user!.id).order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Order[];
    },
  });
  if (orders.isLoading) return <Spinner label="جارٍ تحميل طلباتك…" />;
  if (orders.isError) return <ErrorBox message={errorMessage(orders.error)} />;
  if (!orders.data || orders.data.length === 0) {
    return <EmptyState title="لا طلبات بعد" body="عند إتمام أول طلب سيظهر هنا مع حالته وتفاصيله." action={<Link to="/products" className={btnPrimary}>ابدأ التسوق</Link>} />;
  }
  return (
    <div className="space-y-4">
      {orders.data.map((o) => (
        <Link key={o.id} to={`/account/orders/${o.id}`} className={`${cardCls} flex flex-wrap items-center gap-4 p-5 transition hover:shadow-md`}>
          <div className="min-w-40">
            <div className="font-black" dir="ltr">{o.order_number}</div>
            <div className="text-sm text-stone-500">{formatDate(o.created_at)}</div>
          </div>
          <StatusBadge label={ORDER_STATUS_AR[o.status]} tone={orderStatusTone(o.status)} />
          <span className="text-sm font-medium text-stone-500">
            {o.payment_method === 'cod' ? 'دفع عند الاستلام' : 'تحويل بنكي'} — {PAYMENT_STATUS_AR[o.payment_status]}
          </span>
          <span className="mr-auto text-lg font-black text-emerald-700 dark:text-emerald-400">{formatPrice(o.grand_total)}</span>
        </Link>
      ))}
    </div>
  );
}

export function OrderDetailPage() {
  const { id = '' } = useParams();
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const [proofFile, setProofFile] = useState<File | null>(null);
  const [reference, setReference] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const detail = useQuery({
    queryKey: ['order', id],
    queryFn: async () => {
      const [order, items, address, history, payment] = await Promise.all([
        supabase!.from('orders').select('*').eq('id', id).maybeSingle(),
        supabase!.from('order_items').select('*').eq('order_id', id),
        supabase!.from('order_addresses').select('*').eq('order_id', id).maybeSingle(),
        supabase!.from('order_status_history').select('*').eq('order_id', id).order('created_at'),
        supabase!.from('payments').select('*').eq('order_id', id).maybeSingle(),
      ]);
      if (order.error) throw order.error;
      return {
        order: order.data as Order | null,
        items: (items.data ?? []) as OrderItem[],
        address: address.data as OrderAddress | null,
        history: (history.data ?? []) as OrderStatusHistory[],
        payment: payment.data as Payment | null,
      };
    },
  });

  function refresh() {
    queryClient.invalidateQueries({ queryKey: ['order', id] });
    queryClient.invalidateQueries({ queryKey: ['orders'] });
  }

  const cancel = useMutation({
    mutationFn: () => rpc('cancel_my_order', { p_order_id: id }),
    onSuccess: () => { setMsg('أُلغي الطلب.'); refresh(); },
    onError: (e) => setErr(errorMessage(e)),
  });
  const confirmReceived = useMutation({
    mutationFn: () => rpc('confirm_order_received', { p_order_id: id }),
    onSuccess: () => { setMsg('شكراً لتأكيد الاستلام! يمكنك الآن تقييم منتجاتك.'); refresh(); },
    onError: (e) => setErr(errorMessage(e)),
  });
  const uploadProof = useMutation({
    mutationFn: async () => {
      if (!proofFile || !user) throw new Error('اختر ملف إثبات التحويل أولاً.');
      const ext = proofFile.name.split('.').pop() ?? 'jpg';
      const path = `${user.id}/${id}-${Date.now()}.${ext}`;
      const { error: upErr } = await supabase!.storage.from('payment-proofs').upload(path, proofFile);
      if (upErr) throw upErr;
      await rpc('submit_payment_proof', { p_order_id: id, p_proof_path: path, p_reference: reference.trim() || null });
    },
    onSuccess: () => { setMsg('رُفع إثبات التحويل، وسيراجعه فريق المنصة قريباً.'); setErr(''); refresh(); },
    onError: (e) => setErr(errorMessage(e)),
  });

  if (detail.isLoading) return <Spinner label="جارٍ تحميل الطلب…" />;
  if (detail.isError) return <ErrorBox message={errorMessage(detail.error)} />;
  const { order: o, items, address, history, payment } = detail.data!;
  if (!o) return <EmptyState title="الطلب غير موجود" action={<Link to="/account/orders" className={btnSecondary}>عودة لطلباتي</Link>} />;

  const canUploadProof = o.payment_method === 'bank_transfer' && o.status === 'awaiting_payment'
    && payment && (payment.status === 'pending' || payment.status === 'rejected');

  return (
    <div className="space-y-6">
      {params.get('placed') === '1' && <SuccessBox message={`🎉 تم استلام طلبك بنجاح! رقم الطلب ${o.order_number}`} />}
      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}

      <section className={`${cardCls} p-6`}>
        <div className="flex flex-wrap items-center gap-3">
          <h2 className="text-xl font-black">طلب <span dir="ltr">{o.order_number}</span></h2>
          <StatusBadge label={ORDER_STATUS_AR[o.status]} tone={orderStatusTone(o.status)} />
          <span className="text-stone-500">{formatDate(o.created_at)}</span>
          <div className="mr-auto flex gap-2">
            {(o.status === 'pending' || o.status === 'awaiting_payment') && o.payment_status !== 'paid' && (
              <button disabled={cancel.isPending} onClick={() => { if (confirm('إلغاء هذا الطلب؟')) cancel.mutate(); }} className={btnDanger}>إلغاء الطلب</button>
            )}
            {o.status === 'shipped' && (
              <button disabled={confirmReceived.isPending} onClick={() => confirmReceived.mutate()} className={btnPrimary}>✓ تأكيد الاستلام</button>
            )}
          </div>
        </div>

        <ul className="mt-5 divide-y divide-stone-100 dark:divide-stone-800">
          {items.map((item) => (
            <li key={item.id} className="flex items-center gap-4 py-3">
              {item.image_url
                ? <img src={item.image_url} alt={item.product_name} className="h-14 w-14 rounded-xl object-cover" />
                : <span className="flex h-14 w-14 items-center justify-center rounded-xl bg-stone-100 text-2xl dark:bg-stone-800">📦</span>}
              <div className="min-w-0 flex-1">
                <div className="font-extrabold">{item.product_name}</div>
                {item.variant_title && <div className="text-sm text-stone-500">{item.variant_title}</div>}
                <div className="text-sm text-stone-500">{formatPrice(item.unit_price)} × {item.quantity}</div>
              </div>
              <span className="font-black">{formatPrice(item.line_total)}</span>
            </li>
          ))}
        </ul>

        <dl className="mt-4 space-y-2 border-t border-stone-200 pt-4 font-medium dark:border-stone-800">
          <div className="flex justify-between"><dt>المجموع الفرعي</dt><dd>{formatPrice(o.subtotal)}</dd></div>
          {Number(o.discount_total) > 0 && <div className="flex justify-between text-emerald-700 dark:text-emerald-400"><dt>الخصم{o.coupon_code ? ` (${o.coupon_code})` : ''}</dt><dd>−{formatPrice(o.discount_total)}</dd></div>}
          <div className="flex justify-between"><dt>الشحن{o.shipping_method_name ? ` — ${o.shipping_method_name}` : ''}</dt><dd>{Number(o.shipping_total) === 0 ? 'مجاني' : formatPrice(o.shipping_total)}</dd></div>
          {Number(o.tax_total) > 0 && <div className="flex justify-between"><dt>الضريبة</dt><dd>{formatPrice(o.tax_total)}</dd></div>}
          <div className="flex justify-between text-lg font-black"><dt>الإجمالي</dt><dd className="text-emerald-700 dark:text-emerald-400">{formatPrice(o.grand_total)}</dd></div>
          <div className="flex justify-between"><dt>طريقة الدفع</dt><dd>{o.payment_method === 'cod' ? 'الدفع عند الاستلام' : 'تحويل بنكي'} — {PAYMENT_STATUS_AR[o.payment_status]}</dd></div>
        </dl>
      </section>

      {canUploadProof && (
        <section className={`${cardCls} border-amber-300 p-6 dark:border-amber-800`}>
          <h3 className="mb-2 font-black">🏦 رفع إثبات التحويل البنكي</h3>
          <p className="mb-4 text-stone-600 dark:text-stone-300">
            {payment?.status === 'rejected'
              ? `تعذّر اعتماد الإثبات السابق${payment.review_note ? `: ${payment.review_note}` : ''}. ارفع إثباتاً جديداً.`
              : 'حوّل إجمالي الطلب ثم ارفع صورة الإثبات هنا ليراجعه فريق المنصة ويعتمد الدفع.'}
          </p>
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="ملف الإثبات (صورة أو PDF)">
              <input type="file" accept="image/*,.pdf" onChange={(e) => setProofFile(e.target.files?.[0] ?? null)} className={inputCls} />
            </Field>
            <Field label="رقم العملية / المرجع (اختياري)">
              <input value={reference} onChange={(e) => setReference(e.target.value)} className={inputCls} dir="ltr" />
            </Field>
          </div>
          <button disabled={uploadProof.isPending || !proofFile} onClick={() => uploadProof.mutate()} className={`${btnPrimary} mt-4`}>
            {uploadProof.isPending ? 'جارٍ الرفع…' : 'رفع الإثبات'}
          </button>
        </section>
      )}
      {payment?.status === 'awaiting_review' && (
        <SuccessBox message="إثبات التحويل قيد المراجعة من فريق المنصة، وسيصلك إشعار عند اعتماده." />
      )}

      <div className="grid gap-6 md:grid-cols-2">
        {address && (
          <section className={`${cardCls} p-6`}>
            <h3 className="mb-3 font-black">📍 عنوان التوصيل</h3>
            <p className="leading-relaxed text-stone-600 dark:text-stone-300">
              {address.recipient_name} — <span dir="ltr">{address.phone}</span><br />
              {address.state}، {address.city}{address.area ? `، ${address.area}` : ''}{address.street ? `، ${address.street}` : ''}
              {address.notes && <><br />ملاحظات: {address.notes}</>}
            </p>
          </section>
        )}
        <section className={`${cardCls} p-6`}>
          <h3 className="mb-3 font-black">سجل حالة الطلب</h3>
          <ol className="space-y-3">
            {history.map((h) => (
              <li key={h.id} className="flex gap-3">
                <span className="mt-1.5 h-2.5 w-2.5 shrink-0 rounded-full bg-emerald-600" />
                <div>
                  <span className="font-extrabold">{ORDER_STATUS_AR[h.status]}</span>
                  {h.note && <span className="text-stone-500"> — {h.note}</span>}
                  <div className="text-sm text-stone-400">{formatDate(h.created_at)}</div>
                </div>
              </li>
            ))}
          </ol>
        </section>
      </div>

      <button onClick={() => navigate('/account/orders')} className={btnSecondary}>← عودة لطلباتي</button>
    </div>
  );
}

export function WishlistPage() {
  const { user } = useAuth();
  const wishlist = useQuery({
    queryKey: ['wishlist', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data: list } = await supabase!.from('wishlists').select('id').eq('user_id', user!.id).maybeSingle();
      if (!list) return [] as Product[];
      const { data, error } = await supabase!.from('wishlist_items')
        .select('product_id, products(*, product_images(url, sort_order), inventory(variant_id, quantity), seller_stores(id, slug, name, city, rating_avg, rating_count), categories(id, slug, name_ar))')
        .eq('wishlist_id', list.id)
        .order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []).map((r: { products: unknown }) => r.products).filter(Boolean) as Product[];
    },
  });
  if (wishlist.isLoading) return <Spinner />;
  if (!wishlist.data || wishlist.data.length === 0) {
    return <EmptyState title="المفضلة فارغة" body="اضغط ♥ على أي منتج لحفظه هنا والعودة إليه لاحقاً." action={<Link to="/products" className={btnPrimary}>تصفح المنتجات</Link>} />;
  }
  return <ProductGrid products={wishlist.data} />;
}

export function AccountSection({ children }: { children: ReactNode }) {
  return <>{children}</>;
}
