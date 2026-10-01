# 📗 راهنمای آپدیت پروژه

این فایل رو بخون هر وقت خواستی چیزی به پروژه اضافه کنی یا تغییر بدی.

---

## ⚡ قانون طلایی

> **هیچ‌وقت فایل migration قبلی رو ویرایش نکن.**
> **همیشه تغییرت رو در یک فایل جدید با شمارهٔ بالاتر بنویس.**

مثلاً اگه آخرین فایل الان `0004_service_role_grants.sql` هست، فایل بعدی می‌شه:

```
supabase/migrations/0005_اسم_تغییر.sql
```

**چرا؟** چون ورک‌فلو `supabase db push` اجرا می‌کنه و این دستور فقط فایل‌های **جدیدی** که هنوز اجرا نشدن رو اعمال می‌کنه. اگه فایل قدیمی رو تغییر بدی، هیچ اتفاقی نمی‌افته.

---

## 🎯 migrationها مثل دفترچه ثبت تغییرات هستن

فرض کن این سه تا فایل رو داری:

| فایل | کار |
|---|---|
| `0000_initial_schema.sql` | همهٔ جداول اصلی رو می‌سازه |
| `0005_create_x.sql` | جدول `x` رو می‌سازه |
| `0006_drop_x.sql` | جدول `x` رو حذف می‌کنه |

### 🆕 پروژهٔ جدید (خالی)

هیچ migrationی اجرا نشده، پس `db push` **همه رو به ترتیب** اجرا می‌کنه:

```
0000 ✅ (ساخت جداول)
0005 ✅ (ساخت x)
0006 ✅ (حذف x)
─────────────────────
نتیجه نهایی: جدول x وجود نداره ❌
```

### 🔄 پروژهٔ قدیمی (که قبلاً نصب شده)

فقط `0000` اجرا شده، پس `db push` فقط بقیه رو اجرا می‌کنه:

```
0000 ⏭️ (skip شده، قبلاً اجرا شده)
0005 ✅ (ساخت x)
0006 ✅ (حذف x)
─────────────────────
نتیجه نهایی: جدول x وجود نداره ❌
```

### 💡 نتیجه

> **هر دو پروژه به یک حالت نهایی می‌رسن.**

مهم نیست پروژه کِی ساخته شده — در نهایت همه به یک اسکیما می‌رسن.
پس می‌تونی با خیال راحت:

- جدول بسازی بعد حذفش کنی
- ستون اضافه کنی بعد نوعش رو عوض کنی
- فانکشن بسازی بعد تغییرش بدی

فقط **همیشه در فایل جدید با شمارهٔ بالاتر** و **به ترتیب زمانی**.

---

## 🆕 پروژه جدید vs 🔄 آپدیت پروژهٔ قدیمی

فرق این دو تا فقط **یک چیزه**: `project_ref` که وارد می‌کنی.

| کار | چه باید کرد |
|---|---|
| **نصب پروژهٔ جدید** | ورک‌فلو رو اجرا کن + `project_ref` پروژهٔ جدید |
| **آپدیت پروژهٔ قدیمی** | ورک‌فلو رو اجرا کن + `project_ref` **همون پروژهٔ قدیمی** |

به همین سادگی. ورک‌فلو طوری نوشته شده که دوباره اجرا شدنش چیزی رو خراب نمی‌کنه:

- migrationهای قدیمی skip می‌شن، فقط جدیدها اعمال می‌شن
- یوزر اگه وجود داشته باشه، پیدا می‌شه (خطا نمی‌ده)
- پروفایل با `ON CONFLICT DO UPDATE` آپدیت می‌شه
- فایل‌های استوریج overwrite می‌شن
- Edge Functionها دوباره دیپلوی می‌شن (جایگزین نسخهٔ قبلی می‌شن)

---

## 📋 چک‌لیست قبل از اجرا

هر بار که چیزی تغییر دادی، این سه کار رو بکن:

```
۱. کدت رو بنویس (migration جدید / function جدید)
۲. commit کن به ریپو
۳. برو به:  Actions → Migrate Supabase Project → Run workflow
۴. project_ref پروژه‌ای که می‌خوای آپدیت بشه رو وارد کن
۵. اجرا کن ✅
```

---

## 🗑️ حذف یک ستون از یک جدول

فایل جدید بساز: `supabase/migrations/0005_drop_column.sql`

```sql
ALTER TABLE public.profiles DROP COLUMN IF EXISTS اسم_ستون;
```

⚠️ **نکتهٔ مهم:** اگه ستونی که حذف می‌کنی توی توابع `get_profile_by_path` یا
`get_profile_by_domain` (فایل `0003`) استفاده شده، اون توابع خطا می‌دن.
پس در همون فایل جدید، تابع رو هم بازنویسی کن:

```sql
CREATE OR REPLACE FUNCTION public.get_profile_by_path(p_path_url text)
RETURNS json
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
  ...
$$;
```

---

## ➕ اضافه کردن یک ستون جدید

فایل جدید: `supabase/migrations/0005_add_column.sql`

