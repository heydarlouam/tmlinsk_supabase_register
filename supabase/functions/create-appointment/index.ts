// functions/create-appointment/index.ts
// ================================================
// CORS Headers
// ================================================
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS'
};
// ================================================
// ایمپورت Supabase
// ================================================
import { createClient } from "jsr:@supabase/supabase-js@2";
// ================================================
// هندلر اصلی
// ================================================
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
    const data = await req.json();
    // ============================================
    // 1. اعتبارسنجی داده‌ها
    // ============================================
    if (!data.profiles_id) {
      return new Response(JSON.stringify({
        success: false,
        message: 'شناسه پروفایل الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    if (!data.user_fullname || data.user_fullname.length < 3) {
      return new Response(JSON.stringify({
        success: false,
        message: 'نام و نام خانوادگی باید حداقل ۳ حرف باشد'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    if (!data.user_phone) {
      return new Response(JSON.stringify({
        success: false,
        message: 'شماره تلفن الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    data.user_phone = data.user_phone.replace(/[^0-9]/g, '');
    if (data.user_phone.length !== 11 || !data.user_phone.startsWith('09')) {
      return new Response(JSON.stringify({
        success: false,
        message: 'شماره تلفن باید ۱۱ رقم باشد و با ۰۹ شروع شود'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    if (!data.appointment_date_only) {
      return new Response(JSON.stringify({
        success: false,
        message: 'تاریخ رزرو الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    if (!data.appointment_time_start) {
      return new Response(JSON.stringify({
        success: false,
        message: 'ساعت شروع الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    if (!data.appointment_time_end) {
      return new Response(JSON.stringify({
        success: false,
        message: 'ساعت پایان الزامی است'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // ============================================
    // 2. بررسی زمان شروع و پایان
    // ============================================
    function timeToMinutes(time) {
      const parts = time.split(':');
      return parseInt(parts[0]) * 60 + parseInt(parts[1]);
    }
    const startMin = timeToMinutes(data.appointment_time_start);
    const endMin = timeToMinutes(data.appointment_time_end);
    if (startMin >= endMin) {
      return new Response(JSON.stringify({
        success: false,
        message: 'ساعت شروع باید قبل از ساعت پایان باشد'
      }), {
        status: 400,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    const durationMinutes = endMin - startMin;
    // ============================================
    // 3. اتصال به Supabase
    // ============================================
    const SUPABASE_URL = Deno.env.get('SUPABASE_URL');
    const secretKeysJson = Deno.env.get('SUPABASE_SECRET_KEYS');
    let SUPABASE_SECRET_KEY;
    try {
      const secretKeys = JSON.parse(secretKeysJson);
      SUPABASE_SECRET_KEY = secretKeys.default || Object.values(secretKeys)[0];
    } catch  {
      SUPABASE_SECRET_KEY = secretKeysJson;
    }
    const supabase = createClient(SUPABASE_URL, SUPABASE_SECRET_KEY);
    // ============================================
    // 4. ثبت رکورد با RPC (بدون RLS)
    // ============================================
    const { data: newAppointment, error } = await supabase.rpc('insert_appointment', {
      p_profiles_id: data.profiles_id,
      p_user_fullname: data.user_fullname,
      p_user_phone: data.user_phone,
      p_appointment_date_only: data.appointment_date_only,
      p_appointment_time_start: data.appointment_time_start,
      p_appointment_time_end: data.appointment_time_end,
      p_service_duration: durationMinutes,
      p_status: 'registered'
    });
    if (error) {
      console.error('❌ RPC error:', error);
      return new Response(JSON.stringify({
        success: false,
        message: 'خطا در ثبت رزرو',
        error: error.message
      }), {
        status: 500,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json'
        }
      });
    }
    // ============================================
    // 5. پاسخ به کلاینت
    // ============================================
    return new Response(JSON.stringify({
      success: true,
      message: 'رزرو با موفقیت ثبت شد',
      data: newAppointment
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
