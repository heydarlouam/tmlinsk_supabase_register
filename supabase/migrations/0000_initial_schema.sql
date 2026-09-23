


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE OR REPLACE FUNCTION "public"."get_appointments_by_date"("p_profiles_id" "uuid", "p_date" "text") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(a))
  INTO result
  FROM (
    SELECT 
      id,
      profiles_id,
      user_fullname,
      user_phone,
      appointment_date_only,
      appointment_time_start,
      appointment_time_end,
      service_duration,
      status,
      created_at
    FROM public.appointments
    WHERE profiles_id = p_profiles_id
      AND appointment_date_only = p_date
      AND status IN ('registered', 'confirmed')
    ORDER BY appointment_time_start ASC
  ) a;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."get_appointments_by_date"("p_profiles_id" "uuid", "p_date" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_banners"("p_profile_id" "uuid" DEFAULT NULL::"uuid") RETURNS TABLE("id" "uuid", "profiles_id" "uuid", "image_url" "text", "is_active" smallint, "sort_order" integer, "created_at" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT b.id, b.profiles_id, b.image_url, b.is_active, b.sort_order, b.created_at
  FROM public.banners b
  WHERE 
    b.profiles_id = COALESCE(
      p_profile_id, 
      (SELECT id FROM public.profiles WHERE user_id = auth.uid())
    )
  ORDER BY b.sort_order ASC, b.created_at DESC;
$$;


ALTER FUNCTION "public"."get_banners"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_categories_by_profile"("p_profiles_id" "uuid") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(pc))
  INTO result
  FROM (
    SELECT 
      id,
      profiles_id,
      name_fa,
      type,
      is_active,
      created_at
    FROM public.profile_categories
    WHERE profiles_id = p_profiles_id
      AND is_active = true
    ORDER BY created_at ASC
  ) pc;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."get_categories_by_profile"("p_profiles_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_category_items"("p_profile_categories_id" "uuid", "p_offset" integer DEFAULT 0, "p_limit" integer DEFAULT 10) RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(ci))
  INTO result
  FROM (
    SELECT 
      id,
      profile_categories_id,
      title,
      description,
      image_url,
      price,
      click_url,
      is_active,
      created_at
    FROM public.category_items
    WHERE profile_categories_id = p_profile_categories_id
      AND is_active = true
    ORDER BY created_at ASC
    OFFSET p_offset
    LIMIT p_limit
  ) ci;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."get_category_items"("p_profile_categories_id" "uuid", "p_offset" integer, "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_monthly_appointments"("p_profiles_id" "uuid", "p_start_date" "text", "p_end_date" "text") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(a))
  INTO result
  FROM (
    SELECT 
      id,
      profiles_id,
      user_fullname,
      user_phone,
      appointment_date_only,
      appointment_time_start,
      appointment_time_end,
      service_duration,
      status,
      created_at
    FROM public.appointments
    WHERE profiles_id = p_profiles_id
      AND appointment_date_only >= p_start_date
      AND appointment_date_only <= p_end_date
      AND status IN ('registered', 'confirmed')
    ORDER BY appointment_date_only ASC, appointment_time_start ASC
  ) a;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."get_monthly_appointments"("p_profiles_id" "uuid", "p_start_date" "text", "p_end_date" "text") OWNER TO "postgres";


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
  SELECT * INTO v_profile
  FROM public.profiles
  WHERE domain_url = p_domain_url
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
  
  v_profile.pass := NULL;
  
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
  SELECT * INTO v_profile
  FROM public.profiles
  WHERE path_url = p_path_url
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
  
  v_profile.pass := NULL;
  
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


CREATE OR REPLACE FUNCTION "public"."get_working_hours_by_profile"("p_profiles_id" "uuid") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(wh))
  INTO result
  FROM (
    SELECT 
      id,
      profiles_id,
      day_of_week,
      start_time,
      end_time,
      is_active,
      lunch_break,
      break_duration,
      slot_duration,
      slot_gap,
      break_after_slots,
      created_at
    FROM public.working_hours
    WHERE profiles_id = p_profiles_id
      AND is_active = 1
    ORDER BY day_of_week ASC
  ) wh;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."get_working_hours_by_profile"("p_profiles_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."increment_link_visit"("link_id" "uuid") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  new_visit integer;
BEGIN
  UPDATE public.profile_links
  SET visit = visit + 1
  WHERE id = link_id
  RETURNING visit INTO new_visit;
  
  IF new_visit IS NULL THEN
    RAISE EXCEPTION 'لینک با این شناسه پیدا نشد';
  END IF;
  
  RETURN new_visit;
END;
$$;


ALTER FUNCTION "public"."increment_link_visit"("link_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."insert_appointment"("p_profiles_id" "uuid", "p_user_fullname" "text", "p_user_phone" "text", "p_appointment_date_only" "text", "p_appointment_time_start" "text", "p_appointment_time_end" "text", "p_service_duration" integer, "p_status" "text") RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  new_record record;
BEGIN
  INSERT INTO public.appointments (
    profiles_id,
    user_fullname,
    user_phone,
    appointment_date_only,
    appointment_time_start,
    appointment_time_end,
    service_duration,
    status
  )
  VALUES (
    p_profiles_id,
    p_user_fullname,
    p_user_phone,
    p_appointment_date_only,
    p_appointment_time_start,
    p_appointment_time_end,
    p_service_duration,
    p_status
  )
  RETURNING * INTO new_record;
  
  RETURN row_to_json(new_record);
END;
$$;


ALTER FUNCTION "public"."insert_appointment"("p_profiles_id" "uuid", "p_user_fullname" "text", "p_user_phone" "text", "p_appointment_date_only" "text", "p_appointment_time_start" "text", "p_appointment_time_end" "text", "p_service_duration" integer, "p_status" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."owns_profile"("p_profiles_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    AS $$
  select exists (
    select 1 from public.profiles
    where id = p_profiles_id
      and user_id = auth.uid()
  );
$$;


ALTER FUNCTION "public"."owns_profile"("p_profiles_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."rls_auto_enable"() RETURNS "event_trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;


ALTER FUNCTION "public"."rls_auto_enable"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."search_appointments"("p_profiles_id" "uuid", "p_phone" "text", "p_offset" integer DEFAULT 0, "p_limit" integer DEFAULT 10) RETURNS json
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  result json;
BEGIN
  SELECT json_agg(row_to_json(a))
  INTO result
  FROM (
    SELECT 
      id, profiles_id, user_fullname, user_phone,
      appointment_date_only, appointment_time_start,
      appointment_time_end, service_duration, status, created_at
    FROM public.appointments
    WHERE profiles_id = p_profiles_id
      AND user_phone = p_phone
      AND status IN ('registered', 'confirmed')
    ORDER BY appointment_date_only DESC, appointment_time_start DESC
    OFFSET p_offset
    LIMIT p_limit
  ) a;

  RETURN COALESCE(result, '[]'::json);
END;
$$;


ALTER FUNCTION "public"."search_appointments"("p_profiles_id" "uuid", "p_phone" "text", "p_offset" integer, "p_limit" integer) OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."api_bucket" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "accesskey" "text",
    "secretkey" "text",
    "bucket" "text",
    "region" "text",
    "endpoint" "text",
    "publicurl" "text",
    "apikeypanel" "text",
    "bucket_project_name" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."api_bucket" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."appointments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "user_fullname" "text",
    "user_phone" "text",
    "appointment_date_only" "text",
    "appointment_time_start" "text",
    "appointment_time_end" "text",
    "service_duration" integer,
    "status" "text" DEFAULT 'registered'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."appointments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."bank_cards" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "card_number" "text",
    "shaba_number" "text",
    "icon_url" "text",
    "name_fa" "text",
    "fullname" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."bank_cards" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."banners" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "image_url" "text" NOT NULL,
    "is_active" smallint DEFAULT 0 NOT NULL,
    "sort_order" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "link_url" "text",
    CONSTRAINT "banners_is_active_check" CHECK (("is_active" = ANY (ARRAY[0, 1])))
);


ALTER TABLE "public"."banners" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."categories_link" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "type" "text",
    "name_fa" "text",
    "icon_url" "text",
    CONSTRAINT "categories_link_type_check" CHECK (("type" = ANY (ARRAY['social'::"text", 'messenger'::"text", 'card'::"text", 'address'::"text", 'video'::"text", 'audio'::"text", 'custom'::"text"])))
);


ALTER TABLE "public"."categories_link" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."category_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profile_categories_id" "uuid" NOT NULL,
    "title" "text",
    "description" "text",
    "image_url" "text",
    "price" "text",
    "click_url" "text",
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."category_items" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."certificates" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "image_url" "text",
    "name_fa" "text",
    "link_url" "text",
    "is_active" smallint DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "certificates_is_active_check" CHECK (("is_active" = ANY (ARRAY[0, 1])))
);


ALTER TABLE "public"."certificates" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profile_categories" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "name_fa" "text",
    "type" "text",
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "profile_categories_type_check" CHECK (("type" = ANY (ARRAY['portfolio'::"text", 'menu'::"text"])))
);


ALTER TABLE "public"."profile_categories" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profile_links" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "icon_url" "text",
    "name_fa" "text",
    "link_url" "text",
    "type" "text",
    "visit" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "profile_links_type_check" CHECK (("type" = ANY (ARRAY['social'::"text", 'messenger'::"text", 'card'::"text", 'address'::"text", 'video'::"text", 'audio'::"text", 'custom'::"text"])))
);


