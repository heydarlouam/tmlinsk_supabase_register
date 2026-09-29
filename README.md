# tmlinsk_supabase_register

## 🎥 دمو پروژه

<video src="tmlinks.mov" controls width="100%"></video>

---

## 📋 شرح حال پروژه

این پروژه یک **سیستم خودکارسازی (Automation) برای راه‌اندازی کامل یک پروژه Supabase** است.
با اجرای یک GitHub Action، تمام زیرساخت لازم برای یک سرویس «لینک‌دین ایرانی / صفحه شخصی»
روی یک پروژه Supabase خالی ساخته می‌شود: دیتابیس، استوریج، Edge Functionها، کرون‌جاب،
یوزر احراز هویت و پروفایل کاربر.

به عبارتی، این ریپو **«قالب نصب سریع»** یک بک‌اند کامل است که با یک کلیک روی هر پروژه
Supabase جدید نصب می‌شود.

---

## 🚀 این پروژه دقیقاً چه کار می‌کند؟

ورک‌فلو `Migrate Supabase Project` (در `.github/workflows/migrate.yml`) این مراحل را
به ترتیب اجرا می‌کند:

| مرحله | نام | کار انجام‌شده |
|---|---|---|
| ۱ | **Link and migrate** | اتصال به پروژه، جایگزینی `NEW_PROJECT_REF` در فایل seed و اجرای `supabase db push` برای ساخت تمام جداول، توابع RPC و Policyها |
| ۱.۵ | **Fix icon URLs** | اصلاح مستقیم `icon_url`های جدول `categories_link` با `psql` (جایگزینی placeholder با Project Ref واقعی) |
| ۱.۷ | **wake_up_supabase + Cron** | ساخت جدول `wake_up_supabase` + Policyهای anon + زمان‌بندی `pg_cron` برای پاکسازی رکوردهای قدیمی هر روز ساعت ۳ صبح UTC |
| ۱.۸ | **Configure Auth URLs** | تنظیم `site_url` و `uri_allow_list` (Redirect URLs) از طریق Supabase Management API؛ دامنه ورودی (`site_url`) به صورت خودکار به `console.دامنه` تبدیل می‌شود *(قابلیت جدید)* |
| ۲ | **Get project API keys** | دریافت `service_role` key از Supabase Management API و ماسک کردن آن در لاگ‌ها |
| ۲.۵ | **Create auth user and profile** | ساخت یوزر احراز هویت + درج رکورد پروفایل *(قابلیت جدید)* |
| ۳ | **Migrate storage** | آپلود تمام فایل‌های پوشه `storage-images/` به bucket به نام `images` |
| ۳.۵ | **Set Edge Function secret** | تنظیم `PANEL_APIKEY` روی پروژه (استفاده در Edge Function ثبت‌نام) *(قابلیت جدید)* |
| ۴ | **Deploy Edge Functions** | دیپلوی ۹ عدد Edge Function روی پروژه |
| ۵ | **Summary** | تولید گزارش نهایی در GitHub Step Summary |

---

## 🗄️ دیتابیس

فایل `supabase/migrations/0000_initial_schema.sql` شامل:

- **۱۰ جدول:** `profiles`, `profile_links`, `profile_categories`,
  `category_items`, `bank_cards`, `banners`, `certificates`, `appointments`,
  `working_hours`, `categories_link`
- **توابع RPC:** `get_profile_by_path`, `get_profile_by_domain`, `insert_appointment`,
  `get_appointments_by_date`, `get_monthly_appointments`, `search_appointments`,
  `increment_link_visit`, `get_banners`, `get_categories_by_profile`,
  `get_category_items`, `get_working_hours_by_profile`, `owns_profile`
- **RLS Policyها** بر اساس `auth.uid()` برای تمام جداول
- **Storage bucket** به نام `images` (عمومی، حداکثر ۵۰ مگابایت)

فایل `supabase/migrations/0001_seed_categories.sql` نیز **۶۸ دسته‌بندی آماده**
(شبکه‌های اجتماعی، پیام‌رسان‌ها، بانک‌های ایرانی، مکان‌یاب‌ها و...) را با آیکون‌های
مربوطه درج می‌کند.

---

## ⚡ Edge Functionها

