-- =====================================================================
-- عزامة - إصلاحات الأمان: المرحلة 2 (أ) - دوال جديدة فقط
-- =====================================================================
-- آمنة للتشغيل في أي وقت: تضيف دوال جديدة ولا تغيّر أي جدول أو قاعدة
-- قائمة. شغّلها في Supabase (مشروع Da3wa) > SQL Editor قبل نشر نسخة
-- الويب الجديدة، لأن التطبيق الجديد يستخدمها.
--
-- ليش؟ حالياً أي أحد عنده المفتاح العام يقدر يقرأ جدول الدعوات كامل
-- (ومنها رمز الحارس السري لكل دعوة) وجدول الضيوف كامل (أسماء الضيوف
-- وتذاكرهم). هذي الدوال تعطي التطبيق والصفحات بالضبط اللي تحتاجه
-- وبس، عشان نقدر بالمرحلة (ب) نقفل القراءة المفتوحة.
-- =====================================================================

begin;

-- 1) فتح دعوة منشورة برابطها (شاشة عرض الدعوة بالتطبيق)
--    ترجع المعرّف ومحتوى الدعوة فقط، بدون رمز الحارس أو بيانات المالك.
create or replace function public.get_public_invitation(p_slug text)
returns table(id uuid, slug text, draft_json jsonb)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.slug, i.draft_json
  from public.invitations i
  where i.slug = p_slug
  limit 1;
$$;

-- 2) هل الرابط (slug) مستخدم؟ (عند توليد رابط دعوة جديدة)
create or replace function public.is_slug_taken(p_slug text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.invitations where slug = p_slug);
$$;

-- 3) هل باقة الدعوة صاحبة رمز الحارس تسمح ببوابة الحارس؟
--    ترجع true/false فقط، رمز خطأ = false.
create or replace function public.guard_gate_allowed(p_guard_code text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((
    select pl.allow_guard_gate
    from public.invitations i
    join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
    where i.guard_access_code = p_guard_code
    limit 1
  ), false);
$$;

-- 4) تذكرة ضيف واحد برمزها (صفحة الباركود للضيف)
--    ترجع الاسم والعدد فقط للتذكرة اللي رمزها معروف.
create or replace function public.guest_get_ticket(p_token text)
returns table(guest_name text, allowed_count int, remaining_count int)
language sql stable security definer
set search_path = public
as $$
  select g.guest_name, g.allowed_count, g.remaining_count
  from public.invitation_guests g
  where g.checkin_token = p_token
  limit 1;
$$;

-- 5) إرسال أو تعديل رد تأكيد الحضور
--    - الضيف يرسل برابط الدعوة (p_slug) أو بمعرّفها (p_invitation_id).
--    - أول رد: يُضاف صف جديد (ويمر على حد الباقة كالعادة).
--    - تعديل: نفس معرّف الرد المحفوظ عند الضيف (p_response_id) لنفس
--      الدعوة يُحدَّث بدل ما يضيف صف ثاني. هذا يصلح خطأ "تعديل الرد ما
--      ينحفظ" اللي كان يفشل بصمت.
create or replace function public.submit_rsvp(
  p_slug text default null,
  p_invitation_id uuid default null,
  p_response_id uuid default null,
  p_attending boolean default true,
  p_guest_count int default null,
  p_guest_name text default null,
  p_guest_phone text default null
)
returns uuid
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_invitation_id uuid;
  v_name text := btrim(coalesce(p_guest_name, ''));
  v_phone text := btrim(coalesce(p_guest_phone, ''));
  v_id uuid;
begin
  if p_invitation_id is not null then
    select id into v_invitation_id from public.invitations where id = p_invitation_id;
  elsif p_slug is not null then
    select id into v_invitation_id from public.invitations where slug = p_slug;
  end if;
  if v_invitation_id is null then
    raise exception 'invitation_not_found';
  end if;

  if char_length(v_name) < 2 or char_length(v_name) > 120 then
    raise exception 'invalid_name';
  end if;
  if char_length(v_phone) > 20 then
    raise exception 'invalid_phone';
  end if;
  if p_guest_count is not null and (p_guest_count < 0 or p_guest_count > 100) then
    raise exception 'invalid_guest_count';
  end if;

  if p_response_id is not null then
    update public.rsvp_responses
    set attending = coalesce(p_attending, true),
        guest_count = p_guest_count,
        guest_name = v_name,
        guest_phone = nullif(v_phone, '')
    where id = p_response_id
      and invitation_id = v_invitation_id
    returning id into v_id;
    if v_id is not null then
      return v_id;
    end if;
  end if;

  -- رد جديد. لو المعرّف المرسل مستخدم لدعوة ثانية، نولّد معرّف جديد.
  v_id := p_response_id;
  if v_id is null or exists (select 1 from public.rsvp_responses where id = v_id) then
    v_id := gen_random_uuid();
  end if;

  insert into public.rsvp_responses(id, invitation_id, attending, guest_count, guest_name, guest_phone)
  values (v_id, v_invitation_id, coalesce(p_attending, true), p_guest_count, v_name, nullif(v_phone, ''));

  return v_id;
end;
$$;

-- صلاحيات التشغيل: للزوار وللمسجلين فقط
revoke all on function public.get_public_invitation(text) from public;
revoke all on function public.is_slug_taken(text) from public;
revoke all on function public.guard_gate_allowed(text) from public;
revoke all on function public.guest_get_ticket(text) from public;
revoke all on function public.submit_rsvp(text, uuid, uuid, boolean, int, text, text) from public;

grant execute on function public.get_public_invitation(text) to anon, authenticated;
grant execute on function public.is_slug_taken(text) to anon, authenticated;
grant execute on function public.guard_gate_allowed(text) to anon, authenticated;
grant execute on function public.guest_get_ticket(text) to anon, authenticated;
grant execute on function public.submit_rsvp(text, uuid, uuid, boolean, int, text, text) to anon, authenticated;

commit;

-- تحقق سريع (قراءة فقط): لازم يطلع 5
-- select count(*) from pg_proc where proname in
--   ('get_public_invitation','is_slug_taken','guard_gate_allowed','guest_get_ticket','submit_rsvp');

-- تراجع (لو احتجت):
-- drop function if exists public.get_public_invitation(text);
-- drop function if exists public.is_slug_taken(text);
-- drop function if exists public.guard_gate_allowed(text);
-- drop function if exists public.guest_get_ticket(text);
-- drop function if exists public.submit_rsvp(text, uuid, uuid, boolean, int, text, text);
