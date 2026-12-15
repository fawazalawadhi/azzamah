-- =====================================================================
-- عزامة - المرحلة 6: حماية صفحات الدعوات + الباقات والدفع + الأصوات
-- الجاهزة + دفتر التهاني
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين.
--
-- وش يسوي:
--   1) صفحات الدعوات (مخزن invitations-html):
--      قبل: أي أحد (حتى بدون تسجيل دخول) يقدر يكتب فوق صفحة أي دعوة،
--      وما أحد يقدر يحذف صفحة. فالدعوة المحذوفة تبقى صفحتها شغّالة.
--      بعد: صفحة الدعوة يكتبها ويحذفها صاحبها بس (أو الأدمن)، وصفحات
--      معاينة القوالب (preview-...) للأدمن بس. القراءة تبقى للجميع.
--   2) الباقات والصلاحيات:
--      قبل: المستخدم يقدر يغيّر باقة دعوته بنفسه، ويقدر يغيّر صلاحية
--      حسابه لأدمن (لأن صلاحية "يعدّل صفه" ما كانت محددة بأعمدة).
--      بعد: الباقة وحالة الدفع والرقم المرجعي وصلاحية الحساب يغيّرها
--      الأدمن بس.
--   3) تأكيد الدفع: لما الأدمن يعطي الدعوة المحجوزة باقة مدفوعة، تتحول
--      حالتها من "بانتظار الدفع" لـ "مفعّلة" تلقائياً (ويتصلّح الموجود).
--   4) دفتر التهاني: دالة تأكيد الحضور تقبل تهنئة قصيرة (حتى 300 حرف).
--   5) الأصوات الجاهزة: جدول audio_presets يعبّيه الأدمن من التطبيق.
--      ملفاتها ما تنحذف مع حذف الدعوات.
--   6) حذف الدعوة من التطبيق يحذف ملفاتها الخاصة بس (مو المشتركة مع
--      قالب أو دعوة ثانية أو صوت جاهز).
--
-- الترتيب: بعد phase2a/2b و phase5. التطبيق الجديد يشتغل قبل وبعد هذا
-- الملف، والتطبيق القديم يبقى يشتغل بعده.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 0) أدوات مساعدة
-- ---------------------------------------------------------------------

-- هل المتصل أدمن؟ (من جدول profiles مباشرة)
create or replace function public.azz_is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;

-- نوع المتصل من مفتاح الدخول: anon / authenticated / service_role، أو
-- null لما يكون من SQL Editor أو قاعدة البيانات نفسها.
create or replace function public.azz_request_role()
returns text
language sql stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    nullif(current_setting('request.jwt.claim.role', true), '')
  );
$$;

-- مسموح يغيّر الأعمدة المحمية؟ الأدمن، أو الخادم (service_role)، أو
-- SQL Editor. المستخدم العادي والزائر لا.
create or replace function public.azz_is_privileged()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce(public.azz_request_role(), '') not in ('anon', 'authenticated')
      or public.azz_is_admin();
$$;

grant execute on function public.azz_is_admin() to anon, authenticated, service_role;
grant execute on function public.azz_request_role() to anon, authenticated, service_role;
grant execute on function public.azz_is_privileged() to anon, authenticated, service_role;

-- ---------------------------------------------------------------------
-- 1) صفحات الدعوات: الكتابة والحذف لصاحب الدعوة أو الأدمن بس
-- ---------------------------------------------------------------------

-- يقدر المتصل يكتب/يحذف ملف بهذا الاسم؟
--   - الأدمن: أي ملف (منها صفحات معاينة القوالب preview-...)
--   - صاحب الدعوة: <slug>.html لدعوته هو بس
create or replace function public.can_write_page_file(p_name text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select auth.uid() is not null
     and (
       public.azz_is_admin()
       or (
         p_name not like 'preview-%'
         and exists (
           select 1 from public.invitations i
           where i.owner_user_id = auth.uid()
             and i.slug || '.html' = p_name
         )
       )
     );
$$;
revoke all on function public.can_write_page_file(text) from public;
grant execute on function public.can_write_page_file(text) to authenticated;

-- نشيل كل صلاحيات الكتابة/الحذف القديمة على المخزن (مهما كان اسمها)
do $$
declare
  r record;
begin
  for r in
    select policyname
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and cmd in ('INSERT', 'UPDATE', 'DELETE', 'ALL')
      and (coalesce(qual, '') || ' ' || coalesce(with_check, '')) like '%invitations-html%'
  loop
    execute format('drop policy %I on storage.objects', r.policyname);
  end loop;
end;
$$;

-- القراءة العامة تبقى (الضيف يفتح الصفحة)
drop policy if exists "قراءة عامة - invitations-html" on storage.objects;
create policy "قراءة عامة - invitations-html"
on storage.objects for select
to public
using (bucket_id = 'invitations-html');

create policy "رفع صفحة الدعوة - صاحبها"
on storage.objects for insert
to authenticated
with check (bucket_id = 'invitations-html' and public.can_write_page_file(name));

create policy "تحديث صفحة الدعوة - صاحبها"
on storage.objects for update
to authenticated
using (bucket_id = 'invitations-html' and public.can_write_page_file(name))
with check (bucket_id = 'invitations-html' and public.can_write_page_file(name));

create policy "حذف صفحة الدعوة - صاحبها"
on storage.objects for delete
to authenticated
using (bucket_id = 'invitations-html' and public.can_write_page_file(name));

-- ---------------------------------------------------------------------
-- 2) الباقات والصلاحيات: يغيّرها الأدمن بس
-- ---------------------------------------------------------------------

