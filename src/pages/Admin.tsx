import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { PRODUCT_SELECT, fetchBrands, fetchCategories, fetchSettings, rpc } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import {
  EmptyState, ErrorBox, Field, Spinner, StatusBadge, SuccessBox,
  btnDanger, btnPrimary, btnSecondary, cardCls, inputCls,
} from '../components/ui';
import { PageShell } from '../components/Layout';
import ProductForm from '../components/ProductForm';
import { errorMessage, formatDate, formatPrice, slugify } from '../lib/utils';
import {
  ORDER_STATUS_AR, PAYMENT_STATUS_AR, PRODUCT_STATUS_AR, SELLER_STATUS_AR,
  type Banner, type Coupon, type Order, type OrderItem, type OrderStatus, type Payment, type Product, type Seller, type SellerStatus,
} from '../lib/types';
import { orderStatusTone } from './Account';

type Tab = 'overview' | 'products' | 'catalog' | 'orders' | 'sellers' | 'marketing' | 'settings';

export default function Admin() {
  const { hasPermission } = useAuth();
  const [tab, setTab] = useState<Tab>('overview');
  const tabs: { id: Tab; label: string; perm?: string }[] = [
    { id: 'overview', label: '📊 نظرة عامة', perm: 'dashboard.view' },
    { id: 'products', label: '📦 المنتجات', perm: 'products.manage' },
    { id: 'catalog', label: '🗂️ التصنيفات والعلامات', perm: 'catalog.manage' },
    { id: 'orders', label: '🧾 الطلبات', perm: 'orders.view' },
    { id: 'sellers', label: '🏪 التجار', perm: 'sellers.manage' },
    { id: 'marketing', label: '🎟️ التسويق', perm: 'marketing.manage' },
    { id: 'settings', label: '⚙️ الإعدادات', perm: 'settings.manage' },
  ];
  const visible = tabs.filter((t) => !t.perm || hasPermission(t.perm));
  const active = visible.some((t) => t.id === tab) ? tab : visible[0]?.id;

  return (
    <PageShell title="🛠️ لوحة الإدارة" subtitle="إدارة المنصة والمنتجات والطلبات والتجار">
      <div className="mb-6 flex flex-wrap gap-2">
        {visible.map((t) => (
          <button key={t.id} onClick={() => setTab(t.id)}
            className={`rounded-xl px-4 py-2.5 font-bold transition ${active === t.id ? 'bg-emerald-600 text-white' : 'bg-white hover:bg-stone-100 dark:bg-stone-900 dark:hover:bg-stone-800'}`}>
            {t.label}
          </button>
        ))}
      </div>
      {active === 'overview' && <Overview />}
      {active === 'products' && <AdminProducts />}
      {active === 'catalog' && <AdminCatalog />}
      {active === 'orders' && <AdminOrders />}
      {active === 'sellers' && <AdminSellers />}
      {active === 'marketing' && <AdminMarketing />}
      {active === 'settings' && <AdminSettings />}
    </PageShell>
  );
}

interface DashboardStats {
  sales: number; paid_revenue: number; commission: number; refunds: number; discounts: number;
  orders: number; avg_order: number; customers: number; products: number; active_products: number;
  pending_products: number; sellers: number; pending_sellers: number; pending_payments: number; low_stock: number;
  by_status: Record<string, number>;
  daily: { day: string; sales: number; orders: number }[];
  top_products: { name: string; quantity: number; total: number }[];
}

function Overview() {
  const [days, setDays] = useState(30);
  const stats = useQuery({
    queryKey: ['admin-stats', days],
    queryFn: () => rpc<DashboardStats>('admin_dashboard_stats', { p_days: days }),
  });
  if (stats.isLoading) return <Spinner label="جارٍ حساب الإحصائيات…" />;
  if (stats.isError) return <ErrorBox message={errorMessage(stats.error)} />;
  const s = stats.data!;
  const cards: [string, string, string][] = [
    ['💰', 'إجمالي المبيعات', formatPrice(s.sales)],
    ['✅', 'الإيرادات المدفوعة', formatPrice(s.paid_revenue)],
    ['🧾', 'عدد الطلبات', String(s.orders)],
    ['🛒', 'متوسط قيمة الطلب', formatPrice(s.avg_order)],
    ['👥', 'العملاء', String(s.customers)],
    ['📦', 'المنتجات المنشورة', `${s.active_products} من ${s.products}`],
    ['🏪', 'التجار', String(s.sellers)],
    ['🏦', 'عمولات المنصة', formatPrice(s.commission)],
    ['⏳', 'منتجات بانتظار الاعتماد', String(s.pending_products)],
    ['📝', 'طلبات تجار جديدة', String(s.pending_sellers)],
    ['🔍', 'إثباتات دفع بانتظار المراجعة', String(s.pending_payments)],
    ['⚠️', 'منتجات منخفضة المخزون', String(s.low_stock)],
  ];
  const maxDaily = Math.max(1, ...s.daily.map((d) => Number(d.sales)));
  return (
    <div className="space-y-6">
      <label className="flex items-center gap-2 font-bold">
        الفترة:
        <select value={days} onChange={(e) => setDays(Number(e.target.value))}
          className="rounded-xl border border-stone-300 bg-white px-3 py-2 dark:border-stone-700 dark:bg-stone-900">
          <option value={7}>آخر 7 أيام</option>
          <option value={30}>آخر 30 يوماً</option>
          <option value={90}>آخر 90 يوماً</option>
          <option value={365}>آخر سنة</option>
        </select>
      </label>
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        {cards.map(([icon, label, value]) => (
          <div key={label} className={`${cardCls} p-5`}>
            <div className="text-2xl">{icon}</div>
            <div className="mt-2 text-sm font-bold text-stone-500 dark:text-stone-400">{label}</div>
            <div className="mt-1 text-xl font-black">{value}</div>
          </div>
        ))}
      </div>
      <div className="grid gap-6 lg:grid-cols-2">
        <section className={`${cardCls} p-6`}>
          <h3 className="mb-4 font-black">المبيعات اليومية</h3>
          {s.daily.length > 0 ? (
            <div className="flex h-40 items-end gap-1" dir="ltr">
              {s.daily.map((d) => (
                <div key={d.day} className="group relative flex-1 rounded-t bg-emerald-500 transition hover:bg-emerald-600"
                  style={{ height: `${Math.max(2, (Number(d.sales) / maxDaily) * 100)}%` }}
                  title={`${d.day}: ${formatPrice(d.sales)} — ${d.orders} طلب`} />
              ))}
            </div>
          ) : <p className="text-stone-500">لا بيانات بعد.</p>}
          <div className="mt-4 flex flex-wrap gap-2">
            {Object.entries(s.by_status).map(([status, count]) => (
              <StatusBadge key={status} label={`${ORDER_STATUS_AR[status as OrderStatus] ?? status}: ${count}`}
                tone={orderStatusTone(status as OrderStatus)} />
            ))}
          </div>
        </section>
        <section className={`${cardCls} p-6`}>
          <h3 className="mb-4 font-black">الأكثر مبيعاً</h3>
          {s.top_products.length > 0 ? (
            <ol className="space-y-3">
              {s.top_products.map((p, i) => (
                <li key={i} className="flex items-center gap-3 font-medium">
                  <span className="flex h-7 w-7 items-center justify-center rounded-full bg-emerald-100 font-black text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">{i + 1}</span>
                  <span className="min-w-0 flex-1 truncate">{p.name}</span>
                  <span className="text-stone-500">{p.quantity} قطعة</span>
                  <span className="font-black">{formatPrice(p.total)}</span>
                </li>
              ))}
            </ol>
          ) : <p className="text-stone-500">لا مبيعات في هذه الفترة بعد.</p>}
        </section>
      </div>
    </div>
  );
}