```sql
ALTER TABLE public.profiles ADD COLUMN IF EXISTS اسم_ستون text;
```

---

## 📦 اضافه کردن یک جدول جدید

فایل جدید: `supabase/migrations/0005_new_table.sql`

```sql
-- ۱. ساخت جدول
CREATE TABLE IF NOT EXISTS public.my_new_table (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    profiles_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    title text,
    created_at timestamptz DEFAULT now()
);

-- ۲. فعال‌سازی RLS
ALTER TABLE public.my_new_table ENABLE ROW LEVEL SECURITY;

-- ۳. Policy مالک (کاربر فقط رکوردهای خودش رو ببینه/ویرایش کنه)
CREATE POLICY "owner full access my_new_table"
ON public.my_new_table FOR ALL TO authenticated
USING (public.owns_profile(profiles_id))
WITH CHECK (public.owns_profile(profiles_id));

-- ۴. دسترسی service_role (بدون این، Edge Functionها خطا می‌دن)
GRANT ALL ON TABLE public.my_new_table TO service_role;

-- ۵. ایندکس
CREATE INDEX idx_my_new_table_profiles_id ON public.my_new_table (profiles_id);
```

> هر ۵ تا بخش رو بنویس. اگه بخش ۳ یا ۴ رو ننویسی، یا امنیتت می‌شکنه یا
> Edge Functionها خطای `permission denied` می‌گیرن.

---

## ⚙️ اضافه کردن یک فانکشن دیتابیس (RPC) جدید

فایل جدید: `supabase/migrations/0005_new_function.sql`

```sql
CREATE OR REPLACE FUNCTION public.get_my_data(p_profiles_id uuid)
RETURNS json
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(t)) INTO result
  FROM (
    SELECT id, title, created_at
    FROM public.my_new_table
    WHERE profiles_id = p_profiles_id
  ) t;

  RETURN COALESCE(result, '[]'::json);
END;
$$;

ALTER FUNCTION public.get_my_data(uuid) OWNER TO postgres;
```

---

## 🚀 اضافه کردن یک Edge Function جدید

این یکی **دو مرحله** داره:

### مرحلهٔ ۱ — ساخت پوشه

```
supabase/functions/اسم-فانکشن/index.ts
```

### مرحلهٔ ۲ — اضافه کردن به ورک‌فلو

فایل `.github/workflows/migrate.yml` رو باز کن و اسم پوشه رو به این لیست اضافه کن:

```yaml
for func in \
  configure-ssl \
  create-panel-website \
  create-upload-folder \
  create-static-website \
  create-appointment \
  get-profile \
  register-user \
  Upload_Api \
  visit-profile-link \
  اسم-فانکشن        # ← اینجا اضافه کن
do
```

### موارد اختیاری

- اگه فانکشنت **secret** لازم داره → به مرحلهٔ `۳.۵` در ورک‌فلو اضافه کن
- اگه فانکشنت باید **بدون JWT** کار کنه → به `supabase/config.toml` این رو اضافه کن:

  ```toml
  [functions.اسم-فانکشن]
  verify_jwt = false
  ```

---

## 🏷️ اضافه کردن دسته‌بندی جدید به categories_link

نکته: فایل `0001_seed_categories.sql` فقط **یک بار** اجرا می‌شه. پس نمی‌تونی
اون رو ویرایش کنی. به جاش فایل جدید بساز:

`supabase/migrations/0005_new_categories.sql`

```sql
INSERT INTO public.categories_link (id, type, name_fa, icon_url)
VALUES
  ('یک-uuid-جدید', 'social', 'نام شبکه', 'https://PROJECT_REF.supabase.co/storage/v1/object/public/images/فایل.png'),
  ('یک-uuid-دیگر', 'card', 'نام بانک', 'https://PROJECT_REF.supabase.co/storage/v1/object/public/images/فایل.png')
ON CONFLICT (id) DO NOTHING;
```

> جای `PROJECT_REF` باید project ref پروژه‌ای که اجرا می‌کنی رو بذاری.
> برای uuid هم از یه تولیدکنندهٔ uuid استفاده کن (هر ردیف یه uuid یکتا).

---

## 🚫 کارهایی که نباید بکنی

| ❌ نکن | چرا |
|---|---|
| فایل migration قدیمی رو ویرایش کنی | اجرا نمی‌شه، تغییری اعمال نمی‌شه |
| از `NEW_PROJECT_REF` در migration جدید استفاده کنی | جایگزین نمی‌شه، به صورت متن خام ذخیره می‌شه |
| `supabase db reset` بزنی روی پروژهٔ قدیمی | **همهٔ داده‌های کاربرها پاک می‌شن** |
| فایل `0001_seed_categories.sql` رو برای اضافه کردن دسته ویرایش کنی | دوباره اجرا نمی‌شه |

---

## ✅ خلاصهٔ یک خطی

> هر تغییری که خواستی → **یه فایل migration جدید با شمارهٔ بالاتر بساز** →
> **commit کن** → **ورک‌فلو رو با project_ref همون پروژه دوباره اجرا کن**.
