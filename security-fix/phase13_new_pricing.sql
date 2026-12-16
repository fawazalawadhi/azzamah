-- =====================================================================
-- عزّامة - المرحلة 13: التسعيرة الجديدة (البسيطة / الزفاف / البوابة)
-- =====================================================================
-- اللي يسويه هذا الملف:
--   1) يحدّث حدود الباقات الثلاث وأسعارها (بالريال اليمني، عمود price_sar
--      اسمه قديم بس القيمة يمني):
--        البسيطة (standard)      3,000  حتى 50 رد، القوالب العادية،
--                                        بدون فيديو ولا عرض صور ولا PDF
--                                        وخلفيات، بدون باركود ولا حارس.
--        الزفاف (plus)           8,000  حتى 300 رد، كل القوالب وكل المزايا،
--                                        بدون باركود ولا حارس.
--        البوابة (professional) 15,000  كل شي في الزفاف + 300 تذكرة باركود
--                                        والحارس.
--      العلامة «صنع بواسطة عزّامة» تبقى إجبارية بكل الباقات.
--   2) عمود جديد allow_video: الفيديو مقفول على البسيطة بس.
--   3) قائمة الضيوف صار حدها max_guests (50 / 300 / 300) بدل عدد تذاكر
--      الباركود، فتقدر تسوي قائمة ضيوف وتصدّرها بالبسيطة والزفاف.
--   4) صفحة تذكرة الضيف (azzamah.com/g/...) تشتغل بس لو باقة الدعوة فيها
--      باركود. التذاكر اللي انعملت قبل هذا الملف تبقى شغالة كما هي
--      (عمود legacy_ticket)، ونفس الشي بوابة الحارس للدعوات اللي عندها
--      تذاكر قديمة.
--
-- شغّله مرة وحدة في Supabase > SQL Editor، بعد phase10 و phase11 و phase12.
-- آمن لو انشغّل مرتين.
-- =====================================================================

begin;

-- 1) عمود الفيديو (افتراضياً مسموح، عشان أي صف ما نحدّثه يبقى على حاله)
alter table public.plan_limits
  add column if not exists allow_video boolean not null default true;

-- 2) علامة "تذكرة قديمة" على الضيوف الموجودين الحين بس. نضيف العمود
--    ونعبّيه مرة وحدة فقط (لو العمود موجود من تشغيل سابق ما نلمسه، عشان
--    الضيوف اللي انضافوا بعد أول تشغيل ما ينحسبون قديمين).
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'invitation_guests' and column_name = 'legacy_ticket'
  ) then
    alter table public.invitation_guests add column legacy_ticket boolean not null default false;
    update public.invitation_guests set legacy_ticket = true;
  end if;
end $$;

-- 3) حدود وأسعار الباقات الجديدة
insert into public.plan_limits (
  tier, max_guests, max_rsvp, max_qr_tickets, max_program_items, max_rules_lines,
  max_gallery_images, allow_slideshow, allow_watermark_removal, allow_pdf, allow_gifts,
  allow_music, allow_particles, allow_live_countdown, allow_guard_gate, allow_video, price_sar
) values
  ('standard',     50,  50,  0,   4,    5,    4,    false, false, false, true, true, true, true, false, false, 3000),
  ('plus',         300, 300, 0,   null, null, null, true,  false, true,  true, true, true, true, false, true,  8000),
  ('professional', 300, 300, 300, null, null, null, true,  false, true,  true, true, true, true, true,  true,  15000)
on conflict (tier) do update set
  max_guests = excluded.max_guests,
  max_rsvp = excluded.max_rsvp,
  max_qr_tickets = excluded.max_qr_tickets,
  max_program_items = excluded.max_program_items,
  max_rules_lines = excluded.max_rules_lines,
  max_gallery_images = excluded.max_gallery_images,
  allow_slideshow = excluded.allow_slideshow,
  allow_watermark_removal = excluded.allow_watermark_removal,
  allow_pdf = excluded.allow_pdf,
  allow_gifts = excluded.allow_gifts,
  allow_music = excluded.allow_music,
  allow_particles = excluded.allow_particles,
  allow_live_countdown = excluded.allow_live_countdown,
  allow_guard_gate = excluded.allow_guard_gate,
  allow_video = excluded.allow_video,
  price_sar = excluded.price_sar;

-- صف 'free' القديم يبقى (للدعوات المجانية القديمة)، بس العلامة إجبارية عليه أيضاً
update public.plan_limits set allow_watermark_removal = false where tier = 'free';

-- 4) حد قائمة الضيوف: max_guests، ولو فاضي نرجع لعدد التذاكر (السلوك القديم)
create or replace function public.enforce_guest_plan_limit()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_plan_tier text;
  v_max int;
  v_current_count int;
begin
  select plan_tier into v_plan_tier from public.invitations where id = new.invitation_id;

  select coalesce(pl.max_guests, pl.max_qr_tickets) into v_max
  from public.plan_limits pl where pl.tier = coalesce(v_plan_tier, 'free');

  if v_max is null then
    return new; -- null = بدون حد
  end if;

  select count(*) into v_current_count
  from public.invitation_guests
  where invitation_id = new.invitation_id;

  if v_current_count >= v_max then
    raise exception 'plan_limit_exceeded: وصلت قائمة الضيوف لحد باقتك';
  end if;

  -- الضيف الجديد ما يكون "تذكرة قديمة" أبداً، حتى لو أحد حاول يرسلها
  new.legacy_ticket := false;
  return new;
end;
$$;

