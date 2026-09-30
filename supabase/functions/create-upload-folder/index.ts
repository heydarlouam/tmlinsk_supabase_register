import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createHash } from "node:crypto";

// ============ CORS Headers ============
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// ============ Helpers ============

// HMAC-SHA1 + Base64 (AWS Signature v2)
async function hmacSha1Base64(key: string, data: string): Promise<string> {
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(key),
    { name: "HMAC", hash: "SHA-1" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "HMAC",
    cryptoKey,
    new TextEncoder().encode(data),
  );
  return btoa(String.fromCharCode(...new Uint8Array(sig)));
}

// MD5 + Base64
function md5Base64(data: Uint8Array): string {
  const hash = createHash("md5");
  hash.update(data);
  const digest = hash.digest();
  return btoa(String.fromCharCode(...digest));
}

// RFC1123 Date
function rfc1123Date(): string {
  const now = new Date();
  const weekDays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const months = [
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];
  const two = (n: number) => n.toString().padStart(2, "0");
  return `${weekDays[now.getUTCDay()]}, ${two(now.getUTCDate())} ${
    months[now.getUTCMonth()]
  } ${now.getUTCFullYear()} ${two(now.getUTCHours())}:${two(
    now.getUTCMinutes(),
  )}:${two(now.getUTCSeconds())} +0000`;
}

// ساخت هدرهای امضا شده برای S3
async function buildS3Headers(opts: {
  method: string;
  bucket: string;
  accessKey: string;
  secretKey: string;
  endpointHost: string;
  resourcePath?: string;
  contentMd5?: string;
  contentType?: string;
  amzHeaders?: Record<string, string>;
}): Promise<Record<string, string>> {
  const date = rfc1123Date();
  const canonicalAmz = Object.keys(opts.amzHeaders || {})
    .sort()
    .map((k) => `${k}:${opts.amzHeaders![k]}\n`)
    .join("");
  const canonicalResource = `/${opts.bucket}/${opts.resourcePath || ""}`;

  const stringToSign = `${opts.method}\n${opts.contentMd5 || ""}\n${
    opts.contentType || ""
  }\n${date}\n${canonicalAmz}${canonicalResource}`;

  const signature = await hmacSha1Base64(opts.secretKey, stringToSign);

  const headers: Record<string, string> = {
    "Host": `${opts.bucket}.${opts.endpointHost}`,
    "Date": date,
    "Authorization": `AWS ${opts.accessKey}:${signature}`,
  };
  if (opts.contentType) headers["Content-Type"] = opts.contentType;
  if (opts.contentMd5) headers["Content-MD5"] = opts.contentMd5;
  Object.assign(headers, opts.amzHeaders || {});
  return headers;
}

// ============ Steps ============

async function createBucket(opts: {
  accessKey: string;
  secretKey: string;
  endpointHost: string;
  bucketName: string;
  acl: string;
}) {
  try {
    const headers = await buildS3Headers({
      method: "PUT",
      bucket: opts.bucketName,
      accessKey: opts.accessKey,
      secretKey: opts.secretKey,
      endpointHost: opts.endpointHost,
      amzHeaders: { "x-amz-acl": opts.acl },
    });
    const uri = `https://${opts.bucketName}.${opts.endpointHost}/`;
    const res = await fetch(uri, { method: "PUT", headers });
    const body = await res.text();
    if (res.status >= 200 && res.status < 300) {
      return { success: true, message: "Bucket ساخته شد." };
    }
    // اگر قبلاً ساخته شده باشه (409) رو هم موفق در نظر می‌گیریم
    if (res.status === 409) {
      return { success: true, message: "Bucket از قبل موجود بود." };
    }
    return {
      success: false,
      message: `خطا (${res.status}): ${body}`,
    };
  } catch (e) {
    return { success: false, message: `خطا: ${e}` };
  }
}

// ============ CORS غیرفعال شد ============
// ⚠️ این تابع کامنت شده چون CDN آروان خودش CORS رو تنظیم می‌کنه
// و فعال بودن این تابع باعث تداخل و خطای «multiple values» در مرورگر می‌شد.
// در صورت نیاز، فقط کامنت‌ها را بردارید تا دوباره فعال شود.
/*
async function setBucketCors(opts: {
  accessKey: string;
  secretKey: string;
  endpointHost: string;
  bucketName: string;
}) {
  try {
    const bodyXml = `<?xml version="1.0" encoding="UTF-8"?>
<CORSConfiguration>
  <CORSRule>
    <AllowedMethod>GET</AllowedMethod>
    <AllowedMethod>PUT</AllowedMethod>
    <AllowedMethod>POST</AllowedMethod>
    <AllowedMethod>DELETE</AllowedMethod>
    <AllowedMethod>HEAD</AllowedMethod>
    <AllowedOrigin>*</AllowedOrigin>
    <AllowedHeader>*</AllowedHeader>
    <MaxAgeSeconds>5000</MaxAgeSeconds>
  </CORSRule>
</CORSConfiguration>`;
    const bodyBytes = new TextEncoder().encode(bodyXml);
    const contentMd5 = md5Base64(bodyBytes);

    const headers = await buildS3Headers({
      method: "PUT",
      bucket: opts.bucketName,
      accessKey: opts.accessKey,
      secretKey: opts.secretKey,
      endpointHost: opts.endpointHost,
      resourcePath: "?cors",
      contentMd5,
      contentType: "application/xml",
    });

    const uri = `https://${opts.bucketName}.${opts.endpointHost}/?cors`;
    const res = await fetch(uri, {
      method: "PUT",
      headers,
      body: bodyBytes,
    });
    const body = await res.text();
    if (res.status >= 200 && res.status < 300) {
      return { success: true, message: "CORS اعمال شد." };
    }
    return {
      success: false,
      message: `خطا (${res.status}): ${body}`,
    };
  } catch (e) {
    return { success: false, message: `خطا: ${e}` };
  }
}
*/

