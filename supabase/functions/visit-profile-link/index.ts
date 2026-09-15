// functions/visit-profile-link/index.ts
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
    const body = await req.json();
    const id = body?.id;
    if (!id) {
      return new Response(JSON.stringify({
        success: false,
        message: 'ارسال id لینک الزامی است.'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // خواندن Secrets پیش‌فرض Supabase (خودکار در دسترس)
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
    // ================================================
    // فراخوانی RPC Function (بدون RLS)
    // ================================================
    const { data: newVisit, error } = await supabase.rpc('increment_link_visit', {
      link_id: id
    });
    console.log('📦 newVisit:', newVisit);
    console.log('❌ error:', error);
    if (error) {
      return new Response(JSON.stringify({
        success: false,
        message: 'لینک پروفایلی با این شناسه پیدا نشد.',
        error: error.message
      }), {
        status: 404,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    return new Response(JSON.stringify({
      success: true,
      message: 'بازدید لینک با موفقیت ثبت شد.',
      id: id,
      visit: newVisit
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
      message: 'خطای داخلی سرور',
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