drop trigger if exists trg_enforce_guest_plan_limit on public.invitation_guests;
create trigger trg_enforce_guest_plan_limit
  before insert on public.invitation_guests
  for each row execute procedure public.enforce_guest_plan_limit();

-- ما أحد يقدر يغيّر علامة التذكرة القديمة من التطبيق
create or replace function public.azz_keep_legacy_ticket()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.legacy_ticket := old.legacy_ticket;
  return new;
end;
$$;

drop trigger if exists trg_keep_legacy_ticket on public.invitation_guests;
create trigger trg_keep_legacy_ticket
  before update on public.invitation_guests
  for each row execute procedure public.azz_keep_legacy_ticket();

-- 5) هل تذكرة هذا الضيف شغالة؟ (باقة فيها باركود، أو تذكرة قديمة)
create or replace function public.azz_ticket_active(p_guest_id uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((
    select g.legacy_ticket or coalesce(pl.max_qr_tickets, 1) > 0
    from public.invitation_guests g
    join public.invitations i on i.id = g.invitation_id
    left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
    where g.id = p_guest_id
  ), false);
$$;

revoke all on function public.azz_ticket_active(uuid) from public;
grant execute on function public.azz_ticket_active(uuid) to authenticated;

-- 6) صفحة تذكرة الضيف: نفس مخرجات المرحلة 7 بالضبط، مع شرط التذكرة الشغالة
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
         case
           when nullif(btrim(i.draft_json->>'titleDesignFontFamily'), '') is not null
            and nullif(btrim(i.draft_json->>'titleDesignChar'), '') is not null
           then null
           else nullif(btrim(i.draft_json->>'titleText'), '')
         end,
         nullif(btrim(i.draft_json->>'hostFamilyLine1'), ''),
         nullif(btrim(i.draft_json->>'hostFamilyLine2'), ''),
         nullif(btrim(i.draft_json->>'closingNamesText'), ''),
         nullif(btrim(i.draft_json->>'eventDate'), ''),
         nullif(btrim(i.draft_json->>'locationText'), ''),
         nullif(btrim(i.draft_json->>'locationMapUrl'), '')
  from public.invitation_guests g
  join public.invitations i on i.id = g.invitation_id
  left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
  where g.checkin_token = p_token
    and (g.legacy_ticket or coalesce(pl.max_qr_tickets, 1) > 0)
  limit 1;
$$;

create or replace function public.guest_get_ticket(p_token text)
returns table(guest_name text, allowed_count int, remaining_count int)
language sql stable security definer
set search_path = public
as $$
  select g.guest_name, g.allowed_count, g.remaining_count
  from public.invitation_guests g
  join public.invitations i on i.id = g.invitation_id
  left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
  where g.checkin_token = p_token
    and (g.legacy_ticket or coalesce(pl.max_qr_tickets, 1) > 0)
  limit 1;
$$;

-- 7) بوابة الحارس: الباقة تسمح، أو الدعوة عندها تذاكر قديمة
create or replace function public.guard_gate_allowed(p_guard_code text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((
    select pl.allow_guard_gate
           or exists (select 1 from public.invitation_guests g
                      where g.invitation_id = i.id and g.legacy_ticket)
    from public.invitations i
    join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
    where i.guard_access_code = p_guard_code
    limit 1
  ), false);
$$;

revoke all on function public.guest_ticket_page(text) from public;
revoke all on function public.guest_get_ticket(text) from public;
revoke all on function public.guard_gate_allowed(text) from public;
grant execute on function public.guest_ticket_page(text) to anon, authenticated;
grant execute on function public.guest_get_ticket(text) to anon, authenticated;
grant execute on function public.guard_gate_allowed(text) to anon, authenticated;

commit;

notify pgrst, 'reload schema';

-- =====================================================================
-- فحص (قراءة فقط، شغّله بعد الملف لو تبي تشوف):
-- =====================================================================
-- select tier, price_sar, max_rsvp, max_guests, max_qr_tickets, allow_video,
--        allow_slideshow, allow_pdf, allow_guard_gate
-- from public.plan_limits order by price_sar;
--
-- دعوات البسيطة اللي فيها فيديو (الفيديو يختفي منها لو صاحبها عدّلها ونشر):
-- select count(*) from public.invitations
-- where plan_tier = 'standard' and nullif(draft_json->>'revealVideoPath', '') is not null;
--
-- دعوات الزفاف (بلس سابقاً) اللي عندها تذاكر قديمة (تبقى شغالة):
-- select count(distinct g.invitation_id) from public.invitation_guests g
-- join public.invitations i on i.id = g.invitation_id
-- where i.plan_tier = 'plus' and g.legacy_ticket;

-- =====================================================================
-- التراجع (لو احتجته): يرجّع الحدود والأسعار القديمة
-- =====================================================================
-- update public.plan_limits set max_guests = null, max_rsvp = 25, max_qr_tickets = 0,
--   allow_pdf = true, allow_video = true, price_sar = 3000 where tier = 'standard';
-- update public.plan_limits set max_guests = null, max_rsvp = 75, max_qr_tickets = 5,
--   allow_guard_gate = true, allow_video = true, price_sar = 7500 where tier = 'plus';
-- update public.plan_limits set max_guests = null, max_rsvp = 250, max_qr_tickets = 250,
--   allow_video = true, price_sar = 15000 where tier = 'professional';
-- (دوال التذكرة والحارس ترجع لنسختها بملف phase7_ticket_title.sql و phase3_light_pages.sql)