async function createCnameRecord(opts: {
  cdnApiKey: string;
  domain: string;
  subdomain: string;
  targetHost: string;
}) {
  try {
    const url =
      `https://napi.arvancloud.ir/cdn/4.0/domains/${opts.domain}/dns-records`;
    const body = {
      type: "CNAME",
      name: opts.subdomain,
      cloud: true,
      value: {
        host: opts.targetHost,
        host_header: "dest",
        port: -1,
      },
      upstream_https: "auto",
      ip_filter_mode: {
        count: "single",
        geo_filter: "none",
        order: "none",
      },
      ttl: 120,
    };

    const res = await fetch(url, {
      method: "POST",
      headers: {
        "Authorization": `Apikey ${opts.cdnApiKey}`,
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify(body),
    });

    const resText = await res.text();
    if (res.status >= 200 && res.status < 300) {
      let recordId: string | undefined;
      try {
        const decoded = JSON.parse(resText);
        recordId = decoded?.data?.id?.toString();
      } catch (_) {/* ignore */ }
      return {
        success: true,
        message: "رکورد CNAME ساخته شد.",
        recordId,
        raw: resText,
      };
    }
    return {
      success: false,
      message: `خطا (${res.status}): ${resText}`,
    };
  } catch (e) {
    return { success: false, message: `خطا: ${e}` };
  }
}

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

    // اعتبارسنجی ورودی‌ها
    const required = [
      "access_key",
      "secret_key",
      "cdn_api_key",
      "endpoint",
      "domain",
      "subdomain",
      "bucket_name",
    ];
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

    const {
      access_key,
      secret_key,
      cdn_api_key,
      endpoint,
      domain,
      subdomain,
      bucket_name,
    } = body;
    const acl = body.acl || "public-read";
    const bucketRegionHost = endpoint.replace(/^https?:\/\//, "");

    const steps: Array<{
      step: string;
      success: boolean;
      message: string;
      recordId?: string;
    }> = [];

    // ---- مرحله ۱: ساخت Bucket ----
    const r1 = await createBucket({
      accessKey: access_key,
      secretKey: secret_key,
      endpointHost: bucketRegionHost,
      bucketName: bucket_name,
      acl,
    });
    steps.push({ step: "create_bucket", ...r1 });
    if (!r1.success) {
      return new Response(
        JSON.stringify({ success: false, steps }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // ---- مرحله ۲: تنظیم CORS (غیرفعال شد) ----
    // ⚠️ این مرحله کامنت شده چون CDN آروان خودش CORS رو تنظیم می‌کنه
    // و فعال بودن این مرحله باعث خطای «multiple values» در مرورگر می‌شد.
    /*
    const r2 = await setBucketCors({
      accessKey: access_key,
      secretKey: secret_key,
      endpointHost: bucketRegionHost,
      bucketName: bucket_name,
    });
    steps.push({ step: "set_cors", ...r2 });
    if (!r2.success) {
      return new Response(
        JSON.stringify({ success: false, steps }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }
    */

    // ---- مرحله ۳: ساخت رکورد CNAME در CDN آروان ----
    const targetHost = `${bucket_name}.${bucketRegionHost}`;
    const r3 = await createCnameRecord({
      cdnApiKey: cdn_api_key,
      domain,
      subdomain,
      targetHost,
    });
    steps.push({
      step: "create_cname",
      success: r3.success,
      message: r3.message,
      recordId: (r3 as any).recordId,
    });

    if (!r3.success) {
      return new Response(
        JSON.stringify({ success: false, steps }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // ---- خروجی نهایی ----
    return new Response(
      JSON.stringify({
        success: true,
        bucket_name,
        public_url: `https://${subdomain}.${domain}`,
        record_id: (r3 as any).recordId ?? null,
        steps,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (e) {
    return new Response(
      JSON.stringify({ success: false, error: `${e}` }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});