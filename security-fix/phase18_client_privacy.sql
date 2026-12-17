-- =====================================================================
-- عزامة - المرحلة 18: خصوصية ردود العميل
-- =====================================================================
-- لما الأدمن يصمم دعوة لعميل (عمود client_name فيه اسم، من phase8):
--   1) الأدمن يشوف أعداد الردود بس (حضور / اعتذار) للدعم، بدون أسماء
--      الضيوف ولا أرقامهم ولا تهانيهم.
--   2) العميل أول ما يفتح رابطه (azzamah.com/r/...) ويكتب الرمز اللي وصله،
--      يختار كلمة مرور خاصة فيه، والرمز القديم يوقف. بعدها الرابط ما ينفتح
--      إلا بكلمة مرور العميل. لو "غيّرت الرابط والرمز" من التطبيق، الرابط
--      القديم وكلمة مرور العميل يوقفون، ولازم ترسل له الجديد.
--
-- الدعوات اللي للأدمن نفسه (client_name فاضي) ودعوات باقي الحسابات ما
-- يتغير فيها شي، غير إن رابط العميل صار يطلب كلمة مرور خاصة بعد أول دخول.
--
-- الترتيب: لازم phase4_owner_link.sql و phase8_client_name.sql متشغّلين
-- قبل هذا الملف. شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل
-- مرتين. ما يحذف ولا يغيّر أي رد أو دعوة.
-- =====================================================================

begin;

do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'invitations' and column_name = 'client_name') then
    raise exception 'شغّل phase8_client_name.sql أول، وبعدين هذا الملف';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'invitations' and column_name = 'owner_view_token') then
    raise exception 'شغّل phase4_owner_link.sql أول، وبعدين هذا الملف';
  end if;
end
$$;

-- لتشفير كلمة مرور العميل (bcrypt). موجودة أصلاً في Supabase غالباً.
create extension if not exists pgcrypto with schema extensions;

alter table public.invitations
  add column if not exists owner_view_pass_hash text,
  add column if not exists owner_view_claimed_at timestamptz;

-- ---------------------------------------------------------------------
-- 0) دعوة عميل؟ (الأدمن كتب اسم عميل لها)
-- ---------------------------------------------------------------------
create or replace function public.azz_invitation_is_client(p_client_name text)
returns boolean
language sql
immutable
as $$
  select coalesce(btrim(p_client_name), '') <> '';
$$;

-- ---------------------------------------------------------------------
-- 1) سياسة القراءة المباشرة لجدول الردود: صاحب الدعوة يقرا ردوده،
--    إلا دعوات العملاء (ردودها للعميل على رابطه).
-- ---------------------------------------------------------------------
drop policy if exists "owner can view rsvp" on public.rsvp_responses;
create policy "owner can view rsvp" on public.rsvp_responses for select using (
  exists (
    select 1 from public.invitations i
    where i.id = rsvp_responses.invitation_id
      and i.owner_user_id = auth.uid()
      and not public.azz_invitation_is_client(i.client_name)
  )
);

-- ---------------------------------------------------------------------
-- 2) ردود صاحب الحساب داخل التطبيق والموقع: نفس السابق، ودعوة العميل
--    ترجع فاضية (الأعداد من owner_rsvp_summary تحت).
-- ---------------------------------------------------------------------
drop function if exists public.get_rsvp_responses_for_owner(uuid);
create function public.get_rsvp_responses_for_owner(p_invitation_id uuid)
returns table(
  id uuid,
  guest_name text,
  guest_phone text,
  attending boolean,
  guest_count integer,
  note text,
  created_at timestamptz,
  total_responses bigint
)
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_owner uuid;
  v_tier text;
  v_client text;
  v_max int;
  v_total bigint;
begin
  select i.owner_user_id, i.plan_tier, i.client_name into v_owner, v_tier, v_client
  from public.invitations i where i.id = p_invitation_id;

  if v_owner is null or v_owner <> auth.uid() or public.azz_invitation_is_client(v_client) then
    return;
  end if;

  select max_rsvp into v_max from public.plan_limits where tier = coalesce(v_tier, 'free');
  select count(*) into v_total from public.rsvp_responses r where r.invitation_id = p_invitation_id;

  return query
    select r.id, r.guest_name, r.guest_phone, r.attending, r.guest_count, r.note, r.created_at, v_total
    from public.rsvp_responses r
    where r.invitation_id = p_invitation_id
    order by r.created_at desc
    limit v_max;
end;
$$;