create or replace function public.azz_guard_invitation_columns()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  n jsonb := to_jsonb(new);
  o jsonb;
begin
  if public.azz_is_privileged() then
    return new;
  end if;

  -- صفحات معاينة القوالب محجوزة للأدمن
  if coalesce(n ->> 'slug', '') like 'preview-%' then
    raise exception 'رابط الدعوة غير مسموح';
  end if;

  if tg_op = 'INSERT' then
    -- دعوة جديدة تبدأ مجانية دايماً لحد ما الأدمن يأكد الدفع
    if coalesce(n ->> 'plan_tier', 'free') <> 'free' then
      raise exception 'ما تقدر تختار باقة مدفوعة بنفسك';
    end if;
    return new;
  end if;

  o := to_jsonb(old);
  if (n -> 'plan_tier') is distinct from (o -> 'plan_tier')
     or (n -> 'payment_status') is distinct from (o -> 'payment_status')
     or (n -> 'reference_code') is distinct from (o -> 'reference_code') then
    raise exception 'الباقة وحالة الدفع يغيّرها الأدمن بس';
  end if;
  return new;
end;
$$;

drop trigger if exists zz_azz_guard_invitation_columns on public.invitations;
create trigger zz_azz_guard_invitation_columns
  before insert or update on public.invitations
  for each row execute function public.azz_guard_invitation_columns();

create or replace function public.azz_guard_profile_columns()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  n jsonb := to_jsonb(new);
begin
  if public.azz_is_privileged() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    if coalesce(n ->> 'role', 'user') <> 'user'
       or coalesce(n ->> 'plan_tier', 'free') <> 'free' then
      raise exception 'غير مسموح';
    end if;
    return new;
  end if;
  if (n -> 'role') is distinct from (to_jsonb(old) -> 'role')
     or (n -> 'plan_tier') is distinct from (to_jsonb(old) -> 'plan_tier') then
    raise exception 'صلاحية الحساب يغيّرها الأدمن بس';
  end if;
  return new;
end;
$$;

drop trigger if exists zz_azz_guard_profile_columns on public.profiles;
create trigger zz_azz_guard_profile_columns
  before insert or update on public.profiles
  for each row execute function public.azz_guard_profile_columns();

-- ---------------------------------------------------------------------
-- 3) تأكيد الدفع: باقة مدفوعة من الأدمن = الدعوة مفعّلة
-- ---------------------------------------------------------------------

create or replace function public.azz_activate_paid_invitation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if to_jsonb(new) ->> 'payment_status' = 'pending'
     and coalesce(new.plan_tier, 'free') <> 'free' then
    begin
      execute 'update public.invitations set payment_status = ''active'' where id = $1' using new.id;
    exception when others then
      -- لو قاعدة البيانات ما تقبل القيمة لأي سبب: الباقة نفسها انحفظت،
      -- والتطبيق الجديد يعتبر الدعوة مدفوعة من الباقة.
      raise warning 'azz_activate_paid_invitation: %', sqlerrm;
    end;
  end if;
  return null;
end;
$$;

drop trigger if exists zz_azz_activate_paid_invitation on public.invitations;
create trigger zz_azz_activate_paid_invitation
  after update of plan_tier on public.invitations
  for each row
  when (new.plan_tier is distinct from old.plan_tier)
  execute function public.azz_activate_paid_invitation();

