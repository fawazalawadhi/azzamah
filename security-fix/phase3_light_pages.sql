-- =====================================================================
-- عزامة - دوال صفحتي تذكرة الضيف وبوابة الحارس الخفيفتين
-- =====================================================================
-- آمنة للتشغيل في أي وقت: دوال جديدة فقط، ما تغيّر أي جدول أو قاعدة.
-- شغّلها في Supabase (Da3wa) > SQL Editor قبل نشر الصفحتين الجديدتين
-- (azzamah.com/g/... و azzamah.com/guard).
-- =====================================================================

begin;

-- 1) بيانات تذكرة ضيف واحد مع اسم الدعوة وأصحابها وموعدها، للترحيب
--    بالضيف. ترجع بيانات هذي التذكرة فقط لمن عنده رمزها.
create or replace function public.guest_ticket_page(p_token text)
returns table(
  guest_name text,
  allowed_count int,
  remaining_count int,
  title text,
  host_line1 text,
  host_line2 text,
  couple_names text,
  event_date text,
  location_text text,
  location_map_url text
)
language sql stable security definer
set search_path = public
as $$
  select g.guest_name,
         g.allowed_count,
         g.remaining_count,
         nullif(btrim(i.draft_json->>'titleText'), ''),
         nullif(btrim(i.draft_json->>'hostFamilyLine1'), ''),
         nullif(btrim(i.draft_json->>'hostFamilyLine2'), ''),
         nullif(btrim(i.draft_json->>'closingNamesText'), ''),
         nullif(btrim(i.draft_json->>'eventDate'), ''),
         nullif(btrim(i.draft_json->>'locationText'), ''),
         nullif(btrim(i.draft_json->>'locationMapUrl'), '')
  from public.invitation_guests g
  join public.invitations i on i.id = g.invitation_id
  where g.checkin_token = p_token
  limit 1;
$$;

-- 2) هل باقة الدعوة تسمح ببوابة الحارس؟ (نفس الدالة في phase2a، مكررة هنا
--    عشان هذا الملف يشتغل لحاله. تشغيلها مرتين ما يضر)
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

-- 3) اسم الدعوة لرأس صفحة الحارس (فقط لمن عنده رمز الحارس الصحيح)
create or replace function public.guard_invitation_title(p_guard_code text)
returns text
language sql stable security definer
set search_path = public
as $$
  select coalesce(nullif(btrim(i.draft_json->>'titleText'), ''), 'دعوة')
  from public.invitations i
  where i.guard_access_code = p_guard_code
  limit 1;
$$;

revoke all on function public.guest_ticket_page(text) from public;
revoke all on function public.guard_gate_allowed(text) from public;
revoke all on function public.guard_invitation_title(text) from public;
grant execute on function public.guest_ticket_page(text) to anon, authenticated;
grant execute on function public.guard_gate_allowed(text) to anon, authenticated;
grant execute on function public.guard_invitation_title(text) to anon, authenticated;

commit;

-- تراجع:
-- drop function if exists public.guest_ticket_page(text);
-- drop function if exists public.guard_invitation_title(text);
-- (guard_gate_allowed تخليها، يستخدمها التطبيق بعد طلب 5)
