// functions/register-user/index.ts
// ============================================
// ثبت‌نام کاربر جدید از طریق پنل (بدون نیاز به JWT)
// ============================================
import { createClient } from "jsr:@supabase/supabase-js@2";

// ================================================
// CORS Headers
// ================================================
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS'
};

Deno.serve(async (req) => {
  // ============================================
  // CORS Preflight
  // ============================================
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  if (req.method !== 'POST') {
    return jsonError('متد نامعتبر است', 405);
  }

  try {
    // ============================================
    // ۱. اعتبارسنجی ورودی
    // ============================================
    const body = await req.json().catch(() => null);
    if (!body) {
      return jsonError('بدنه درخواست نامعتبر است', 400);
    }

    const { email, password, apikey_panel, path_url } = body;

    if (!email || !password || !apikey_panel || !path_url) {
      return jsonError('ایمیل، پسورد، شناسه پنل و نام کاربری الزامی هستند', 400);
    }

    // اعتبارسنجی ایمیل
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    if (!emailRegex.test(email)) {
      return jsonError('فرمت ایمیل نامعتبر است', 400);
    }

    // اعتبارسنجی پسورد
    if (typeof password !== 'string' || password.length < 6) {
      return jsonError('پسورد باید حداقل ۶ کاراکتر باشد', 400);
    }

    // اعتبارسنجی path_url
    if (typeof path_url !== 'string' || !/^[a-zA-Z0-9_-]{3,50}$/.test(path_url)) {
      return jsonError(
        'نام کاربری باید بین ۳ تا ۵۰ کاراکتر و شامل حروف انگلیسی، اعداد، خط تیره یا زیرخط باشد',
        400
      );
    }

    // ============================================
    // ۲. چک کردن apikey_panel با مقدار مخفی سرور
    // ============================================
    const EXPECTED_APIKEY = Deno.env.get('PANEL_APIKEY');

    if (!EXPECTED_APIKEY) {
      console.error('PANEL_APIKEY is not configured');
      return jsonError('خطای پیکربندی سرور', 500);
    }

    if (!timingSafeEqual(apikey_panel, EXPECTED_APIKEY)) {
      return jsonError('شناسه پنل نامعتبر است', 400);
    }

    // ============================================
    // ۳. ساخت کلاینت ادمین (با service_role)
    // ============================================
    const SUPABASE_URL = Deno.env.get('SUPABASE_URL');
    const secretKeysJson = Deno.env.get('SUPABASE_SECRET_KEYS');
    let SUPABASE_SECRET_KEY;
    try {
      const secretKeys = JSON.parse(secretKeysJson);
      SUPABASE_SECRET_KEY = secretKeys.default || Object.values(secretKeys)[0];
    } catch {
      SUPABASE_SECRET_KEY = secretKeysJson;
    }

    if (!SUPABASE_URL || !SUPABASE_SECRET_KEY) {
      console.error('SUPABASE_URL or SUPABASE_SECRET_KEYS is not configured');
      return jsonError('خطای پیکربندی سرور', 500);
    }

    const supabaseAdmin = createClient(SUPABASE_URL, SUPABASE_SECRET_KEY, {
      auth: { persistSession: false }
    });

    // ============================================
    // ۳.۵. چک کردن تکراری بودن path_url
    // ============================================
    const { data: existingPath, error: pathCheckError } = await supabaseAdmin
      .from('profiles')
      .select('id')
      .eq('path_url', path_url)
      .maybeSingle();

    if (pathCheckError) {
      console.error('path_url check error:', pathCheckError);
      return jsonError('خطا در بررسی نام کاربری', 500);
    }

    if (existingPath) {
      return jsonError('این نام کاربری قبلاً استفاده شده است', 409);
    }

    // ============================================
    // ۴. ساخت کاربر جدید در Auth
    //    email_confirm: true → نیازی به تایید ایمیل نیست (mailer_autoconfirm فعال است)
    //    app_metadata: { role: 'user' } → کاربر عادی، نه ادمین
    // ============================================
    const { data: userData, error: userError } = await supabaseAdmin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      app_metadata: { role: 'user' }
    });

    if (userError) {
      const msg = userError.message.toLowerCase();

      if (msg.includes('already') || msg.includes('duplicate') || msg.includes('exists')) {
        return jsonError('این ایمیل قبلاً ثبت شده است', 409);
      }

      if (msg.includes('email') && (msg.includes('not authorized') || msg.includes('smtp'))) {
        console.error('Email send error:', userError);
        return jsonError(
          'ارسال ایمیل تایید با مشکل مواجه شد. لطفاً با پشتیبانی تماس بگیرید.',
          500
        );
      }

      console.error('createUser error:', userError);
      return jsonError(`خطا در ساخت کاربر: ${userError.message}`, 500);
    }

    const userId = userData.user.id;

    // ============================================
    // ۵. ساخت پروفایل با apikey_panel + path_url
    // ============================================
    const { error: profileError } = await supabaseAdmin
      .from('profiles')
      .insert({
        user_id: userId,
        apikey_panel: apikey_panel,
        path_url: path_url
      });

    if (profileError) {
      // Rollback: اگه پروفایل ساخته نشد، کاربر Auth رو حذف کن
      console.error('profile insert error:', profileError);

      try {
        await supabaseAdmin.auth.admin.deleteUser(userId);
        console.log('Rollback: user deleted from auth:', userId);
      } catch (e) {
        console.error('rollback deleteUser failed:', e);
      }

      if (
        profileError.code === '23505' ||
        profileError.message.toLowerCase().includes('duplicate') ||
        profileError.message.toLowerCase().includes('unique')
      ) {
        if (profileError.message.includes('path_url')) {
          return jsonError('این نام کاربری قبلاً استفاده شده است', 409);
        }
        if (profileError.message.includes('user_id')) {
          return jsonError('این کاربر قبلاً ثبت‌نام کرده است', 409);
        }
        return jsonError('اطلاعات وارد شده تکراری است', 409);
      }

      return jsonError(`خطا در ساخت پروفایل: ${profileError.message}`, 500);
    }

    // ============================================
    // ۶. پاسخ موفق
    // ============================================
    return new Response(
      JSON.stringify({
        success: true,
        user_id: userId,
        email: userData.user.email,
        path_url: path_url,
        message: 'ثبت‌نام با موفقیت انجام شد. لطفاً ایمیل خود را برای تایید بررسی کنید.',
        email_confirmed: userData.user.email_confirmed_at !== null
      }),
      {
        status: 201,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' }
      }
    );
  } catch (error) {
    console.error('Unexpected error:', error);
    return jsonError('خطای غیرمنتظره رخ داد', 500);
  }
});

// ============================================
// Helpers
// ============================================

function jsonError(message: string, status: number) {
  return new Response(
    JSON.stringify({ success: false, error: message }),
    {
      status,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    }
  );
}

// مقایسه امن رشته‌ها (timing-safe)
function timingSafeEqual(a: string, b: string): boolean {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  if (a.length !== b.length) return false;
  let result = 0;
  for (let i = 0; i < a.length; i++) {
    result |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return result === 0;
}
