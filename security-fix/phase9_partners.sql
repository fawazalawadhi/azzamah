-- =====================================================================
-- عزامة - المرحلة 9: حسابات الشركاء (محلات تطلع دعوات بدون ترقية)
-- =====================================================================
-- الفكرة:
--   * الأدمن يحوّل أي حساب موجود (بالإيميل) لشريك، ويحدد له:
--     باقة، حد أقصى لعدد الدعوات، إيقاف/تشغيل، وظهوره في الموقع.
--   * كل دعوة جديدة ينشرها الشريك تاخذ باقته تلقائياً (بدون دفع)،
--     وتنحسب من الحد. الدعوة المحذوفة تبقى محسوبة.
--   * لو وصل الحد، أو الشريك موقوف، النشر يرفض برسالة واضحة.
--   * صفحة الموقع تعرض الشركاء اللي "يظهرون في الموقع" فقط، والقسم
--     يختفي كامل لو ما فيه أحد.
--
-- الحماية:
--   * جدول partners مقفول بالكامل (RLS بدون سياسات)، وكل القراءة
--     والكتابة عن طريق دوال تتحقق من الأدمن.
--   * الحد يُفرض في قاعدة البيانات نفسها (تريغر)، مو بالتطبيق بس.
--
-- الترتيب: بعد phase1 و phase6. التطبيق يشتغل قبل وبعد هذا الملف.
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1) جدول الشركاء
-- ---------------------------------------------------------------------
create table if not exists public.partners (
  user_id          uuid primary key references auth.users(id) on delete cascade,
  display_name     text not null default '',
  logo_url         text,
  plan_tier        text not null default 'standard' references public.plan_limits(tier),
  invitation_limit int  not null default 10 check (invitation_limit >= 0),
  used_count       int  not null default 0 check (used_count >= 0),
  active           boolean not null default true,
  show_on_site     boolean not null default false,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint partners_display_name_len check (char_length(display_name) <= 80),
  constraint partners_logo_url_https check (logo_url is null or logo_url ~ '^https://')
);

alter table public.partners enable row level security;
-- ما فيه أي سياسة: لا أحد يقرأ أو يكتب مباشرة من التطبيق.
revoke all on public.partners from anon, authenticated;

-- علامة على الدعوة: انعملت من حساب شريك (لعدّها في لوحة الأدمن)
alter table public.invitations
  add column if not exists issued_by_partner boolean not null default false;

-- ---------------------------------------------------------------------
-- 2) تريغر الدعوات: فرض الحد وإعطاء باقة الشريك
-- ---------------------------------------------------------------------

-- (أ) دالة داخلية: تحجز دعوة من رصيد الشريك الحالي وترجع باقته،
--     أو null لو الحساب مو شريك. تشتغل فقط على حساب المتصل نفسه.
create or replace function public.azz_partner_claim_invitation(p_owner uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_partner public.partners%rowtype;
begin
  if p_owner is null or p_owner is distinct from auth.uid() then
    return null;
  end if;

  select * into v_partner
  from public.partners
  where user_id = p_owner
  for update;

  if not found then
    return null; -- حساب عادي
  end if;

  if not v_partner.active then
    raise exception 'partner_paused' using errcode = 'P0001',
      hint = 'حساب الشريك موقوف مؤقتاً. تواصل مع عزّامة.';
  end if;

  if v_partner.used_count >= v_partner.invitation_limit then
    raise exception 'partner_limit_reached' using errcode = 'P0001',
      hint = 'وصلت للحد المتفق عليه من الدعوات. تواصل مع عزّامة لزيادة العدد.';
  end if;

  update public.partners
  set used_count = used_count + 1, updated_at = now()
  where user_id = p_owner;

  return v_partner.plan_tier;
end;
$$;

revoke all on function public.azz_partner_claim_invitation(uuid) from public, anon;
grant execute on function public.azz_partner_claim_invitation(uuid) to authenticated;

-- (ب) التريغر نفسه: بدون security definer عمداً، عشان is_client_request()
--     تعرف إن الطلب جاي من التطبيق (نفس أسلوب phase1).
--     الاسم يبدأ بـ trg_b عشان يشتغل بعد trg_a_protect_invitation_columns
--     (اللي يرجّع أي دعوة جديدة مجانية)، فالشريك ياخذ باقته بعده.
create or replace function public.azz_partner_invitation()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_tier text;
begin
  if not public.is_client_request() then
    return new; -- من SQL Editor أو دوال الأدمن: بدون تدخل
  end if;

  if tg_op = 'UPDATE' then
    -- العلامة ما تتغير من التطبيق
    new.issued_by_partner := old.issued_by_partner;
    return new;
  end if;

  -- INSERT
  new.issued_by_partner := false;
  v_tier := public.azz_partner_claim_invitation(new.owner_user_id);
  if v_tier is null then
    return new; -- حساب عادي
  end if;

  new.issued_by_partner := true;
  -- باقة الشريك، بدون انتظار دفع
  new := jsonb_populate_record(new, jsonb_build_object(
    'plan_tier', v_tier,
    'payment_status', 'active',
    'requested_plan_tier', null
  ));
  return new;
end;
$$;

drop trigger if exists trg_b_partner_invitation on public.invitations;
create trigger trg_b_partner_invitation
  before insert or update on public.invitations
  for each row execute function public.azz_partner_invitation();

-- ---------------------------------------------------------------------
-- 3) دوال الأدمن
-- ---------------------------------------------------------------------

