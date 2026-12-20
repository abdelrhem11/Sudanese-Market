import { createClient, type SupabaseClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const isSupabaseConfigured = Boolean(
  url && anonKey && !url.includes('your-project-ref') && anonKey !== 'your-anon-public-key',
);

/** عميل Supabase، أو null إذا لم تُضبط متغيرات البيئة بعد. */
export const supabase: SupabaseClient | null = isSupabaseConfigured
  ? createClient(url as string, anonKey as string)
  : null;

/** يعيد العميل أو يرمي خطأ عربياً واضحاً عند غياب الإعدادات. */
export function db(): SupabaseClient {
  if (!supabase) throw new Error('لم يتم ربط قاعدة البيانات بعد. اضبط VITE_SUPABASE_URL وVITE_SUPABASE_ANON_KEY في ملف .env');
  return supabase;
}
