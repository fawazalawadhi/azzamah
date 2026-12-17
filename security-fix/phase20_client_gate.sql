-- =====================================================================
-- عزامة - المرحلة 20: رمز بوابة الحارس عند العميل
-- =====================================================================
-- دعوة صممها الأدمن لعميل (client_name فيه اسم):
--   * قبل ما يختار العميل كلمة مروره على رابطه: البوابة تشتغل برمز الدعوة
--     العادي (guard_access_code) اللي يشوفه الأدمن، مثل قبل.
--   * بعد ما يختار العميل كلمة مروره (phase18): العميل ياخذ رمز بوابة خاص
--     فيه على رابطه (azzamah.com/r/...) ويقدر يغيّره، ورمز الأدمن القديم
--     يوقف عند البوابة. الحارس اللي يعطيه العميل الرمز يشوف الأسماء ويسجل
--     الدخول مثل قبل.
--   * لو الأدمن سوّى رابط جديد للعميل (owner_link_get مع reset)، رمز العميل
--     ينمسح ويرجع رمز الدعوة العادي يشتغل لين يختار العميل كلمة مرور جديدة.
--
-- دوال الحارس (guard_verify_code و guard_load_guest_list و guard_checkin
-- و guard_peek_ticket و guard_gate_allowed و guard_invitation_title) ما
-- تنكتب من جديد: الملف يعدّل بس سطر البحث عن الرمز فيها بنسختها الموجودة
-- عندك بقاعدة البيانات، عشان ما يضيع أي تعديل سابق فيها.
--
-- الترتيب: لازم phase18 و phase19 متشغّلة قبل هذا الملف.
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين. ما يحذف
-- ولا يغيّر أي ضيف أو دعوة، وما يغيّر تطبيق الحارس.
-- =====================================================================

begin;

do $$
begin
  if not exists (select 1 from pg_proc where proname = 'azz_owner_guest_access') then
    raise exception 'شغّل phase18_client_privacy.sql و phase19_client_guest_list.sql أول، وبعدين هذا الملف';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 1) رمز بوابة العميل: جدول ما يقراه أحد إلا دوال السيرفر
-- ---------------------------------------------------------------------
create table if not exists public.invitation_client_gate (
  invitation_id uuid primary key references public.invitations(id) on delete cascade,
  code text not null unique,
  updated_at timestamptz not null default now()
);
alter table public.invitation_client_gate enable row level security;
revoke all on public.invitation_client_gate from public, anon, authenticated;

-- رمز جديد بنفس شكل رمز الحارس (12 حرف)، ما يتكرر مع أي رمز ثاني
create or replace function public.azz_new_gate_code()
returns text
language plpgsql volatile security definer
set search_path = public, extensions
as $$
declare
  v text;
begin
  loop
    v := encode(extensions.gen_random_bytes(6), 'hex');
    exit when not exists (select 1 from public.invitations where guard_access_code = v)
          and not exists (select 1 from public.invitation_client_gate where code = v);
  end loop;
  return v;
end;
$$;
revoke all on function public.azz_new_gate_code() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2) الرمز اللي كتبه الحارس، لأي دعوة يرجع؟
--    رمز العميل -> رمز الدعوة الداخلي (عشان دوال الحارس تلقاها)
--    رمز الأدمن لدعوة صارت عند العميل -> null (ما يفتح شي)
--    غير كذا -> نفس الرمز
-- ---------------------------------------------------------------------
create or replace function public.azz_guard_resolve(p_code text)
returns text
language plpgsql stable security definer
set search_path = public
as $$
declare
  v text;
begin
  if p_code is null or p_code = '' then
    return p_code;
  end if;

  select i.guard_access_code into v
  from public.invitation_client_gate c
  join public.invitations i on i.id = c.invitation_id
  where c.code = p_code
    and public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at)
  limit 1;
  if v is not null then
    return v;
  end if;

  if exists (select 1 from public.invitations i
             where i.guard_access_code = p_code
               and public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at)) then
    return null;
  end if;

  return p_code;
end;
$$;
revoke all on function public.azz_guard_resolve(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 3) دوال الحارس: سطر "guard_access_code = p_guard_code" يصير
--    "guard_access_code = public.azz_guard_resolve(p_guard_code)"
-- ---------------------------------------------------------------------
do $$
declare
  r record;
  v_def text;
  v_new text;
  v_missing text;