ALTER TABLE "public"."profile_links" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid",
    "fullname" "text",
    "brand_name" "text",
    "bio" "text",
    "path_url" "text",
    "phone" "text",
    "logo_url" "text",
    "domain_url" "text",
    "expire_date" "text",
    "visit" integer DEFAULT 0 NOT NULL,
    "change_logo_color" boolean DEFAULT false NOT NULL,
    "save_contact" boolean DEFAULT false NOT NULL,
    "view_phone_number" boolean DEFAULT false NOT NULL,
    "page_type" "text",
    "fonts" "text",
    "pass" "text",
    "apikey_panel" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."seo_profiles" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "displayname" "text",
    "brandname" "text",
    "jobtitle" "text",
    "description" "text",
    "location" "text",
    "profileurl" "text",
    "seotitle" "text",
    "seodescription" "text",
    "canonicalurl" "text",
    "alternatenames" "jsonb" DEFAULT '[]'::"jsonb",
    "searchterms" "jsonb" DEFAULT '[]'::"jsonb",
    "knowsabout" "jsonb" DEFAULT '[]'::"jsonb",
    "launchericon" "text",
    "splashlogolight" "text",
    "splashlogodark" "text",
    "pwaenabled" boolean DEFAULT false NOT NULL,
    "google_verification_url" "text",
    "robots_url" "text",
    "sitemap_url" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."seo_profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tickets" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "fullname" "text",
    "phone" "text",
    "path_url" "text",
    "requested_type" "text",
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "message" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tickets" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."working_hours" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profiles_id" "uuid" NOT NULL,
    "day_of_week" smallint,
    "start_time" "text",
    "end_time" "text",
    "is_active" integer DEFAULT 1,
    "lunch_break" "text",
    "break_duration" integer DEFAULT 0,
    "slot_duration" integer,
    "slot_gap" integer DEFAULT 0,
    "break_after_slots" integer DEFAULT 0,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "working_hours_day_of_week_check" CHECK ((("day_of_week" >= 1) AND ("day_of_week" <= 7)))
);


