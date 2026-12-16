-- =====================================================================
-- عزامة - المرحلة 12: مفتاح فتح الدعوة للأدمن + تنظيف الحجوزات غير المدفوعة
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- الترتيب: بعد phase5 و phase6 و phase11.
--
-- وش يسوي:
--   1) قائمة "بانتظار الدفع" للأدمن: كل دعوة محفوظة وما انفتحت، مع رقمها
--      المرجعي وإيميل صاحبها والباقة اللي طلبها ومتى انحفظت.
--   2) مفتاح "فتح الدعوة للنشر": الأدمن يكتب الرقم المرجعي ويختار باقة
--      مدفوعة، فتنفتح الدعوة (الباقة + حالة الدفع مفعّلة) وصاحبها يقدر
--      ينشرها. كل فتح ينسجل (مين فتح، أي دعوة، أي باقة، متى).
--      ما يقبل باقة مجانية.
--   3) الحجز اللي ما انفتح خلال 30 يوم من حفظه ينضاف لقائمة الحذف
--      التلقائي (نفس آلية phase5: الـ Worker يحذفه مع ملفاته، وبس لما
--      AUTO_DELETE = "on"). الدعوات المفتوحة والقديمة ما يتغير عليها شي.
--
-- المسودة قبل الدفع: الموقع والتطبيق يحفظون التصميم في المتصفح أو الجهاز
-- بس، وما يرتفع شي للسيرفر إلا لما العميل يسجّل دخول ويضغط "انشر". هنا
-- تنشئ الدعوة بحالة "بانتظار الدفع" (phase11)، وهذي هي المسودة على السيرفر.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 0) سجل الفتح
-- ---------------------------------------------------------------------
create table if not exists public.invitation_open_log (
  id bigserial primary key,
  invitation_id uuid not null,
  reference_code text,
  plan_tier text not null,
  opened_by uuid,
  opened_at timestamptz not null default now()
);
alter table public.invitation_open_log enable row level security;
-- بدون أي policy: القراءة من لوحة Supabase أو دوال الأدمن بس.

-- دعوة "بانتظار الدفع" = محفوظة وما أخذت باقة
create or replace function public.azz_awaiting_payment(i public.invitations)
returns boolean
language sql stable
as $$
  select coalesce(to_jsonb(i) ->> 'payment_status', '') = 'pending'
     and coalesce(i.plan_tier, 'free') = 'free';
$$;

-- ---------------------------------------------------------------------
-- 1) قائمة بانتظار الدفع (للأدمن)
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
  order by i.published_at desc
  limit 200;
end;
$$;

revoke all on function public.admin_list_awaiting_payment() from public, anon;
grant execute on function public.admin_list_awaiting_payment() to authenticated;

-- ---------------------------------------------------------------------
-- 2) مفتاح الفتح (للأدمن)
-- ---------------------------------------------------------------------
create or replace function public.admin_open_invitation(p_reference_code text, p_plan_tier text)
returns table(invitation_id uuid, slug text, plan_tier text)
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_slug text;
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  if p_plan_tier is null or p_plan_tier not in ('standard', 'plus', 'professional') then
    raise exception 'اختر باقة مدفوعة (الأساسية أو بلس أو برو)';
  end if;

  select i.id, i.slug into v_id, v_slug
  from public.invitations i
  where i.reference_code = trim(p_reference_code)
  for update;

  if v_id is null then
    raise exception 'لا توجد دعوة بهذا الرقم المرجعي';
  end if;

  -- الباقة أولاً (تريغر phase6 يفعّل الدفع)، وبعدها نتأكد من الحالة نفسها.
  update public.invitations set plan_tier = p_plan_tier where id = v_id;
  begin
    execute 'update public.invitations set payment_status = ''active'' where id = $1' using v_id;
  exception when undefined_column then
    null; -- قاعدة بدون عمود payment_status: الباقة لحالها تكفي
  end;

  insert into public.invitation_open_log(invitation_id, reference_code, plan_tier, opened_by)
  values (v_id, trim(p_reference_code), p_plan_tier, auth.uid());

  return query select v_id, v_slug, p_plan_tier;
