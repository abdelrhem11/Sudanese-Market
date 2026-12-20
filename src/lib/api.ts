import { db, supabase } from './supabase';
import { sanitizeSearch } from './utils';
import type { Banner, Brand, Category, Product, ShippingMethod, StoreSetting } from './types';

export const PRODUCT_SELECT =
  '*, product_images(url, alt, sort_order), inventory(variant_id, quantity), seller_stores(id, slug, name, city, rating_avg, rating_count), categories(id, slug, name_ar), brands(id, slug, name_ar)';

export async function fetchCategories(): Promise<Category[]> {
  if (!supabase) return [];
  const { data, error } = await supabase.from('categories').select('*').eq('is_active', true).order('sort_order');
  if (error) throw error;
  return (data ?? []) as Category[];
}

export async function fetchBrands(): Promise<Brand[]> {
  if (!supabase) return [];
  const { data, error } = await supabase.from('brands').select('*').eq('is_active', true).order('sort_order');
  if (error) throw error;
  return (data ?? []) as Brand[];
}

export async function fetchBanners(): Promise<Banner[]> {
  if (!supabase) return [];
  const now = new Date().toISOString();
  const { data, error } = await supabase.from('banners').select('*').eq('is_active', true).order('sort_order');
  if (error) throw error;
  return ((data ?? []) as Banner[]).filter(
    (b) => (!b.starts_at || b.starts_at <= now) && (!b.ends_at || b.ends_at > now),
  );
}

export async function fetchSettings(): Promise<Record<string, unknown>> {
  if (!supabase) return {};
  const { data, error } = await supabase.from('store_settings').select('key, value, is_public');
  if (error) return {};
  const out: Record<string, unknown> = {};
  for (const row of (data ?? []) as StoreSetting[]) out[row.key] = row.value;
  return out;
}

export async function fetchShippingMethods(): Promise<ShippingMethod[]> {
  if (!supabase) return [];
  const { data, error } = await supabase.from('shipping_methods').select('*').eq('is_active', true).order('sort_order');
  if (error) throw error;
  return (data ?? []) as ShippingMethod[];
}

export interface ProductFilters {
  search?: string;
  categorySlug?: string;
  brandId?: string;
  minPrice?: number;
  maxPrice?: number;
  inStockOnly?: boolean;
  featuredOnly?: boolean;
  storeId?: string;
  sort?: 'newest' | 'price_asc' | 'price_desc' | 'rating' | 'sales';
  page?: number;
  pageSize?: number;
}

export async function fetchProducts(f: ProductFilters): Promise<{ items: Product[]; total: number }> {
  if (!supabase) return { items: [], total: 0 };
  const page = f.page ?? 1;
  const pageSize = f.pageSize ?? 12;

  let categoryId: string | undefined;
  if (f.categorySlug) {
    const { data: cat } = await supabase.from('categories').select('id').eq('slug', f.categorySlug).maybeSingle();
    if (!cat) return { items: [], total: 0 };
    // تضمين التصنيفات الفرعية عند اختيار تصنيف رئيسي
    const { data: children } = await supabase.from('categories').select('id').eq('parent_id', cat.id);
    const ids = [cat.id, ...((children ?? []).map((c: { id: string }) => c.id))];
    categoryId = ids.join(',');
  }

  const select = f.inStockOnly
    ? PRODUCT_SELECT.replace('inventory(', 'inventory!inner(')
    : PRODUCT_SELECT;
  let q = supabase.from('products').select(select, { count: 'exact' }).eq('status', 'active');

  if (categoryId) q = q.in('category_id', categoryId.split(','));
  if (f.brandId) q = q.eq('brand_id', f.brandId);
  if (f.storeId) q = q.eq('store_id', f.storeId);
  if (f.featuredOnly) q = q.eq('is_featured', true);
  if (f.minPrice != null) q = q.gte('price', f.minPrice);
  if (f.maxPrice != null) q = q.lte('price', f.maxPrice);
  if (f.inStockOnly) q = q.gt('inventory.quantity', 0);
  const term = f.search ? sanitizeSearch(f.search) : '';
  if (term) q = q.or(`name_ar.ilike.%${term}%,description.ilike.%${term}%,short_description.ilike.%${term}%`);

  switch (f.sort) {
    case 'price_asc': q = q.order('price', { ascending: true }); break;
    case 'price_desc': q = q.order('price', { ascending: false }); break;
    case 'rating': q = q.order('rating_avg', { ascending: false }); break;
    case 'sales': q = q.order('sales_count', { ascending: false }); break;
    default: q = q.order('created_at', { ascending: false });
  }
  q = q.range((page - 1) * pageSize, page * pageSize - 1);

  const { data, error, count } = await q;
  if (error) throw error;
  return { items: (data ?? []) as unknown as Product[], total: count ?? 0 };
}

export function productImage(p: Product): string | null {
  const imgs = [...(p.product_images ?? [])].sort((a, b) => a.sort_order - b.sort_order);
  return imgs[0]?.url ?? null;
}

export function productStock(p: Product): number {
  return (p.inventory ?? []).reduce((sum, i) => sum + (i.quantity ?? 0), 0);
}

export async function rpc<T>(name: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await db().rpc(name, args);
  if (error) throw error;
  return data as T;
}
