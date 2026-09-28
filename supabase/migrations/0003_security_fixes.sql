-- ============================================
-- رفع آسیب‌پذیری‌های امنیتی جدول profiles
-- ============================================
-- ۱. حذف Policy "public can view profiles"
--    هر کسی (حتی anon) می‌توانست کل جدول profiles را
--    بخواند، شامل apikey_panel و pass و شماره تلفن.
--    داده‌های عمومی از طریق RPCهای SECURITY DEFINER
--    (get_profile_by_path / get_profile_by_domain) سرو
--    می‌شوند، پس این Policy نیازی نیست.
--
-- ۲. حذف Policy "auth insert own profile"
--    هر کاربر authenticate‌شده می‌توانست مستقیماً پروفایل
--    بسازد و کل مکانیزم register-user (و چک apikey_panel)
--    را دور بزند. ثبت‌نام فقط از طریق Edge Function
--    register-user مجاز است.
--
-- ۳. بازنویسی get_profile_by_path و get_profile_by_domain
--    این توابع قبلاً SELECT * می‌زدند و فقط pass را
--    NULL می‌کردند، در نتیجه apikey_panel به صورت متن
--    خام در پاسخ JSON لو می‌رفت. حالا فقط ستون‌های
--    مجاز را برمی‌گردانیم (allowlist).
-- ============================================


-- ============================================
-- ۱. حذف Policyهای خطرناک
-- ============================================
DROP POLICY IF EXISTS "public can view profiles" ON public.profiles;
DROP POLICY IF EXISTS "auth insert own profile" ON public.profiles;


-- ============================================
-- ۲. بازنویسی get_profile_by_path
--    (بدون افشای apikey_panel / pass)
-- ============================================
CREATE OR REPLACE FUNCTION "public"."get_profile_by_path"("p_path_url" "text") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_profile record;
  v_bank_cards jsonb;
  v_links jsonb;
  v_banners jsonb;
  v_certificates jsonb;
  v_next_visit integer;
  v_result jsonb;
BEGIN
  -- فقط ستون‌های مجاز (apikey_panel و pass سرو نمی‌شوند)
  SELECT
    p.id, p.user_id, p.fullname, p.brand_name, p.bio, p.path_url,
    p.phone, p.logo_url, p.domain_url, p.expire_date, p.visit,
    p.change_logo_color, p.save_contact, p.view_phone_number,
    p.page_type, p.fonts, p.created_at
  INTO v_profile
  FROM public.profiles p
  WHERE p.path_url = p_path_url
  LIMIT 1;

  IF v_profile IS NULL THEN
    RAISE EXCEPTION 'پروفایل با path_url = % یافت نشد', p_path_url;
  END IF;

  v_next_visit := COALESCE(v_profile.visit, 0) + 1;

  UPDATE public.profiles
  SET visit = v_next_visit
  WHERE id = v_profile.id;

  v_profile.visit := v_next_visit;

  SELECT jsonb_agg(to_jsonb(bc)) INTO v_bank_cards
  FROM (
    SELECT id, card_number, fullname, name_fa, icon_url, shaba_number
    FROM public.bank_cards
    WHERE profiles_id = v_profile.id
  ) bc;

  SELECT jsonb_agg(to_jsonb(pl)) INTO v_links
  FROM (
    SELECT id, icon_url, name_fa, link_url, type, visit
    FROM public.profile_links
    WHERE profiles_id = v_profile.id
  ) pl;

  SELECT jsonb_agg(to_jsonb(b)) INTO v_banners
  FROM (
    SELECT id, image_url, link_url, sort_order
    FROM public.banners
    WHERE profiles_id = v_profile.id
      AND is_active = 1
    ORDER BY sort_order ASC, created_at DESC
  ) b;

  SELECT jsonb_agg(to_jsonb(c)) INTO v_certificates
  FROM (
    SELECT id, image_url, name_fa, link_url
    FROM public.certificates
    WHERE profiles_id = v_profile.id
      AND is_active = 1
    ORDER BY created_at DESC
  ) c;

  v_result := jsonb_build_object(
    'profile', to_jsonb(v_profile),
    'bank_cards', COALESCE(v_bank_cards, '[]'::jsonb),
    'links', COALESCE(v_links, '[]'::jsonb)
  );

  IF v_banners IS NOT NULL AND jsonb_array_length(v_banners) > 0 THEN
    v_result := v_result || jsonb_build_object('banners', v_banners);
  END IF;

  IF v_certificates IS NOT NULL AND jsonb_array_length(v_certificates) > 0 THEN
    v_result := v_result || jsonb_build_object('certificates', v_certificates);
  END IF;

  RETURN v_result::json;
