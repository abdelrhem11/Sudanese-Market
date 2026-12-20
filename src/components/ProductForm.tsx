import { useState, type FormEvent } from 'react';
import { supabase } from '../lib/supabase';
import { ErrorBox, Field, SuccessBox, btnPrimary, btnSecondary, inputCls } from './ui';
import { errorMessage, slugify } from '../lib/utils';
import { PRODUCT_STATUS_AR, type Brand, type Category, type Product, type ProductStatus } from '../lib/types';

export interface ProductFormProps {
  product?: Product | null;
  categories: Category[];
  brands: Brand[];
  /** متاجر يمكن الاختيار منها (للإدارة)؛ للتاجر يُمرَّر متجره فقط */
  stores: { id: string; name: string }[];
  /** حالات مسموحة في نموذج الحالة */
  allowedStatuses: ProductStatus[];
  onDone: () => void;
  onCancel?: () => void;
}

export default function ProductForm({ product, categories, brands, stores, allowedStatuses, onDone, onCancel }: ProductFormProps) {
  const [storeId, setStoreId] = useState(product?.store_id ?? stores[0]?.id ?? '');
  const [nameAr, setNameAr] = useState(product?.name_ar ?? '');
  const [slug, setSlug] = useState(product?.slug ?? '');
  const [categoryId, setCategoryId] = useState(product?.category_id ?? '');
  const [brandId, setBrandId] = useState(product?.brand_id ?? '');
  const [price, setPrice] = useState(String(product?.price ?? ''));
  const [compareAt, setCompareAt] = useState(product?.compare_at_price != null ? String(product.compare_at_price) : '');
  const [sku, setSku] = useState(product?.sku ?? '');
  const [unit, setUnit] = useState(product?.unit ?? '');
  const [shortDesc, setShortDesc] = useState(product?.short_description ?? '');
  const [description, setDescription] = useState(product?.description ?? '');
  const [status, setStatus] = useState<ProductStatus>(
    product && allowedStatuses.includes(product.status) ? product.status : allowedStatuses[0],
  );
  const [isFeatured, setIsFeatured] = useState(product?.is_featured ?? false);
  const [imageUrl, setImageUrl] = useState(
    [...(product?.product_images ?? [])].sort((a, b) => a.sort_order - b.sort_order)[0]?.url ?? '',
  );
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [stock, setStock] = useState(
    String((product?.inventory ?? []).filter((i) => !i.variant_id).reduce((s, i) => s + i.quantity, 0) || ''),
  );
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [msg, setMsg] = useState('');

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!storeId) { setErr('اختر المتجر أولاً.'); return; }
    const priceNum = Number(price);
    if (!nameAr.trim() || !(priceNum >= 0)) { setErr('اسم المنتج والسعر مطلوبان.'); return; }
    setBusy(true); setErr(''); setMsg('');
    try {
      const finalSlug = (slug.trim() || slugify(nameAr)).toLowerCase();
      const payload = {
        store_id: storeId,
        category_id: categoryId || null,
        brand_id: brandId || null,
        slug: finalSlug,
        name_ar: nameAr.trim(),
        short_description: shortDesc.trim() || null,
        description: description.trim() || null,
        price: priceNum,
        compare_at_price: compareAt ? Number(compareAt) : null,
        sku: sku.trim() || null,
        unit: unit.trim() || null,
        status,
        is_featured: isFeatured,
      };
      let productId = product?.id;
      if (productId) {
        const { error } = await supabase!.from('products').update(payload).eq('id', productId);
        if (error) throw error;
      } else {
        const { data, error } = await supabase!.from('products').insert(payload).select('id').single();
        if (error) throw error;
        productId = data.id as string;
      }

      // الصورة: رفع ملف إن وجد، وإلا استخدام الرابط
      let finalImage = imageUrl.trim();
      if (imageFile) {
        const ext = imageFile.name.split('.').pop() ?? 'jpg';
        const path = `${productId}/${Date.now()}.${ext}`;
        const { error: upErr } = await supabase!.storage.from('product-images').upload(path, imageFile, { upsert: true });
        if (upErr) throw new Error(`حُفظ المنتج لكن فشل رفع الصورة: ${upErr.message}. تأكد من إنشاء Bucket باسم product-images.`);
        finalImage = supabase!.storage.from('product-images').getPublicUrl(path).data.publicUrl;
      }
      if (finalImage) {
        await supabase!.from('product_images').delete().eq('product_id', productId).eq('sort_order', 0);
        const { error: imgErr } = await supabase!.from('product_images')
          .insert({ product_id: productId, url: finalImage, alt: nameAr.trim(), sort_order: 0 });
        if (imgErr) throw imgErr;
      }

      // المخزون الأساسي (بدون متغيرات)
      if (stock !== '') {
        const qty = Math.max(0, Math.floor(Number(stock) || 0));
        const { data: inv } = await supabase!.from('inventory').select('id')
          .eq('product_id', productId).is('variant_id', null).maybeSingle();
        if (inv) {
          const { error } = await supabase!.from('inventory').update({ quantity: qty }).eq('id', inv.id);
          if (error) throw error;
        } else {
          const { error } = await supabase!.from('inventory').insert({ product_id: productId, variant_id: null, quantity: qty });
          if (error) throw error;
        }
      }
      setMsg(product ? 'حُدّث المنتج بنجاح.' : 'أُضيف المنتج بنجاح.');
      onDone();
    } catch (e2) {
      setErr(errorMessage(e2));
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={onSubmit} className="grid gap-4 sm:grid-cols-2">
      {stores.length > 1 && (
        <Field label="المتجر">
          <select required value={storeId} onChange={(e) => setStoreId(e.target.value)} className={inputCls}>
            <option value="">اختر المتجر…</option>
            {stores.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
          </select>
        </Field>
      )}
      <Field label="اسم المنتج *"><input required value={nameAr} onChange={(e) => setNameAr(e.target.value)} className={inputCls} /></Field>
      <Field label="رابط المنتج (Slug)" hint="حروف إنجليزية وأرقام وشرطات؛ يُولَّد تلقائياً إن تُرك فارغاً">
        <input dir="ltr" className={`${inputCls} text-left`} value={slug} onChange={(e) => setSlug(e.target.value)} placeholder="karkade-500g" />
      </Field>
      <Field label="التصنيف">
        <select value={categoryId} onChange={(e) => setCategoryId(e.target.value)} className={inputCls}>
          <option value="">بدون تصنيف</option>
          {categories.map((c) => <option key={c.id} value={c.id}>{c.parent_id ? '— ' : ''}{c.name_ar}</option>)}
        </select>
      </Field>
      <Field label="العلامة التجارية">
        <select value={brandId} onChange={(e) => setBrandId(e.target.value)} className={inputCls}>
          <option value="">بدون علامة</option>
          {brands.map((b) => <option key={b.id} value={b.id}>{b.name_ar}</option>)}
        </select>
      </Field>
      <Field label="السعر (ج.س) *"><input required type="number" min="0" step="0.01" value={price} onChange={(e) => setPrice(e.target.value)} className={inputCls} /></Field>
      <Field label="السعر قبل الخصم"><input type="number" min="0" step="0.01" value={compareAt} onChange={(e) => setCompareAt(e.target.value)} className={inputCls} /></Field>
      <Field label="الكمية بالمخزون"><input type="number" min="0" step="1" value={stock} onChange={(e) => setStock(e.target.value)} className={inputCls} /></Field>
      <Field label="وحدة البيع" hint="مثال: كيس 500غ، كيلو، قطعة"><input value={unit} onChange={(e) => setUnit(e.target.value)} className={inputCls} /></Field>
      <Field label="SKU"><input dir="ltr" className={`${inputCls} text-left`} value={sku} onChange={(e) => setSku(e.target.value)} /></Field>
      <Field label="حالة المنتج">
        <select value={status} onChange={(e) => setStatus(e.target.value as ProductStatus)} className={inputCls}>
          {allowedStatuses.map((s) => <option key={s} value={s}>{PRODUCT_STATUS_AR[s]}</option>)}
        </select>
      </Field>
      <label className="flex cursor-pointer items-center gap-2 self-end pb-2 font-medium">
        <input type="checkbox" checked={isFeatured} onChange={(e) => setIsFeatured(e.target.checked)} className="h-5 w-5 accent-emerald-600" />
        منتج مميز
      </label>
      <Field label="رابط صورة المنتج"><input dir="ltr" className={`${inputCls} text-left`} value={imageUrl} onChange={(e) => setImageUrl(e.target.value)} placeholder="https://…" /></Field>
      <Field label="أو ارفع صورة">
        <input type="file" accept="image/*" onChange={(e) => setImageFile(e.target.files?.[0] ?? null)} className={inputCls} />
      </Field>
      <div className="sm:col-span-2">
        <Field label="وصف مختصر"><input value={shortDesc} onChange={(e) => setShortDesc(e.target.value)} className={inputCls} maxLength={300} /></Field>
      </div>
      <div className="sm:col-span-2">
        <Field label="الوصف الكامل"><textarea rows={4} value={description} onChange={(e) => setDescription(e.target.value)} className={inputCls} /></Field>
      </div>
      {err && <div className="sm:col-span-2"><ErrorBox message={err} /></div>}
      {msg && <div className="sm:col-span-2"><SuccessBox message={msg} /></div>}
      <div className="flex gap-2 sm:col-span-2">
        <button disabled={busy} className={btnPrimary}>{busy ? 'جارٍ الحفظ…' : product ? 'حفظ التعديلات' : 'إضافة المنتج'}</button>
        {onCancel && <button type="button" onClick={onCancel} className={btnSecondary}>إلغاء</button>}
      </div>
    </form>
  );
}
