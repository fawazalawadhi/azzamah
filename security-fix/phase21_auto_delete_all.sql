-- =====================================================================
-- عزامة - المرحلة 21: تشغيل الحذف التلقائي بعد 30 يوم، لكل بيانات الدعوة
-- =====================================================================
-- هذا الملف يجهّز الدوال بس، وما يحذف شي بنفسه. الحذف الفعلي يسويه
-- media-worker كل ساعة بعد ما تنشره و AUTO_DELETE = "on".
--
-- متى تنحذف الدعوة:
--   1) فيها تاريخ مناسبة: بعد يوم المناسبة بـ 30 يوم.
--   2) حجز ما انتدفع (بانتظار الدفع): بعد حفظه بـ 30 يوم (مثل phase12).
--   3) مدفوعة وما فيها تاريخ مناسبة: بعد حفظها أول مرة بـ 90 يوم.
--      (قبل هذا الملف كانت هذي ما تنحذف أبداً.)
--   الأيام محسوبة بتوقيت السعودية.
--
-- وش ينحذف لكل دعوة (من قاعدة البيانات، والـ Worker يحذف الملفات):
--   - صف الدعوة نفسه (فيه التصميم والأسماء والنصوص ورابط العميل ورموزه)
--   - ردود الحضور (أسماء الضيوف وجوالاتهم وملاحظاتهم)
--   - قائمة الضيوف والتذاكر (الباركود)
--   - رمز بوابة العميل (invitation_client_gate)
--   - سجل فتح الدعوة من الأدمن (invitation_open_log: الرقم المرجعي والباقة)
--   - الملفات (يحذفها الـ Worker): صفحة الدعوة HTML، والصور والفيديو والصوت
--     اللي تخص الدعوة بس، من R2 و Supabase، ويمسحها من كاش Cloudflare.
--
-- وش يبقى:
--   - سطر في invitation_deletion_log: رقم الدعوة وتاريخ المناسبة وعدد
--     الملفات ووقت الحذف بس، بدون أي اسم أو جوال أو نص.
--   - أي ملف تستخدمه دعوة ثانية أو قالب، والأصوات الجاهزة، والخطوط.
--   - حساب صاحب الدعوة نفسه (الحساب ما ينحذف مع دعواته).
--
-- الترتيب: بعد phase5 و phase6 و phase12 و phase20.
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1) يوم حذف الدعوة (null = ما تنحذف)
-- ---------------------------------------------------------------------
create or replace function public.azz_deletion_date(i public.invitations)
returns date
language sql stable
set search_path = public
as $$
  select case
    when public.invitation_event_date(i.draft_json) is not null
      then public.invitation_event_date(i.draft_json) + 30
    when i.published_at is null
      then null
    when public.azz_awaiting_payment(i)
      then (i.published_at at time zone 'Asia/Riyadh')::date + 30
    else (i.published_at at time zone 'Asia/Riyadh')::date + 90
  end;
$$;

-- ---------------------------------------------------------------------
-- 2) الدعوات اللي جا وقت حذفها (للـ Worker فقط)
-- ---------------------------------------------------------------------
create or replace function public.deletion_due(p_limit int default 10)
returns table(invitation_id uuid, slug text, event_date date, media text[])
language sql stable security definer
set search_path = public
as $$
  select i.id, i.slug, public.invitation_event_date(i.draft_json),
         public.invitation_private_media(i.id)
  from public.invitations i
  where public.azz_deletion_date(i) <= (now() at time zone 'Asia/Riyadh')::date
  order by public.azz_deletion_date(i)
  limit greatest(1, least(coalesce(p_limit, 10), 50));
$$;

-- ---------------------------------------------------------------------
-- 3) يحذف كل بيانات الدعوة من القاعدة، بعد ما الـ Worker يحذف ملفاتها.
--    يتأكد مرة ثانية إن وقتها جا، عشان ما تنحذف دعوة بالغلط.
-- ---------------------------------------------------------------------
create or replace function public.purge_invitation(p_invitation_id uuid, p_media_count int default 0)
returns boolean
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_inv public.invitations;
  v_due date;
begin
  select * into v_inv from public.invitations where id = p_invitation_id;
  if not found then
    return false;
  end if;

  v_due := public.azz_deletion_date(v_inv);
  if v_due is null or v_due > (now() at time zone 'Asia/Riyadh')::date then
    return false;
  end if;

  delete from public.rsvp_responses where invitation_id = p_invitation_id;
  delete from public.invitation_guests where invitation_id = p_invitation_id;
  if to_regclass('public.invitation_client_gate') is not null then
    execute 'delete from public.invitation_client_gate where invitation_id = $1' using p_invitation_id;
  end if;
  if to_regclass('public.invitation_open_log') is not null then
    execute 'delete from public.invitation_open_log where invitation_id = $1' using p_invitation_id;
  end if;
  delete from public.invitations where id = p_invitation_id;

  insert into public.invitation_deletion_log(invitation_id, event_date, media_count)
  values (p_invitation_id, public.invitation_event_date(v_inv.draft_json), coalesce(p_media_count, 0));
  return true;
end;
$$;

revoke all on function public.azz_deletion_date(public.invitations) from public, anon, authenticated;
revoke all on function public.deletion_due(int) from public, anon, authenticated;
revoke all on function public.purge_invitation(uuid, int) from public, anon, authenticated;
grant execute on function public.deletion_due(int) to service_role;
grant execute on function public.purge_invitation(uuid, int) to service_role;

commit;

-- =====================================================================
-- معاينة (قراءة فقط، ما تحذف شي)
-- =====================================================================
-- كم دعوة بتنحذف أول ما يشتغل الحذف، وكم في كل نوع:
-- select count(*) as due_now,
--        count(*) filter (where public.invitation_event_date(i.draft_json) is not null) as by_event_date,
--        count(*) filter (where public.invitation_event_date(i.draft_json) is null
--                           and public.azz_awaiting_payment(i)) as unpaid,
--        count(*) filter (where public.invitation_event_date(i.draft_json) is null
--                           and not public.azz_awaiting_payment(i)) as paid_no_date
-- from public.invitations i
-- where public.azz_deletion_date(i) <= (now() at time zone 'Asia/Riyadh')::date;
--
-- أول 50 دعوة بتنحذف:
-- select slug, event_date, cardinality(media) as files from public.deletion_due(50);

-- =====================================================================
-- التراجع: شغّل phase12_open_switch.sql مرة ثانية (يرجّع deletion_due و
-- purge_invitation كما كانت)، وبعدها:
-- drop function if exists public.azz_deletion_date(public.invitations);
-- =====================================================================