-- قائمة الشركاء مع عدد دعواتهم المنشورة
create or replace function public.admin_list_partners()
returns table(
  user_id uuid,
  email text,
  display_name text,
  logo_url text,
  plan_tier text,
  invitation_limit int,
  used_count int,
  published_count int,
  active boolean,
  show_on_site boolean,
  created_at timestamptz
)
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return query
    select p.user_id, pr.email, p.display_name, p.logo_url, p.plan_tier,
           p.invitation_limit, p.used_count,
           (select count(*)::int from public.invitations i
             where i.owner_user_id = p.user_id and i.issued_by_partner),
           p.active, p.show_on_site, p.created_at
    from public.partners p
    left join public.profiles pr on pr.id = p.user_id
    order by p.created_at desc;
end;
$$;

-- إضافة شريك (بالإيميل) أو تعديله
create or replace function public.admin_upsert_partner(
  p_email text,
  p_display_name text,
  p_logo_url text,
  p_plan_tier text,
  p_invitation_limit int,
  p_active boolean,
  p_show_on_site boolean
)
returns uuid
language plpgsql security definer
set search_path = public
as $$
declare
  v_user uuid;
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  select id into v_user
  from public.profiles
  where lower(email) = lower(btrim(p_email))
  limit 1;

  if v_user is null then
    raise exception 'user_not_found' using errcode = 'P0002';
  end if;

  if not exists (select 1 from public.plan_limits where tier = p_plan_tier) then
    raise exception 'bad_plan' using errcode = '22023';
  end if;

  insert into public.partners as p
    (user_id, display_name, logo_url, plan_tier, invitation_limit, active, show_on_site)
  values
    (v_user, coalesce(btrim(p_display_name), ''), nullif(btrim(p_logo_url), ''),
     p_plan_tier, greatest(coalesce(p_invitation_limit, 0), 0),
     coalesce(p_active, true), coalesce(p_show_on_site, false))
  on conflict (user_id) do update set
    display_name     = excluded.display_name,
    logo_url         = excluded.logo_url,
    plan_tier        = excluded.plan_tier,
    invitation_limit = excluded.invitation_limit,
    active           = excluded.active,
    show_on_site     = excluded.show_on_site,
    updated_at       = now();

  return v_user;
end;
$$;

-- إلغاء الشراكة (دعواته الموجودة تبقى كما هي)
create or replace function public.admin_remove_partner(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  delete from public.partners where user_id = p_user_id;
end;
$$;

-- دعوات شريك معيّن المنشورة
create or replace function public.admin_partner_invitations(p_user_id uuid)
returns table(id uuid, slug text, title text, plan_tier text, published_at timestamptz)
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return query
    select i.id, i.slug,
           coalesce(nullif(btrim(i.draft_json->>'closingNamesText'), ''),
                    nullif(btrim(i.draft_json->>'titleText'), ''), i.slug),
           i.plan_tier, i.published_at
    from public.invitations i
    where i.owner_user_id = p_user_id and i.issued_by_partner
    order by i.published_at desc;
end;
$$;

-- ---------------------------------------------------------------------
-- 4) الشريك يشوف حالته (استخدمت X من Y)
-- ---------------------------------------------------------------------
create or replace function public.partner_my_status()
returns table(display_name text, plan_tier text, invitation_limit int, used_count int, active boolean)
language sql stable security definer
set search_path = public
as $$
  select p.display_name, p.plan_tier, p.invitation_limit, p.used_count, p.active
  from public.partners p
  where p.user_id = auth.uid();
$$;

-- ---------------------------------------------------------------------
-- 5) قائمة الشركاء للموقع (الاسم والشعار فقط)
-- ---------------------------------------------------------------------
create or replace function public.public_partners()
returns table(display_name text, logo_url text)
language sql stable security definer
set search_path = public
as $$
  select p.display_name, p.logo_url
  from public.partners p
  where p.active and p.show_on_site and btrim(p.display_name) <> ''
  order by p.created_at;
$$;

-- الصلاحيات
-- (Supabase يعطي anon صلاحية تلقائية على الدوال الجديدة، فنشيلها صراحة)
revoke all on function public.admin_list_partners() from public, anon;
revoke all on function public.admin_upsert_partner(text, text, text, text, int, boolean, boolean) from public, anon;
revoke all on function public.admin_remove_partner(uuid) from public, anon;
revoke all on function public.admin_partner_invitations(uuid) from public, anon;
revoke all on function public.partner_my_status() from public, anon;
revoke all on function public.public_partners() from public;

grant execute on function public.admin_list_partners() to authenticated;
grant execute on function public.admin_upsert_partner(text, text, text, text, int, boolean, boolean) to authenticated;
grant execute on function public.admin_remove_partner(uuid) to authenticated;
grant execute on function public.admin_partner_invitations(uuid) to authenticated;
grant execute on function public.partner_my_status() to authenticated;
grant execute on function public.public_partners() to anon, authenticated;

commit;
