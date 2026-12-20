import { Link, useParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';
import { fetchSettings } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { Spinner, btnPrimary, cardCls } from '../components/ui';
import { PageShell } from '../components/Layout';
import type { PageRow } from '../lib/types';

const DEFAULTS: Record<string, { title: string; body: string }> = {
  about: {
    title: 'من نحن',
    body: `سوقنا منصة تجارة إلكترونية سودانية تجمع التجار والمشترين من كل ولايات السودان في سوق واحد موثوق.

بدأنا بفكرة بسيطة: منتجات السودان الأصيلة — من الكركديه والتبلدي والعرديب والقضيم إلى الصمغ العربي وصمغ اللبان — تستحق أن تصل إلى كل بيت بسهولة وأمان، إلى جانب منتجات التجار في الإلكترونيات والأزياء والبقالة والمنزل وغيرها.

نحمي المشتري بحجز مبلغ الشراء حتى تأكيد الاستلام، ونتيح الدفع عند الاستلام أو بالتحويل البنكي مع مراجعة إثبات التحويل، ونقيّم التجار والمنتجات بتقييمات حقيقية من مشترين فعليين.`,
  },
  contact: {
    title: 'اتصل بنا',
    body: `يسعدنا خدمتك والإجابة عن استفساراتك حول الطلبات والمنتجات وفتح متجر على المنصة.

يمكنك التواصل معنا عبر بيانات التواصل الظاهرة أسفل الصفحة، أو من خلال حسابك بعد تسجيل الدخول لمتابعة طلباتك مباشرة.

إذا كنت تاجراً وتريد البيع على سوقنا، توجّه إلى صفحة «بِع على سوقنا» وقدّم طلبك، وسيتواصل معك فريقنا بعد مراجعته.`,
  },
  privacy: {
    title: 'سياسة الخصوصية',
    body: `نحترم خصوصيتك ونلتزم بحماية بياناتك الشخصية.

نجمع فقط البيانات اللازمة لتشغيل المنصة: الاسم ورقم الهاتف والبريد الإلكتروني وعنوان التوصيل وتفاصيل طلباتك. تُستخدم هذه البيانات لتنفيذ الطلبات والتوصيل والتواصل معك بشأنها، ولا تُباع لأي طرف ثالث.

تُحفظ البيانات في قاعدة بيانات مؤمّنة بسياسات وصول صارمة (Row Level Security)، فلا يطّلع أي مستخدم على بيانات مستخدم آخر، ولا يرى التاجر إلا طلبات منتجاته.

يحق لك طلب تعديل بياناتك أو حذف حسابك بالتواصل مع إدارة المنصة.`,
  },
  terms: {
    title: 'الشروط والأحكام',
    body: `باستخدامك منصة سوقنا فأنت توافق على هذه الشروط.

المنصة وسيط بين التجار والمشترين؛ كل تاجر مسؤول عن صحة وصف منتجاته وأسعارها وتوفرها. تُعرض الأسعار بالجنيه السوداني ما لم يُذكر خلاف ذلك.

يُعد الطلب مؤكداً بعد إتمامه في المنصة، وفي حال الدفع بالتحويل البنكي يُعتمد الدفع بعد مراجعة إثبات التحويل من إدارة المنصة، ولا يُعتبر الطلب مدفوعاً قبل ذلك.

يحق للمنصة إلغاء أي طلب يتبين عدم صحة بياناته أو تعذر تنفيذه، مع إعادة أي مبلغ مدفوع لصاحبه.

يُحظر استخدام المنصة في بيع منتجات مخالفة للقانون أو منتهكة لحقوق الآخرين، ويحق للمنصة إيقاف أي متجر يخالف ذلك.`,
  },
  returns: {
    title: 'سياسة الاستبدال والاسترجاع',
    body: `رضاك أولويتنا. إذا وصلك منتج تالف أو مختلف عما طلبته، تواصل معنا خلال 48 ساعة من الاستلام مع صور توضح المشكلة.

يُستبدل المنتج أو يُسترجع مبلغه بعد التحقق، على أن يكون المنتج بحالته الأصلية غير مستخدم، باستثناء العيوب المصنعية والتلف أثناء الشحن.

المنتجات الغذائية والمحاصيل القابلة للتلف تُراجع حالتها عند الاستلام مباشرة، ويُبلَّغ عن أي مشكلة في نفس اليوم.

تُعاد المبالغ المستردة بنفس طريقة الدفع الأصلية متى أمكن، خلال مدة معقولة بعد اعتماد الاسترجاع.`,
  },
  'shipping-policy': {
    title: 'سياسة الشحن والتوصيل',
    body: `نوصل الطلبات داخل الولايات وبينها عبر طرق الشحن المتاحة عند إتمام الطلب، وتظهر رسوم كل طريقة ومدتها المتوقعة قبل تأكيد الطلب.

تُجهَّز الطلبات بعد تأكيدها — وبعد اعتماد الدفع في حال التحويل البنكي — ثم تُشحن ويُحدَّث حالتها في حسابك خطوة بخطوة حتى التسليم.

يرجى التأكد من صحة رقم الهاتف والعنوان لضمان وصول الطلب دون تأخير، وتفقّد المنتج عند الاستلام قبل تأكيد الاستلام في المنصة.`,
  },
  faq: {
    title: 'الأسئلة الشائعة',
    body: `كيف أطلب؟
تصفح المنتجات، أضف ما تريد إلى السلة، ثم أكمل الطلب بعنوانك واختر طريقة الشحن والدفع.

ما طرق الدفع المتاحة؟
الدفع نقداً عند الاستلام، أو التحويل البنكي/بنكيك مع رفع إثبات التحويل ليراجعه فريق المنصة.

متى يُحوَّل مبلغي للتاجر؟
لا يُحوَّل إلا بعد تأكيد استلامك للطلب، حمايةً لك.

كيف أبيع على سوقنا؟
أنشئ حساباً ثم توجّه إلى صفحة «بِع على سوقنا» وقدّم طلب تاجر، وبعد الاعتماد يمكنك إضافة منتجاتك فوراً.

هل التقييمات حقيقية؟
نعم، لا يستطيع تقييم منتج إلا من اشتراه واستلمه فعلياً.`,
  },
};

export default function StaticPage() {
  const { slug = 'about' } = useParams();
  const { configured } = useAuth();

  const page = useQuery({
    queryKey: ['page', slug],
    enabled: configured,
    queryFn: async () => {
      const { data, error } = await supabase!.from('pages').select('*').eq('slug', slug).maybeSingle();
      if (error) throw error;
      return data as PageRow | null;
    },
  });
  const settings = useQuery({ queryKey: ['settings'], queryFn: fetchSettings, enabled: configured });
  const contact = (settings.data?.contact ?? {}) as Record<string, string>;

  const fallback = DEFAULTS[slug] ?? { title: 'صفحة', body: 'المحتوى قيد الإعداد.' };
  const title = page.data?.title ?? fallback.title;
  const body = page.data?.body?.trim() ? page.data.body : fallback.body;

  if (configured && page.isLoading) return <Spinner />;
  return (
    <PageShell title={title}>
      <article className={`${cardCls} mx-auto max-w-3xl p-7`}>
        <div className="leading-loose whitespace-pre-line text-stone-700 dark:text-stone-200">{body}</div>
        {slug === 'contact' && (contact.phone || contact.email || contact.whatsapp || contact.address) && (
          <ul className="mt-6 space-y-2 border-t border-stone-200 pt-5 font-medium dark:border-stone-800">
            {contact.phone && <li>📞 الهاتف: <span dir="ltr">{contact.phone}</span></li>}
            {contact.whatsapp && <li>💬 واتساب: <span dir="ltr">{contact.whatsapp}</span></li>}
            {contact.email && <li>✉️ البريد: {contact.email}</li>}
            {contact.address && <li>📍 العنوان: {contact.address}</li>}
          </ul>
        )}
        {slug === 'about' && (
          <div className="mt-6 text-center">
            <Link to="/products" className={btnPrimary}>ابدأ التسوق</Link>
          </div>
        )}
      </article>
    </PageShell>
  );
}
