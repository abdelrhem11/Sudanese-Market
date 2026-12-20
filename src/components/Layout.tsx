import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { Link, NavLink, Outlet, useNavigate } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { useAuth } from '../context/AuthContext';
import { fetchCategories, fetchSettings } from '../lib/api';
import { supabase } from '../lib/supabase';
import { errorMessage } from '../lib/utils';

function useDarkMode() {
  const [dark, setDark] = useState(() => {
    const saved = localStorage.getItem('souqna-theme');
    if (saved) return saved === 'dark';
    return window.matchMedia?.('(prefers-color-scheme: dark)').matches ?? false;
  });
  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
    localStorage.setItem('souqna-theme', dark ? 'dark' : 'light');
  }, [dark]);
  return { dark, toggle: () => setDark((d) => !d) };
}

export default function Layout() {
  const { user, configured, isStaff, roles, signOut } = useAuth();
  const navigate = useNavigate();
  const { dark, toggle } = useDarkMode();
  const [search, setSearch] = useState('');
  const [menuOpen, setMenuOpen] = useState(false);

  const { data: categories = [] } = useQuery({ queryKey: ['categories'], queryFn: fetchCategories, enabled: configured });
  const { data: settings = {} } = useQuery({ queryKey: ['settings'], queryFn: fetchSettings, enabled: configured });
  const storeName = typeof settings.store_name === 'string' ? settings.store_name : 'سوقنا';
  const contact = (settings.contact ?? {}) as Record<string, string>;
  const topCategories = categories.filter((c) => !c.parent_id).slice(0, 8);

  function onSearch(e: FormEvent) {
    e.preventDefault();
    navigate(`/products${search.trim() ? `?q=${encodeURIComponent(search.trim())}` : ''}`);
    setMenuOpen(false);
  }

  const navCls = ({ isActive }: { isActive: boolean }) =>
    `rounded-lg px-3 py-2 font-bold transition ${isActive ? 'bg-emerald-50 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300' : 'text-stone-700 hover:bg-stone-100 dark:text-stone-200 dark:hover:bg-stone-800'}`;

  return (
    <div className="flex min-h-screen flex-col bg-stone-50 text-stone-900 dark:bg-stone-950 dark:text-stone-100">
      <header className="sticky top-0 z-40 border-b border-stone-200 bg-white/95 backdrop-blur dark:border-stone-800 dark:bg-stone-900/95">
        <div className="mx-auto flex max-w-7xl items-center gap-3 px-4 py-3">
          <Link to="/" className="flex shrink-0 items-center gap-2">
            <img src="https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/brand-images/souqna-logo.webp" alt="شعار سوقنا" className="h-11 w-11 rounded-xl bg-white object-cover ring-1 ring-emerald-100" />
            <span className="leading-tight">
              <span className="block text-xl font-black">{storeName}</span>
              <span className="block text-xs font-medium text-stone-500 dark:text-stone-400">سوق السودان الإلكتروني</span>
            </span>
          </Link>

          <form onSubmit={onSearch} className="mx-2 hidden flex-1 md:flex">
            <div className="relative w-full">
              <input
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder="ابحث عن منتج، كركديه، صمغ عربي…"
                className="w-full rounded-xl border border-stone-300 bg-stone-50 py-2.5 pr-4 pl-12 outline-none focus:border-emerald-500 focus:bg-white focus:ring-2 focus:ring-emerald-200 dark:border-stone-700 dark:bg-stone-800 dark:focus:ring-emerald-900"
              />
              <button type="submit" aria-label="بحث" className="absolute top-1/2 left-2 -translate-y-1/2 rounded-lg bg-emerald-600 px-3 py-1.5 font-bold text-white hover:bg-emerald-700">بحث</button>
            </div>
          </form>

          <nav className="mr-auto flex items-center gap-1">
            <NavLink to="/products" className={`${navCls} hidden lg:block`}>المنتجات</NavLink>
            <NavLink to="/account/wishlist" className={navCls} title="المفضلة">♥ <span className="hidden sm:inline">المفضلة</span></NavLink>
            <NavLink to="/cart" className={navCls} title="سلة المشتريات">🛒 <span className="hidden sm:inline">السلة</span></NavLink>
            {user ? (
              <>
                <NavLink to="/account" className={navCls}>حسابي</NavLink>
                {(isStaff) && <NavLink to="/admin" className={`${navCls} hidden md:block`}>الإدارة</NavLink>}
                {roles.includes('seller') && <NavLink to="/seller" className={`${navCls} hidden md:block`}>متجري</NavLink>}
                <button onClick={async () => { await signOut(); navigate('/'); }} className="rounded-lg px-3 py-2 font-bold text-red-600 hover:bg-red-50 dark:hover:bg-red-950">
                  خروج
                </button>
              </>
            ) : (
              <Link to="/login" className="rounded-xl bg-emerald-600 px-4 py-2 font-bold text-white hover:bg-emerald-700">دخول</Link>
            )}
            <button onClick={toggle} aria-label="تبديل الوضع الداكن" className="rounded-lg px-2.5 py-2 text-lg hover:bg-stone-100 dark:hover:bg-stone-800">
              {dark ? '☀️' : '🌙'}
            </button>
            <button onClick={() => setMenuOpen((o) => !o)} aria-label="القائمة" className="rounded-lg px-2.5 py-2 text-lg hover:bg-stone-100 md:hidden dark:hover:bg-stone-800">☰</button>
          </nav>
        </div>

        <div className="border-t border-stone-100 dark:border-stone-800">
          <div className="mx-auto flex max-w-7xl gap-1 overflow-x-auto px-4 py-1.5">
            <NavLink to="/products?category=sudanese-crops" className="shrink-0 rounded-full bg-amber-100 px-3 py-1 font-bold text-amber-900 hover:bg-amber-200 dark:bg-amber-950 dark:text-amber-200">
              🌾 المحاصيل السودانية
            </NavLink>
            {topCategories.filter((c) => c.slug !== 'sudanese-crops').map((c) => (
              <NavLink key={c.id} to={`/products?category=${c.slug}`} className="shrink-0 rounded-full px-3 py-1 font-medium text-stone-600 hover:bg-stone-100 dark:text-stone-300 dark:hover:bg-stone-800">
                {c.name_ar}
              </NavLink>
            ))}
            <NavLink to="/seller" className="mr-auto shrink-0 rounded-full px-3 py-1 font-bold text-emerald-700 hover:bg-emerald-50 dark:text-emerald-400 dark:hover:bg-emerald-950">
              بِع على سوقنا
            </NavLink>
          </div>
        </div>

        {menuOpen && (
          <div className="border-t border-stone-100 px-4 py-3 md:hidden dark:border-stone-800">
            <form onSubmit={onSearch} className="flex gap-2">
              <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="ابحث عن منتج…" className="flex-1 rounded-xl border border-stone-300 px-3 py-2 dark:border-stone-700 dark:bg-stone-800" />
              <button type="submit" className="rounded-xl bg-emerald-600 px-4 font-bold text-white">بحث</button>
            </form>
            <div className="mt-3 flex flex-wrap gap-2">
              <NavLink to="/products" className={navCls} onClick={() => setMenuOpen(false)}>كل المنتجات</NavLink>
              <NavLink to="/account/orders" className={navCls} onClick={() => setMenuOpen(false)}>طلباتي</NavLink>
              {isStaff && <NavLink to="/admin" className={navCls} onClick={() => setMenuOpen(false)}>لوحة الإدارة</NavLink>}
              <NavLink to="/seller" className={navCls} onClick={() => setMenuOpen(false)}>بوابة التجار</NavLink>
            </div>
          </div>
        )}
      </header>

      {!configured && (
        <div className="bg-amber-100 px-4 py-2.5 text-center font-medium text-amber-900 dark:bg-amber-950 dark:text-amber-200">
          ⚠️ وضع المعاينة: لم يتم ربط قاعدة البيانات بعد. اضبط متغيرات Supabase في ملف <code dir="ltr">.env</code> لتفعيل المنتجات والحسابات والطلبات — راجع ملف README.
        </div>
      )}

      <main className="mx-auto w-full max-w-7xl flex-1 px-4 py-6">
        <Outlet />
      </main>

      <Footer storeName={storeName} contact={contact} />
    </div>
  );
}

