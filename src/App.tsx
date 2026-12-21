import { Suspense, lazy, type ReactNode } from 'react';
import { Link, Navigate, Route, Routes, useLocation } from 'react-router-dom';
import Layout from './components/Layout';
import { EmptyState, Spinner, btnPrimary } from './components/ui';
import { useAuth } from './context/AuthContext';
const Home = lazy(() => import('./pages/Home'));
const Products = lazy(() => import('./pages/Products'));
const ProductDetail = lazy(() => import('./pages/ProductDetail'));
const StorePage = lazy(() => import('./pages/StorePage'));
const Cart = lazy(() => import('./pages/Cart'));
const Checkout = lazy(() => import('./pages/Checkout'));
const Login = lazy(() => import('./pages/Auth').then((m) => ({ default: m.Login })));
const Register = lazy(() => import('./pages/Auth').then((m) => ({ default: m.Register })));
const ForgotPassword = lazy(() => import('./pages/Auth').then((m) => ({ default: m.ForgotPassword })));
const ResetPassword = lazy(() => import('./pages/Auth').then((m) => ({ default: m.ResetPassword })));
const AccountLayout = lazy(() => import('./pages/Account').then((m) => ({ default: m.AccountLayout })));
const ProfilePage = lazy(() => import('./pages/Account').then((m) => ({ default: m.ProfilePage })));
const AddressesPage = lazy(() => import('./pages/Account').then((m) => ({ default: m.AddressesPage })));
const OrdersPage = lazy(() => import('./pages/Account').then((m) => ({ default: m.OrdersPage })));
const OrderDetailPage = lazy(() => import('./pages/Account').then((m) => ({ default: m.OrderDetailPage })));
const WishlistPage = lazy(() => import('./pages/Account').then((m) => ({ default: m.WishlistPage })));
const SellerPage = lazy(() => import('./pages/Seller'));
const Admin = lazy(() => import('./pages/Admin'));
const StaticPage = lazy(() => import('./pages/StaticPage'));

function RequireAuth({ children }: { children: ReactNode }) {
  const { user, loading, configured } = useAuth();
  const location = useLocation();
  if (loading) return <Spinner />;
  if (!configured) {
    return (
      <EmptyState
        title="وضع المعاينة"
        body="هذه الصفحة تحتاج حساباً، والحسابات تُفعَّل بعد ربط قاعدة بيانات Supabase في ملف .env — راجع README."
        action={<Link to="/" className={btnPrimary}>عودة للرئيسية</Link>}
      />
    );
  }
  if (!user) {
    return <Navigate to={`/login?next=${encodeURIComponent(location.pathname + location.search)}`} replace />;
  }
  return <>{children}</>;
}

function RequireAdmin({ children }: { children: ReactNode }) {
  const { user, loading, configured, isStaff, hasPermission } = useAuth();
  const location = useLocation();
  if (loading) return <Spinner />;
  if (!configured) {
    return <EmptyState title="وضع المعاينة" body="لوحة الإدارة تُفعَّل بعد ربط قاعدة بيانات Supabase ومنح حسابك دوراً إدارياً." />;
  }
  if (!user) return <Navigate to={`/login?next=${encodeURIComponent(location.pathname)}`} replace />;
  if (!isStaff && !hasPermission('dashboard.view')) {
    return (
      <EmptyState
        title="غير مصرح بالدخول"
        body="لوحة الإدارة متاحة لفريق المنصة فقط. إذا كنت من الفريق، اطلب من المدير العام منح حسابك الدور المناسب."
        action={<Link to="/account" className={btnPrimary}>عودة لحسابي</Link>}
      />
    );
  }
  return <>{children}</>;
}

function NotFound() {
  return (
    <EmptyState
      title="الصفحة غير موجودة (404)"
      body="ربما تغيّر الرابط أو حُذفت الصفحة. تصفح المنتجات أو عد للرئيسية."
      action={<Link to="/" className={btnPrimary}>الصفحة الرئيسية</Link>}
    />
  );
}

export default function App() {
  return (
    <Suspense fallback={<Spinner />}><Routes>
      <Route element={<Layout />}>
        <Route index element={<Home />} />
        <Route path="products" element={<Products />} />
        <Route path="products/:slug" element={<ProductDetail />} />
        <Route path="store/:slug" element={<StorePage />} />
        <Route path="cart" element={<RequireAuth><Cart /></RequireAuth>} />
        <Route path="checkout" element={<RequireAuth><Checkout /></RequireAuth>} />
        <Route path="login" element={<Login />} />
        <Route path="register" element={<Register />} />
        <Route path="forgot-password" element={<ForgotPassword />} />
        <Route path="reset-password" element={<ResetPassword />} />
        <Route path="seller" element={<RequireAuth><SellerPage /></RequireAuth>} />
        <Route path="admin" element={<RequireAdmin><Admin /></RequireAdmin>} />
        <Route path="page/:slug" element={<StaticPage />} />
        <Route path="account" element={<RequireAuth><AccountLayout /></RequireAuth>}>
          <Route index element={<ProfilePage />} />
          <Route path="orders" element={<OrdersPage />} />
          <Route path="orders/:id" element={<OrderDetailPage />} />
          <Route path="addresses" element={<AddressesPage />} />
          <Route path="wishlist" element={<WishlistPage />} />
        </Route>
        <Route path="*" element={<NotFound />} />
      </Route>
    </Routes></Suspense>
  );
}
