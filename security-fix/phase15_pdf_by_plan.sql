-- =====================================================================
-- عزّامة - المرحلة 15: زر PDF حسب الباقة
-- =====================================================================
-- اللي يسويه هذا الملف:
--   حماية بالسيرفر: لو انحفظت دعوة باقتها ما تسمح بالـ PDF
--   (plan_limits.allow_pdf = false، يعني المجانية والبسيطة)، يتطفّى زر PDF
--   داخل draft_json (showPdfButton = false) حتى لو التطبيق أرسله مفعّل
--   (تطبيق قديم أو معدّل). الدعوة اللي بانتظار الدفع تنحسب على الباقة
--   اللي طلبها صاحبها (requested_plan_tier)، ونزول الباقة يطفّيه بعد.
--
-- التطبيق نفسه يقفل الزر بالمحرر ويشيله من صفحة الضيف لو الباقة ما تسمح،
-- حتى قبل تشغيل هذا الملف.
--
-- شغّله مرة وحدة في Supabase > SQL Editor، بعد phase14. آمن لو انشغّل
-- مرتين.
-- =====================================================================

begin;

-- بدون security definer عمداً، عشان is_client_request() تعرف إن الطلب
-- جاي من التطبيق (نفس أسلوب phase14). الاسم يبدأ بـ trg_e عشان يشتغل بعد
-- تريغرات الباقة (trg_b الشريك، trg_c بانتظار الدفع) ويشوف الباقة النهائية.
create or replace function public.azz_pdf_by_plan()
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

  if new.draft_json is null then
    return new;
  end if;

  v_tier := coalesce(new.plan_tier, 'free');
  if (to_jsonb(new) ->> 'payment_status') = 'pending' then
    v_tier := coalesce(to_jsonb(new) ->> 'requested_plan_tier', v_tier);
  end if;

  select pl.allow_pdf into v_allow
  from public.plan_limits pl
  where pl.tier = v_tier;

  if coalesce(v_allow, false) then
    return new;
  end if;

  -- التطبيق يعتبر الزر مفعّل لو المفتاح مو موجود، فنكتبه false صراحة.
  if coalesce(new.draft_json ->> 'showPdfButton', 'true') <> 'false' then
    new.draft_json := jsonb_set(new.draft_json, '{showPdfButton}', 'false'::jsonb, true);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_e_pdf_by_plan on public.invitations;
create trigger trg_e_pdf_by_plan
  before insert or update on public.invitations
  for each row execute function public.azz_pdf_by_plan();

commit;

-- ---------------------------------------------------------------------
-- اختياري: دعوات حساب الأدمن القديمة انحفظت على المجانية، فصفحتها طالعة
-- بدون PDF وبدون أشكال الأقسام. هذا يرفعها لباقة البوابة (احذف -- من أول
-- السطرين وشغّلهم)، وبعدها افتح كل دعوة منها بالتطبيق واضغط نشر عشان
-- تنعاد صفحتها:
-- update public.invitations set plan_tier = 'professional'
--  where coalesce(plan_tier, 'free') = 'free' and owner_user_id in (select id from public.profiles where role = 'admin');
-- ---------------------------------------------------------------------
-- للتأكد بعد التشغيل:
-- select tier, allow_pdf from public.plan_limits order by tier;
-- للتراجع:
-- drop trigger if exists trg_e_pdf_by_plan on public.invitations;
-- drop function if exists public.azz_pdf_by_plan();
-- ---------------------------------------------------------------------