begin
  for r in
    select p.oid, p.proname
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname like 'guard\_%'
      and p.prosrc ~ 'guard_access_code\s*=\s*p_guard_code\M'
  loop
    v_def := pg_get_functiondef(r.oid);
    v_new := regexp_replace(v_def, 'guard_access_code(\s*)=(\s*)p_guard_code\M',
                            'guard_access_code\1=\2public.azz_guard_resolve(p_guard_code)', 'g');
    execute v_new;
    raise notice 'عدّلت %', r.proname;
  end loop;

  -- تأكد إن كل دالة حارس تقرا الرمز صارت تمر على azz_guard_resolve
  select string_agg(p.proname, ', ') into v_missing
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname like 'guard\_%'
    and p.prosrc like '%p_guard_code%'
    and p.prosrc like '%guard_access_code%'
    and p.prosrc not like '%azz_guard_resolve(p_guard_code)%';
  if v_missing is not null then
    raise exception 'دوال حارس ما قدرت أعدّلها: %. أرسل نصها للمطور قبل تشغيل الملف.', v_missing;
  end if;

  if not exists (select 1 from pg_proc where proname = 'guard_load_guest_list'
                   and prosrc like '%azz_guard_resolve(p_guard_code)%') then
    raise exception 'ما لقيت guard_load_guest_list بالشكل المتوقع';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 4) رابط جديد للعميل (reset) يمسح رمزه
-- ---------------------------------------------------------------------
create or replace function public.azz_client_gate_on_unclaim()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if old.owner_view_claimed_at is not null and new.owner_view_claimed_at is null then
    delete from public.invitation_client_gate where invitation_id = new.id;
  end if;
  return new;
end;
$$;
revoke all on function public.azz_client_gate_on_unclaim() from public, anon, authenticated;

drop trigger if exists trg_client_gate_on_unclaim on public.invitations;
create trigger trg_client_gate_on_unclaim
  after update of owner_view_claimed_at on public.invitations
  for each row execute function public.azz_client_gate_on_unclaim();

-- ---------------------------------------------------------------------
-- 5) العميل على رابطه: يشوف رمز البوابة ويغيّره
-- ---------------------------------------------------------------------
-- يرجع status: ok | invalid | wrong_pin | locked | set_password | not_client
-- مع ok: allowed (الباقة فيها بوابة)، و code و link لو allowed
create or replace function public.owner_gate_view(p_token text, p_pin text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_acc jsonb;
  v_id uuid;
  v_with boolean;
  v_code text;
  v_allowed boolean;
begin
  v_acc := public.azz_owner_guest_access(p_token, p_pin);
  if v_acc->>'status' <> 'ok' then
    return v_acc;
  end if;
  v_id := (v_acc->>'id')::uuid;

  select public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at)
    into v_with
  from public.invitations i where i.id = v_id;
  if not coalesce(v_with, false) then
    return jsonb_build_object('status', 'not_client');
  end if;

  insert into public.invitation_client_gate(invitation_id, code)
  values (v_id, public.azz_new_gate_code())
  on conflict (invitation_id) do nothing;
  select code into v_code from public.invitation_client_gate where invitation_id = v_id;

  v_allowed := public.guard_gate_allowed(v_code);
  if not v_allowed then
    return jsonb_build_object('status', 'ok', 'allowed', false);
  end if;
  return jsonb_build_object('status', 'ok', 'allowed', true,
                            'code', v_code, 'link', 'https://azzamah.com/guard');
end;
$$;

-- رمز جديد، والقديم يوقف. يرجع مثل owner_gate_view
create or replace function public.owner_gate_change(p_token text, p_pin text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_res jsonb;
begin
  v_res := public.owner_gate_view(p_token, p_pin);
  if v_res->>'status' <> 'ok' or not (v_res->>'allowed')::boolean then
    return v_res;
  end if;
  update public.invitation_client_gate
     set code = public.azz_new_gate_code(), updated_at = now()
   where invitation_id = (select id from public.invitations where owner_view_token = p_token);
  -- نقرا من جديد بدون ما نحسب محاولة دخول ثانية
  return jsonb_build_object('status', 'ok', 'allowed', true,
    'code', (select c.code from public.invitation_client_gate c
             join public.invitations i on i.id = c.invitation_id
             where i.owner_view_token = p_token),
    'link', 'https://azzamah.com/guard');
end;
$$;

revoke all on function public.owner_gate_view(text, text) from public;
revoke all on function public.owner_gate_change(text, text) from public;
grant execute on function public.owner_gate_view(text, text) to anon, authenticated;
grant execute on function public.owner_gate_change(text, text) to anon, authenticated;

commit;

notify pgrst, 'reload schema';
