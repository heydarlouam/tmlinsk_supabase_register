// functions/Upload_Api/index.ts
// ================================================
// CORS Headers
// ================================================
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS'
};
// ================================================
// ایمپورت‌ها
// ================================================
import { S3Client, PutObjectCommand, DeleteObjectCommand } from "npm:@aws-sdk/client-s3@3.529.1";
import { getSignedUrl } from "npm:@aws-sdk/s3-request-presigner@3.529.1";
import { v4 as uuid } from "npm:uuid@9.0.1";
// ================================================
// توابع کمکی
// ================================================
function validateStorage(data) {
  const required = [
    'accessKey',
    'secretKey',
    'bucket',
    'endpoint',
    'region'
  ];
  for (const field of required){
    if (!data[field] || typeof data[field] !== 'string') {
      return `${field} is required`;
    }
  }
  return null;
}
function sanitizeFileName(fileName) {
  return fileName.replace(/[^a-zA-Z0-9._-]/g, '_');
}
function buildObjectKey(folder, fileName) {
  const prefix = folder?.trim()?.replace(/^\/+|\/+$/g, '') || 'uploads';
  return `${prefix}/${uuid()}-${sanitizeFileName(fileName)}`;
}
function normalizeEndpoint(endpoint, region, bucket) {
  if (endpoint.includes('hot.') || endpoint.includes('ir-central1')) {
    return {
      endpoint: 'https://hot.ir-central1.arvanstorage.ir',
      region: region || 'ir-central1',
      type: 'HiOps',
      forcePathStyle: false,
      publicEndpoint: `https://${bucket}.hot.ir-central1.arvanstorage.ir`
    };
  }
  if (endpoint.includes('s3.') || endpoint.includes('ir-thr-at1')) {
    return {
      endpoint: 'https://s3.ir-thr-at1.arvanstorage.ir',
      region: region || 'ir-thr-at1',
      type: 'Standard',
      forcePathStyle: true,
      publicEndpoint: 'https://s3.ir-thr-at1.arvanstorage.ir'
    };
  }
  return {
    endpoint,
    region: region || 'ir-thr-at1',
    type: 'Unknown',
    forcePathStyle: true,
    publicEndpoint: endpoint
  };
}
function createS3Client({ accessKey, secretKey, endpoint, region, forcePathStyle }) {
  return new S3Client({
    endpoint,
    region,
    forcePathStyle,
    credentials: {
      accessKeyId: accessKey,
      secretAccessKey: secretKey
    },
    maxAttempts: 3
  });
}
// ================================================
// هندلر اصلی
// ================================================
Deno.serve(async (req)=>{
  // مدیریت CORS برای Preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: corsHeaders
    });
  }
  try {
    const url = new URL(req.url);
    let path = url.pathname.replace(/^\/Upload_Api/, '') || '/';
    console.log('📍 Path:', path);
    console.log('📍 Method:', req.method);
    // ================================================
    // GET / - Health Check
    // ================================================
    if (path === '/' || path === '') {
      return new Response(JSON.stringify({
        ok: true,
        service: 'Arvan Upload API'
      }), {
        status: 200,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // دریافت body
    let body = {};
    if (req.method === 'POST' || req.method === 'DELETE') {
      try {
        const rawBody = await req.text();
        console.log('📦 Raw Body:', rawBody);
        body = JSON.parse(rawBody);
        console.log('📦 Parsed Body Keys:', Object.keys(body));
      } catch (error) {
        console.log('❌ Body Parse Error:', error);
      }
    }
    // ================================================
    // POST /get-upload-url
    // ================================================
    if (path === '/get-upload-url' && req.method === 'POST') {
      console.log('✅ Processing get-upload-url');
      const { fileName, mimeType, folder, accessKey, secretKey, bucket, region, endpoint, publicBaseUrl, expiresIn = 300 } = body;
      console.log('🔑 accessKey:', accessKey ? '✅ Received' : '❌ Missing');
      console.log('🔑 secretKey:', secretKey ? '✅ Received' : '❌ Missing');
      console.log('📦 bucket:', bucket || '❌ Missing');
      const validationError = validateStorage({
        accessKey,
        secretKey,
        bucket,
        endpoint,
        region
      });
      if (validationError) {
        return new Response(JSON.stringify({
          ok: false,
          message: validationError
        }), {
          status: 400,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json'
          }
        });
      }
      if (!fileName) {
        return new Response(JSON.stringify({
          ok: false,
          message: 'fileName is required'
        }), {
          status: 400,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json'
          }
        });
      }
      const normalized = normalizeEndpoint(endpoint, region, bucket);
      if (normalized.type === 'Unknown') {
        return new Response(JSON.stringify({
          ok: false,
          message: 'Unsupported endpoint'
        }), {
          status: 400,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json'
          }
        });
      }
      const s3 = createS3Client({
        accessKey,
        secretKey,
        endpoint: normalized.endpoint,
        region: normalized.region,
        forcePathStyle: normalized.forcePathStyle
      });
      const objectKey = buildObjectKey(folder, sanitizeFileName(fileName));
      const expiresInSeconds = Math.min(expiresIn, 3600);
      const putCommand = new PutObjectCommand({
        Bucket: bucket,
        Key: objectKey,
        ContentType: mimeType || 'application/octet-stream',
        ACL: 'public-read'
      });
      const uploadUrl = await getSignedUrl(s3, putCommand, {
         expiresIn: expiresInSeconds,
         unhoistableHeaders: new Set(["x-amz-acl"])
      });
      const basePublic = (publicBaseUrl || normalized.publicEndpoint).replace(/\/+$/, '');
      return new Response(JSON.stringify({
        ok: true,
        data: {
          uploadUrl,
          publicUrl: `${basePublic}/${objectKey}`,
          key: objectKey,
          expiresIn: expiresInSeconds
        }
      }), {
        status: 200,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // ================================================
    // DELETE /delete-file
    // ================================================
    if (path === '/delete-file' && req.method === 'DELETE') {
      console.log('✅ Processing delete-file');
      const { accessKey, secretKey, bucket, region, endpoint, objectKey } = body;
      const validationError = validateStorage({
        accessKey,
        secretKey,
        bucket,
        endpoint,
        region
      });
      if (validationError) {
        return new Response(JSON.stringify({
          ok: false,
          message: validationError
        }), {
          status: 400,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json'
          }
        });
      }
      if (!objectKey) {
        return new Response(JSON.stringify({
          ok: false,
          message: 'objectKey is required'
        }), {
          status: 400,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json'
          }
        });
      }
      const normalized = normalizeEndpoint(endpoint, region, bucket);
      const s3 = createS3Client({
        accessKey,
        secretKey,
        endpoint: normalized.endpoint,
        region: normalized.region,
        forcePathStyle: normalized.forcePathStyle
      });
      await s3.send(new DeleteObjectCommand({
        Bucket: bucket,
        Key: objectKey
      }));
      return new Response(JSON.stringify({
        ok: true,
        message: 'File deleted successfully'
      }), {
        status: 200,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // مسیر پیدا نشد
    console.log('❌ Path not found:', path);
    return new Response(JSON.stringify({
      ok: false,
      message: 'Not Found',
      path
    }), {
      status: 404,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json'
      }
    });
  } catch (err) {
    console.error('❌ Error:', err);
    return new Response(JSON.stringify({
      ok: false,
      message: 'Internal server error',
      error: err.message
    }), {
      status: 500,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json'
      }
    });
  }
});