ALTER TABLE "public"."working_hours" OWNER TO "postgres";


ALTER TABLE ONLY "public"."api_bucket"
    ADD CONSTRAINT "api_bucket_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."appointments"
    ADD CONSTRAINT "appointments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."bank_cards"
    ADD CONSTRAINT "bank_cards_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."banners"
    ADD CONSTRAINT "banners_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."categories_link"
    ADD CONSTRAINT "categories_link_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."category_items"
    ADD CONSTRAINT "category_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."certificates"
    ADD CONSTRAINT "certificates_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profile_categories"
    ADD CONSTRAINT "profile_categories_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profile_links"
    ADD CONSTRAINT "profile_links_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_path_url_key" UNIQUE ("path_url");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_user_id_key" UNIQUE ("user_id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."seo_profiles"
    ADD CONSTRAINT "seo_profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."seo_profiles"
    ADD CONSTRAINT "seo_profiles_profiles_id_key" UNIQUE ("profiles_id");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."working_hours"
    ADD CONSTRAINT "working_hours_pkey" PRIMARY KEY ("id");



CREATE INDEX "idx_api_bucket_profiles_id" ON "public"."api_bucket" USING "btree" ("profiles_id");



CREATE INDEX "idx_appointments_date" ON "public"."appointments" USING "btree" ("appointment_date_only");



