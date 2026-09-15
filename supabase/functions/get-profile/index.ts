// functions/get-profile/index.ts
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS'
};
import { createClient } from "jsr:@supabase/supabase-js@2";
Deno.serve(async (req)=>{
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: corsHeaders
    });
  }
  try {
    if (req.method !== 'POST') {
      return new Response(JSON.stringify({
        success: false,
        message: 'فقط متد POST مجاز است'
      }), {
        status: 405,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    const body = await req.json() || {};
    const { domain_url, path_url } = body;
    console.log('🔍 domain_url:', domain_url);
    console.log('🔍 path_url:', path_url);
    if (!domain_url && !path_url) {
      return new Response(JSON.stringify({
        success: false,
        message: 'حداقل یکی از فیلدهای domain_url یا path_url الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    const SUPABASE_URL = Deno.env.get('SUPABASE_URL');
    const secretKeysJson = Deno.env.get('SUPABASE_SECRET_KEYS');
    let SUPABASE_SECRET_KEY;
    try {
      const secretKeys = JSON.parse(secretKeysJson);
      SUPABASE_SECRET_KEY = secretKeys.default || Object.values(secretKeys)[0];
    } catch  {
      SUPABASE_SECRET_KEY = secretKeysJson;
    }
    console.log('🔑 URL:', SUPABASE_URL ? '✅' : '❌');
    console.log('🔑 KEY:', SUPABASE_SECRET_KEY ? '✅' : '❌');
    const supabase = createClient(SUPABASE_URL, SUPABASE_SECRET_KEY);
    // ============================================
    // فراخوانی RPC
    // ============================================
    let rpcResult;
    let rpcError;
    if (path_url) {
      const { data, error } = await supabase.rpc('get_profile_by_path', {
        p_path_url: path_url
      });
      rpcResult = data;
      rpcError = error;
    } else {
      const { data, error } = await supabase.rpc('get_profile_by_domain', {
        p_domain_url: domain_url
      });
      rpcResult = data;
      rpcError = error;
    }
    console.log('📦 rpcResult:', JSON.stringify(rpcResult)?.substring(0, 200));
    console.log('❌ rpcError:', rpcError);
    if (rpcError || !rpcResult) {
      return new Response(JSON.stringify({
        success: false,
        message: 'پروفایلی با این مشخصات یافت نشد',
        error: rpcError?.message
      }), {
        status: 404,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    const profile = rpcResult.profile;
    const bankCards = rpcResult.bank_cards || [];
    const allLinks = rpcResult.links || [];
    const banners = rpcResult.banners || [];
    const certificates = rpcResult.certificates || []; // 🆕
    // دسته‌بندی لینک‌ها
    const social = [];
    const audio = [];
    const video = [];
    const messenger = [];
    const custom = [];
    const address = [];
    for (const link of allLinks){
      switch(link.type){
        case 'social':
          social.push(link);
          break;
        case 'audio':
          audio.push(link);
          break;
        case 'video':
          video.push(link);
          break;
        case 'messenger':
          messenger.push(link);
          break;
        case 'custom':
          custom.push(link);
          break;
        case 'address':
          address.push(link);
          break;
      }
    }
    // ساختار نهایی
    const result = {
      ...profile
    };
    delete result.pass;
    result.bank_cards = bankCards;
    result.custom = custom;
    result.address = address;
    result.links = {
      social,
      audio,
      video,
      messenger
    };
    // فقط اگه بنر داشتیم اضافه کن
    if (Array.isArray(banners) && banners.length > 0) {
      result.banners = banners;
    }
    // 🆕 فقط اگه مجوز داشتیم اضافه کن
    if (Array.isArray(certificates) && certificates.length > 0) {
      result.certificates = certificates;
    }
    if (typeof result.page_type === 'string') {
      result.page_type = result.page_type.split(',').map((item)=>item.trim()).filter(Boolean);
    }
    if (typeof result.fonts === 'string') {
      result.fonts = result.fonts.split(',').map((item)=>item.trim()).filter(Boolean);
    }
    return new Response(JSON.stringify({
      success: true,
      message: 'پروفایل پیدا شد',
      searchMethod: domain_url ? 'cache by domain: ' + domain_url : 'cache by path: ' + path_url,
      profile: result
    }), {
      status: 200,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json'
      }
    });
  } catch (err) {
    console.error('❌ Error:', err);
    return new Response(JSON.stringify({
      success: false,
      message: err.message || 'خطای داخلی سرور',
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