-- تصليح الموجود: دعوات أكّد الأدمن دفعها وبقت "بانتظار الدفع"
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'invitations' and column_name = 'payment_status') then
    begin
      update public.invitations
      set payment_status = 'active'
      where payment_status = 'pending' and coalesce(plan_tier, 'free') <> 'free';
    exception when others then
      raise warning 'payment fix skipped: %', sqlerrm;
    end;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 4) دفتر التهاني: تأكيد الحضور يقبل تهنئة (p_note)
-- ---------------------------------------------------------------------

alter table public.rsvp_responses add column if not exists note text;

-- نشيل النسخة القديمة (7 مدخلات) عشان ما يصير فيه نسختين بنفس الاسم.
-- الصفحات والتطبيق القديم يبقون يشتغلون: نفس المدخلات + p_note اختياري.
drop function if exists public.submit_rsvp(text, uuid, uuid, boolean, int, text, text);

create or replace function public.submit_rsvp(
  p_slug text default null,
  p_invitation_id uuid default null,
  p_response_id uuid default null,
  p_attending boolean default true,
  p_guest_count int default null,
  p_guest_name text default null,
  p_guest_phone text default null,
  p_note text default null
)
returns uuid
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_invitation_id uuid;
  v_name text := btrim(coalesce(p_guest_name, ''));
  v_phone text := btrim(coalesce(p_guest_phone, ''));
  -- null = ما انرسلت تهنئة (نخلي القديمة كما هي عند التعديل)
  -- '' = الضيف مسحها
  v_note text := case when p_note is null then null else left(btrim(p_note), 300) end;
  v_id uuid;
begin
  if p_invitation_id is not null then
    select id into v_invitation_id from public.invitations where id = p_invitation_id;
  elsif p_slug is not null then
    select id into v_invitation_id from public.invitations where slug = p_slug;
  end if;
  if v_invitation_id is null then
    raise exception 'invitation_not_found';
  end if;

  if char_length(v_name) < 2 or char_length(v_name) > 120 then
    raise exception 'invalid_name';
  end if;
  if char_length(v_phone) > 20 then
    raise exception 'invalid_phone';
  end if;
  if p_guest_count is not null and (p_guest_count < 0 or p_guest_count > 100) then
    raise exception 'invalid_guest_count';
  end if;

  if p_response_id is not null then
    update public.rsvp_responses
    set attending = coalesce(p_attending, true),
        guest_count = p_guest_count,
        guest_name = v_name,
        guest_phone = nullif(v_phone, ''),
        note = case when v_note is null then note else nullif(v_note, '') end
    where id = p_response_id
      and invitation_id = v_invitation_id
    returning id into v_id;
    if v_id is not null then
      return v_id;
    end if;
  end if;

  -- رد جديد. لو المعرّف المرسل مستخدم لدعوة ثانية، نولّد معرّف جديد.
  v_id := p_response_id;
  if v_id is null or exists (select 1 from public.rsvp_responses where id = v_id) then
    v_id := gen_random_uuid();
  end if;

  insert into public.rsvp_responses(id, invitation_id, attending, guest_count, guest_name, guest_phone, note)
  values (v_id, v_invitation_id, coalesce(p_attending, true), p_guest_count, v_name, nullif(v_phone, ''), nullif(v_note, ''));

  return v_id;
end;
$$;

revoke all on function public.submit_rsvp(text, uuid, uuid, boolean, int, text, text, text) from public;
grant execute on function public.submit_rsvp(text, uuid, uuid, boolean, int, text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 5) الأصوات الجاهزة
-- ---------------------------------------------------------------------

create table if not exists public.audio_presets (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 60),
  url text not null check (url like 'https://%'),
  sort int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.audio_presets enable row level security;

drop policy if exists "الأصوات الظاهرة للجميع" on public.audio_presets;
create policy "الأصوات الظاهرة للجميع"
  on public.audio_presets for select
  using (active or public.azz_is_admin());

drop policy if exists "الأدمن يضيف الأصوات" on public.audio_presets;
create policy "الأدمن يضيف الأصوات"
  on public.audio_presets for insert
  to authenticated
  with check (public.azz_is_admin());

drop policy if exists "الأدمن يعدّل الأصوات" on public.audio_presets;
create policy "الأدمن يعدّل الأصوات"
  on public.audio_presets for update
  to authenticated
  using (public.azz_is_admin())
  with check (public.azz_is_admin());

drop policy if exists "الأدمن يحذف الأصوات" on public.audio_presets;
create policy "الأدمن يحذف الأصوات"
  on public.audio_presets for delete
  to authenticated
  using (public.azz_is_admin());

grant select on public.audio_presets to anon, authenticated;
grant insert, update, delete on public.audio_presets to authenticated;