CREATE INDEX "idx_appointments_profiles_id" ON "public"."appointments" USING "btree" ("profiles_id");



CREATE INDEX "idx_bank_cards_profiles_id" ON "public"."bank_cards" USING "btree" ("profiles_id");



CREATE INDEX "idx_banners_active" ON "public"."banners" USING "btree" ("profiles_id", "is_active") WHERE ("is_active" = 1);



CREATE INDEX "idx_banners_profiles_id" ON "public"."banners" USING "btree" ("profiles_id");



CREATE INDEX "idx_category_items_profile_categories_id" ON "public"."category_items" USING "btree" ("profile_categories_id");



CREATE INDEX "idx_certificates_active" ON "public"."certificates" USING "btree" ("profiles_id", "is_active") WHERE ("is_active" = 1);



CREATE INDEX "idx_certificates_profiles_id" ON "public"."certificates" USING "btree" ("profiles_id");



CREATE INDEX "idx_profile_categories_profiles_id" ON "public"."profile_categories" USING "btree" ("profiles_id");



CREATE INDEX "idx_profile_links_profiles_id" ON "public"."profile_links" USING "btree" ("profiles_id");



CREATE INDEX "idx_profiles_domain_url" ON "public"."profiles" USING "btree" ("domain_url");



CREATE INDEX "idx_profiles_user_id" ON "public"."profiles" USING "btree" ("user_id");



CREATE INDEX "idx_tickets_profiles_id" ON "public"."tickets" USING "btree" ("profiles_id");



CREATE INDEX "idx_tickets_status" ON "public"."tickets" USING "btree" ("status");



CREATE INDEX "idx_working_hours_profiles_id" ON "public"."working_hours" USING "btree" ("profiles_id");



ALTER TABLE ONLY "public"."api_bucket"
    ADD CONSTRAINT "api_bucket_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."appointments"
    ADD CONSTRAINT "appointments_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."bank_cards"
    ADD CONSTRAINT "bank_cards_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."banners"
    ADD CONSTRAINT "banners_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."category_items"
    ADD CONSTRAINT "category_items_profile_categories_id_fkey" FOREIGN KEY ("profile_categories_id") REFERENCES "public"."profile_categories"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."certificates"
    ADD CONSTRAINT "certificates_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_categories"
    ADD CONSTRAINT "profile_categories_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_links"
    ADD CONSTRAINT "profile_links_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."seo_profiles"
    ADD CONSTRAINT "seo_profiles_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."working_hours"
    ADD CONSTRAINT "working_hours_profiles_id_fkey" FOREIGN KEY ("profiles_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



CREATE POLICY "anyone can book appointment" ON "public"."appointments" FOR INSERT TO "authenticated", "anon" WITH CHECK (true);



CREATE POLICY "anyone can submit ticket" ON "public"."tickets" FOR INSERT TO "authenticated", "anon" WITH CHECK (true);



ALTER TABLE "public"."api_bucket" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."appointments" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "auth delete own profile" ON "public"."profiles" FOR DELETE TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "auth full access api_bucket" ON "public"."api_bucket" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "api_bucket"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "api_bucket"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access appointments" ON "public"."appointments" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "appointments"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "appointments"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access bank_cards" ON "public"."bank_cards" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "bank_cards"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "bank_cards"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access category_items" ON "public"."category_items" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM ("public"."profile_categories" "pc"
     JOIN "public"."profiles" "p" ON (("p"."id" = "pc"."profiles_id")))
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND ("p"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM ("public"."profile_categories" "pc"
     JOIN "public"."profiles" "p" ON (("p"."id" = "pc"."profiles_id")))
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND ("p"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access profile_categories" ON "public"."profile_categories" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "profile_categories"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "profile_categories"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access profile_links" ON "public"."profile_links" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "profile_links"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "profile_links"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access seo_profiles" ON "public"."seo_profiles" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "seo_profiles"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "seo_profiles"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access tickets" ON "public"."tickets" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "tickets"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "tickets"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth full access working_hours" ON "public"."working_hours" TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "working_hours"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"()))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles"
  WHERE (("profiles"."id" = "working_hours"."profiles_id") AND ("profiles"."user_id" = "auth"."uid"())))));



