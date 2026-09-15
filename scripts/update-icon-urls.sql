-- ============================================
-- آپدیت icon_urlها به پروژه جدید
-- ============================================
UPDATE public.categories_link
SET icon_url = REPLACE(
  icon_url,
  'https://OLD_PROJECT_REF.supabase.co',
  'https://NEW_PROJECT_REF.supabase.co'
)
WHERE icon_url LIKE 'https://OLD_PROJECT_REF.supabase.co%';

SELECT id, name_fa, icon_url 
FROM public.categories_link 
ORDER BY name_fa;