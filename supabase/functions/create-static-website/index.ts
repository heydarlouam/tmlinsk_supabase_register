import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createHash } from "node:crypto";

// ============ CORS Headers ============
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// ============ Timeout Helper ============
const DEFAULT_TIMEOUT_MS = 15000; // ۱۵ ثانیه پیش‌فرض
const ANAME_TIMEOUT_MS = 60000; // ۶۰ ثانیه برای ANAME (ریشه دامنه)

function fetchWithTimeout(
  url: string,
  options: RequestInit = {},
  timeoutMs: number = DEFAULT_TIMEOUT_MS,
): Promise<Response> {
  return fetch(url, {
    ...options,
    signal: AbortSignal.timeout(timeoutMs),
  });
}

// ============ Helpers ============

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

function md5Base64(data: Uint8Array): string {
  const hash = createHash("md5");
  hash.update(data);
  const digest = hash.digest();
  return btoa(String.fromCharCode(...digest));
}

function rfc1123Date(): string {
  const now = new Date();
  const weekDays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const months = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
  ];
  const two = (n: number) => n.toString().padStart(2, "0");
  return `${weekDays[now.getUTCDay()]}, ${two(now.getUTCDate())} ${
    months[now.getUTCMonth()]
  } ${now.getUTCFullYear()} ${two(now.getUTCHours())}:${two(
    now.getUTCMinutes(),
  )}:${two(now.getUTCSeconds())} +0000`;
}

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
}) {
  try {
    const headers = await buildS3Headers({
      method: "PUT",
      bucket: opts.bucketName,
      accessKey: opts.accessKey,
      secretKey: opts.secretKey,
      endpointHost: opts.endpointHost,
      amzHeaders: { "x-amz-acl": "public-read" },
    });
    const uri = `https://${opts.bucketName}.${opts.endpointHost}/`;
    const res = await fetchWithTimeout(uri, { method: "PUT", headers });
    const body = await res.text();
    if (res.status >= 200 && res.status < 300) {
      return { success: true, message: "Bucket ساخته شد." };
    }
    if (res.status === 409) {
      return { success: true, message: "Bucket از قبل موجود بود." };
    }
    return { success: false, message: `خطا (${res.status}): ${body}` };
  } catch (e) {
    const errMsg = e instanceof Error ? e.message : `${e}`;
    const isTimeout = errMsg.includes("timed out") ||
      errMsg.includes("TimeoutError");
    return {
      success: false,
      message: isTimeout
        ? `خطا: تایم‌اوت در ساخت Bucket (بعد از ${
          DEFAULT_TIMEOUT_MS / 1000
        } ثانیه)`
        : `خطا: ${errMsg}`,
    };
  }
}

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
    const res = await fetchWithTimeout(uri, {
      method: "PUT",
      headers,
      body: bodyBytes,
    });
    const body = await res.text();
    if (res.status >= 200 && res.status < 300) {
      return { success: true, message: "CORS اعمال شد." };
    }
    return { success: false, message: `خطا (${res.status}): ${body}` };
  } catch (e) {
    const errMsg = e instanceof Error ? e.message : `${e}`;
    const isTimeout = errMsg.includes("timed out") ||
      errMsg.includes("TimeoutError");
    return {
      success: false,
      message: isTimeout
        ? `خطا: تایم‌اوت در تنظیم CORS (بعد از ${
          DEFAULT_TIMEOUT_MS / 1000
        } ثانیه)`
        : `خطا: ${errMsg}`,
    };
  }
}

async function enableStaticWebsite(opts: {
  accessKey: string;
  secretKey: string;
  endpointHost: string;
  bucketName: string;
}) {
  try {
    const bodyXml = `<?xml version="1.0" encoding="UTF-8"?>
<WebsiteConfiguration>
  <IndexDocument>
    <Suffix>index.html</Suffix>
  </IndexDocument>
  <ErrorDocument>
    <Key>index.html</Key>
  </ErrorDocument>
</WebsiteConfiguration>`;
    const bodyBytes = new TextEncoder().encode(bodyXml);
    const contentMd5 = md5Base64(bodyBytes);

    const headers = await buildS3Headers({
      method: "PUT",
      bucket: opts.bucketName,
      accessKey: opts.accessKey,
      secretKey: opts.secretKey,
      endpointHost: opts.endpointHost,
      resourcePath: "?website",
      contentMd5,
      contentType: "application/xml",
    });

    const uri = `https://${opts.bucketName}.${opts.endpointHost}/?website`;
    const res = await fetchWithTimeout(uri, {
      method: "PUT",
      headers,
      body: bodyBytes,
    });
    const body = await res.text();
    if (res.status >= 200 && res.status < 300) {
      return { success: true, message: "Static Website فعال شد." };
    }
    return { success: false, message: `خطا (${res.status}): ${body}` };
  } catch (e) {
    const errMsg = e instanceof Error ? e.message : `${e}`;
    const isTimeout = errMsg.includes("timed out") ||
      errMsg.includes("TimeoutError");
    return {
      success: false,
      message: isTimeout
        ? `خطا: تایم‌اوت در فعال‌سازی Static Website (بعد از ${
          DEFAULT_TIMEOUT_MS / 1000
        } ثانیه)`
        : `خطا: ${errMsg}`,
    };
  }
}