CREATE POLICY "auth insert own profile" ON "public"."profiles" FOR INSERT TO "authenticated" WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "auth update own profile" ON "public"."profiles" FOR UPDATE TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "authenticated can view own profile" ON "public"."profiles" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."bank_cards" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."banners" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."categories_link" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."category_items" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."certificates" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "owner can delete api_bucket" ON "public"."api_bucket" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete appointments" ON "public"."appointments" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete bank_cards" ON "public"."bank_cards" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete banners" ON "public"."banners" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete category_items" ON "public"."category_items" FOR DELETE USING ((EXISTS ( SELECT 1
   FROM "public"."profile_categories" "pc"
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND "public"."owns_profile"("pc"."profiles_id")))));



CREATE POLICY "owner can delete certificates" ON "public"."certificates" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete profile_categories" ON "public"."profile_categories" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete profile_links" ON "public"."profile_links" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete seo_profiles" ON "public"."seo_profiles" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete tickets" ON "public"."tickets" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can delete working_hours" ON "public"."working_hours" FOR DELETE USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert api_bucket" ON "public"."api_bucket" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert bank_cards" ON "public"."bank_cards" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert banners" ON "public"."banners" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert category_items" ON "public"."category_items" FOR INSERT WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profile_categories" "pc"
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND "public"."owns_profile"("pc"."profiles_id")))));



CREATE POLICY "owner can insert certificates" ON "public"."certificates" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert profile_categories" ON "public"."profile_categories" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert profile_links" ON "public"."profile_links" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert seo_profiles" ON "public"."seo_profiles" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can insert working_hours" ON "public"."working_hours" FOR INSERT WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update api_bucket" ON "public"."api_bucket" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update appointments" ON "public"."appointments" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update bank_cards" ON "public"."bank_cards" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update banners" ON "public"."banners" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update category_items" ON "public"."category_items" FOR UPDATE USING ((EXISTS ( SELECT 1
   FROM "public"."profile_categories" "pc"
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND "public"."owns_profile"("pc"."profiles_id"))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profile_categories" "pc"
  WHERE (("pc"."id" = "category_items"."profile_categories_id") AND "public"."owns_profile"("pc"."profiles_id")))));



CREATE POLICY "owner can update certificates" ON "public"."certificates" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update profile_categories" ON "public"."profile_categories" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update profile_links" ON "public"."profile_links" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update seo_profiles" ON "public"."seo_profiles" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update tickets" ON "public"."tickets" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can update working_hours" ON "public"."working_hours" FOR UPDATE USING ("public"."owns_profile"("profiles_id")) WITH CHECK ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view api_bucket" ON "public"."api_bucket" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view appointments" ON "public"."appointments" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view bank_cards" ON "public"."bank_cards" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view banners" ON "public"."banners" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view certificates" ON "public"."certificates" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



CREATE POLICY "owner can view tickets" ON "public"."tickets" FOR SELECT USING ("public"."owns_profile"("profiles_id"));



ALTER TABLE "public"."profile_categories" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profile_links" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "public can view categories_link" ON "public"."categories_link" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view category_items" ON "public"."category_items" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view profile_categories" ON "public"."profile_categories" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view profile_links" ON "public"."profile_links" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view profiles" ON "public"."profiles" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view seo_profiles" ON "public"."seo_profiles" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "public can view working_hours" ON "public"."working_hours" FOR SELECT TO "authenticated", "anon" USING (true);



ALTER TABLE "public"."seo_profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "service_role full access to profile_links" ON "public"."profile_links" TO "service_role" USING (true) WITH CHECK (true);



ALTER TABLE "public"."tickets" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."working_hours" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



