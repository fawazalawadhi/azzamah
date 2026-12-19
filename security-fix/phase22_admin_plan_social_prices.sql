-- =====================================================================
-- عزامة - المرحلة 22: الأسعار بالعملتين + روابط السوشيل ميديا + تخصيص
-- الأدمن لباقة دعوة وحدة
-- =====================================================================
-- الملف هذا:
--   1) يضيف عمود price_saudi لجدول plan_limits (25 / 60 / 110 ريال سعودي)
--      جنب price_sar اللي هو فعلياً بالريال اليمني القديم (3000/8000/15000).
--   2) جدول site_social_links لروابط السوشيل ميديا: القراءة للكل،
--      والإضافة والتعديل والحذف للأدمن بس. ودالة public_social_links
--      اللي يقراها الموقع والتطبيق.
--   3) عمودين جديدين بالدعوة يحددهم الأدمن بس:
--        max_qr_tickets_override : عدد تذاكر الباركود/الضيوف لهذي الدعوة
--                                  بدل حد الباقة (فاضي = حسب الباقة)،
--                                  ولو أكبر من صفر تنفتح التذاكر والحارس.
--        hide_watermark          : يشيل "صنع بواسطة عزّامة" من هذي الدعوة.
--      تريغر يمنع أي حساب غير الأدمن يغيّرهم، ودالة
--      admin_set_invitation_overrides للأدمن.
--   4) يحدّث دوال قائمة الضيوف والتذاكر والحارس عشان تقرا التخصيص.
--
-- ما يحذف أي بيانات. آمن لو انشغّل أكثر من مرة.
-- يحتاج إن ملفات المراحل 13 و19 و20 انشغّلت قبله.
-- شغّله مرة وحدة في Supabase > SQL Editor، وبعدها انشر الموقع.
-- =====================================================================

begin;

-- 0) تأكد إن المراحل اللي قبله موجودة
do $$
begin
  if to_regprocedure('public.azz_guard_resolve(text)') is null then
    raise exception 'شغّل phase20_client_gate.sql قبل هذا الملف';
  end if;
  if to_regprocedure('public.azz_owner_guest_access(text, text)') is null then
    raise exception 'شغّل phase19_client_guest_list.sql قبل هذا الملف';
  end if;
  if to_regprocedure('public.azz_is_admin()') is null then
    raise exception 'شغّل phase6_pages_payments_sounds.sql قبل هذا الملف';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 1) السعر بالريال السعودي
-- ---------------------------------------------------------------------
alter table public.plan_limits add column if not exists price_saudi int;

update public.plan_limits set price_saudi = 25  where tier = 'standard'     and price_saudi is distinct from 25;
update public.plan_limits set price_saudi = 60  where tier = 'plus'         and price_saudi is distinct from 60;
update public.plan_limits set price_saudi = 110 where tier = 'professional' and price_saudi is distinct from 110;

comment on column public.plan_limits.price_sar is 'السعر بالريال اليمني القديم (الاسم قديم)';
comment on column public.plan_limits.price_saudi is 'السعر بالريال السعودي';

-- ---------------------------------------------------------------------
-- 2) روابط السوشيل ميديا
-- ---------------------------------------------------------------------
create table if not exists public.site_social_links (
  id uuid primary key default gen_random_uuid(),
  platform text not null default 'other',
  label text,
  url text not null,
  sort_order int not null default 0,
  visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.site_social_links drop constraint if exists site_social_links_platform_check;
alter table public.site_social_links add constraint site_social_links_platform_check
  check (platform in ('instagram','tiktok','snapchat','x','facebook','youtube','whatsapp','telegram','linkedin','other'));

-- https بس، وبدون مسافات
alter table public.site_social_links drop constraint if exists site_social_links_url_check;
alter table public.site_social_links add constraint site_social_links_url_check
  check (url ~ '^https://[^[:space:]]+$' and char_length(url) <= 500);

alter table public.site_social_links drop constraint if exists site_social_links_label_check;
alter table public.site_social_links add constraint site_social_links_label_check
  check (label is null or char_length(label) <= 40);

create or replace function public.azz_touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_site_social_links_touch on public.site_social_links;
create trigger trg_site_social_links_touch
  before update on public.site_social_links
  for each row execute procedure public.azz_touch_updated_at();

alter table public.site_social_links enable row level security;

drop policy if exists "social links: read" on public.site_social_links;
create policy "social links: read" on public.site_social_links
  for select to anon, authenticated
  using (visible or public.azz_is_admin());

drop policy if exists "social links: admin insert" on public.site_social_links;
create policy "social links: admin insert" on public.site_social_links
  for insert to authenticated
  with check (public.azz_is_admin());

drop policy if exists "social links: admin update" on public.site_social_links;
create policy "social links: admin update" on public.site_social_links
  for update to authenticated
  using (public.azz_is_admin())
  with check (public.azz_is_admin());

drop policy if exists "social links: admin delete" on public.site_social_links;
create policy "social links: admin delete" on public.site_social_links
  for delete to authenticated
  using (public.azz_is_admin());

revoke all on public.site_social_links from anon;
grant select on public.site_social_links to anon;
grant select, insert, update, delete on public.site_social_links to authenticated;

-- اللي يقراه الموقع والتطبيق: الظاهر بس، بالترتيب
create or replace function public.public_social_links()
returns table(platform text, label text, url text)
language sql stable security definer
set search_path = public
as $$
  select s.platform, nullif(btrim(s.label), ''), s.url
  from public.site_social_links s
  where s.visible
  order by s.sort_order, s.created_at;
$$;

revoke all on function public.public_social_links() from public;
grant execute on function public.public_social_links() to anon, authenticated;

-- ---------------------------------------------------------------------
-- 3) تخصيص الأدمن لدعوة وحدة
-- ---------------------------------------------------------------------
alter table public.invitations add column if not exists max_qr_tickets_override int;
alter table public.invitations add column if not exists hide_watermark boolean;