-- ---------------------------------------------------------------------
-- 3) أعداد الردود لدعوات صاحب الحساب (بدون أي اسم أو رقم). التطبيق
--    يستخدمها لدعوات العملاء ولعدّاد الحساب.
-- ---------------------------------------------------------------------
create or replace function public.owner_rsvp_summary(p_invitation_ids uuid[])
returns table(
  invitation_id uuid,
  is_client boolean,
  client_claimed boolean,
  responses int,
  attending_responses int,
  attending_people int,
  declined_responses int
)
language sql stable security definer
set search_path = public
as $$
  select i.id,
         public.azz_invitation_is_client(i.client_name),
         i.owner_view_claimed_at is not null,
         count(r.id)::int,
         (count(r.id) filter (where r.attending))::int,
         coalesce(sum(greatest(coalesce(r.guest_count, 1), 1)) filter (where r.attending), 0)::int,
         (count(r.id) filter (where r.attending = false))::int
  from public.invitations i
  left join public.rsvp_responses r on r.invitation_id = i.id
  where i.id = any(p_invitation_ids)
    and i.owner_user_id = auth.uid()
  group by i.id;
$$;

-- ---------------------------------------------------------------------
-- 4) رابط العميل في التطبيق: يرجع كمان claimed = العميل حط كلمة مرور
--    خاصة (الرمز القديم وقف). التغيير يمسح كلمة مرور العميل.
-- ---------------------------------------------------------------------
drop function if exists public.owner_link_get(uuid, boolean);
create function public.owner_link_get(p_invitation_id uuid, p_reset boolean default false)
returns table(token text, pin text, claimed boolean)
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
    owner_view_pin = case when p_reset or (owner_view_pin is null and owner_view_claimed_at is null)
      then lpad(((('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))::bit(32)::bigint) % 10000)::text, 4, '0')
      else owner_view_pin end,
    owner_view_pass_hash = case when p_reset then null else owner_view_pass_hash end,
    owner_view_claimed_at = case when p_reset then null else owner_view_claimed_at end,
    owner_view_failed = case when p_reset then 0 else owner_view_failed end,
    owner_view_locked_until = case when p_reset then null else owner_view_locked_until end
  where id = p_invitation_id;

  return query
    select i.owner_view_token,
           case when i.owner_view_claimed_at is null then i.owner_view_pin end,
           i.owner_view_claimed_at is not null
    from public.invitations i where i.id = p_invitation_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 5) صفحة /r: حالة الرابط قبل ما يكتب العميل شي
--    يرجع status: invalid | new (يكتب الرمز) | claimed (يكتب كلمة مروره)
-- ---------------------------------------------------------------------
create or replace function public.owner_view_state(p_token text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_claimed timestamptz;
  v_found boolean;
begin
  if p_token is null or length(p_token) < 20 then
    return jsonb_build_object('status', 'invalid');
  end if;
  select true, owner_view_claimed_at into v_found, v_claimed
  from public.invitations where owner_view_token = p_token;
  if v_found is null then
    return jsonb_build_object('status', 'invalid');
  end if;
  return jsonb_build_object('status', case when v_claimed is null then 'new' else 'claimed' end);
end;
$$;

-- ---------------------------------------------------------------------
-- 6) فحص الرمز أو كلمة المرور مع القفل (5 محاولات غلط = 15 دقيقة)
--    يرجع null لو صحيح، أو jsonb فيه السبب.
-- ---------------------------------------------------------------------
create or replace function public.azz_owner_view_check(p_id uuid, p_secret text)
returns jsonb
language plpgsql volatile security definer
set search_path = public, extensions
as $$
declare
  v public.invitations%rowtype;
  v_ok boolean;
begin
  select * into v from public.invitations where id = p_id for update;

  if v.owner_view_locked_until is not null and v.owner_view_locked_until > now() then
    return jsonb_build_object('status', 'locked',
      'retry_after_seconds', ceil(extract(epoch from v.owner_view_locked_until - now()))::int);
  end if;

  if v.owner_view_claimed_at is not null then
    v_ok := v.owner_view_pass_hash is not null and p_secret is not null
            and crypt(p_secret, v.owner_view_pass_hash) = v.owner_view_pass_hash;
  else
    v_ok := v.owner_view_pin is not null and coalesce(p_secret, '') = v.owner_view_pin;
  end if;

  if not v_ok then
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
  return null;
end;
$$;

-- ---------------------------------------------------------------------
-- 7) العميل يختار كلمة مروره بعد ما يكتب الرمز الصحيح أول مرة.
--    يرجع status: ok | invalid | wrong_pin | locked | already_set | weak
-- ---------------------------------------------------------------------
create or replace function public.owner_view_claim(p_token text, p_pin text, p_password text)
returns jsonb
language plpgsql volatile security definer
set search_path = public, extensions
as $$
declare
  v_id uuid;
  v_claimed timestamptz;
  v_err jsonb;
begin
  if p_token is null or length(p_token) < 20 then
    return jsonb_build_object('status', 'invalid');
  end if;
  select id, owner_view_claimed_at into v_id, v_claimed
  from public.invitations where owner_view_token = p_token;
  if v_id is null then
    return jsonb_build_object('status', 'invalid');
  end if;
  if v_claimed is not null then
    return jsonb_build_object('status', 'already_set');
  end if;
  if p_password is null or char_length(p_password) < 6 or char_length(p_password) > 72 then
    return jsonb_build_object('status', 'weak');
  end if;

  v_err := public.azz_owner_view_check(v_id, p_pin);
  if v_err is not null then
    return v_err;
  end if;

  update public.invitations set
    owner_view_pass_hash = crypt(p_password, gen_salt('bf')),
    owner_view_claimed_at = now(),
    owner_view_pin = null,
    owner_view_failed = 0,
    owner_view_locked_until = null
  where id = v_id;

  return jsonb_build_object('status', 'ok');
end;
$$;

-- ---------------------------------------------------------------------
-- 8) صفحة /r: الردود كاملة لصاحب الرابط.
--    قبل ما يختار العميل كلمة مرور: الرمز الصحيح يرجع set_password بدون
--    ردود. بعدها: كلمة المرور بس.
--    يرجع status: ok | invalid | wrong_pin | locked | set_password
-- ---------------------------------------------------------------------
create or replace function public.owner_rsvp_view(p_token text, p_pin text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v public.invitations%rowtype;
  v_err jsonb;
  v_max int;
  v_total int;
  v_rows jsonb;
  v_sum jsonb;
begin
  if p_token is null or length(p_token) < 20 then
    return jsonb_build_object('status', 'invalid');
  end if;

  select * into v from public.invitations where owner_view_token = p_token;
  if not found then
    return jsonb_build_object('status', 'invalid');
  end if;

  v_err := public.azz_owner_view_check(v.id, p_pin);
  if v_err is not null then
    return v_err;
  end if;

  if v.owner_view_claimed_at is null then
    return jsonb_build_object('status', 'set_password');
  end if;

  -- نفس حد الباقة اللي يطبقه التطبيق على صاحب الحساب
  select max_rsvp into v_max from public.plan_limits where tier = coalesce(v.plan_tier, 'free');
  select count(*) into v_total from public.rsvp_responses where invitation_id = v.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', r.guest_name, 'phone', r.guest_phone, 'attending', r.attending,
           'count', r.guest_count, 'note', r.note, 'at', r.created_at)
           order by r.created_at desc), '[]'::jsonb)
    into v_rows
  from (
    select * from public.rsvp_responses
    where invitation_id = v.id
    order by created_at desc
    limit v_max
  ) r;

  select jsonb_build_object(
           'attending_responses', count(*) filter (where r.attending),
           'attending_people', coalesce(sum(greatest(coalesce(r.guest_count, 1), 1)) filter (where r.attending), 0),
           'declined_responses', count(*) filter (where not r.attending))
    into v_sum
  from public.rsvp_responses r
  where r.invitation_id = v.id;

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