GRANT ALL ON FUNCTION "public"."get_appointments_by_date"("p_profiles_id" "uuid", "p_date" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."get_appointments_by_date"("p_profiles_id" "uuid", "p_date" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_appointments_by_date"("p_profiles_id" "uuid", "p_date" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_categories_by_profile"("p_profiles_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."get_categories_by_profile"("p_profiles_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_categories_by_profile"("p_profiles_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_category_items"("p_profile_categories_id" "uuid", "p_offset" integer, "p_limit" integer) TO "anon";
GRANT ALL ON FUNCTION "public"."get_category_items"("p_profile_categories_id" "uuid", "p_offset" integer, "p_limit" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_category_items"("p_profile_categories_id" "uuid", "p_offset" integer, "p_limit" integer) TO "service_role";



GRANT ALL ON FUNCTION "public"."get_monthly_appointments"("p_profiles_id" "uuid", "p_start_date" "text", "p_end_date" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."get_monthly_appointments"("p_profiles_id" "uuid", "p_start_date" "text", "p_end_date" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_monthly_appointments"("p_profiles_id" "uuid", "p_start_date" "text", "p_end_date" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_profile_by_domain"("p_domain_url" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."get_profile_by_domain"("p_domain_url" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_profile_by_domain"("p_domain_url" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_profile_by_path"("p_path_url" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."get_profile_by_path"("p_path_url" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_profile_by_path"("p_path_url" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."get_working_hours_by_profile"("p_profiles_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."get_working_hours_by_profile"("p_profiles_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_working_hours_by_profile"("p_profiles_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."increment_link_visit"("link_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."increment_link_visit"("link_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."increment_link_visit"("link_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."insert_appointment"("p_profiles_id" "uuid", "p_user_fullname" "text", "p_user_phone" "text", "p_appointment_date_only" "text", "p_appointment_time_start" "text", "p_appointment_time_end" "text", "p_service_duration" integer, "p_status" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."insert_appointment"("p_profiles_id" "uuid", "p_user_fullname" "text", "p_user_phone" "text", "p_appointment_date_only" "text", "p_appointment_time_start" "text", "p_appointment_time_end" "text", "p_service_duration" integer, "p_status" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."insert_appointment"("p_profiles_id" "uuid", "p_user_fullname" "text", "p_user_phone" "text", "p_appointment_date_only" "text", "p_appointment_time_start" "text", "p_appointment_time_end" "text", "p_service_duration" integer, "p_status" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."search_appointments"("p_profiles_id" "uuid", "p_phone" "text", "p_offset" integer, "p_limit" integer) TO "anon";
GRANT ALL ON FUNCTION "public"."search_appointments"("p_profiles_id" "uuid", "p_phone" "text", "p_offset" integer, "p_limit" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."search_appointments"("p_profiles_id" "uuid", "p_phone" "text", "p_offset" integer, "p_limit" integer) TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."api_bucket" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."api_bucket" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."api_bucket" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."appointments" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."appointments" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."appointments" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."bank_cards" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."bank_cards" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."bank_cards" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."banners" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."banners" TO "authenticated";
GRANT ALL ON TABLE "public"."banners" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."categories_link" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."categories_link" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."categories_link" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."category_items" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."category_items" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."category_items" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."certificates" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."certificates" TO "authenticated";
GRANT ALL ON TABLE "public"."certificates" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."profile_categories" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."profile_categories" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profile_categories" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."profile_links" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."profile_links" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profile_links" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."profiles" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."profiles" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profiles" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."seo_profiles" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."seo_profiles" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."seo_profiles" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."tickets" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."tickets" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."tickets" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."working_hours" TO "anon";
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE "public"."working_hours" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."working_hours" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT MAINTAIN ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "service_role";




-- ============================================
-- ایجاد bucket "images" در Storage
-- ============================================
INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
VALUES (
  'images', 'images', true, 52428800,
  ARRAY['image/png', 'image/jpeg', 'image/svg+xml', 'image/webp', 'image/heic', 'image/heif']
)
ON CONFLICT (id) DO NOTHING;

-- ============================================
-- پالیسی‌های Storage برای bucket "images"
-- ============================================
DROP POLICY IF EXISTS "Public read access" ON storage.objects;
CREATE POLICY "Public read access"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'images');

DROP POLICY IF EXISTS "Authenticated users can upload" ON storage.objects;
CREATE POLICY "Authenticated users can upload"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'images');

DROP POLICY IF EXISTS "Users can update own files" ON storage.objects;
CREATE POLICY "Users can update own files"
ON storage.objects FOR UPDATE
TO authenticated
USING (bucket_id = 'images' AND owner = auth.uid())
WITH CHECK (bucket_id = 'images' AND owner = auth.uid());

DROP POLICY IF EXISTS "Users can delete own files" ON storage.objects;
CREATE POLICY "Users can delete own files"
ON storage.objects FOR DELETE
TO authenticated
USING (bucket_id = 'images' AND owner = auth.uid());


