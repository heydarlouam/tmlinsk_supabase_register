-- ============================================
-- اصلاح GRANTهای نقش service_role
-- ============================================
-- مشکل: نقش service_role روی اکثر جداول فقط
-- REFERENCES, TRIGGER, TRUNCATE, MAINTAIN داشت و
-- SELECT/INSERT/UPDATE/DELETE نداشت.
--
-- این برای Edge Functionهایی که از RPC استفاده
-- می‌کنند مشکلی نمی‌ساخت (چون RPCهای SECURITY DEFINER
-- به عنوان postgres اجرا می‌شوند و GRANT صدا زننده
-- بی‌اهمیت است)؛ ولی هر تابعی که مستقیماً با
-- supabase.from('table') کار می‌کند (مثل register-user)
-- با خطای "permission denied for table" شکست می‌خورد.
--
-- راه‌حل: GRANT ALL روی همه جداول public به service_role
-- (همانند banners و certificates که از قبل ALL داشتند).
-- این کار امن است چون service_role کلیدی ممتاز است که
-- RLS را دور می‌زند و فقط در سمت سرور استفاده می‌شود.
-- ============================================

GRANT ALL ON TABLE "public"."profiles" TO "service_role";
GRANT ALL ON TABLE "public"."appointments" TO "service_role";
GRANT ALL ON TABLE "public"."bank_cards" TO "service_role";
GRANT ALL ON TABLE "public"."categories_link" TO "service_role";
GRANT ALL ON TABLE "public"."category_items" TO "service_role";
GRANT ALL ON TABLE "public"."profile_categories" TO "service_role";
GRANT ALL ON TABLE "public"."profile_links" TO "service_role";
GRANT ALL ON TABLE "public"."working_hours" TO "service_role";

-- banners و certificates از قبل GRANT ALL داشتند
-- (بر اطمینان از یکدستی مجدد داده می‌شوند)
GRANT ALL ON TABLE "public"."banners" TO "service_role";
GRANT ALL ON TABLE "public"."certificates" TO "service_role";
