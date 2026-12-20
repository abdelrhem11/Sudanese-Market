import { useState, type FormEvent } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { useAuth } from '../context/AuthContext';
import { ErrorBox, Field, SuccessBox, btnPrimary, cardCls, inputCls } from '../components/ui';
import { errorMessage } from '../lib/utils';

function AuthShell({ title, subtitle, children }: { title: string; subtitle: string; children: React.ReactNode }) {
  return (
    <div className="fade-up mx-auto max-w-md">
      <div className={`${cardCls} p-7`}>
        <div className="mb-6 text-center">
          <span className="mx-auto flex h-14 w-14 items-center justify-center rounded-2xl bg-emerald-600 text-2xl font-black text-white">س</span>
          <h1 className="mt-3 text-2xl font-black">{title}</h1>
          <p className="mt-1 text-stone-500 dark:text-stone-400">{subtitle}</p>
        </div>
        {children}
      </div>
    </div>
  );
}

function useNext(): string {
  const [params] = useSearchParams();
  const next = params.get('next');
  return next && next.startsWith('/') ? next : '/account';
}

export function Login() {
  const { configured } = useAuth();
  const navigate = useNavigate();
  const next = useNext();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!supabase) { setErr('تسجيل الدخول غير متاح حتى يتم ربط قاعدة البيانات.'); return; }
    setBusy(true); setErr('');
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    setBusy(false);
    if (error) setErr(error.message === 'Invalid login credentials' ? 'البريد أو كلمة المرور غير صحيحة.' : errorMessage(error));
    else navigate(next);
  }

  return (
    <AuthShell title="تسجيل الدخول" subtitle="أهلاً بعودتك إلى سوقنا">
      <form onSubmit={onSubmit} className="space-y-4">
        <Field label="البريد الإلكتروني">
          <input type="email" required dir="ltr" className={`${inputCls} text-left`} value={email} onChange={(e) => setEmail(e.target.value)} placeholder="name@example.com" />
        </Field>
        <Field label="كلمة المرور">
          <input type="password" required dir="ltr" className={`${inputCls} text-left`} value={password} onChange={(e) => setPassword(e.target.value)} placeholder="••••••••" />
        </Field>
        {err && <ErrorBox message={err} />}
        {!configured && <ErrorBox message="وضع المعاينة: اربط Supabase في ملف .env لتفعيل الحسابات." />}
        <button disabled={busy} className={`${btnPrimary} w-full py-3`}>{busy ? 'جارٍ الدخول…' : 'دخول'}</button>
      </form>
      <div className="mt-5 flex items-center justify-between font-medium">
        <Link to={`/register?next=${encodeURIComponent(next)}`} className="text-emerald-700 hover:underline dark:text-emerald-400">إنشاء حساب جديد</Link>
        <Link to="/forgot-password" className="text-stone-500 hover:underline dark:text-stone-400">نسيت كلمة المرور؟</Link>
      </div>
    </AuthShell>
  );
}