END;
$$;


ALTER FUNCTION "public"."get_profile_by_path"("p_path_url" "text") OWNER TO "postgres";


-- ============================================
-- ۳. بازنویسی get_profile_by_domain
--    (بدون افشای apikey_panel / pass)
-- ============================================
CREATE OR REPLACE FUNCTION "public"."get_profile_by_domain"("p_domain_url" "text") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_profile record;
  v_bank_cards jsonb;
  v_links jsonb;
  v_banners jsonb;
  v_certificates jsonb;
  v_next_visit integer;
  v_result jsonb;
BEGIN
  -- فقط ستون‌های مجاز (apikey_panel و pass سرو نمی‌شوند)
  SELECT
    p.id, p.user_id, p.fullname, p.brand_name, p.bio, p.path_url,
    p.phone, p.logo_url, p.domain_url, p.expire_date, p.visit,
    p.change_logo_color, p.save_contact, p.view_phone_number,
    p.page_type, p.fonts, p.created_at
  INTO v_profile
  FROM public.profiles p
  WHERE p.domain_url = p_domain_url
  LIMIT 1;

  IF v_profile IS NULL THEN
    RAISE EXCEPTION 'پروفایل با domain_url = % یافت نشد', p_domain_url;
  END IF;

  v_next_visit := COALESCE(v_profile.visit, 0) + 1;

  UPDATE public.profiles
  SET visit = v_next_visit
  WHERE id = v_profile.id;

  v_profile.visit := v_next_visit;

  SELECT jsonb_agg(to_jsonb(bc)) INTO v_bank_cards
  FROM (
    SELECT id, card_number, fullname, name_fa, icon_url, shaba_number
    FROM public.bank_cards
    WHERE profiles_id = v_profile.id
  ) bc;

  SELECT jsonb_agg(to_jsonb(pl)) INTO v_links
  FROM (
    SELECT id, icon_url, name_fa, link_url, type, visit
    FROM public.profile_links
    WHERE profiles_id = v_profile.id
  ) pl;

  SELECT jsonb_agg(to_jsonb(b)) INTO v_banners
  FROM (
    SELECT id, image_url, link_url, sort_order
    FROM public.banners
    WHERE profiles_id = v_profile.id
      AND is_active = 1
    ORDER BY sort_order ASC, created_at DESC
  ) b;

  SELECT jsonb_agg(to_jsonb(c)) INTO v_certificates
  FROM (
    SELECT id, image_url, name_fa, link_url
    FROM public.certificates
    WHERE profiles_id = v_profile.id
      AND is_active = 1
    ORDER BY created_at DESC
  ) c;

  v_result := jsonb_build_object(
    'profile', to_jsonb(v_profile),
    'bank_cards', COALESCE(v_bank_cards, '[]'::jsonb),
    'links', COALESCE(v_links, '[]'::jsonb)
  );

  IF v_banners IS NOT NULL AND jsonb_array_length(v_banners) > 0 THEN
    v_result := v_result || jsonb_build_object('banners', v_banners);
  END IF;

  IF v_certificates IS NOT NULL AND jsonb_array_length(v_certificates) > 0 THEN
    v_result := v_result || jsonb_build_object('certificates', v_certificates);
  END IF;

  RETURN v_result::json;
END;
$$;


ALTER FUNCTION "public"."get_profile_by_domain"("p_domain_url" "text") OWNER TO "postgres";
