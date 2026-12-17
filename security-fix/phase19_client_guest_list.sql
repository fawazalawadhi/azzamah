-- =====================================================================
-- عزامة - المرحلة 19: قائمة ضيوف العميل عند العميل
-- =====================================================================
-- دعوة صممها الأدمن لعميل (client_name فيه اسم):
--   * قبل ما يفتح العميل رابطه ويختار كلمة مروره: الأدمن يقدر يدخل قائمة
--     الضيوف اللي يعطيه إياها العميل، مثل قبل.
--   * بعد ما يختار العميل كلمة مروره (phase18): القائمة تنتقل للعميل على
--     رابطه (azzamah.com/r/...) يضيف ويحذف ويرسل التذاكر ويحمّلها Excel،
--     والأدمن يشوف الأعداد بس (عدد الضيوف، المسموح لهم، اللي دخلوا).
--
-- بوابة الحارس ما تتغير بهذا الملف.
--
-- الترتيب: لازم phase18_client_privacy.sql متشغّل قبل هذا الملف.
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين. ما يحذف
-- ولا يغيّر أي ضيف أو دعوة.
-- =====================================================================

begin;

do $$
begin
  if not exists (select 1 from pg_proc where proname = 'azz_owner_view_check') then
    raise exception 'شغّل phase18_client_privacy.sql أول، وبعدين هذا الملف';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 0) قائمة ضيوف هذي الدعوة صارت عند العميل؟
-- ---------------------------------------------------------------------
create or replace function public.azz_guest_list_with_client(p_client_name text, p_claimed_at timestamptz)
returns boolean
language sql
immutable
as $$
  select public.azz_invitation_is_client(p_client_name) and p_claimed_at is not null;
$$;

-- ---------------------------------------------------------------------
-- 1) صاحب الحساب يدير قائمة ضيوفه، إلا لما تصير عند العميل
-- ---------------------------------------------------------------------
drop policy if exists "owner manages own guests" on public.invitation_guests;
create policy "owner manages own guests" on public.invitation_guests for all using (
  exists (select 1 from public.invitations i
          where i.id = invitation_id and i.owner_user_id = auth.uid()
            and not public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at))
) with check (
  exists (select 1 from public.invitations i
          where i.id = invitation_id and i.owner_user_id = auth.uid()
            and not public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at))
);

-- ---------------------------------------------------------------------
-- 2) أعداد قائمة الضيوف لصاحب الحساب (بدون أي اسم)
-- ---------------------------------------------------------------------
drop function if exists public.owner_guest_summary(uuid[]);
create function public.owner_guest_summary(p_invitation_ids uuid[])
returns table(
  invitation_id uuid,
  is_client boolean,
  with_client boolean,
  guests int,
  allowed_people int,
  checked_in int
)
language sql stable security definer
set search_path = public
as $$
  select i.id,
         public.azz_invitation_is_client(i.client_name),
         public.azz_guest_list_with_client(i.client_name, i.owner_view_claimed_at),
         count(g.id)::int,
         coalesce(sum(g.allowed_count), 0)::int,
         coalesce(sum(g.total_checked_in), 0)::int
  from public.invitations i
  left join public.invitation_guests g on g.invitation_id = i.id
  where i.id = any(p_invitation_ids)
    and i.owner_user_id = auth.uid()
  group by i.id;
$$;

-- ---------------------------------------------------------------------
-- 3) صفحة العميل: يفتح القائمة بكلمة مروره (بعد ما اختارها)
--    يرجع status: ok | invalid | wrong_pin | locked | set_password
-- ---------------------------------------------------------------------
create or replace function public.azz_owner_guest_access(p_token text, p_secret text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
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
  v_err := public.azz_owner_view_check(v_id, p_secret);
  if v_err is not null then
    return v_err;
  end if;
  if v_claimed is null then
    return jsonb_build_object('status', 'set_password');
  end if;
  return jsonb_build_object('status', 'ok', 'id', v_id);
end;
$$;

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

  select coalesce(i.plan_tier, 'free'), coalesce(pl.max_guests, pl.max_qr_tickets),
         coalesce(pl.max_qr_tickets, 1) > 0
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

-- يرجع status: ok | invalid | wrong_pin | locked | set_password | bad_name | limit
create or replace function public.owner_guest_add(p_token text, p_pin text, p_name text, p_allowed int)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_acc jsonb;
  v_name text := btrim(coalesce(p_name, ''));
  v_allowed int := greatest(1, least(coalesce(p_allowed, 1), 30));
begin
  v_acc := public.azz_owner_guest_access(p_token, p_pin);
  if v_acc->>'status' <> 'ok' then
    return v_acc;
  end if;
  if v_name = '' or char_length(v_name) > 80 then
    return jsonb_build_object('status', 'bad_name');
  end if;

  begin
    insert into public.invitation_guests(invitation_id, guest_name, allowed_count, remaining_count)
    values ((v_acc->>'id')::uuid, v_name, v_allowed, v_allowed);
  exception when raise_exception then
    -- trg_enforce_guest_plan_limit: وصلت القائمة لحد الباقة
    return jsonb_build_object('status', 'limit');
  end;
  return jsonb_build_object('status', 'ok');
end;
$$;

-- يرجع status: ok | invalid | wrong_pin | locked | set_password | not_found | checked_in
create or replace function public.owner_guest_remove(p_token text, p_pin text, p_guest_id uuid)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_acc jsonb;
  v_checked int;
begin
  v_acc := public.azz_owner_guest_access(p_token, p_pin);
  if v_acc->>'status' <> 'ok' then
    return v_acc;
  end if;
  select total_checked_in into v_checked
  from public.invitation_guests
  where id = p_guest_id and invitation_id = (v_acc->>'id')::uuid;
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  if coalesce(v_checked, 0) > 0 then
    return jsonb_build_object('status', 'checked_in');
  end if;
  delete from public.invitation_guests where id = p_guest_id;
  return jsonb_build_object('status', 'ok');
end;
$$;

revoke all on function public.azz_guest_list_with_client(text, timestamptz) from public;
revoke all on function public.owner_guest_summary(uuid[]) from public;
revoke all on function public.azz_owner_guest_access(text, text) from public;
revoke all on function public.owner_guests_view(text, text) from public;
revoke all on function public.owner_guest_add(text, text, text, int) from public;
revoke all on function public.owner_guest_remove(text, text, uuid) from public;

grant execute on function public.azz_guest_list_with_client(text, timestamptz) to anon, authenticated;
grant execute on function public.owner_guest_summary(uuid[]) to authenticated;
grant execute on function public.owner_guests_view(text, text) to anon, authenticated;
grant execute on function public.owner_guest_add(text, text, text, int) to anon, authenticated;
grant execute on function public.owner_guest_remove(text, text, uuid) to anon, authenticated;
-- azz_owner_guest_access داخلية: ما لها صلاحية تشغيل مباشرة لأحد

commit;

notify pgrst, 'reload schema';

-- تحقق سريع (قراءة فقط): لازم يطلع 4
-- select count(*) from pg_proc where proname in ('owner_guest_summary','owner_guests_view',
--   'owner_guest_add','owner_guest_remove');