function Footer({ storeName, contact }: { storeName: string; contact: Record<string, string> }) {
  const [email, setEmail] = useState('');
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);

  async function subscribe(e: FormEvent) {
    e.preventDefault();
    if (!supabase) { setMsg('النشرة البريدية غير مفعلة حتى يتم ربط قاعدة البيانات.'); return; }
    setBusy(true); setMsg('');
    const { error } = await supabase.from('newsletter_subscribers').insert({ email: email.trim().toLowerCase() });
    setBusy(false);
    if (error) {
      setMsg(error.code === '23505' ? 'هذا البريد مشترك مسبقاً، شكراً لك!' : errorMessage(error));
    } else {
      setMsg('تم الاشتراك بنجاح، أهلاً بك في سوقنا!');
      setEmail('');
    }
  }

  const col = (title: string, links: [string, string][]) => (
    <div>
      <h4 className="mb-3 font-black">{title}</h4>
      <ul className="space-y-2">
        {links.map(([label, to]) => (
          <li key={to}><Link to={to} className="text-stone-300 hover:text-white hover:underline">{label}</Link></li>
        ))}
      </ul>
    </div>
  );

  return (
    <footer className="mt-10 bg-stone-900 text-stone-100">
      <div className="mx-auto grid max-w-7xl gap-10 px-4 py-12 md:grid-cols-2 lg:grid-cols-4">
        <div>
          <div className="flex items-center gap-2">
            <img src="https://zlagnbooybgxfiwvofvk.supabase.co/storage/v1/object/public/brand-images/souqna-logo.webp" alt="شعار سوقنا" className="h-11 w-11 rounded-xl bg-white object-cover ring-1 ring-emerald-100" />
            <span className="text-xl font-black">{storeName}</span>
          </div>
          <p className="mt-3 leading-relaxed text-stone-300">
            سوق إلكتروني سوداني يجمع التجار والمشترين في مكان واحد، مع قسم مميز للمحاصيل السودانية الأصيلة، ودفع عند الاستلام أو تحويل بنكي، وحماية للمشتري حتى تأكيد الاستلام.
          </p>
          {(contact.phone || contact.email || contact.whatsapp) && (
            <ul className="mt-4 space-y-1 text-stone-300">
              {contact.phone && <li>📞 <span dir="ltr">{contact.phone}</span></li>}
              {contact.whatsapp && <li>💬 واتساب: <span dir="ltr">{contact.whatsapp}</span></li>}
              {contact.email && <li>✉️ {contact.email}</li>}
              {contact.address && <li>📍 {contact.address}</li>}
            </ul>
          )}
        </div>
        {col('تسوّق', [['كل المنتجات', '/products'], ['المحاصيل السودانية', '/products?category=sudanese-crops'], ['سلة المشتريات', '/cart'], ['المفضلة', '/account/wishlist'], ['طلباتي', '/account/orders']])}
        {col('عن المنصة', [['من نحن', '/page/about'], ['اتصل بنا', '/page/contact'], ['الأسئلة الشائعة', '/page/faq'], ['بِع على سوقنا', '/seller']])}
        <div>
          <h4 className="mb-3 font-black">النشرة البريدية</h4>
          <p className="mb-3 text-stone-300">اشترك ليصلك جديد المنتجات والعروض الموسمية.</p>
          <form onSubmit={subscribe} className="flex gap-2">
            <input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} placeholder="بريدك الإلكتروني"
              className="min-w-0 flex-1 rounded-xl border border-stone-700 bg-stone-800 px-3 py-2.5 text-white outline-none focus:border-emerald-500" />
            <button disabled={busy} className="shrink-0 rounded-xl bg-emerald-600 px-4 font-bold text-white hover:bg-emerald-700 disabled:opacity-50">
              {busy ? '…' : 'اشترك'}
            </button>
          </form>
          {msg && <p className="mt-2 text-sm font-medium text-emerald-300">{msg}</p>}
          <ul className="mt-5 space-y-2">
            {[['سياسة الخصوصية', '/page/privacy'], ['الشروط والأحكام', '/page/terms'], ['الاستبدال والاسترجاع', '/page/returns'], ['الشحن والتوصيل', '/page/shipping-policy']].map(([label, to]) => (
              <li key={to}><Link to={to} className="text-stone-300 hover:text-white hover:underline">{label}</Link></li>
            ))}
          </ul>
        </div>
      </div>
      <div className="border-t border-stone-800 py-4 text-center text-sm text-stone-400">
        © {new Date().getFullYear()} {storeName} — صُنع في السودان 🇸🇩
      </div>
    </footer>
  );
}

export function PageShell({ title, subtitle, children }: { title: string; subtitle?: string; children: ReactNode }) {
  return (
    <div className="fade-up">
      <h1 className="text-3xl font-black">{title}</h1>
      {subtitle && <p className="mt-1 text-stone-500 dark:text-stone-400">{subtitle}</p>}
      <div className="mt-6">{children}</div>
    </div>
  );
}
