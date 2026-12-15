-- =====================================================================
-- عزامة - رابط سري لصاحب الدعوة (للعميل اللي ما عنده حساب) + رمز من 4 أرقام
-- =====================================================================
-- الفكرة: كل دعوة يصير لها رابط خاص  azzamah.com/r/<رمز طويل>  ورمز من
-- 4 أرقام. صاحب الحساب (أنت) ترسلهم للعميل، والعميل يفتح الرابط ويكتب
-- الرمز ويشوف الردود أول بأول ويحمّلها كملف Excel.
--
-- الحماية:
--   - الرابط فيه رمز عشوائي طويل (40 حرف) ما ينخمّن.
--   - الرمز من 4 أرقام: بعد 5 محاولات غلط يتقفل الرابط 15 دقيقة.
--   - الأعمدة الجديدة ما يقدر يقراها الزائر (anon) أبداً، فقط عبر الدوال.
--
-- الترتيب: لازم يكون phase2b_lockdown.sql (طلب 5) متشغّل قبل هذا الملف،
-- وإلا يوقف ويطلع لك رسالة.
-- =====================================================================

begin;

do $$
begin
  if has_table_privilege('anon', 'public.invitations', 'select') then
    raise exception 'شغّل phase2b_lockdown.sql (طلب 5) أول، وبعدين هذا الملف';
  end if;
end
$$;

alter table public.invitations
  add column if not exists owner_view_token text unique,
  add column if not exists owner_view_pin text,
  add column if not exists owner_view_failed int not null default 0,
  add column if not exists owner_view_locked_until timestamptz;

-- 1) لصاحب الحساب داخل التطبيق: يجيب الرابط والرمز (وينشئهم أول مرة).
--    p_reset = true يغيّرهم الاثنين (لو الرابط وصل لأحد ما تبيه).
create or replace function public.owner_link_get(p_invitation_id uuid, p_reset boolean default false)
returns table(token text, pin text)
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  select owner_user_id into v_owner from public.invitations where id = p_invitation_id;
  if v_owner is null or (v_owner <> auth.uid() and not public.is_admin()) then
    raise exception 'not_owner';
  end if;

  update public.invitations set
    owner_view_token = case when p_reset or owner_view_token is null
      then replace(gen_random_uuid()::text, '-', '') || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)
      else owner_view_token end,
    owner_view_pin = case when p_reset or owner_view_pin is null
      then lpad(((('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))::bit(32)::bigint) % 10000)::text, 4, '0')
      else owner_view_pin end,
    owner_view_failed = case when p_reset then 0 else owner_view_failed end,
    owner_view_locked_until = case when p_reset then null else owner_view_locked_until end
  where id = p_invitation_id;

  return query
    select i.owner_view_token, i.owner_view_pin
    from public.invitations i where i.id = p_invitation_id;
end;
$$;

-- 2) للعميل في صفحة /r: يتحقق من الرابط والرمز ويرجع الردود.
--    يرجع status: ok | invalid | wrong_pin | locked
create or replace function public.owner_rsvp_view(p_token text, p_pin text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v public.invitations%rowtype;
  v_max int;
  v_total int;
  v_rows jsonb;
  v_sum jsonb;
begin
  if p_token is null or length(p_token) < 20 then
    return jsonb_build_object('status', 'invalid');
  end if;

  select * into v from public.invitations where owner_view_token = p_token for update;
  if not found then
    return jsonb_build_object('status', 'invalid');
  end if;

  if v.owner_view_locked_until is not null and v.owner_view_locked_until > now() then
    return jsonb_build_object('status', 'locked',
      'retry_after_seconds', ceil(extract(epoch from v.owner_view_locked_until - now()))::int);
  end if;

  if v.owner_view_pin is null or coalesce(p_pin, '') <> v.owner_view_pin then
    if v.owner_view_failed + 1 >= 5 then
      update public.invitations
        set owner_view_failed = 0, owner_view_locked_until = now() + interval '15 minutes'
        where id = v.id;
      return jsonb_build_object('status', 'locked', 'retry_after_seconds', 900);
    end if;
    update public.invitations set owner_view_failed = v.owner_view_failed + 1 where id = v.id;
    return jsonb_build_object('status', 'wrong_pin', 'attempts_left', 5 - (v.owner_view_failed + 1));
  end if;

  if v.owner_view_failed <> 0 or v.owner_view_locked_until is not null then
    update public.invitations set owner_view_failed = 0, owner_view_locked_until = null where id = v.id;
  end if;

  -- نفس حد الباقة اللي يطبقه التطبيق على صاحب الحساب
  select max_rsvp into v_max from public.plan_limits where tier = coalesce(v.plan_tier, 'free');
  select count(*) into v_total from public.rsvp_responses where invitation_id = v.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', r.guest_name, 'phone', r.guest_phone, 'attending', r.attending,
           'count', r.guest_count, 'note', r.note, 'at', r.created_at)
           order by r.created_at desc), '[]'::jsonb),
         jsonb_build_object(
           'attending_responses', count(*) filter (where r.attending),
           'attending_people', coalesce(sum(greatest(coalesce(r.guest_count, 1), 1)) filter (where r.attending), 0),
           'declined_responses', count(*) filter (where not r.attending))
    into v_rows, v_sum
  from (
    select * from public.rsvp_responses
    where invitation_id = v.id
    order by created_at desc
    limit v_max
  ) r;

  return jsonb_build_object(
    'status', 'ok',
    'title', coalesce(nullif(btrim(v.draft_json->>'titleText'), ''), v.slug),
    'event_date', nullif(btrim(v.draft_json->>'eventDate'), ''),
    'total_responses', v_total,
    'shown_limit', v_max,
    'summary', v_sum,
    'responses', v_rows
  );
end;
$$;

revoke all on function public.owner_link_get(uuid, boolean) from public;
revoke all on function public.owner_rsvp_view(text, text) from public;
grant execute on function public.owner_link_get(uuid, boolean) to authenticated;
grant execute on function public.owner_rsvp_view(text, text) to anon, authenticated;

commit;

-- تحقق سريع (قراءة فقط): لازم يطلع 2
-- select count(*) from pg_proc where proname in ('owner_link_get','owner_rsvp_view');

-- تراجع:
-- drop function if exists public.owner_rsvp_view(text, text);
-- drop function if exists public.owner_link_get(uuid, boolean);
-- alter table public.invitations
--   drop column if exists owner_view_token, drop column if exists owner_view_pin,
--   drop column if exists owner_view_failed, drop column if exists owner_view_locked_until;