alter table public.invitations drop constraint if exists invitations_qr_override_range;
alter table public.invitations add constraint invitations_qr_override_range
  check (max_qr_tickets_override is null or max_qr_tickets_override between 1 and 5000);

comment on column public.invitations.max_qr_tickets_override is 'الأدمن بس: عدد تذاكر/ضيوف هذي الدعوة بدل حد الباقة (فاضي = حسب الباقة)';
comment on column public.invitations.hide_watermark is 'الأدمن بس: إخفاء صنع بواسطة عزّامة من هذي الدعوة';

-- غير الأدمن ما يقدر يحطهم أو يغيّرهم (من التطبيق أو الموقع).
-- SQL Editor و service_role ما عليهم هالقيد.
create or replace function public.azz_protect_invitation_overrides()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(auth.role(), '') not in ('anon', 'authenticated') or public.azz_is_admin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.max_qr_tickets_override := null;
    new.hide_watermark := null;
    return new;
  end if;

  if new.max_qr_tickets_override is distinct from old.max_qr_tickets_override then
    raise exception 'تعديل max_qr_tickets_override غير مسموح' using errcode = '42501';
  end if;
  if new.hide_watermark is distinct from old.hide_watermark then
    raise exception 'تعديل hide_watermark غير مسموح' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_f_protect_invitation_overrides on public.invitations;
create trigger trg_f_protect_invitation_overrides
  before insert or update on public.invitations
  for each row execute procedure public.azz_protect_invitation_overrides();

-- الأدمن يحدد التخصيص. p_max_qr_tickets فاضي = حسب الباقة.
create or replace function public.admin_set_invitation_overrides(
  p_invitation_id uuid,
  p_max_qr_tickets int,
  p_hide_watermark boolean
)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح' using errcode = '42501';
  end if;
  if p_max_qr_tickets is not null and (p_max_qr_tickets < 1 or p_max_qr_tickets > 5000) then
    raise exception 'عدد التذاكر لازم من 1 إلى 5000';
  end if;

  update public.invitations
     set max_qr_tickets_override = p_max_qr_tickets,
         hide_watermark = case when coalesce(p_hide_watermark, false) then true else null end
   where id = p_invitation_id;

  if not found then
    raise exception 'الدعوة غير موجودة';
  end if;
end;
$$;

revoke all on function public.admin_set_invitation_overrides(uuid, int, boolean) from public, anon;
grant execute on function public.admin_set_invitation_overrides(uuid, int, boolean) to authenticated;

-- ---------------------------------------------------------------------
-- 4) دوال الضيوف والتذاكر والحارس تقرا التخصيص
--    (نفس تعريفات المراحل 13 و19 و20، والفرق الوحيد سطر التخصيص)
-- ---------------------------------------------------------------------

-- حد قائمة الضيوف: التخصيص، وإلا max_guests، وإلا عدد التذاكر
create or replace function public.enforce_guest_plan_limit()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_plan_tier text;
  v_override int;
  v_max int;
  v_current_count int;
begin
  select plan_tier, max_qr_tickets_override into v_plan_tier, v_override
  from public.invitations where id = new.invitation_id;

  select coalesce(v_override, pl.max_guests, pl.max_qr_tickets) into v_max
  from public.plan_limits pl where pl.tier = coalesce(v_plan_tier, 'free');

  if v_max is null then
    v_max := v_override; -- باقة بدون صف: التخصيص لو موجود
  end if;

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

