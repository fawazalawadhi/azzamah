-- =====================================================================
-- عزامة - المرحلة 32: زر «رفض» لطلب دعوة ما اندفعت
-- =====================================================================
--   1) الأدمن يرفض الدعوة من «بانتظار الدفع»: تطلع من القائمة.
--   2) التصميم يبقى عند صاحبها 3 أيام، وبعدها ينحذف تلقائياً مع ملفاته
--      (نفس الحذف التلقائي: media-worker كل ساعة، phase21).
--   3) لو انفتحت بعد الرفض (باقة مدفوعة) يسقط الرفض وما تنحذف بسببه.
--
-- الترتيب: بعد phase21_auto_delete_all.sql (و phase12 و phase23).
-- شغّله في Supabase > SQL Editor. آمن لو انشغّل أكثر من مرة.
-- ما يحذف أي شي وقت تشغيله.
-- ملاحظة: لو شغّلت phase21 مرة ثانية بعد هذا الملف، شغّل هذا بعده.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.azz_deletion_date(public.invitations)') is null then
    raise exception 'شغّل security-fix/phase21_auto_delete_all.sql أول، وبعده هذا الملف.';
  end if;
end $$;

alter table public.invitations add column if not exists rejected_at timestamptz;

-- ---------------------------------------------------------------------
-- 1) صاحب الدعوة ما يقدر يكتب الرفض ولا يمسحه
-- ---------------------------------------------------------------------
create or replace function public.azz_protect_rejected_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  -- بدون مستخدم (SQL Editor أو service_role) أو أدمن: بدون تدخل.
  if auth.uid() is null or public.azz_is_admin() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.rejected_at := null;
  else
    new.rejected_at := old.rejected_at;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_g_protect_rejected_at on public.invitations;
create trigger trg_g_protect_rejected_at
  before insert or update on public.invitations
  for each row execute function public.azz_protect_rejected_at();

-- ---------------------------------------------------------------------
-- 2) زر الرفض (للأدمن)
-- ---------------------------------------------------------------------
create or replace function public.admin_reject_invitation(p_invitation_id uuid)
returns timestamptz
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_inv public.invitations;
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  select * into v_inv from public.invitations where id = p_invitation_id for update;
  if not found then
    raise exception 'الدعوة مو موجودة';
  end if;
  if not public.azz_awaiting_payment(v_inv) then
    raise exception 'هذي الدعوة مدفوعة أو مفتوحة، ما تنرفض';
  end if;

  -- رفض ثاني ما يمدّد المدة.
  update public.invitations
     set rejected_at = coalesce(rejected_at, now())
   where id = p_invitation_id
  returning rejected_at into v_inv.rejected_at;
  return v_inv.rejected_at;
end;
$$;

revoke all on function public.admin_reject_invitation(uuid) from public, anon;
grant execute on function public.admin_reject_invitation(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 3) يوم الحذف: المرفوضة بعد 3 أيام (72 ساعة) من الرفض، والباقي مثل قبل
-- ---------------------------------------------------------------------
create or replace function public.azz_deletion_date(i public.invitations)
returns date
language sql stable
set search_path = public
as $$
  select case
    -- قبل تمام 72 ساعة يرجّع يوم بالمستقبل، وبعدها يوم مستحق.
    when i.rejected_at is not null and public.azz_awaiting_payment(i)
      then ((i.rejected_at + interval '3 days') at time zone 'Asia/Riyadh')::date
           + case when i.rejected_at + interval '3 days' <= now() then 0 else 1 end
    when public.invitation_event_date(i.draft_json) is not null
      then public.invitation_event_date(i.draft_json) + 30
    when i.published_at is null
      then null
    when public.azz_awaiting_payment(i)
      then (i.published_at at time zone 'Asia/Riyadh')::date + 30
    else (i.published_at at time zone 'Asia/Riyadh')::date + 90
  end;
$$;

revoke all on function public.azz_deletion_date(public.invitations) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 4) المرفوضة ما تطلع في «بانتظار الدفع» ولا تنعدّ فيها
-- ---------------------------------------------------------------------
create or replace function public.admin_list_awaiting_payment()
returns table(
  invitation_id uuid,
  reference_code text,
  invitation_name text,
  owner_email text,
  requested_plan_tier text,
  saved_at timestamptz
)
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  return query
  select i.id,
         i.reference_code,
         coalesce(nullif(i.draft_json ->> 'closingNamesText', ''),
                  nullif(i.draft_json ->> 'titleText', ''),
                  i.slug),
         pr.email,
         to_jsonb(i) ->> 'requested_plan_tier',
         i.published_at
  from public.invitations i
  left join public.profiles pr on pr.id = i.owner_user_id
  where public.azz_awaiting_payment(i)
    and i.rejected_at is null
  order by i.published_at desc
  limit 200;
end;
$$;

revoke all on function public.admin_list_awaiting_payment() from public, anon;
grant execute on function public.admin_list_awaiting_payment() to authenticated;

create or replace function public.admin_invitation_stats()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  v jsonb;
  v_day timestamptz := date_trunc('day', now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh';
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح' using errcode = '42501';
  end if;

  with inv as (
    select coalesce(i.plan_tier, 'free') as tier,
           public.azz_awaiting_payment(i) and i.rejected_at is null as awaiting,
           nullif(to_jsonb(i) ->> 'created_at', '')::timestamptz as created
    from public.invitations i
  )
  select jsonb_build_object(
    'total', (select count(*) from inv),
    'paid', (select count(*) from inv where tier <> 'free'),
    'awaiting', (select count(*) from inv where awaiting),
    'today', (select count(*) from inv where created >= v_day),
    'last7', (select count(*) from inv where created >= v_day - interval '6 days'),
    'by_plan', coalesce((select jsonb_object_agg(tier, n) from (select tier, count(*) as n from inv group by tier) t), '{}'::jsonb)
  ) into v;

  return v;
end;
$$;

revoke all on function public.admin_invitation_stats() from public, anon;
grant execute on function public.admin_invitation_stats() to authenticated;

commit;

-- آخر نتيجة لازم تطلع true في الأعمدة الثلاثة:
select exists (select 1 from information_schema.columns
               where table_schema = 'public' and table_name = 'invitations' and column_name = 'rejected_at') as has_column,
       to_regprocedure('public.admin_reject_invitation(uuid)') is not null as has_reject,
       position('rejected_at' in pg_get_functiondef('public.azz_deletion_date(public.invitations)'::regprocedure)) > 0 as deletes_rejected;