async function createDnsRecord(opts: {
  cdnApiKey: string;
  domain: string;
  subdomain: string;
  recordType: string;
  hotWebsiteHost: string;
}) {
  // تایم‌اوت اختصاصی: ANAME بیشتر، CNAME معمولی
  const timeoutMs = opts.recordType === "ANAME"
    ? ANAME_TIMEOUT_MS
    : DEFAULT_TIMEOUT_MS;

  try {
    const url =
      `https://napi.arvancloud.ir/cdn/4.0/domains/${opts.domain}/dns-records`;

    // ✅ host_header فقط "source" یا "dest" می‌تواند باشد
    // مقدار FQDN در location (برای ANAME) یا host (برای CNAME) قرار می‌گیرد
    const valueObj = opts.recordType === "ANAME"
      ? {
        location: opts.hotWebsiteHost,
        host_header: "dest",
        port: -1,
      }
      : {
        host: opts.hotWebsiteHost,
        host_header: "dest",
        port: -1,
      };

    const body = {
      type: opts.recordType,
      name: opts.subdomain,
      cloud: true,
      value: valueObj,
      upstream_https: "https",
      ip_filter_mode: {
        count: "single",
        geo_filter: "none",
        order: "none",
      },
      ttl: 120,
    };

    const res = await fetchWithTimeout(
      url,
      {
        method: "POST",
        headers: {
          "Authorization": `Apikey ${opts.cdnApiKey}`,
          "Content-Type": "application/json",
          "Accept": "application/json",
        },
        body: JSON.stringify(body),
      },
      timeoutMs,
    );

    const resText = await res.text();
    if (res.status >= 200 && res.status < 300) {
      let recordId: string | undefined;
      try {
        const decoded = JSON.parse(resText);
        recordId = decoded?.data?.id?.toString();
      } catch (_) {}
      return {
        success: true,
        message: `رکورد ${opts.recordType} برای ${
          opts.subdomain === "@" ? "" : opts.subdomain + "."
        }${opts.domain} ساخته شد.`,
        recordId,
        raw: resText,
      };
    }
    return { success: false, message: `خطا (${res.status}): ${resText}` };
  } catch (e) {
    const errMsg = e instanceof Error ? e.message : `${e}`;
    const isTimeout = errMsg.includes("timed out") ||
      errMsg.includes("TimeoutError");
    return {
      success: false,
      message: isTimeout
        ? `خطا: تایم‌اوت در ساخت رکورد ${opts.recordType} (بعد از ${
          timeoutMs / 1000
        } ثانیه)`
        : `خطا: ${errMsg}`,
    };
  }
}

// ============ Main Handler ============

serve(async (req) => {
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

    const required = [
      "access_key",
      "secret_key",
      "cdn_api_key",
      "endpoint",
      "domain",
      "bucket_project_name",
    ];
    for (const key of required) {
      if (!body[key] || typeof body[key] !== "string") {
        return new Response(
          JSON.stringify({ success: false, error: `فیلد ${key} الزامی است.` }),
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
      bucket_project_name,
    } = body;

    const bucketRegionHost = endpoint.replace(/^https?:\/\//, "");
    const subdomainWww = "www";

    // ساخت آدرس مخصوص Static Website آروان
    //   endpoint: hot.ir-central1.arvanstorage.ir
    //   region:   ir-central1
    //   hotWebsiteHost: {bucket}.hot-website.ir-central1.arvanstorage.ir
    const regionMatch = bucketRegionHost.match(
      /^hot\.(.+)\.arvanstorage\.ir$/,
    );
    const region = regionMatch ? regionMatch[1] : "ir-central1";
    const hotWebsiteHost =
      `${bucket_project_name}.hot-website.${region}.arvanstorage.ir`;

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
      bucketName: bucket_project_name,
    });
    steps.push({ step: "create_bucket", ...r1 });
    if (!r1.success) {
      return new Response(JSON.stringify({ success: false, steps }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ---- مرحله ۲: تنظیم CORS ----
    const r2 = await setBucketCors({
      accessKey: access_key,
      secretKey: secret_key,
      endpointHost: bucketRegionHost,
      bucketName: bucket_project_name,
    });
    steps.push({ step: "set_cors", ...r2 });
    if (!r2.success) {
      return new Response(JSON.stringify({ success: false, steps }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ---- مرحله ۳: فعال‌سازی Static Website ----
    const r3 = await enableStaticWebsite({
      accessKey: access_key,
      secretKey: secret_key,
      endpointHost: bucketRegionHost,
      bucketName: bucket_project_name,
    });
    steps.push({ step: "enable_static_website", ...r3 });
    if (!r3.success) {
      return new Response(JSON.stringify({ success: false, steps }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ---- مرحله ۴: رکورد CNAME برای www (اول) ----
    const r5 = await createDnsRecord({
      cdnApiKey: cdn_api_key,
      domain,
      subdomain: subdomainWww,
      recordType: "CNAME",
      hotWebsiteHost,
    });
    steps.push({
      step: "create_cname_www",
      success: r5.success,
      message: r5.message,
      recordId: (r5 as any).recordId,
    });

    // ---- مرحله ۵: رکورد ANAME برای ریشه (@) (بعد) ----
    const r4 = await createDnsRecord({
      cdnApiKey: cdn_api_key,
      domain,
      subdomain: "@",
      recordType: "ANAME",
      hotWebsiteHost,
    });
    steps.push({
      step: "create_aname_root",
      success: r4.success,
      message: r4.message,
      recordId: (r4 as any).recordId,
    });

    const allSuccess = r4.success && r5.success;
    return new Response(
      JSON.stringify({
        success: allSuccess,
        bucket_project_name,
        hot_website_host: hotWebsiteHost,
        public_url: `https://${domain}`,
        www_url: `https://${subdomainWww}.${domain}`,
        aname_record_id: (r4 as any).recordId ?? null,
        cname_record_id: (r5 as any).recordId ?? null,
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