-- ---------------------------------------------------------------------
-- 6) ملفات الدعوة الخاصة: ما تشمل الأصوات الجاهزة
-- ---------------------------------------------------------------------

-- نفس دالة المرحلة 5 + استثناء روابط الأصوات الجاهزة (الحذف التلقائي
-- بعد 30 يوم يستخدمها، فما ينحذف صوت جاهز مع أي دعوة).
create or replace function public.invitation_private_media(p_invitation_id uuid)
returns text[]
language sql stable security definer
set search_path = public
as $$
  with mine as (
    select distinct m[1] as url
    from public.invitations i,
         regexp_matches(
           i.draft_json::text,
           '(https://media\.azzamah\.com/(?:covers|videos|audio)/[^"\\\s?#]+|https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(?:covers|videos|audio)/[^"\\\s?#]+)',
           'g') as m
    where i.id = p_invitation_id
  )
  select coalesce(array_agg(url order by url), '{}')
  from mine
  where not exists (
          select 1 from public.invitations o
          where o.id <> p_invitation_id and strpos(o.draft_json::text, mine.url) > 0)
    and not exists (
          select 1 from public.templates t
          where strpos(t.draft_json::text, mine.url) > 0
             or strpos(coalesce(t.thumbnail_image_path, ''), mine.url) > 0)
    and not exists (
          select 1 from public.audio_presets a
          where a.url = mine.url);
$$;

revoke all on function public.invitation_private_media(uuid) from public, anon, authenticated;
grant execute on function public.invitation_private_media(uuid) to service_role;

-- نفسها لصاحب الدعوة (التطبيق يستخدمها وقت حذف دعوة)
create or replace function public.owner_invitation_private_media(p_invitation_id uuid)
returns text[]
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_owner uuid;
begin
  select owner_user_id into v_owner from public.invitations where id = p_invitation_id;
  if v_owner is null or (v_owner <> auth.uid() and not public.azz_is_admin()) then
    return '{}';
  end if;
  return public.invitation_private_media(p_invitation_id);
end;
$$;

revoke all on function public.owner_invitation_private_media(uuid) from public, anon;
grant execute on function public.owner_invitation_private_media(uuid) to authenticated;

commit;

-- تحديث ذاكرة واجهة البيانات عشان الدوال الجديدة تظهر فوراً
notify pgrst, 'reload schema';

-- =====================================================================
-- تحقق (قراءة فقط) - شغّلها بعد التنفيذ:
-- =====================================================================
-- 1) صلاحيات مخزن الصفحات: لازم يطلع 4 (قراءة للجميع + رفع/تحديث/حذف لصاحبها)
-- select policyname, cmd, roles from pg_policies
-- where schemaname = 'storage' and tablename = 'objects'
--   and (coalesce(qual,'') || coalesce(with_check,'')) like '%invitations-html%';
--
-- 2) دعوات لسه بانتظار الدفع (المفروض كلها مجانية الباقة):
-- select reference_code, plan_tier, payment_status, requested_plan_tier
-- from public.invitations where payment_status = 'pending';
--
-- 3) صفحات دعوات محذوفة لسه موجودة بالمخزن (احذفها من Storage >
--    invitations-html بلوحة Supabase، بالاسم):
-- select o.name, o.created_at
-- from storage.objects o
-- where o.bucket_id = 'invitations-html'
--   and o.name like '%.html'
--   and o.name not like 'preview-%'
--   and not exists (select 1 from public.invitations i where i.slug || '.html' = o.name)
-- order by o.created_at;

-- =====================================================================
-- تراجع (يرجع الوضع زي ما كان قبل هذا الملف، ما عدا عمود note وجدول
-- الأصوات اللي يبقون بدون ضرر):
-- =====================================================================
-- begin;
-- drop policy if exists "رفع صفحة الدعوة - صاحبها" on storage.objects;
-- drop policy if exists "تحديث صفحة الدعوة - صاحبها" on storage.objects;
-- drop policy if exists "حذف صفحة الدعوة - صاحبها" on storage.objects;
-- create policy "رفع - invitations-html" on storage.objects for insert to public
--   with check (bucket_id = 'invitations-html');
-- create policy "تحديث - invitations-html" on storage.objects for update to public
--   using (bucket_id = 'invitations-html');
-- drop trigger if exists zz_azz_guard_invitation_columns on public.invitations;
-- drop trigger if exists zz_azz_guard_profile_columns on public.profiles;
-- drop trigger if exists zz_azz_activate_paid_invitation on public.invitations;
-- commit;
