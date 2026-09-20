import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

// ============ CORS Headers ============
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// ============ Timeout Helper ============
const FETCH_TIMEOUT_MS = 15000;

function fetchWithTimeout(
  url: string,
  options: RequestInit = {},
): Promise<Response> {
  return fetch(url, {
    ...options,
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });
}

// ============ تنظیمات پیش‌فرض (ثابت) ============
// ✅ بر اساس پاسخ واقعی آروان، اسم فیلدها:
//   - quic_status (نه http3)
//   - hsts_status, hsts_max_age, hsts_subdomain, hsts_preload
//   - tls_version
//   - fingerprint_status
const DEFAULT_SSL_SETTINGS = {
  ssl_status: true,              // فعال‌سازی HTTPS
  https_redirect: true,          // هدایت HTTP به HTTPS
  replace_http: true,            // ارتقای درخواست‌های ناامن HTTP
  quic_status: false,            // HTTP/3 (QUIC) — غیرفعال
  origin_protocol: "AUTO",       // پروتکل خودکار با سرور اصلی

  // --- تنظیمات امنیتی اضافی (اختیاری) ---
  hsts_status: false,            // HSTS — غیرفعال (پتانسیل باگ)
  hsts_max_age: "2mo",           // مدت زمان HSTS
  hsts_subdomain: false,         // شامل زیردامنه‌ها
  hsts_preload: false,           // preload در مرورگرها
  fingerprint_status: false,     // JA3 Fingerprint — غیرفعال
  tls_version: "",               // حداقل نسخه TLS (خالی = Default)
} as const;

// ============ Main Handler ============

serve(async (req) => {
  // Preflight
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(
      JSON.stringify({ success: false, error: "Method not allowed" }),
      {
        status: 405,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }

  try {
    const body = await req.json();

    // اعتبارسنجی ورودی‌های الزامی
    const required = ["cdn_api_key", "domain"];
    for (const key of required) {
      if (!body[key] || typeof body[key] !== "string") {
        return new Response(
          JSON.stringify({
            success: false,
            error: `فیلد ${key} الزامی است.`,
          }),
          {
            status: 400,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }
    }

    const { cdn_api_key, domain } = body;

    // ادغام تنظیمات پیش‌فرض با تنظیمات اختیاری کاربر
    const settings = {
      ...DEFAULT_SSL_SETTINGS,
      ...(body.settings || {}),
    };

    // اعتبارسنجی origin_protocol
    const validProtocols = ["HTTP", "HTTPS", "AUTO"];
    if (!validProtocols.includes(settings.origin_protocol)) {
      return new Response(
        JSON.stringify({
          success: false,
          error: `origin_protocol باید یکی از مقادیر ${
            validProtocols.join(", ")
          } باشد.`,
        }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // اعتبارسنجی tls_version (اگه override شده باشه)
    const validTlsVersions = ["", "TLSv1", "TLSv1.1", "TLSv1.2", "TLSv1.3"];
    if (!validTlsVersions.includes(settings.tls_version)) {
      return new Response(
        JSON.stringify({
          success: false,
          error: `tls_version باید یکی از مقادیر ${
            validTlsVersions.filter(Boolean).join(", ")
          } یا خالی باشد.`,
        }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // آدرس API آروان
    const url = `https://napi.arvancloud.ir/cdn/4.0/domains/${domain}/ssl`;

    // ارسال درخواست PATCH با Timeout
    const response = await fetchWithTimeout(url, {
      method: "PATCH",
      headers: {
        "Authorization": `Apikey ${cdn_api_key}`,
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify(settings),
    });

    const responseText = await response.text();

    // بررسی نتیجه
    if (response.status >= 200 && response.status < 300) {
      let responseData: unknown;
      try {
        responseData = JSON.parse(responseText);
      } catch (_) {
        responseData = responseText;
      }

      return new Response(
        JSON.stringify({
          success: true,
          domain,
          applied_settings: settings,
          message: "تنظیمات SSL/TLS با موفقیت اعمال شد.",
          arvan_response: responseData,
        }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // خطا از سمت آروان
    return new Response(
      JSON.stringify({
        success: false,
        error: `خطا از سمت آروان (${response.status})`,
        arvan_response: responseText,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (e) {
    const errMsg = e instanceof Error ? e.message : `${e}`;
    const isTimeout = errMsg.includes("timed out") ||
      errMsg.includes("TimeoutError");

    return new Response(
      JSON.stringify({
        success: false,
        error: isTimeout
          ? `خطا: تایم‌اوت در تنظیم SSL (بعد از ${
            FETCH_TIMEOUT_MS / 1000
          } ثانیه)`
          : `خطا: ${errMsg}`,
      }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});