end;
$$;

revoke all on function public.admin_open_invitation(text, text) from public, anon;
grant execute on function public.admin_open_invitation(text, text) to authenticated;

-- ---------------------------------------------------------------------
-- 3) الحجز غير المدفوع بعد 30 يوم = ينحذف تلقائياً (مع phase5)
-- ---------------------------------------------------------------------
-- نفس الدالتين من phase5 بنفس المدخلات، مع شرط إضافي للحجز غير المدفوع.

create or replace function public.azz_unpaid_expired(i public.invitations)
returns boolean
language sql stable
as $$
  select public.azz_awaiting_payment(i)
     and i.published_at is not null
     and i.published_at + interval '30 days' <= now();
$$;

create or replace function public.deletion_due(p_limit int default 10)
returns table(invitation_id uuid, slug text, event_date date, media text[])
language sql stable security definer
set search_path = public
as $$
  select i.id, i.slug, public.invitation_event_date(i.draft_json),
         public.invitation_private_media(i.id)
  from public.invitations i
  where (
          public.invitation_event_date(i.draft_json) is not null
          and public.invitation_event_date(i.draft_json) + 30 <= (now() at time zone 'Asia/Riyadh')::date
        )
     or public.azz_unpaid_expired(i)
  order by coalesce(public.invitation_event_date(i.draft_json), (i.published_at at time zone 'Asia/Riyadh')::date)
  limit greatest(1, least(coalesce(p_limit, 10), 50));
$$;

create or replace function public.purge_invitation(p_invitation_id uuid, p_media_count int default 0)
returns boolean
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_inv public.invitations;
  v_date date;
begin
  select * into v_inv from public.invitations where id = p_invitation_id;
  if not found then
    return false;
  end if;

  v_date := public.invitation_event_date(v_inv.draft_json);

  -- نتأكد مرة ثانية إن وقتها جا، عشان ما تنحذف دعوة بالغلط.
  if not (
       (v_date is not null and v_date + 30 <= (now() at time zone 'Asia/Riyadh')::date)
       or public.azz_unpaid_expired(v_inv)
     ) then
    return false;
  end if;

  delete from public.rsvp_responses where invitation_id = p_invitation_id;
  delete from public.invitation_guests where invitation_id = p_invitation_id;
  delete from public.invitations where id = p_invitation_id;

  insert into public.invitation_deletion_log(invitation_id, event_date, media_count)
  values (p_invitation_id, v_date, coalesce(p_media_count, 0));
  return true;
end;
$$;

revoke all on function public.deletion_due(int) from public, anon, authenticated;
revoke all on function public.purge_invitation(uuid, int) from public, anon, authenticated;
grant execute on function public.deletion_due(int) to service_role;
grant execute on function public.purge_invitation(uuid, int) to service_role;

commit;

-- =====================================================================
-- للاطلاع بس (ما يغيّر شي)
-- =====================================================================
-- كم حجز بانتظار الدفع، وكم منها عدّى 30 يوم:
-- select count(*) filter (where public.azz_awaiting_payment(i)) as awaiting,
--        count(*) filter (where public.azz_unpaid_expired(i)) as expired_unpaid
-- from public.invitations i;

-- =====================================================================
-- التراجع: شغّل phase5_auto_delete.sql مرة ثانية يرجّع دالتي الحذف كما
-- كانت، وبعدها:
-- =====================================================================
-- drop function if exists public.admin_open_invitation(text, text);
-- drop function if exists public.admin_list_awaiting_payment();
-- drop function if exists public.azz_unpaid_expired(public.invitations);
-- drop function if exists public.azz_awaiting_payment(public.invitations);
-- drop table if exists public.invitation_open_log;
