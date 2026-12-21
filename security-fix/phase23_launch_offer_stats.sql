-- =====================================================================
-- عزامة - المرحلة 23: عرض الإطلاق + تحكم الأدمن بالأسعار + عدّاد الدعوات
-- =====================================================================
-- الملف هذا:
--   1) يضيف لجدول plan_limits أعمدة عرض السعر:
--        offer_active        : العرض شغّال ولا لا
--        offer_price_yer     : سعر العرض بالريال اليمني القديم
--        offer_price_saudi   : سعر العرض بالريال السعودي
--      ويحدّث البسيطة: السعر الرسمي 5,000 يمني (40 سعودي)، وعليها عرض
--      الإطلاق 3,500 يمني (25 سعودي) شغّال.
--   2) دالة admin_set_plan_price للأدمن بس: يعدّل السعر الرسمي وسعر العرض
--      ويشغّل العرض أو يوقفه. الموقع والتطبيق يقرون الأسعار من الجدول.
--   3) حد معرض الصور 4 صور بكل الباقات.
--   4) دالة admin_invitation_stats للأدمن بس: عدد الدعوات كلها، والمدفوعة،
--      واللي بانتظار الدفع، وحسب الباقة، واللي انضافت اليوم وآخر 7 أيام.
--
-- ما يحذف أي بيانات. آمن لو انشغّل أكثر من مرة.
-- يحتاج إن ملفات المراحل 12 و13 و22 انشغّلت قبله.
-- شغّله مرة وحدة في Supabase > SQL Editor، وبعدها انشر الموقع.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.azz_is_admin()') is null then
    raise exception 'شغّل phase6_pages_payments_sounds.sql قبل هذا الملف';
  end if;
  if to_regprocedure('public.azz_awaiting_payment(public.invitations)') is null then
    raise exception 'شغّل phase12_open_switch.sql قبل هذا الملف';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'plan_limits' and column_name = 'price_saudi'
  ) then
    raise exception 'شغّل phase22_admin_plan_social_prices.sql قبل هذا الملف';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 1) عرض السعر
-- ---------------------------------------------------------------------
alter table public.plan_limits add column if not exists offer_active boolean not null default false;
alter table public.plan_limits add column if not exists offer_price_yer int;
alter table public.plan_limits add column if not exists offer_price_saudi int;

comment on column public.plan_limits.offer_active is 'عرض السعر شغّال (يطلع السعر الرسمي مشطوب وجنبه سعر العرض)';
comment on column public.plan_limits.offer_price_yer is 'سعر العرض بالريال اليمني القديم';
comment on column public.plan_limits.offer_price_saudi is 'سعر العرض بالريال السعودي';

-- البسيطة: الرسمي 5,000 / 40، وعرض الإطلاق 3,500 / 25.
-- ما نرجّع العرض شغّال لو الأدمن طفاه بعد ما انشغّل الملف أول مرة:
-- نحط قيم العرض بس لو ما فيه سعر عرض محفوظ.
update public.plan_limits
   set price_sar = 5000,
       price_saudi = 40
 where tier = 'standard' and price_sar = 3000; -- بس لو لسه على السعر القديم

update public.plan_limits
   set offer_active = true,
       offer_price_yer = 3500,
       offer_price_saudi = 25
 where tier = 'standard' and offer_price_yer is null;

-- ---------------------------------------------------------------------
-- 2) الأدمن يعدّل الأسعار والعرض
-- ---------------------------------------------------------------------
create or replace function public.admin_set_plan_price(
  p_tier text,
  p_price_yer int,
  p_price_saudi int,
  p_offer_active boolean,
  p_offer_price_yer int,
  p_offer_price_saudi int
)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح' using errcode = '42501';
  end if;
  if p_price_yer is null or p_price_yer < 1 or p_price_saudi is null or p_price_saudi < 1 then
    raise exception 'السعر الرسمي لازم أكبر من صفر بالعملتين';
  end if;
  if coalesce(p_offer_active, false) then
    if p_offer_price_yer is null or p_offer_price_yer < 1 or p_offer_price_saudi is null or p_offer_price_saudi < 1 then
      raise exception 'سعر العرض لازم أكبر من صفر بالعملتين';
    end if;
    if p_offer_price_yer >= p_price_yer then
      raise exception 'سعر العرض لازم أقل من السعر الرسمي';
    end if;
  end if;

  update public.plan_limits
     set price_sar = p_price_yer,
         price_saudi = p_price_saudi,
         offer_active = coalesce(p_offer_active, false),
         offer_price_yer = coalesce(p_offer_price_yer, offer_price_yer),
         offer_price_saudi = coalesce(p_offer_price_saudi, offer_price_saudi)
   where tier = p_tier;

  if not found then
    raise exception 'الباقة غير موجودة';
  end if;
end;
$$;

revoke all on function public.admin_set_plan_price(text, int, int, boolean, int, int) from public, anon;
grant execute on function public.admin_set_plan_price(text, int, int, boolean, int, int) to authenticated;

-- ---------------------------------------------------------------------
-- 3) معرض الصور: 4 صور بكل الباقات
-- ---------------------------------------------------------------------
update public.plan_limits
   set max_gallery_images = 4
 where tier in ('standard', 'plus', 'professional')
   and max_gallery_images is distinct from 4;

-- ---------------------------------------------------------------------
-- 4) عدّاد الدعوات للأدمن
-- ---------------------------------------------------------------------
create or replace function public.admin_invitation_stats()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  v jsonb;
  v_day timestamptz := date_trunc('day', now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh';
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح' using errcode = '42501';
  end if;

  with inv as (
    select coalesce(i.plan_tier, 'free') as tier,
           public.azz_awaiting_payment(i) as awaiting,
           nullif(to_jsonb(i) ->> 'created_at', '')::timestamptz as created
    from public.invitations i
  )
  select jsonb_build_object(
    'total', (select count(*) from inv),
    'paid', (select count(*) from inv where tier <> 'free'),
    'awaiting', (select count(*) from inv where awaiting),
    'today', (select count(*) from inv where created >= v_day),
    'last7', (select count(*) from inv where created >= v_day - interval '6 days'),
    'by_plan', coalesce((select jsonb_object_agg(tier, n) from (select tier, count(*) as n from inv group by tier) t), '{}'::jsonb)
  ) into v;

  return v;
end;
$$;

revoke all on function public.admin_invitation_stats() from public, anon;
grant execute on function public.admin_invitation_stats() to authenticated;

commit;

-- للتأكد بعد التشغيل:
-- select tier, price_sar as yemeni_old, price_saudi, offer_active, offer_price_yer, offer_price_saudi, max_gallery_images
-- from public.plan_limits order by price_sar;
--
-- لإيقاف عرض الإطلاق بدون التطبيق (نفس زر الأدمن):
-- update public.plan_limits set offer_active = false where tier = 'standard';