revoke all on function public.azz_invitation_is_client(text) from public;
revoke all on function public.get_rsvp_responses_for_owner(uuid) from public;
revoke all on function public.owner_rsvp_summary(uuid[]) from public;
revoke all on function public.owner_link_get(uuid, boolean) from public;
revoke all on function public.owner_view_state(text) from public;
revoke all on function public.azz_owner_view_check(uuid, text) from public;
revoke all on function public.owner_view_claim(text, text, text) from public;
revoke all on function public.owner_rsvp_view(text, text) from public;

grant execute on function public.azz_invitation_is_client(text) to anon, authenticated;
grant execute on function public.get_rsvp_responses_for_owner(uuid) to authenticated;
grant execute on function public.owner_rsvp_summary(uuid[]) to authenticated;
grant execute on function public.owner_link_get(uuid, boolean) to authenticated;
grant execute on function public.owner_view_state(text) to anon, authenticated;
grant execute on function public.owner_view_claim(text, text, text) to anon, authenticated;
grant execute on function public.owner_rsvp_view(text, text) to anon, authenticated;
-- azz_owner_view_check داخلية: ما لها صلاحية تشغيل مباشرة لأحد

commit;

notify pgrst, 'reload schema';

-- تحقق سريع (قراءة فقط): لازم يطلع 6
-- select count(*) from pg_proc where proname in ('get_rsvp_responses_for_owner','owner_rsvp_summary',
--   'owner_link_get','owner_view_state','owner_view_claim','owner_rsvp_view');
--
-- سياسات القراءة على جدول الردود (لو طلع غير "owner can view rsvp"، قل لي):
-- select policyname, cmd from pg_policies where schemaname = 'public' and tablename = 'rsvp_responses';
