import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { PRODUCT_SELECT, fetchBrands, fetchCategories, rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import {
  EmptyState, ErrorBox, Field, Spinner, StatusBadge, SuccessBox,
  btnDanger, btnPrimary, btnSecondary, cardCls, inputCls,
} from '../components/ui';
import { PageShell } from '../components/Layout';
import ProductForm from '../components/ProductForm';
import { errorMessage, formatDate, formatPrice } from '../lib/utils';
import {
  ORDER_STATUS_AR, PRODUCT_STATUS_AR, SELLER_STATUS_AR,
  type OrderItem, type Product, type Seller, type Store,
} from '../lib/types';
import { orderStatusTone } from './Account';

export default function SellerPage() {
  const { user, refreshRoles } = useAuth();
  const seller = useQuery({
    queryKey: ['my-seller', user?.id],
    enabled: Boolean(user),
    queryFn: async () => {
      const { data, error } = await supabase!.from('sellers')
        .select('*, seller_stores(*)').eq('user_id', user!.id).maybeSingle();
      if (error) throw error;
      return data as Seller | null;
    },
  });

  if (seller.isLoading) return <Spinner />;
  if (!seller.data) return <ApplyAsSeller onDone={() => { seller.refetch(); refreshRoles(); }} />;

  const store = (Array.isArray(seller.data.seller_stores) ? seller.data.seller_stores[0] : seller.data.seller_stores) as Store | undefined;
  return <SellerDashboard seller={seller.data} store={store} onRefresh={() => seller.refetch()} />;
}

function ApplyAsSeller({ onDone }: { onDone: () => void }) {
  const [legalName, setLegalName] = useState('');
  const [phone, setPhone] = useState('');
  const [storeName, setStoreName] = useState('');
  const [storeSlug, setStoreSlug] = useState('');
  const [city, setCity] = useState('');
  const [description, setDescription] = useState('');
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');

  const apply = useMutation({
    mutationFn: () => rpc('apply_as_seller', {
      p_legal_name: legalName.trim(), p_phone: phone.trim() || null,
      p_store_name: storeName.trim(), p_store_slug: storeSlug.trim().toLowerCase(),
      p_city: city.trim() || null, p_description: description.trim() || null,
    }),
    onSuccess: () => { setMsg('استلمنا طلبك! سيراجعه فريق المنصة ويصلك إشعار عند الاعتماد.'); setErr(''); setTimeout(onDone, 800); },
    onError: (e) => setErr(errorMessage(e)),
  });

  return (
    <PageShell title="🏪 بِع على سوقنا" subtitle="افتح متجرك واعرض منتجاتك لعملاء في كل السودان">
      <div className="grid gap-6 lg:grid-cols-[1fr_380px]">
        <section className={`${cardCls} p-6`}>
          <h2 className="mb-4 text-xl font-black">طلب فتح متجر</h2>
          <form onSubmit={(e: FormEvent) => { e.preventDefault(); apply.mutate(); }} className="grid gap-4 sm:grid-cols-2">
            <Field label="الاسم القانوني / اسم النشاط *"><input required value={legalName} onChange={(e) => setLegalName(e.target.value)} className={inputCls} /></Field>
            <Field label="رقم الهاتف"><input dir="ltr" className={`${inputCls} text-left`} value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="+2499xxxxxxxx" /></Field>
            <Field label="اسم المتجر *"><input required value={storeName} onChange={(e) => setStoreName(e.target.value)} placeholder="مثال: محاصيل النيل" className={inputCls} /></Field>
            <Field label="رابط المتجر *" hint="حروف إنجليزية صغيرة وأرقام وشرطات، 3 أحرف على الأقل">
              <input required dir="ltr" className={`${inputCls} text-left`} value={storeSlug} onChange={(e) => setStoreSlug(e.target.value)} placeholder="nile-crops" />
            </Field>
            <Field label="المدينة"><input value={city} onChange={(e) => setCity(e.target.value)} placeholder="مثال: الأبيض" className={inputCls} /></Field>
            <div className="sm:col-span-2">
              <Field label="نبذة عن متجرك ومنتجاتك">
                <textarea rows={3} value={description} onChange={(e) => setDescription(e.target.value)} className={inputCls}
                  placeholder="مثال: كركديه وصمغ عربي من كردفان بجودة تصدير…" />
              </Field>
            </div>
            {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
            {msg && <div className="sm:col-span-2"><SuccessBox message={msg} /></div>}
            <div className="sm:col-span-2">
              <button disabled={apply.isPending} className={`${btnPrimary} px-8 py-3`}>{apply.isPending ? 'جارٍ الإرسال…' : 'إرسال طلب فتح المتجر'}</button>
            </div>
          </form>
        </section>
        <aside className="space-y-4">
          {[
            ['🚀', 'ابدأ بسرعة', 'بعد اعتماد طلبك تضيف منتجاتك بصورها وأسعارها ومخزونها من لوحة التاجر.'],
            ['🛡️', 'ثقة المشتري', 'مبلغ الشراء محفوظ لدى المنصة حتى يستلم العميل، فيثق بك عملاء جدد من أول طلب.'],
            ['💰', 'عمولة واضحة', 'عمولة منصة محددة على كل عملية بيع، وصافي مستحقاتك يظهر في طلباتك.'],
            ['🌾', 'قسم للمحاصيل', 'قسم مميز للمحاصيل السودانية يبرز منتجاتك من الكركديه إلى الصمغ العربي.'],
          ].map(([icon, title, body]) => (
            <div key={title} className={`${cardCls} flex gap-3 p-5`}>
              <span className="text-3xl">{icon}</span>
              <div><h3 className="font-extrabold">{title}</h3><p className="mt-1 leading-relaxed text-stone-600 dark:text-stone-300">{body}</p></div>
            </div>
          ))}
        </aside>
      </div>
    </PageShell>
  );
}

function SellerDashboard({ seller, store, onRefresh }: { seller: Seller; store?: Store; onRefresh: () => void }) {
  const queryClient = useQueryClient();
  const [tab, setTab] = useState<'products' | 'orders' | 'store'>('products');
  const [editing, setEditing] = useState<Product | null>(null);
  const [adding, setAdding] = useState(false);
  const [err, setErr] = useState('');

  const categories = useQuery({ queryKey: ['categories'], queryFn: fetchCategories });
  const brands = useQuery({ queryKey: ['brands'], queryFn: fetchBrands });

  const products = useQuery({
    queryKey: ['seller-products', store?.id],
    enabled: Boolean(store?.id),
    queryFn: async () => {
      const { data, error } = await supabase!.from('products').select(PRODUCT_SELECT)
        .eq('store_id', store!.id).order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []) as unknown as Product[];
    },
  });

  const orderItems = useQuery({
    queryKey: ['seller-order-items', store?.id],
    enabled: Boolean(store?.id),
    queryFn: async () => {
      const { data, error } = await supabase!.from('order_items')
        .select('*, orders(id, order_number, status, payment_status, customer_name, customer_phone, created_at, grand_total)')
        .eq('store_id', store!.id).order('created_at', { ascending: false }).limit(100);
      if (error) throw error;
      return (data ?? []) as unknown as OrderItem[];
    },
  });

  const removeProduct = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase!.from('products').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['seller-products'] }),
    onError: (e) => setErr(errorMessage(e)),
  });

  const tabCls = (t: string) =>
    `rounded-xl px-4 py-2.5 font-bold transition ${tab === t ? 'bg-emerald-600 text-white' : 'hover:bg-stone-100 dark:hover:bg-stone-800'}`;

  return (
    <PageShell title={`🏪 ${store?.name ?? 'متجري'}`} subtitle="لوحة التاجر: منتجاتك وطلباتك وإعدادات متجرك">
      <div className="mb-6 flex flex-wrap items-center gap-3">
        <StatusBadge label={`حالة المتجر: ${SELLER_STATUS_AR[seller.status]}`}
          tone={seller.status === 'approved' ? 'emerald' : seller.status === 'pending' ? 'amber' : 'red'} />
        {store && <Link to={`/store/${store.slug}`} className="font-bold text-emerald-700 hover:underline dark:text-emerald-400">عرض صفحة المتجر العامة ←</Link>}
        {seller.commission_rate != null && <span className="text-stone-500">عمولة المنصة: {seller.commission_rate}%</span>}
      </div>

      {seller.status === 'pending' && (
        <div className="mb-6"><SuccessBox message="طلبك قيد المراجعة من إدارة المنصة. يمكنك تجهيز منتجاتك كمسودات الآن، وستُفعَّل عند الاعتماد." /></div>
      )}
      {seller.status === 'suspended' && <div className="mb-6"><ErrorBox message="متجرك موقوف مؤقتاً من إدارة المنصة. تواصل معنا لمعرفة السبب." /></div>}
      {seller.status === 'rejected' && <div className="mb-6"><ErrorBox message="لم يتم قبول طلب فتح المتجر. تواصل مع إدارة المنصة لمزيد من التفاصيل." /></div>}
      {err && <div className="mb-6"><ErrorBox message={err} /></div>}

      <div className="mb-6 flex flex-wrap gap-2">
        <button className={tabCls('products')} onClick={() => setTab('products')}>📦 منتجاتي</button>
        <button className={tabCls('orders')} onClick={() => setTab('orders')}>🧾 طلبات منتجاتي</button>
        <button className={tabCls('store')} onClick={() => setTab('store')}>⚙️ إعدادات المتجر</button>
      </div>

      {tab === 'products' && (
        <div className="space-y-6">
          {!adding && !editing && (
            <button onClick={() => setAdding(true)} className={btnPrimary}>+ إضافة منتج جديد</button>
          )}
          {(adding || editing) && store && (
            <section className={`${cardCls} p-6`}>
              <h3 className="mb-4 text-lg font-black">{editing ? `تعديل: ${editing.name_ar}` : 'منتج جديد'}</h3>
              <p className="mb-4 text-sm text-stone-500">المنتجات الجديدة تُراجع من المنصة قبل النشر؛ اختر «بانتظار الاعتماد» للإرسال للمراجعة أو «مسودة» للحفظ دون نشر.</p>
              <ProductForm
                product={editing}
                categories={categories.data ?? []}
                brands={brands.data ?? []}
                stores={[{ id: store.id, name: store.name }]}
                allowedStatuses={['draft', 'pending_review', 'archived']}
                onDone={() => { setAdding(false); setEditing(null); queryClient.invalidateQueries({ queryKey: ['seller-products'] }); }}
                onCancel={() => { setAdding(false); setEditing(null); }}
              />
            </section>
          )}
          {products.isLoading ? <Spinner /> : products.data && products.data.length > 0 ? (
            <div className="overflow-x-auto rounded-2xl border border-stone-200 bg-white dark:border-stone-800 dark:bg-stone-900">
              <table className="w-full min-w-[720px] text-right">
                <thead className="bg-stone-50 dark:bg-stone-800">
                  <tr>{['المنتج', 'السعر', 'المخزون', 'المبيعات', 'الحالة', 'إجراءات'].map((h) => <th key={h} className="px-4 py-3 font-black">{h}</th>)}</tr>
                </thead>
                <tbody className="divide-y divide-stone-100 dark:divide-stone-800">
                  {products.data.map((p) => (
                    <tr key={p.id}>
                      <td className="px-4 py-3 font-bold">{p.name_ar}</td>
                      <td className="px-4 py-3">{formatPrice(p.price)}</td>
                      <td className="px-4 py-3">{(p.inventory ?? []).reduce((s, i) => s + i.quantity, 0)}</td>
                      <td className="px-4 py-3">{p.sales_count}</td>
                      <td className="px-4 py-3">
                        <StatusBadge label={PRODUCT_STATUS_AR[p.status]}
                          tone={p.status === 'active' ? 'emerald' : p.status === 'pending_review' ? 'amber' : 'stone'} />
                      </td>
                      <td className="px-4 py-3">
                        <div className="flex gap-2">
                          <button className={btnSecondary} onClick={() => { setEditing(p); setAdding(false); window.scrollTo({ top: 0, behavior: 'smooth' }); }}>تعديل</button>
                          <button className={btnDanger} disabled={removeProduct.isPending}
                            onClick={() => { if (confirm(`حذف «${p.name_ar}» نهائياً؟`)) removeProduct.mutate(p.id); }}>حذف</button>
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : (
            <EmptyState title="لا منتجات بعد" body="أضف أول منتج لمتجرك ليظهر للعملاء بعد اعتماده." />
          )}
        </div>
      )}

      {tab === 'orders' && (
        orderItems.isLoading ? <Spinner /> : orderItems.data && orderItems.data.length > 0 ? (
          <div className="overflow-x-auto rounded-2xl border border-stone-200 bg-white dark:border-stone-800 dark:bg-stone-900">
            <table className="w-full min-w-[820px] text-right">
              <thead className="bg-stone-50 dark:bg-stone-800">
                <tr>{['رقم الطلب', 'المنتج', 'الكمية', 'الإجمالي', 'صافي مستحقاتك', 'حالة الطلب', 'حالة الصرف', 'التاريخ'].map((h) => <th key={h} className="px-4 py-3 font-black">{h}</th>)}</tr>
              </thead>
              <tbody className="divide-y divide-stone-100 dark:divide-stone-800">
                {orderItems.data.map((item) => (
                  <tr key={item.id}>
                    <td className="px-4 py-3 font-bold" dir="ltr">{item.orders?.order_number ?? '—'}</td>
                    <td className="px-4 py-3">{item.product_name}{item.variant_title ? ` (${item.variant_title})` : ''}</td>
                    <td className="px-4 py-3">{item.quantity}</td>
                    <td className="px-4 py-3">{formatPrice(item.line_total)}</td>
                    <td className="px-4 py-3 font-bold text-emerald-700 dark:text-emerald-400">{formatPrice(item.seller_net)}</td>
                    <td className="px-4 py-3">{item.orders && <StatusBadge label={ORDER_STATUS_AR[item.orders.status]} tone={orderStatusTone(item.orders.status)} />}</td>
                    <td className="px-4 py-3">{item.payout_status === 'held' ? 'محجوز حتى الاستلام' : item.payout_status === 'released' ? 'مستحق للصرف' : 'مسترد'}</td>
                    <td className="px-4 py-3">{formatDate(item.orders?.created_at)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : (
          <EmptyState title="لا طلبات بعد" body="عند شراء العملاء لمنتجاتك ستظهر طلباتهم هنا مع صافي مستحقاتك." />
        )
      )}

      {tab === 'store' && store && <StoreSettings store={store} onDone={onRefresh} />}
    </PageShell>
  );
}

function StoreSettings({ store, onDone }: { store: Store; onDone: () => void }) {
  const [name, setName] = useState(store.name);
  const [city, setCity] = useState(store.city ?? '');
  const [description, setDescription] = useState(store.description ?? '');
  const [logoUrl, setLogoUrl] = useState(store.logo_url ?? '');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const save = useMutation({
    mutationFn: async () => {
      const { error } = await supabase!.from('seller_stores')
        .update({ name: name.trim(), city: city.trim() || null, description: description.trim() || null, logo_url: logoUrl.trim() || null })
        .eq('id', store.id);
      if (error) throw error;
    },
    onSuccess: () => { setMsg('حُفظت إعدادات المتجر.'); setErr(''); onDone(); },
    onError: (e) => setErr(errorMessage(e)),
  });

  return (
    <section className={`${cardCls} max-w-2xl p-6`}>
      <h3 className="mb-4 text-lg font-black">إعدادات المتجر</h3>
      <form onSubmit={(e: FormEvent) => { e.preventDefault(); save.mutate(); }} className="grid gap-4 sm:grid-cols-2">
        <Field label="اسم المتجر"><input required value={name} onChange={(e) => setName(e.target.value)} className={inputCls} /></Field>
        <Field label="المدينة"><input value={city} onChange={(e) => setCity(e.target.value)} className={inputCls} /></Field>
        <Field label="رابط الشعار"><input dir="ltr" className={`${inputCls} text-left`} value={logoUrl} onChange={(e) => setLogoUrl(e.target.value)} placeholder="https://…" /></Field>
        <Field label="رابط المتجر"><input disabled dir="ltr" className={`${inputCls} text-left opacity-60`} value={`/store/${store.slug}`} /></Field>
        <div className="sm:col-span-2">
          <Field label="وصف المتجر"><textarea rows={3} value={description} onChange={(e) => setDescription(e.target.value)} className={inputCls} /></Field>
        </div>
        {msg && <div className="sm:col-span-2"><SuccessBox message={msg} /></div>}
        {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
        <div><button disabled={save.isPending} className={btnPrimary}>{save.isPending ? 'جارٍ الحفظ…' : 'حفظ الإعدادات'}</button></div>
      </form>
    </section>
  );
}