-- هل تذكرة هذا الضيف شغالة؟
create or replace function public.azz_ticket_active(p_guest_id uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((
    select g.legacy_ticket or coalesce(i.max_qr_tickets_override, pl.max_qr_tickets, 1) > 0
    from public.invitation_guests g
    join public.invitations i on i.id = g.invitation_id
    left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
    where g.id = p_guest_id
  ), false);
$$;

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
    and (g.legacy_ticket or coalesce(i.max_qr_tickets_override, pl.max_qr_tickets, 1) > 0)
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
    and (g.legacy_ticket or coalesce(i.max_qr_tickets_override, pl.max_qr_tickets, 1) > 0)
  limit 1;
$$;

-- بوابة الحارس: الباقة تسمح، أو الأدمن أعطى الدعوة تذاكر، أو عندها تذاكر قديمة.
-- (الرمز يمر على azz_guard_resolve مثل ما سوّت المرحلة 20)
create or replace function public.guard_gate_allowed(p_guard_code text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((
    select coalesce(pl.allow_guard_gate, false)
           or coalesce(i.max_qr_tickets_override, 0) > 0
           or exists (select 1 from public.invitation_guests g
                      where g.invitation_id = i.id and g.legacy_ticket)
    from public.invitations i
    left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
    where i.guard_access_code = public.azz_guard_resolve(p_guard_code)
    limit 1
  ), false);
$$;

-- قائمة الضيوف اللي يشوفها العميل من رابطه (المرحلة 19)
create or replace function public.owner_guests_view(p_token text, p_pin text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_acc jsonb;
  v_id uuid;
  v_tier text;
  v_cap int;
  v_tickets boolean;
  v_rows jsonb;
begin
  v_acc := public.azz_owner_guest_access(p_token, p_pin);
  if v_acc->>'status' <> 'ok' then
    return v_acc;
  end if;
  v_id := (v_acc->>'id')::uuid;

  select coalesce(i.plan_tier, 'free'),
         coalesce(i.max_qr_tickets_override, pl.max_guests, pl.max_qr_tickets),
         coalesce(i.max_qr_tickets_override, pl.max_qr_tickets, 1) > 0
    into v_tier, v_cap, v_tickets
  from public.invitations i
  left join public.plan_limits pl on pl.tier = coalesce(i.plan_tier, 'free')
  where i.id = v_id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', g.id,
           'name', g.guest_name,
           'allowed', g.allowed_count,
           'remaining', g.remaining_count,
           'checked_in', g.total_checked_in,
           'ticket', case when coalesce(v_tickets, true) or g.legacy_ticket then g.checkin_token end)
           order by g.created_at), '[]'::jsonb)
    into v_rows
  from public.invitation_guests g
  where g.invitation_id = v_id;

  return jsonb_build_object('status', 'ok', 'cap', v_cap, 'tickets', coalesce(v_tickets, true), 'guests', v_rows);
end;
$$;

revoke all on function public.azz_ticket_active(uuid) from public;
revoke all on function public.guest_ticket_page(text) from public;
revoke all on function public.guest_get_ticket(text) from public;
revoke all on function public.guard_gate_allowed(text) from public;
revoke all on function public.owner_guests_view(text, text) from public;
grant execute on function public.azz_ticket_active(uuid) to authenticated;
grant execute on function public.guest_ticket_page(text) to anon, authenticated;
grant execute on function public.guest_get_ticket(text) to anon, authenticated;
grant execute on function public.guard_gate_allowed(text) to anon, authenticated;
grant execute on function public.owner_guests_view(text, text) to anon, authenticated;

commit;

notify pgrst, 'reload schema';

-- =====================================================================
-- فحص (قراءة فقط، شغّلها بعد الملف لو تبي تشوف):
-- =====================================================================
-- الأسعار بالعملتين:
-- select tier, price_sar as yemeni_old, price_saudi from public.plan_limits order by price_sar;
--
-- الأعمدة الجديدة بالدعوات:
-- select column_name, data_type from information_schema.columns
--  where table_schema = 'public' and table_name = 'invitations'
--    and column_name in ('max_qr_tickets_override', 'hide_watermark');
--
-- روابط السوشيل (فاضية لحد ما تضيفها من لوحة الأدمن):
-- select * from public.public_social_links();
--
-- الدعوات اللي عليها تخصيص:
-- select reference_code, plan_tier, max_qr_tickets_override, hide_watermark
--   from public.invitations
--  where max_qr_tickets_override is not null or hide_watermark;
--
-- الدوال صارت تقرا التخصيص (لازم كلها true):
-- select proname, prosrc like '%max_qr_tickets_override%' as reads_override
--   from pg_proc where proname in ('enforce_guest_plan_limit','azz_ticket_active','guest_ticket_page',
--                                  'guest_get_ticket','guard_gate_allowed','owner_guests_view');