function AdminProducts() {
  const queryClient = useQueryClient();
  const [statusFilter, setStatusFilter] = useState('');
  const [search, setSearch] = useState('');
  const [editing, setEditing] = useState<Product | null>(null);
  const [adding, setAdding] = useState(false);
  const [err, setErr] = useState('');

  const categories = useQuery({ queryKey: ['categories'], queryFn: fetchCategories });
  const brands = useQuery({ queryKey: ['brands'], queryFn: fetchBrands });
  const stores = useQuery({
    queryKey: ['admin-stores'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('seller_stores').select('id, name, slug').order('name');
      if (error) throw error;
      return (data ?? []) as { id: string; name: string; slug: string }[];
    },
  });
  const products = useQuery({
    queryKey: ['admin-products', statusFilter, search],
    queryFn: async () => {
      let q = supabase!.from('products').select(PRODUCT_SELECT).order('created_at', { ascending: false }).limit(200);
      if (statusFilter) q = q.eq('status', statusFilter);
      if (search.trim()) q = q.ilike('name_ar', `%${search.trim()}%`);
      const { data, error } = await q;
      if (error) throw error;
      return (data ?? []) as unknown as Product[];
    },
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase!.from('products').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['admin-products'] }),
    onError: (e) => setErr(errorMessage(e)),
  });
  const setStatus = useMutation({
    mutationFn: async ({ id, status }: { id: string; status: string }) => {
      const { error } = await supabase!.from('products').update({ status }).eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['admin-products'] }),
    onError: (e) => setErr(errorMessage(e)),
  });

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap gap-3">
        <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="ابحث باسم المنتج…" className={`${inputCls} max-w-xs`} />
        <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)} className={`${inputCls} max-w-56`}>
          <option value="">كل الحالات</option>
          {Object.entries(PRODUCT_STATUS_AR).map(([v, l]) => <option key={v} value={v}>{l}</option>)}
        </select>
        {!adding && !editing && <button onClick={() => setAdding(true)} className={`${btnPrimary} mr-auto`}>+ إضافة منتج</button>}
      </div>
      {err && <ErrorBox message={err} />}
      {(adding || editing) && (
        <section className={`${cardCls} p-6`}>
          <h3 className="mb-4 text-lg font-black">{editing ? `تعديل: ${editing.name_ar}` : 'منتج جديد'}</h3>
          <ProductForm
            product={editing}
            categories={categories.data ?? []}
            brands={brands.data ?? []}
            stores={stores.data ?? []}
            allowedStatuses={['draft', 'pending_review', 'active', 'archived']}
            onDone={() => { setAdding(false); setEditing(null); queryClient.invalidateQueries({ queryKey: ['admin-products'] }); }}
            onCancel={() => { setAdding(false); setEditing(null); }}
          />
        </section>
      )}
      {products.isLoading ? <Spinner /> : products.data && products.data.length > 0 ? (
        <div className="overflow-x-auto rounded-2xl border border-stone-200 bg-white dark:border-stone-800 dark:bg-stone-900">
          <table className="w-full min-w-[860px] text-right">
            <thead className="bg-stone-50 dark:bg-stone-800">
              <tr>{['المنتج', 'المتجر', 'التصنيف', 'السعر', 'المخزون', 'المبيعات', 'الحالة', 'إجراءات'].map((h) => <th key={h} className="px-4 py-3 font-black">{h}</th>)}</tr>
            </thead>
            <tbody className="divide-y divide-stone-100 dark:divide-stone-800">
              {products.data.map((p) => (
                <tr key={p.id}>
                  <td className="px-4 py-3 font-bold">{p.name_ar}{p.is_featured && ' ⭐'}</td>
                  <td className="px-4 py-3">{p.seller_stores?.name ?? '—'}</td>
                  <td className="px-4 py-3">{p.categories?.name_ar ?? '—'}</td>
                  <td className="px-4 py-3">{formatPrice(p.price)}</td>
                  <td className="px-4 py-3">{(p.inventory ?? []).reduce((s, i) => s + i.quantity, 0)}</td>
                  <td className="px-4 py-3">{p.sales_count}</td>
                  <td className="px-4 py-3">
                    <select value={p.status} disabled={setStatus.isPending}
                      onChange={(e) => setStatus.mutate({ id: p.id, status: e.target.value })}
                      className="rounded-lg border border-stone-300 bg-white px-2 py-1.5 font-bold dark:border-stone-700 dark:bg-stone-900">
                      {Object.entries(PRODUCT_STATUS_AR).map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                    </select>
                  </td>
                  <td className="px-4 py-3">
                    <div className="flex gap-2">
                      <button className={btnSecondary} onClick={() => { setEditing(p); setAdding(false); window.scrollTo({ top: 0, behavior: 'smooth' }); }}>تعديل</button>
                      <button className={btnDanger} disabled={remove.isPending}
                        onClick={() => { if (confirm(`حذف «${p.name_ar}» نهائياً؟`)) remove.mutate(p.id); }}>حذف</button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <EmptyState title="لا منتجات" body="لم يُضف أي منتج بعد، أو لا نتائج مطابقة للفلتر." />
      )}
    </div>
  );
}

function SimpleCrud<T extends { id: string }>({
  title, items, columns, renderForm, onDelete,
}: {
  title: string;
  items: T[];
  columns: string[];
  renderForm: (editing: T | null, done: () => void) => ReactNode;
  onDelete: (item: T) => void;
}) {
  const [editing, setEditing] = useState<T | null>(null);
  const [adding, setAdding] = useState(false);
  return (
    <section className="space-y-4">
      <div className="flex items-center justify-between">
        <h3 className="text-lg font-black">{title}</h3>
        {!adding && !editing && <button onClick={() => setAdding(true)} className={btnPrimary}>+ إضافة</button>}
      </div>
      {(adding || editing) && (
        <div className={`${cardCls} p-5`}>
          {renderForm(editing, () => { setAdding(false); setEditing(null); })}
          <button onClick={() => { setAdding(false); setEditing(null); }} className={`${btnSecondary} mt-3`}>إغلاق</button>
        </div>
      )}
      {items.length > 0 ? (
        <div className="overflow-x-auto rounded-2xl border border-stone-200 bg-white dark:border-stone-800 dark:bg-stone-900">
          <table className="w-full min-w-[560px] text-right">
            <thead className="bg-stone-50 dark:bg-stone-800">
              <tr>{columns.map((c) => <th key={c} className="px-4 py-3 font-black">{c}</th>)}<th className="px-4 py-3 font-black">إجراءات</th></tr>
            </thead>
            <tbody className="divide-y divide-stone-100 dark:divide-stone-800">
              {items.map((item) => (
                <tr key={item.id}>
                  {columns.map((c) => (
                    <td key={c} className="px-4 py-3">{String((item as Record<string, unknown>)[c] ?? '—')}</td>
                  ))}
                  <td className="px-4 py-3">
                    <div className="flex gap-2">
                      <button className={btnSecondary} onClick={() => { setEditing(item); setAdding(false); }}>تعديل</button>
                      <button className={btnDanger} onClick={() => onDelete(item)}>حذف</button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : <EmptyState title={`لا عناصر في ${title} بعد`} />}
    </section>
  );
}

function AdminCatalog() {
  const queryClient = useQueryClient();
  const [err, setErr] = useState('');
  const categories = useQuery({
    queryKey: ['admin-categories'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('categories').select('*').order('sort_order');
      if (error) throw error;
      return data ?? [];
    },
  });
  const brands = useQuery({
    queryKey: ['admin-brands'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('brands').select('*').order('sort_order');
      if (error) throw error;
      return data ?? [];
    },
  });

  async function del(table: string, id: string, label: string) {
    if (!confirm(`حذف «${label}»؟`)) return;
    const { error } = await supabase!.from(table).delete().eq('id', id);
    if (error) setErr(errorMessage(error));
    else { queryClient.invalidateQueries({ queryKey: ['admin-categories'] }); queryClient.invalidateQueries({ queryKey: ['admin-brands'] }); queryClient.invalidateQueries({ queryKey: ['categories'] }); queryClient.invalidateQueries({ queryKey: ['brands'] }); }
  }

  if (categories.isLoading || brands.isLoading) return <Spinner />;
  const catRows = (categories.data ?? []).map((c) => ({
    ...c,
    الاسم: `${c.parent_id ? '— ' : ''}${c.name_ar}`,
    الرابط: c.slug,
    مميز: c.is_featured ? 'نعم' : 'لا',
    مفعّل: c.is_active ? 'نعم' : 'لا',
  }));
  const brandRows = (brands.data ?? []).map((b) => ({ ...b, الاسم: b.name_ar, الرابط: b.slug, مفعّل: b.is_active ? 'نعم' : 'لا' }));

  return (
    <div className="space-y-10">
      {err && <ErrorBox message={err} />}
      <SimpleCrud
        title="التصنيفات"
        items={catRows}
        columns={['الاسم', 'الرابط', 'مميز', 'مفعّل']}
        onDelete={(c) => del('categories', c.id, c.name_ar)}
        renderForm={(editing, done) => (
          <CategoryForm editing={editing} parents={(categories.data ?? []).filter((c) => !c.parent_id && c.id !== editing?.id)}
            onDone={() => { queryClient.invalidateQueries({ queryKey: ['admin-categories'] }); queryClient.invalidateQueries({ queryKey: ['categories'] }); done(); }} />
        )}
      />
      <SimpleCrud
        title="العلامات التجارية"
        items={brandRows}
        columns={['الاسم', 'الرابط', 'مفعّل']}
        onDelete={(b) => del('brands', b.id, b.name_ar)}
        renderForm={(editing, done) => (
          <BrandForm editing={editing}
            onDone={() => { queryClient.invalidateQueries({ queryKey: ['admin-brands'] }); queryClient.invalidateQueries({ queryKey: ['brands'] }); done(); }} />
        )}
      />
    </div>
  );
}

function CategoryForm({ editing, parents, onDone }: { editing: { id: string; name_ar: string; slug: string; parent_id: string | null; is_featured: boolean; is_active: boolean; sort_order: number } | null; parents: { id: string; name_ar: string }[]; onDone: () => void }) {
  const [name, setName] = useState(editing?.name_ar ?? '');
  const [slug, setSlug] = useState(editing?.slug ?? '');
  const [parentId, setParentId] = useState(editing?.parent_id ?? '');
  const [featured, setFeatured] = useState(editing?.is_featured ?? false);
  const [active, setActive] = useState(editing?.is_active ?? true);
  const [sortOrder, setSortOrder] = useState(String(editing?.sort_order ?? 0));
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setBusy(true); setErr('');
    const payload = {
      name_ar: name.trim(), slug: (slug.trim() || slugify(name)).toLowerCase(),
      parent_id: parentId || null, is_featured: featured, is_active: active, sort_order: Number(sortOrder) || 0,
    };
    const { error } = editing
      ? await supabase!.from('categories').update(payload).eq('id', editing.id)
      : await supabase!.from('categories').insert(payload);
    setBusy(false);
    if (error) setErr(errorMessage(error)); else onDone();
  }
  return (
    <form onSubmit={submit} className="grid gap-4 sm:grid-cols-2">
      <Field label="اسم التصنيف *"><input required value={name} onChange={(e) => setName(e.target.value)} className={inputCls} /></Field>
      <Field label="الرابط (Slug)"><input dir="ltr" className={`${inputCls} text-left`} value={slug} onChange={(e) => setSlug(e.target.value)} /></Field>
      <Field label="التصنيف الرئيسي">
        <select value={parentId} onChange={(e) => setParentId(e.target.value)} className={inputCls}>
          <option value="">تصنيف رئيسي</option>
          {parents.map((p) => <option key={p.id} value={p.id}>{p.name_ar}</option>)}
        </select>
      </Field>
      <Field label="ترتيب العرض"><input type="number" value={sortOrder} onChange={(e) => setSortOrder(e.target.value)} className={inputCls} /></Field>
      <label className="flex cursor-pointer items-center gap-2 font-medium"><input type="checkbox" checked={featured} onChange={(e) => setFeatured(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> تصنيف مميز</label>
      <label className="flex cursor-pointer items-center gap-2 font-medium"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> مفعّل</label>
      {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
      <div><button disabled={busy} className={btnPrimary}>{busy ? 'جارٍ الحفظ…' : 'حفظ التصنيف'}</button></div>
    </form>
  );
}

function BrandForm({ editing, onDone }: { editing: { id: string; name_ar: string; slug: string; logo_url: string | null; is_active: boolean; sort_order: number } | null; onDone: () => void }) {
  const [name, setName] = useState(editing?.name_ar ?? '');
  const [slug, setSlug] = useState(editing?.slug ?? '');
  const [logo, setLogo] = useState(editing?.logo_url ?? '');
  const [active, setActive] = useState(editing?.is_active ?? true);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setBusy(true); setErr('');
    const payload = { name_ar: name.trim(), slug: (slug.trim() || slugify(name)).toLowerCase(), logo_url: logo.trim() || null, is_active: active };
    const { error } = editing
      ? await supabase!.from('brands').update(payload).eq('id', editing.id)
      : await supabase!.from('brands').insert(payload);
    setBusy(false);
    if (error) setErr(errorMessage(error)); else onDone();
  }
  return (
    <form onSubmit={submit} className="grid gap-4 sm:grid-cols-2">
      <Field label="اسم العلامة *"><input required value={name} onChange={(e) => setName(e.target.value)} className={inputCls} /></Field>
      <Field label="الرابط (Slug)"><input dir="ltr" className={`${inputCls} text-left`} value={slug} onChange={(e) => setSlug(e.target.value)} /></Field>
      <Field label="رابط الشعار"><input dir="ltr" className={`${inputCls} text-left`} value={logo} onChange={(e) => setLogo(e.target.value)} placeholder="https://…" /></Field>
      <label className="flex cursor-pointer items-center gap-2 self-end pb-2 font-medium"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> مفعّلة</label>
      {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
      <div><button disabled={busy} className={btnPrimary}>{busy ? 'جارٍ الحفظ…' : 'حفظ العلامة'}</button></div>
    </form>
  );
}

function AdminOrders() {
  const [statusFilter, setStatusFilter] = useState('');
  const [search, setSearch] = useState('');
  const [selected, setSelected] = useState<string | null>(null);

  const orders = useQuery({
    queryKey: ['admin-orders', statusFilter, search],
    queryFn: async () => {
      let q = supabase!.from('orders').select('*').order('created_at', { ascending: false }).limit(200);
      if (statusFilter) q = q.eq('status', statusFilter);
      if (search.trim()) q = q.or(`order_number.ilike.%${search.trim()}%,customer_name.ilike.%${search.trim()}%,customer_phone.ilike.%${search.trim()}%`);
      const { data, error } = await q;
      if (error) throw error;
      return (data ?? []) as Order[];
    },
  });

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap gap-3">
        <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="ابحث برقم الطلب أو اسم العميل أو الهاتف…" className={`${inputCls} max-w-sm`} />
        <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)} className={`${inputCls} max-w-56`}>
          <option value="">كل الحالات</option>
          {Object.entries(ORDER_STATUS_AR).map(([v, l]) => <option key={v} value={v}>{l}</option>)}
        </select>
      </div>
      {selected && <AdminOrderDetail orderId={selected} onClose={() => setSelected(null)} />}
      {orders.isLoading ? <Spinner /> : orders.data && orders.data.length > 0 ? (
        <div className="overflow-x-auto rounded-2xl border border-stone-200 bg-white dark:border-stone-800 dark:bg-stone-900">
          <table className="w-full min-w-[860px] text-right">
            <thead className="bg-stone-50 dark:bg-stone-800">
              <tr>{['رقم الطلب', 'العميل', 'الإجمالي', 'الدفع', 'حالة الدفع', 'حالة الطلب', 'التاريخ', ''].map((h) => <th key={h} className="px-4 py-3 font-black">{h}</th>)}</tr>
            </thead>
            <tbody className="divide-y divide-stone-100 dark:divide-stone-800">
              {orders.data.map((o) => (
                <tr key={o.id} className={selected === o.id ? 'bg-emerald-50 dark:bg-emerald-950/40' : ''}>
                  <td className="px-4 py-3 font-bold" dir="ltr">{o.order_number}</td>
                  <td className="px-4 py-3">{o.customer_name}<div className="text-sm text-stone-500" dir="ltr">{o.customer_phone}</div></td>
                  <td className="px-4 py-3 font-black">{formatPrice(o.grand_total)}</td>
                  <td className="px-4 py-3">{o.payment_method === 'cod' ? 'عند الاستلام' : 'تحويل بنكي'}</td>
                  <td className="px-4 py-3"><StatusBadge label={PAYMENT_STATUS_AR[o.payment_status]} tone={o.payment_status === 'paid' ? 'emerald' : o.payment_status === 'awaiting_review' ? 'amber' : o.payment_status === 'rejected' ? 'red' : 'stone'} /></td>
                  <td className="px-4 py-3"><StatusBadge label={ORDER_STATUS_AR[o.status]} tone={orderStatusTone(o.status)} /></td>
                  <td className="px-4 py-3">{formatDate(o.created_at)}</td>
                  <td className="px-4 py-3"><button className={btnSecondary} onClick={() => setSelected(selected === o.id ? null : o.id)}>{selected === o.id ? 'إغلاق' : 'التفاصيل'}</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <EmptyState title="لا طلبات" body="لا توجد طلبات مطابقة بعد." />
      )}
    </div>
  );
}

function AdminOrderDetail({ orderId, onClose }: { orderId: string; onClose: () => void }) {
  const queryClient = useQueryClient();
  const [newStatus, setNewStatus] = useState<OrderStatus>('processing');
  const [note, setNote] = useState('');
  const [carrier, setCarrier] = useState('');
  const [tracking, setTracking] = useState('');
  const [reviewNote, setReviewNote] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  const detail = useQuery({
    queryKey: ['admin-order', orderId],
    queryFn: async () => {
      const [order, items, address, payment] = await Promise.all([
        supabase!.from('orders').select('*').eq('id', orderId).maybeSingle(),
        supabase!.from('order_items').select('*, seller_stores(name)').eq('order_id', orderId),
        supabase!.from('order_addresses').select('*').eq('order_id', orderId).maybeSingle(),
        supabase!.from('payments').select('*').eq('order_id', orderId).maybeSingle(),
      ]);
      if (order.error) throw order.error;
      let proofUrl: string | null = null;
      const pay = payment.data as Payment | null;
      if (pay?.proof_path) {
        const { data } = await supabase!.storage.from('payment-proofs').createSignedUrl(pay.proof_path, 3600);
        proofUrl = data?.signedUrl ?? null;
      }
      return {
        order: order.data as Order | null,
        items: (items.data ?? []) as (OrderItem & { seller_stores?: { name: string } | null })[],
        address: address.data as { recipient_name: string; phone: string; state: string; city: string; area: string | null; street: string | null } | null,
        payment: pay,
        proofUrl,
      };
    },
  });

  function refresh() {
    queryClient.invalidateQueries({ queryKey: ['admin-order', orderId] });
    queryClient.invalidateQueries({ queryKey: ['admin-orders'] });
    queryClient.invalidateQueries({ queryKey: ['admin-stats'] });
  }

  const updateStatus = useMutation({
    mutationFn: () => rpc('admin_update_order_status', {
      p_order_id: orderId, p_status: newStatus, p_note: note.trim() || null,
      p_carrier: carrier.trim() || null, p_tracking: tracking.trim() || null,
    }),
    onSuccess: () => { setMsg('حُدّثت حالة الطلب وأُشعر العميل.'); setErr(''); refresh(); },
    onError: (e) => setErr(errorMessage(e)),
  });

  const reviewPayment = useMutation({
    mutationFn: (approve: boolean) => rpc('review_payment', {
      p_order_id: orderId, p_approve: approve, p_note: reviewNote.trim() || null,
    }),
    onSuccess: (_d, approve) => { setMsg(approve ? 'اعتُمد الدفع وأصبح الطلب مدفوعاً.' : 'رُفض إثبات الدفع وأُشعر العميل.'); setErr(''); refresh(); },
    onError: (e) => setErr(errorMessage(e)),
  });

  if (detail.isLoading) return <Spinner />;
  const { order: o, items, address, payment, proofUrl } = detail.data!;
  if (!o) return <ErrorBox message="الطلب غير موجود." />;

  return (
    <section className={`${cardCls} space-y-5 p-6`}>
      <div className="flex flex-wrap items-center gap-3">
        <h3 className="text-lg font-black">طلب <span dir="ltr">{o.order_number}</span></h3>
        <StatusBadge label={ORDER_STATUS_AR[o.status]} tone={orderStatusTone(o.status)} />
        <span className="font-medium text-stone-500">{o.customer_name} — <span dir="ltr">{o.customer_phone}</span>{o.customer_email ? ` — ${o.customer_email}` : ''}</span>
        <button onClick={onClose} className={`${btnSecondary} mr-auto`}>إغلاق</button>
      </div>
      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}

      <ul className="divide-y divide-stone-100 dark:divide-stone-800">
        {items.map((item) => (
          <li key={item.id} className="flex flex-wrap items-center gap-3 py-2.5 font-medium">
            <span className="font-extrabold">{item.product_name}</span>
            {item.variant_title && <span className="text-stone-500">({item.variant_title})</span>}
            {item.seller_stores && <span className="text-stone-500">— {item.seller_stores.name}</span>}
            <span className="text-stone-500">× {item.quantity}</span>
            <span className="mr-auto font-black">{formatPrice(item.line_total)}</span>
            <span className="text-sm text-stone-500">عمولة {formatPrice(item.commission_amount)} — صافي التاجر {formatPrice(item.seller_net)}</span>
          </li>
        ))}
      </ul>

      <div className="grid gap-4 md:grid-cols-2">
        <div className="rounded-xl bg-stone-50 p-4 dark:bg-stone-800/60">
          <h4 className="mb-2 font-black">العنوان والمبالغ</h4>
          {address && <p className="leading-relaxed">{address.state}، {address.city}{address.area ? `، ${address.area}` : ''}{address.street ? `، ${address.street}` : ''}</p>}
          <dl className="mt-2 space-y-1 font-medium">
            <div className="flex justify-between"><dt>المجموع الفرعي</dt><dd>{formatPrice(o.subtotal)}</dd></div>
            {Number(o.discount_total) > 0 && <div className="flex justify-between"><dt>الخصم</dt><dd>−{formatPrice(o.discount_total)}</dd></div>}
            <div className="flex justify-between"><dt>الشحن</dt><dd>{formatPrice(o.shipping_total)}</dd></div>
            <div className="flex justify-between font-black"><dt>الإجمالي</dt><dd>{formatPrice(o.grand_total)}</dd></div>
          </dl>
          {o.notes && <p className="mt-2 text-stone-500">ملاحظات العميل: {o.notes}</p>}
        </div>

        <div className="rounded-xl bg-stone-50 p-4 dark:bg-stone-800/60">
          <h4 className="mb-2 font-black">الدفع</h4>
          <p className="font-medium">
            {o.payment_method === 'cod' ? 'الدفع عند الاستلام' : 'تحويل بنكي'} — {PAYMENT_STATUS_AR[o.payment_status]}
            {payment?.reference && <> — المرجع: <span dir="ltr">{payment.reference}</span></>}
          </p>
          {proofUrl && (
            <a href={proofUrl} target="_blank" rel="noreferrer" className="mt-2 inline-block font-bold text-emerald-700 hover:underline dark:text-emerald-400">
              🖼️ عرض إثبات التحويل
            </a>
          )}
          {payment?.status === 'awaiting_review' && (
            <div className="mt-3 space-y-3">
              <input value={reviewNote} onChange={(e) => setReviewNote(e.target.value)} placeholder="ملاحظة المراجعة (اختيارية)" className={inputCls} />
              <div className="flex gap-2">
                <button disabled={reviewPayment.isPending} onClick={() => reviewPayment.mutate(true)} className={btnPrimary}>✓ اعتماد الدفع</button>
                <button disabled={reviewPayment.isPending} onClick={() => reviewPayment.mutate(false)} className={btnDanger}>رفض الإثبات</button>
              </div>
            </div>
          )}
        </div>
      </div>

      <div className="rounded-xl border border-stone-200 p-4 dark:border-stone-800">
        <h4 className="mb-3 font-black">تحديث حالة الطلب</h4>
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <Field label="الحالة الجديدة">
            <select value={newStatus} onChange={(e) => setNewStatus(e.target.value as OrderStatus)} className={inputCls}>
              {(['pending', 'awaiting_payment', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded'] as OrderStatus[])
                .map((s) => <option key={s} value={s}>{ORDER_STATUS_AR[s]}</option>)}
            </select>
          </Field>
          <Field label="ملاحظة"><input value={note} onChange={(e) => setNote(e.target.value)} className={inputCls} /></Field>
          <Field label="شركة الشحن (عند الشحن)"><input value={carrier} onChange={(e) => setCarrier(e.target.value)} className={inputCls} /></Field>
          <Field label="رقم التتبع"><input dir="ltr" className={`${inputCls} text-left`} value={tracking} onChange={(e) => setTracking(e.target.value)} /></Field>
        </div>
        <button disabled={updateStatus.isPending} onClick={() => updateStatus.mutate()} className={`${btnPrimary} mt-4`}>
          {updateStatus.isPending ? 'جارٍ التحديث…' : 'تحديث الحالة'}
        </button>
        <p className="mt-2 text-sm text-stone-500">اعتماد «مدفوع» للتحويل البنكي يتم من مراجعة الدفع أعلاه فقط. الإلغاء والاسترداد يعيدان المخزون تلقائياً.</p>
      </div>
    </section>
  );
}

function AdminSellers() {
  const queryClient = useQueryClient();
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');
  const sellers = useQuery({
    queryKey: ['admin-sellers'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('sellers').select('*, seller_stores(*)').order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Seller[];
    },
  });

  const setSeller = useMutation({
    mutationFn: ({ id, status, rate }: { id: string; status: SellerStatus; rate: number | null }) =>
      rpc('admin_set_seller', { p_seller_id: id, p_status: status, p_commission_rate: rate }),
    onSuccess: () => { setMsg('حُدّثت حالة التاجر وأُشعر بذلك.'); setErr(''); queryClient.invalidateQueries({ queryKey: ['admin-sellers'] }); },
    onError: (e) => setErr(errorMessage(e)),
  });

  if (sellers.isLoading) return <Spinner />;
  return (
    <div className="space-y-4">
      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}
      {sellers.data && sellers.data.length > 0 ? sellers.data.map((s) => {
        const store = Array.isArray(s.seller_stores) ? s.seller_stores[0] : s.seller_stores;
        return (
          <article key={s.id} className={`${cardCls} flex flex-wrap items-center gap-4 p-5`}>
            <div className="min-w-52">
              <div className="font-black">{store?.name ?? s.legal_name}</div>
              <div className="text-sm text-stone-500">
                {s.legal_name}{s.phone ? <> — <span dir="ltr">{s.phone}</span></> : ''}{store?.city ? ` — ${store.city}` : ''}
              </div>
              {store?.description && <p className="mt-1 max-w-md text-sm text-stone-500">{store.description}</p>}
              <div className="text-sm text-stone-400">طلب في {formatDate(s.created_at)}</div>
            </div>
            <StatusBadge label={SELLER_STATUS_AR[s.status]}
              tone={s.status === 'approved' ? 'emerald' : s.status === 'pending' ? 'amber' : 'red'} />
            <SellerActions seller={s} busy={setSeller.isPending}
              onAction={(status, rate) => setSeller.mutate({ id: s.id, status, rate })} />
          </article>
        );
      }) : <EmptyState title="لا تجار بعد" body="طلبات فتح المتاجر ستظهر هنا للمراجعة والاعتماد." />}
    </div>
  );
}

function SellerActions({ seller, busy, onAction }: { seller: Seller; busy: boolean; onAction: (s: SellerStatus, rate: number | null) => void }) {
  const [rate, setRate] = useState(seller.commission_rate != null ? String(seller.commission_rate) : '');
  return (
    <div className="mr-auto flex flex-wrap items-center gap-2">
      <label className="flex items-center gap-1.5 font-medium">
        العمولة %
        <input type="number" min="0" max="100" step="0.5" value={rate} onChange={(e) => setRate(e.target.value)}
          className="w-20 rounded-lg border border-stone-300 px-2 py-1.5 dark:border-stone-700 dark:bg-stone-900" placeholder="افتراضي" />
      </label>
      {seller.status !== 'approved' && (
        <button disabled={busy} className={btnPrimary} onClick={() => onAction('approved', rate ? Number(rate) : null)}>✓ اعتماد</button>
      )}
      {seller.status === 'approved' && (
        <button disabled={busy} className={btnSecondary} onClick={() => onAction('approved', rate ? Number(rate) : null)}>حفظ العمولة</button>
      )}
      {seller.status === 'approved' && (
        <button disabled={busy} className={btnDanger} onClick={() => { if (confirm('إيقاف هذا المتجر مؤقتاً؟')) onAction('suspended', rate ? Number(rate) : null); }}>إيقاف</button>
      )}
      {seller.status === 'pending' && (
        <button disabled={busy} className={btnDanger} onClick={() => { if (confirm('رفض طلب هذا التاجر؟')) onAction('rejected', null); }}>رفض</button>
      )}
    </div>
  );
}

function AdminMarketing() {
  const queryClient = useQueryClient();
  const [err, setErr] = useState('');
  const banners = useQuery({
    queryKey: ['admin-banners'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('banners').select('*').order('sort_order');
      if (error) throw error;
      return (data ?? []) as Banner[];
    },
  });
  const coupons = useQuery({
    queryKey: ['admin-coupons'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('coupons').select('*').order('created_at', { ascending: false });
      if (error) throw error;
      return (data ?? []) as Coupon[];
    },
  });

  async function del(table: string, id: string, label: string) {
    if (!confirm(`حذف «${label}»؟`)) return;
    const { error } = await supabase!.from(table).delete().eq('id', id);
    if (error) setErr(errorMessage(error));
    else {
      queryClient.invalidateQueries({ queryKey: ['admin-banners'] });
      queryClient.invalidateQueries({ queryKey: ['admin-coupons'] });
      queryClient.invalidateQueries({ queryKey: ['banners'] });
    }
  }

  if (banners.isLoading || coupons.isLoading) return <Spinner />;
  const bannerRows = (banners.data ?? []).map((b) => ({ ...b, العنوان: b.title, الرابط: b.link_url ?? '—', مفعّل: b.is_active ? 'نعم' : 'لا' }));
  const couponRows = (coupons.data ?? []).map((c) => ({
    ...c,
    الكود: c.code,
    النوع: c.type === 'percent' ? `خصم ${c.value}%` : `خصم ${formatPrice(c.value)}`,
    الاستخدام: `${c.used_count}${c.usage_limit ? ` / ${c.usage_limit}` : ''}`,
    مفعّل: c.is_active ? 'نعم' : 'لا',
  }));

  return (
    <div className="space-y-10">
      {err && <ErrorBox message={err} />}
      <SimpleCrud title="بانرات الصفحة الرئيسية" items={bannerRows} columns={['العنوان', 'الرابط', 'مفعّل']}
        onDelete={(b) => del('banners', b.id, b.title)}
        renderForm={(editing, done) => <BannerForm editing={editing} onDone={() => { queryClient.invalidateQueries({ queryKey: ['admin-banners'] }); queryClient.invalidateQueries({ queryKey: ['banners'] }); done(); }} />} />
      <SimpleCrud title="كوبونات الخصم" items={couponRows} columns={['الكود', 'النوع', 'الاستخدام', 'مفعّل']}
        onDelete={(c) => del('coupons', c.id, c.code)}
        renderForm={(editing, done) => <CouponForm editing={editing} onDone={() => { queryClient.invalidateQueries({ queryKey: ['admin-coupons'] }); done(); }} />} />
    </div>
  );
}

function BannerForm({ editing, onDone }: { editing: Banner | null; onDone: () => void }) {
  const [title, setTitle] = useState(editing?.title ?? '');
  const [subtitle, setSubtitle] = useState(editing?.subtitle ?? '');
  const [imageUrl, setImageUrl] = useState(editing?.image_url ?? '');
  const [linkUrl, setLinkUrl] = useState(editing?.link_url ?? '');
  const [active, setActive] = useState(editing?.is_active ?? true);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setBusy(true); setErr('');
    const payload = {
      title: title.trim(), subtitle: subtitle.trim() || null,
      image_url: imageUrl.trim() || null, link_url: linkUrl.trim() || null,
      placement: 'hero', is_active: active,
    };
    const { error } = editing
      ? await supabase!.from('banners').update(payload).eq('id', editing.id)
      : await supabase!.from('banners').insert(payload);
    setBusy(false);
    if (error) setErr(errorMessage(error)); else onDone();
  }
  return (
    <form onSubmit={submit} className="grid gap-4 sm:grid-cols-2">
      <Field label="عنوان البانر *"><input required value={title} onChange={(e) => setTitle(e.target.value)} className={inputCls} /></Field>
      <Field label="النص الفرعي"><input value={subtitle} onChange={(e) => setSubtitle(e.target.value)} className={inputCls} /></Field>
      <Field label="رابط الصورة"><input dir="ltr" className={`${inputCls} text-left`} value={imageUrl} onChange={(e) => setImageUrl(e.target.value)} placeholder="https://…" /></Field>
      <Field label="رابط الوجهة" hint="مثال: /products?category=sudanese-crops"><input dir="ltr" className={`${inputCls} text-left`} value={linkUrl} onChange={(e) => setLinkUrl(e.target.value)} /></Field>
      <label className="flex cursor-pointer items-center gap-2 font-medium"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> مفعّل</label>
      {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
      <div><button disabled={busy} className={btnPrimary}>{busy ? 'جارٍ الحفظ…' : 'حفظ البانر'}</button></div>
    </form>
  );
}

function CouponForm({ editing, onDone }: { editing: Coupon | null; onDone: () => void }) {
  const [code, setCode] = useState(editing?.code ?? '');
  const [type, setType] = useState<'percent' | 'fixed'>(editing?.type ?? 'percent');
  const [value, setValue] = useState(String(editing?.value ?? ''));
  const [minTotal, setMinTotal] = useState(String(editing?.min_order_total ?? '0'));
  const [maxDiscount, setMaxDiscount] = useState(editing?.max_discount != null ? String(editing.max_discount) : '');
  const [usageLimit, setUsageLimit] = useState(editing?.usage_limit != null ? String(editing.usage_limit) : '');
  const [active, setActive] = useState(editing?.is_active ?? true);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setBusy(true); setErr('');
    const payload = {
      code: code.trim().toUpperCase(), type, value: Number(value),
      min_order_total: Number(minTotal) || 0,
      max_discount: maxDiscount ? Number(maxDiscount) : null,
      usage_limit: usageLimit ? Number(usageLimit) : null,
      is_active: active,
    };
    const { error } = editing
      ? await supabase!.from('coupons').update(payload).eq('id', editing.id)
      : await supabase!.from('coupons').insert(payload);
    setBusy(false);
    if (error) setErr(errorMessage(error)); else onDone();
  }
  return (
    <form onSubmit={submit} className="grid gap-4 sm:grid-cols-2">
      <Field label="كود الكوبون *"><input required dir="ltr" className={`${inputCls} text-left uppercase`} value={code} onChange={(e) => setCode(e.target.value)} placeholder="WELCOME10" /></Field>
      <Field label="نوع الخصم">
        <select value={type} onChange={(e) => setType(e.target.value as 'percent' | 'fixed')} className={inputCls}>
          <option value="percent">نسبة مئوية %</option>
          <option value="fixed">مبلغ ثابت (ج.س)</option>
        </select>
      </Field>
      <Field label="قيمة الخصم *"><input required type="number" min="0" step="0.01" value={value} onChange={(e) => setValue(e.target.value)} className={inputCls} /></Field>
      <Field label="الحد الأدنى للطلب"><input type="number" min="0" step="0.01" value={minTotal} onChange={(e) => setMinTotal(e.target.value)} className={inputCls} /></Field>
      <Field label="أقصى خصم (اختياري)"><input type="number" min="0" step="0.01" value={maxDiscount} onChange={(e) => setMaxDiscount(e.target.value)} className={inputCls} /></Field>
      <Field label="حد الاستخدام الكلي (اختياري)"><input type="number" min="1" step="1" value={usageLimit} onChange={(e) => setUsageLimit(e.target.value)} className={inputCls} /></Field>
      <label className="flex cursor-pointer items-center gap-2 font-medium"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> مفعّل</label>
      {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
      <div><button disabled={busy} className={btnPrimary}>{busy ? 'جارٍ الحفظ…' : 'حفظ الكوبون'}</button></div>
    </form>
  );
}

function AdminSettings() {
  const queryClient = useQueryClient();
  const settings = useQuery({ queryKey: ['settings'], queryFn: fetchSettings });
  const [storeName, setStoreName] = useState('');
  const [tagline, setTagline] = useState('');
  const [currencyCode, setCurrencyCode] = useState('SDG');
  const [currencySymbol, setCurrencySymbol] = useState('ج.س');
  const [taxRate, setTaxRate] = useState('0');
  const [cod, setCod] = useState(true);
  const [bankTransfer, setBankTransfer] = useState(true);
  const [bankName, setBankName] = useState('');
  const [accountName, setAccountName] = useState('');
  const [accountNumber, setAccountNumber] = useState('');
  const [bankInstructions, setBankInstructions] = useState('');
  const [contactEmail, setContactEmail] = useState('');
  const [contactPhone, setContactPhone] = useState('');
  const [contactWhatsapp, setContactWhatsapp] = useState('');
  const [contactAddress, setContactAddress] = useState('');
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const shipping = useQuery({
    queryKey: ['admin-shipping'],
    queryFn: async () => {
      const { data, error } = await supabase!.from('shipping_methods').select('*').order('sort_order');
      if (error) throw error;
      return data as { id: string; name_ar: string; base_fee: number; is_active: boolean }[];
    },
  });
  const [shipFees, setShipFees] = useState<Record<string, string>>({});
  const [shipActive, setShipActive] = useState<Record<string, boolean>>({});
  useEffect(() => {
    if (!shipping.data) return;
    setShipFees(Object.fromEntries(shipping.data.map((m) => [m.id, String(m.base_fee)])));
    setShipActive(Object.fromEntries(shipping.data.map((m) => [m.id, m.is_active])));
  }, [shipping.data]);

  useEffect(() => {
    const s = settings.data;
    if (!s) return;
    if (typeof s.store_name === 'string') setStoreName(s.store_name);
    if (typeof s.store_tagline === 'string') setTagline(s.store_tagline);
    const cur = (s.currency ?? {}) as Record<string, string>;
    if (cur.code) setCurrencyCode(cur.code);
    if (cur.symbol) setCurrencySymbol(cur.symbol);
    if (s.tax_rate != null) setTaxRate(String(s.tax_rate));
    const pm = (s.payment_methods ?? {}) as Record<string, boolean>;
    setCod(pm.cod !== false);
    setBankTransfer(pm.bank_transfer !== false);
    const bank = (s.bank_transfer ?? {}) as Record<string, string>;
    setBankName(bank.bank_name ?? ''); setAccountName(bank.account_name ?? '');
    setAccountNumber(bank.account_number ?? ''); setBankInstructions(bank.instructions ?? '');
    const contact = (s.contact ?? {}) as Record<string, string>;
    setContactEmail(contact.email ?? ''); setContactPhone(contact.phone ?? '');
    setContactWhatsapp(contact.whatsapp ?? ''); setContactAddress(contact.address ?? '');
  }, [settings.data]);

  async function save(e: FormEvent) {
    e.preventDefault(); setBusy(true); setErr(''); setMsg('');
    const rows = [
      { key: 'store_name', value: storeName.trim() || 'سوقنا', is_public: true },
      { key: 'store_tagline', value: tagline.trim(), is_public: true },
      { key: 'currency', value: { code: currencyCode.trim() || 'SDG', symbol: currencySymbol.trim() || 'ج.س' }, is_public: true },
      { key: 'tax_rate', value: Number(taxRate) || 0, is_public: true },
      { key: 'payment_methods', value: { cod, bank_transfer: bankTransfer }, is_public: true },
      { key: 'bank_transfer', value: { bank_name: bankName.trim(), account_name: accountName.trim(), account_number: accountNumber.trim(), instructions: bankInstructions.trim() }, is_public: true },
      { key: 'contact', value: { email: contactEmail.trim(), phone: contactPhone.trim(), whatsapp: contactWhatsapp.trim(), address: contactAddress.trim() }, is_public: true },
    ];
    const { error } = await supabase!.from('store_settings').upsert(rows, { onConflict: 'key' });
    let shipError: unknown = null;
    for (const m of shipping.data ?? []) {
      const { error: e2 } = await supabase!.from('shipping_methods')
        .update({ base_fee: Number(shipFees[m.id]) || 0, is_active: shipActive[m.id] !== false })
        .eq('id', m.id);
      if (e2) shipError = e2;
    }
    setBusy(false);
    if (error || shipError) setErr(errorMessage(error ?? shipError));
    else {
      setMsg('حُفظت إعدادات المتجر ورسوم الشحن.');
      queryClient.invalidateQueries({ queryKey: ['settings'] });
      queryClient.invalidateQueries({ queryKey: ['admin-shipping'] });
    }
  }

  if (settings.isLoading) return <Spinner />;
  return (
    <form onSubmit={save} className="space-y-6">
      <section className={`${cardCls} p-6`}>
        <h3 className="mb-4 font-black">بيانات المتجر</h3>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="اسم المنصة"><input value={storeName} onChange={(e) => setStoreName(e.target.value)} className={inputCls} /></Field>
          <Field label="الشعار النصي"><input value={tagline} onChange={(e) => setTagline(e.target.value)} className={inputCls} /></Field>
          <Field label="رمز العملة"><input dir="ltr" className={`${inputCls} text-left`} value={currencyCode} onChange={(e) => setCurrencyCode(e.target.value)} /></Field>
          <Field label="علامة العملة"><input value={currencySymbol} onChange={(e) => setCurrencySymbol(e.target.value)} className={inputCls} /></Field>
          <Field label="نسبة الضريبة %"><input type="number" min="0" step="0.01" value={taxRate} onChange={(e) => setTaxRate(e.target.value)} className={inputCls} /></Field>
        </div>
      </section>

      <section className={`${cardCls} p-6`}>
        <h3 className="mb-4 font-black">الدفع</h3>
        <div className="mb-4 flex flex-wrap gap-6">
          <label className="flex cursor-pointer items-center gap-2 font-medium">
            <input type="checkbox" checked={cod} onChange={(e) => setCod(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> الدفع عند الاستلام
          </label>
          <label className="flex cursor-pointer items-center gap-2 font-medium">
            <input type="checkbox" checked={bankTransfer} onChange={(e) => setBankTransfer(e.target.checked)} className="h-5 w-5 accent-emerald-600" /> التحويل البنكي / بنكيك
          </label>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="اسم البنك"><input value={bankName} onChange={(e) => setBankName(e.target.value)} placeholder="مثال: بنك الخرطوم" className={inputCls} /></Field>
          <Field label="اسم صاحب الحساب"><input value={accountName} onChange={(e) => setAccountName(e.target.value)} className={inputCls} /></Field>
          <Field label="رقم الحساب"><input dir="ltr" className={`${inputCls} text-left`} value={accountNumber} onChange={(e) => setAccountNumber(e.target.value)} /></Field>
          <Field label="تعليمات التحويل"><input value={bankInstructions} onChange={(e) => setBankInstructions(e.target.value)} placeholder="اكتب رقم الطلب في خانة التعليق…" className={inputCls} /></Field>
        </div>
      </section>

      <section className={`${cardCls} p-6`}>
        <h3 className="mb-4 font-black">بيانات التواصل</h3>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="البريد الإلكتروني"><input type="email" dir="ltr" className={`${inputCls} text-left`} value={contactEmail} onChange={(e) => setContactEmail(e.target.value)} /></Field>
          <Field label="الهاتف"><input dir="ltr" className={`${inputCls} text-left`} value={contactPhone} onChange={(e) => setContactPhone(e.target.value)} /></Field>
          <Field label="واتساب"><input dir="ltr" className={`${inputCls} text-left`} value={contactWhatsapp} onChange={(e) => setContactWhatsapp(e.target.value)} /></Field>
          <Field label="العنوان"><input value={contactAddress} onChange={(e) => setContactAddress(e.target.value)} className={inputCls} /></Field>
        </div>
      </section>

      <section className={`${cardCls} p-6`}>
        <h3 className="mb-4 font-black">طرق الشحن ورسومها</h3>
        <div className="space-y-3">
          {(shipping.data ?? []).map((m) => (
            <div key={m.id} className="flex flex-wrap items-center gap-3">
              <span className="min-w-40 font-bold">{m.name_ar}</span>
              <input type="number" min="0" step="1" value={shipFees[m.id] ?? '0'}
                onChange={(e) => setShipFees((f) => ({ ...f, [m.id]: e.target.value }))}
                className={`${inputCls} w-36`} aria-label={`رسوم ${m.name_ar}`} />
              <span className="text-sm text-stone-500">جنيه</span>
              <label className="flex cursor-pointer items-center gap-2 font-medium">
                <input type="checkbox" checked={shipActive[m.id] !== false}
                  onChange={(e) => setShipActive((a) => ({ ...a, [m.id]: e.target.checked }))}
                  className="h-5 w-5 accent-emerald-600" /> مفعّلة
              </label>
            </div>
          ))}
          {shipping.isLoading && <Spinner />}
        </div>
      </section>

      {msg && <SuccessBox message={msg} />}
      {err && <ErrorBox message={err} />}
      <button disabled={busy} className={`${btnPrimary} px-8 py-3`}>{busy ? 'جارٍ الحفظ…' : 'حفظ كل الإعدادات'}</button>
    </form>
  );
}
