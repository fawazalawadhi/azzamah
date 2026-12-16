-- =====================================================================
-- عزّامة - المرحلة 14: اختيار شكل أقسام الدعوة حسب الباقة
-- =====================================================================
-- اللي يسويه هذا الملف:
--   1) عمود جديد allow_section_styles بجدول الباقات:
--        البسيطة (standard): لا - الدعوة تطلع بشكل واحد ثابت.
--        الزفاف (plus) والبوابة (professional): نعم - يختار شكل كل قسم.
--   2) حماية بالسيرفر: لو انحفظت دعوة باقتها ما تسمح بالاختيار وفيها
--      أشكال مختارة (مثلاً من تطبيق قديم أو معدّل)، تنشال الأشكال من
--      draft_json فترجع للشكل الافتراضي. الدعوة اللي بانتظار الدفع تنحسب
--      على الباقة اللي طلبها صاحبها (requested_plan_tier).
--
-- التطبيق نفسه يقفل الاختيار على البسيطة ويرسم الصفحة بالشكل الافتراضي
-- حتى قبل تشغيل هذا الملف (يعتبر البسيطة مقفولة لو العمود مو موجود).
--
-- شغّله مرة وحدة في Supabase > SQL Editor، بعد phase13. آمن لو انشغّل
-- مرتين.
-- =====================================================================

begin;

-- 1) العمود وقيمه
alter table public.plan_limits
  add column if not exists allow_section_styles boolean not null default true;

update public.plan_limits set allow_section_styles = false where tier in ('free', 'standard');
update public.plan_limits set allow_section_styles = true where tier in ('plus', 'professional');

-- 2) التريغر: بدون security definer عمداً، عشان is_client_request()
--    تعرف إن الطلب جاي من التطبيق (نفس أسلوب phase9). الاسم يبدأ بـ trg_d
--    عشان يشتغل بعد تريغرات الباقة (trg_b الشريك، trg_c بانتظار الدفع)،
--    فيشوف الباقة النهائية للدعوة.
create or replace function public.azz_section_styles_by_plan()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_tier text;
  v_allow boolean;
begin
  if not public.is_client_request() or public.azz_is_admin() then
    return new; -- من SQL Editor أو الأدمن: بدون تدخل
  end if;

  if new.draft_json is null or not (new.draft_json ? 'sectionStyles') then
    return new;
  end if;

  v_tier := coalesce(new.plan_tier, 'free');
  if (to_jsonb(new) ->> 'payment_status') = 'pending' then
    v_tier := coalesce(to_jsonb(new) ->> 'requested_plan_tier', v_tier);
  end if;

  select pl.allow_section_styles into v_allow
  from public.plan_limits pl
  where pl.tier = v_tier;

  if coalesce(v_allow, false) then
    return new;
  end if;

  new.draft_json := new.draft_json - 'sectionStyles';
  return new;
end;
$$;

drop trigger if exists trg_d_section_styles on public.invitations;
create trigger trg_d_section_styles
  before insert or update on public.invitations
  for each row execute function public.azz_section_styles_by_plan();

commit;

-- ---------------------------------------------------------------------
-- للتأكد بعد التشغيل:
-- select tier, allow_section_styles from public.plan_limits order by tier;
-- ---------------------------------------------------------------------