| نام | کاربرد |
|---|---|
| `get-profile` | دریافت کامل پروفایل عمومی کاربر به همراه لینک‌ها، بنرها، کارت‌های بانکی و گواهی‌ها (بر اساس `domain_url` یا `path_url`) |
| `register-user` | ثبت‌نام کاربر جدید از پنل (بدون نیاز به JWT) با اعتبارسنجی `apikey_panel` و `path_url` *(جدید)* |
| `create-appointment` | ثبت نوبت توسط بازدیدکننده صفحه |
| `visit-profile-link` | افزایش شمارنده بازدید یک لینک |
| `Upload_Api` | تولید Presigned URL برای آپلود فایل به Arvan Storage و حذف فایل |
| `create-panel-website` | ساخت Bucket + تنظیم CORS + فعال‌سازی Static Website + ساخت رکورد ANAME برای `panel.دامنه` در Arvan CDN |
| `create-static-website` | ساخت Bucket و وب‌سایت استاتیک روی Arvan Storage |
| `create-upload-folder` | ساخت Bucket با ACL دلخواه روی Arvan Storage |
| `configure-ssl` | اعمال تنظیمات SSL/TLS روی دامنه در Arvan CDN |

> تمام این Functionها با پرچم `--no-verify-jwt` دیپلوی می‌شوند و با سرویس‌های
> **آروان کلود** (ArvanCloud) برای Storage و CDN ادغام شده‌اند.
>
> تنها `register-user` علاوه بر این، در `supabase/config.toml` با `verify_jwt = false`
> تنظیم شده است تا کاربران بدون لاگین (و بدون JWT) بتوانند ثبت‌نام کنند.

---

## 🔐 احراز هویت و پروفایل (قابلیت اضافه‌شده)

مرحله **۲.۵** دو کار انجام می‌دهد:

1. **ساخت Auth User** — با فراخوانی `POST /auth/v1/admin/users` و ارسال ایمیل و پسورد.
   یوزر با وضعیت **تأیید شده** (`email_confirm: true`) ساخته می‌شود.
   اگر یوزر از قبل وجود داشته باشد، به جای خطا دادن، `id` همان یوزر پیدا می‌شود
   (در نتیجه ورک‌فلو **Idempotent** است و می‌توان آن را چند بار اجرا کرد).

2. **ساخت رکورد پروفایل** — یک رکورد در جدول `profiles` با این فیلدها درج می‌شود:
   - `user_id` ← شناسه یوزری که در مرحله قبل ساخته شد
   - `apikey_panel` ← کلید پنل ارسالی
   - `domain_url` ← دامنه ورودی (`site_url`) به همان شکلی که وارد شده، مثلاً `tmlinks.ir`
   - `brand_name` ← بخش اصلی دامنه بدون پسوند، مثلاً `tmlinks`

   همچنین `app_metadata` این کاربر با `role: admin` تنظیم می‌شود تا Policyهای
   ادمین (فایل `0002_admin_policies.sql`) برایش اعمال شوند.

   سایر فیلدها (از جمله `path_url`) خالی باقی می‌مانند تا بعداً توسط کاربر تکمیل شوند.
   این INSERT با `ON CONFLICT (user_id) DO UPDATE` انجام می‌شود تا در اجراهای
   مجدد، مقادیر به‌روزرسانی شوند به جای اینکه خطای تکراری بدهد.

> 💡 **نحوه استخراج `brand_name`:** از ورودی `site_url` ابتدا `http(s)://`، `www.`
> و اسلش انتهایی حذف می‌شود، سپس public suffix (مثل `.ir` یا `.co.uk`) و
> ساب‌دامنه‌ها (مثل `console.`) کنار گذاشته می‌شود تا فقط نام اصلی دامنه باقی بماند:
>
> | ورودی `site_url` | `domain_url` | `brand_name` |
> |---|---|---|
> | `tmlinks.ir` | `tmlinks.ir` | `tmlinks` |
> | `https://www.tmlinks.ir/` | `tmlinks.ir` | `tmlinks` |
> | `console.tmlinks.ir` | `console.tmlinks.ir` | `tmlinks` |
> | `sub.tmlinks.co.uk` | `sub.tmlinks.co.uk` | `tmlinks` |

