-- سوقنا: تشديد سياسات التخزين (آمن لإعادة التشغيل)
-- قبل هذا: أي مستخدم مسجل كان يستطيع رفع/تعديل/حذف صور البانرات والشعار والمنتجات.

drop policy if exists "authenticated upload public images" on storage.objects;
drop policy if exists "authenticated update public images" on storage.objects;
drop policy if exists "authenticated delete public images" on storage.objects;
drop policy if exists "staff manage site images" on storage.objects;
drop policy if exists "staff update site images" on storage.objects;
drop policy if exists "staff delete site images" on storage.objects;
drop policy if exists "product image upload" on storage.objects;
drop policy if exists "product image update" on storage.objects;
drop policy if exists "product image delete" on storage.objects;
drop policy if exists "own avatar upload" on storage.objects;
drop policy if exists "own avatar update" on storage.objects;
drop policy if exists "own avatar delete" on storage.objects;

-- صور الموقع (بانرات/شعار/تصنيفات): فريق التسويق أو الإعدادات فقط
create policy "staff manage site images" on storage.objects for insert to authenticated
  with check (bucket_id in ('category-images','brand-images','banners')
    and (public.has_permission(auth.uid(), 'marketing.manage') or public.has_permission(auth.uid(), 'settings.manage')));
create policy "staff update site images" on storage.objects for update to authenticated
  using (bucket_id in ('category-images','brand-images','banners')
    and (public.has_permission(auth.uid(), 'marketing.manage') or public.has_permission(auth.uid(), 'settings.manage')));
create policy "staff delete site images" on storage.objects for delete to authenticated
  using (bucket_id in ('category-images','brand-images','banners')
    and (public.has_permission(auth.uid(), 'marketing.manage') or public.has_permission(auth.uid(), 'settings.manage')));

-- صور المنتجات: صاحب المنتج أو من يدير المنتجات، والمسار يبدأ بمعرف المنتج
create policy "product image upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
    and (public.can_manage_product(((storage.foldername(name))[1])::uuid)
         or public.has_permission(auth.uid(), 'products.manage')));
create policy "product image update" on storage.objects for update to authenticated
  using (bucket_id = 'product-images'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
    and (public.can_manage_product(((storage.foldername(name))[1])::uuid)
         or public.has_permission(auth.uid(), 'products.manage')));
create policy "product image delete" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
    and (public.can_manage_product(((storage.foldername(name))[1])::uuid)
         or public.has_permission(auth.uid(), 'products.manage')));

-- الصور الشخصية: مجلد المستخدم نفسه فقط
create policy "own avatar upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'user-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own avatar update" on storage.objects for update to authenticated
  using (bucket_id = 'user-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own avatar delete" on storage.objects for delete to authenticated
  using (bucket_id = 'user-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