export function Register() {
  const { configured } = useAuth();
  const navigate = useNavigate();
  const next = useNext();
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!supabase) { setErr('إنشاء الحساب غير متاح حتى يتم ربط قاعدة البيانات.'); return; }
    if (password.length < 8) { setErr('كلمة المرور يجب أن تكون 8 أحرف على الأقل.'); return; }
    setBusy(true); setErr(''); setMsg('');
    const { data, error } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: { data: { full_name: fullName.trim(), phone: phone.trim() } },
    });
    setBusy(false);
    if (error) { setErr(errorMessage(error)); return; }
    if (data.session) navigate(next);
    else setMsg('تم إنشاء حسابك! تحقق من بريدك الإلكتروني لتأكيد الحساب ثم سجّل الدخول.');
  }

  return (
    <AuthShell title="إنشاء حساب" subtitle="انضم إلى سوقنا وتسوّق من تجار السودان">
      <form onSubmit={onSubmit} className="space-y-4">
        <Field label="الاسم الكامل">
          <input required value={fullName} onChange={(e) => setFullName(e.target.value)} placeholder="مثال: محمد أحمد" className={inputCls} />
        </Field>
        <Field label="رقم الهاتف">
          <input required dir="ltr" className={`${inputCls} text-left`} value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="+2499xxxxxxxx" />
        </Field>
        <Field label="البريد الإلكتروني">
          <input type="email" required dir="ltr" className={`${inputCls} text-left`} value={email} onChange={(e) => setEmail(e.target.value)} placeholder="name@example.com" />
        </Field>
        <Field label="كلمة المرور" hint="8 أحرف على الأقل">
          <input type="password" required dir="ltr" className={`${inputCls} text-left`} value={password} onChange={(e) => setPassword(e.target.value)} placeholder="••••••••" />
        </Field>
        {err && <ErrorBox message={err} />}
        {msg && <SuccessBox message={msg} />}
        {!configured && <ErrorBox message="وضع المعاينة: اربط Supabase في ملف .env لتفعيل الحسابات." />}
        <button disabled={busy} className={`${btnPrimary} w-full py-3`}>{busy ? 'جارٍ إنشاء الحساب…' : 'إنشاء الحساب'}</button>
      </form>
      <p className="mt-5 text-center font-medium">
        عندك حساب؟{' '}
        <Link to={`/login?next=${encodeURIComponent(next)}`} className="text-emerald-700 hover:underline dark:text-emerald-400">سجّل الدخول</Link>
      </p>
    </AuthShell>
  );
}

export function ForgotPassword() {
  const [email, setEmail] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!supabase) { setErr('الخدمة غير متاحة حتى يتم ربط قاعدة البيانات.'); return; }
    setBusy(true); setErr(''); setMsg('');
    const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), {
      redirectTo: `${window.location.origin}/reset-password`,
    });
    setBusy(false);
    if (error) setErr(errorMessage(error));
    else setMsg('إذا كان هذا البريد مسجلاً لدينا، ستصلك رسالة لإعادة تعيين كلمة المرور.');
  }

  return (
    <AuthShell title="استعادة كلمة المرور" subtitle="أدخل بريدك وسنرسل لك رابط إعادة التعيين">
      <form onSubmit={onSubmit} className="space-y-4">
        <Field label="البريد الإلكتروني">
          <input type="email" required dir="ltr" className={`${inputCls} text-left`} value={email} onChange={(e) => setEmail(e.target.value)} placeholder="name@example.com" />
        </Field>
        {err && <ErrorBox message={err} />}
        {msg && <SuccessBox message={msg} />}
        <button disabled={busy} className={`${btnPrimary} w-full py-3`}>{busy ? 'جارٍ الإرسال…' : 'إرسال رابط الاستعادة'}</button>
      </form>
      <p className="mt-5 text-center font-medium">
        <Link to="/login" className="text-emerald-700 hover:underline dark:text-emerald-400">العودة لتسجيل الدخول</Link>
      </p>
    </AuthShell>
  );
}

export function ResetPassword() {
  const navigate = useNavigate();
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!supabase) { setErr('الخدمة غير متاحة حتى يتم ربط قاعدة البيانات.'); return; }
    if (password.length < 8) { setErr('كلمة المرور يجب أن تكون 8 أحرف على الأقل.'); return; }
    setBusy(true); setErr('');
    const { error } = await supabase.auth.updateUser({ password });
    setBusy(false);
    if (error) setErr(errorMessage(error));
    else { setMsg('تم تحديث كلمة المرور بنجاح.'); setTimeout(() => navigate('/account'), 1200); }
  }

  return (
    <AuthShell title="كلمة مرور جديدة" subtitle="اختر كلمة مرور قوية لحسابك">
      <form onSubmit={onSubmit} className="space-y-4">
        <Field label="كلمة المرور الجديدة" hint="8 أحرف على الأقل">
          <input type="password" required dir="ltr" className={`${inputCls} text-left`} value={password} onChange={(e) => setPassword(e.target.value)} placeholder="••••••••" />
        </Field>
        {err && <ErrorBox message={err} />}
        {msg && <SuccessBox message={msg} />}
        <button disabled={busy} className={`${btnPrimary} w-full py-3`}>{busy ? 'جارٍ الحفظ…' : 'حفظ كلمة المرور'}</button>
      </form>
    </AuthShell>
  );
}
