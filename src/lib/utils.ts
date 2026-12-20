export function formatPrice(value: number | string | null | undefined, currency = 'ج.س'): string {
  const n = Number(value ?? 0);
  return `${n.toLocaleString('ar-SD', { maximumFractionDigits: 2 })} ${currency}`;
}

export function formatDate(iso: string | null | undefined): string {
  if (!iso) return '—';
  return new Date(iso).toLocaleDateString('ar-SD', { year: 'numeric', month: 'long', day: 'numeric' });
}

export function slugify(text: string): string {
  const base = text.trim().toLowerCase()
    .replace(/[\u0600-\u06FF]+/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return base || `item-${Date.now().toString(36)}`;
}

export function errorMessage(err: unknown): string {
  if (err instanceof Error) return err.message;
  if (typeof err === 'object' && err && 'message' in err) return String((err as { message: unknown }).message);
  return 'حدث خطأ غير متوقع، حاول مرة أخرى.';
}

/** تنظيف نص البحث قبل وضعه داخل مرشح or() في PostgREST */
export function sanitizeSearch(q: string): string {
  return q.replace(/[,()%*\\]/g, ' ').trim();
}