### 📥 ورودی‌های جدید ورک‌فلو

چهار ورودی جدید به `workflow_dispatch` اضافه شده است:

```yaml
auth_email:      # ایمیل کاربر اصلی
auth_password:   # پسورد کاربر اصلی
apikey_panel:    # API Key پنل
site_url:        # دامنه پنل (مثلاً tmlinks.ir)
```

> `site_url` فقط دامنه را می‌گیرد (بدون `console.`)؛ مرحله **۱.۸** به صورت خودکار
> `https://console.دامنه` را برای `site_url` و `uri_allow_list` (Redirect URLs)
> تولید و اعمال می‌کند.

### 🗃️ تغییرات دیتابیس

تغییرات زیر در `supabase/migrations/0000_initial_schema.sql` اعمال شده است:

```sql
-- فیلد جدید برای ذخیره API Key پنل
"apikey_panel" "text"

-- ستون path_url از حالت NOT NULL خارج شد تا بتواند خالی بماند
"path_url" "text"          -- قبلاً: "text" NOT NULL

-- UNIQUE جدید روی user_id برای جلوگیری از پروفایل تکراری
ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_user_id_key" UNIQUE ("user_id");
```

فایل `supabase/migrations/0002_admin_policies.sql` نیز **Policyهای ادمین** را برای
جدول `profiles` اضافه می‌کند. کاربری که `app_metadata.role = 'admin'` داشته باشد
می‌تواند **همه پروفایل‌ها** را ببیند، ویرایش و حذف کند:

---

## � اصلاحات امنیتی (`0003_security_fixes.sql`)

فایل `supabase/migrations/0003_security_fixes.sql` سه آسیب‌پذیری را برطرف می‌کند:

| ردیف | مشکل | راه‌حل |
|---|---|---|
| ۱ | Policy `public can view profiles` به **هر کسی** (حتی `anon`) اجازه می‌داد کل جدول `profiles` را مستقیم بخواند — شامل `apikey_panel` و `pass` | حذف Policy (داده‌های عمومی از طریق RPCهای `SECURITY DEFINER` سرو می‌شوند) |
| ۲ | Policy `auth insert own profile` به هر کاربر اجازه می‌داد مستقیم پروفایل بسازد و **کل مکانیزم `register-user` را دور بزند** | حذف Policy (ثبت‌نام فقط از طریق Edge Function مجاز است) |
| ۳ | توابع `get_profile_by_path` و `get_profile_by_domain` با `SELECT *` کار می‌کردند و `apikey_panel` را به صورت **متن خام** در پاسخ JSON لو می‌دادند | بازنویسی توابع با **allowlist صریح** از ستون‌های مجاز |

> 💡 **چرا allowlist به جای `SELECT *`؟** اگر در آینده ستون حساس جدیدی به `profiles`
> اضافه شود، خودبه‌خود در پاسخ RPCها لو نمی‌رود — مگر اینکه صریحاً به این لیست
> اضافه شود.

---
## 🗝️ اصلاح GRANTهای `service_role` (`0004_service_role_grants.sql`)

نقش `service_role` روی بیشتر جداول فقط `REFERENCES, TRIGGER, TRUNCATE, MAINTAIN`
داشت و **`SELECT/INSERT/UPDATE/DELETE` نداشت**. این نقص برای Edge Functionهایی که
از **RPC** استفاده می‌کنند بی‌ضرر بود (RPCهای `SECURITY DEFINER` به عنوان
`postgres` اجرا می‌شوند و GRANT صدا زننده بی‌اهمیت است)؛ ولی هر تابعی که **مستقیماً**
با `supabase.from('table')` کار می‌کند با خطای `permission denied for table`
شکست می‌خورد — دقیقاً علت خطای `خطا در بررسی نام کاربری` در `register-user`.

این migration به `service_role` روی همه جداول `public` دسترسی کامل می‌دهد (امن است،
چون این کلید RLS را دور می‌زند و فقط سمت سرور استفاده می‌شود).

---
## �🛠️ نحوه اجرا

به مسیر **Actions → Migrate Supabase Project → Run workflow** بروید و این مقادیر را وارد کنید:

| ورودی | توضیح |
|---|---|
| `project_ref` | شناسه پروژه Supabase (از داشبورد) |
| `access_token` | Supabase Access Token |
| `db_password` | پسورد دیتابیس |
| `db_host` | هاست دیتابیس (از بخش Connect → Transaction pooler) |
| `db_port` | پورت دیتابیس (پیش‌فرض: `6543`) |
| `db_user` | یوزر دیتابیس (از بخش Connect → Transaction pooler) |
| `auth_email` | ایمیل کاربر اصلی |
| `auth_password` | پسورد کاربر اصلی |
| `apikey_panel` | API Key پنل |
| `site_url` | دامنه پنل (مثلاً `tmlinks.ir`)؛ به `console.دامنه` تبدیل می‌شود |

> ⚠️ **توصیه امنیتی:** به جای وارد کردن مستقیم `auth_password` و `apikey_panel`،
> آن‌ها را در **GitHub Secrets** ذخیره کنید و در زمان اجرا ارجاع دهید.

---

## 👤 ثبت‌نام کاربر جدید (قابلیت اضافه‌شده)

مرحله **۳.۵** مقدار `PANEL_APIKEY` را به عنوان Secret روی پروژه تنظیم می‌کند
(برابر با مقدار `apikey_panel` ورودی). سپس کاربران می‌توانند از طریق Edge Function
`register-user` ثبت‌نام کنند:

```bash
POST {SUPABASE_URL}/functions/v1/register-user
Content-Type: application/json

{
  "email": "user@example.com",
  "password": "secret123",
  "apikey_panel": "<همان مقداری که در ورک‌فلو وارد کردید>",
  "path_url": "username"
}
```

این Function به صورت خودکار این کارها را انجام می‌دهد:

1. ✅ **اعتبارسنجی** ایمیل، پسورد (حداقل ۶ کاراکتر) و `path_url` (۳ تا ۵۰ کاراکتر
   از حروف انگلیسی، اعداد، `-` و `_`)
2. ✅ **بررسی `apikey_panel`** با مقدار مخفی `PANEL_APIKEY` به روش امن (timing-safe)
3. ✅ **بررسی تکراری نبودن** `path_url`
4. ✅ **ساخت کاربر** در Auth با `app_metadata.role = 'user'` (کاربر عادی)
5. ✅ **ساخت پروفایل** با `user_id`، `apikey_panel` و `path_url`
6. ✅ **Rollback** — اگر ساخت پروفایل شکست بخورد، کاربر Auth به طور خودکار حذف می‌شود

> 💡 کاربر ساخته‌شده باید ایمیل خود را تأیید کند (`email_confirm: false`) تا
> بتواند لاگین کند. در صورت تکراری بودن ایمیل یا `path_url`، کد `409` برگردانده
> می‌شود.

**تفاوت نقش‌ها:**

| کاربر | `app_metadata.role` | دسترسی |
|---|---|---|
| کاربر اصلی (ساخته‌شده در ورک‌فلو) | `admin` | دیدن، ویرایش و حذف **همه** پروفایل‌ها |
| کاربران ثبت‌نام‌شده از پنل | `user` | فقط پروفایل خودشان |

---

## 📁 ساختار پروژه

```
.
├── .github/workflows/migrate.yml   # ورک‌فلو اصلی خودکارسازی
├── scripts/migrate-storage.sh      # اسکریپت آپلود فایل‌ها به Storage
├── storage-images/                 # آیکون‌ها و تصاویر (۶۸+ فایل)
├── supabase/
│   ├── config.toml                 # تنظیمات Edge Functionها (verify_jwt)
│   ├── functions/                  # ۹ عدد Edge Function
│   └── migrations/
│       ├── 0000_initial_schema.sql    # ساختار کامل دیتابیس
│       ├── 0001_seed_categories.sql   # داده‌های اولیه دسته‌بندی‌ها
│       ├── 0002_admin_policies.sql    # Policyهای ادمین برای profiles
│       ├── 0003_security_fixes.sql    # حذف Policyهای خطرناک + جلوگیری از لو رفتن apikey_panel
│       └── 0004_service_role_grants.sql # GRANT ALL برای service_role (رفع permission denied)
└── tmlinks.mov                     # دموی پروژه
```