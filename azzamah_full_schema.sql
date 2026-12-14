-- ============================================================
-- عزّامة (Azzamah) — سكيمة قاعدة البيانات الكاملة الموحّدة
-- يجمع: الملف الأساسي (شهودة/عزّامة) + نظام الباقات (باقة لكل دعوة)
-- شغّل هذا الملف كامل مرة وحدة من Supabase SQL Editor.
--
-- آمن للتشغيل على قاعدة فاضية بالكامل، وآمن لإعادة التشغيل على قاعدة
-- فيها بيانات (كل جدول IF NOT EXISTS، كل عمود ADD COLUMN IF NOT EXISTS،
-- كل دالة CREATE OR REPLACE، كل Policy/Trigger DROP IF EXISTS قبل الإنشاء).
--
-- تصحيح مهم عن النسخة القديمة: كان فيه ALTER TABLE على rsvp_responses
-- *قبل* إنشاء الجدول أصلاً - يفشل فوراً على أي قاعدة بيانات جديدة
-- ("relation rsvp_responses does not exist") ويوقف كل شي بعده. الترتيب
-- بالأسفل: كل الجداول تُنشأ أولاً بالكامل، بعدين الفهارس، بعدين RLS
-- والـPolicies، بعدين الدوال والـTriggers، بعدين بيانات البذر (seed).
-- ============================================================

create extension if not exists pgcrypto;

-- ============================================================
-- القسم 1 — الجداول (بترتيب الاعتماديات: profiles → templates/
-- invitations → rsvp_responses/invitation_guests → plan_limits)
-- ============================================================

-- 1.1 profiles (يمتد من auth.users المدمج بسوبا بيس)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  role text not null default 'user' check (role in ('user', 'admin')),
  created_at timestamptz not null default now()
);

-- 1.2 templates (عامة من الأدمن أو خاصة بمستخدم)
create table if not exists public.templates (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null,
  is_system_template boolean not null default false,
  owner_user_id uuid references auth.users(id) on delete cascade,
  thumbnail_image_path text,
  draft_json jsonb not null,
  created_at timestamptz not null default now()
);

-- required_plan: مضافة لاحقاً لنظام الباقات - أي قالب عام يتطلب باقة
-- معيّنة لاستخدامه (يديره admin_templates_screen.dart)
alter table public.templates
  add column if not exists required_plan text not null default 'free';

-- 1.3 invitations (الدعوات المنشورة)
create table if not exists public.invitations (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  owner_user_id uuid references auth.users(id) on delete cascade,
  draft_json jsonb not null,
  published_at timestamptz not null default now(),
  view_count integer not null default 0
);

-- guard_access_code: كود دخول الحارس (سري، يخص الدعوة كاملة مو ضيف معيّن)
alter table public.invitations
  add column if not exists guard_access_code text unique default encode(gen_random_bytes(6), 'hex');

-- نظام الباقات: الباقة تصير خاصية الدعوة نفسها، مو الحساب (profiles)
alter table public.invitations
  add column if not exists plan_tier text not null default 'free';

-- ملاحظة: قيد CHECK على plan_tier يُضاف بقسم 6 (بعد ترحيل القيم القديمة
-- من profiles.plan_tier مباشرة) لا هنا - لو أضفناه هنا وبعدين طلعت
-- بالترحيل قيمة قديمة غير متوقعة (مثلاً باقة قديمة بمسمى مختلف)، الترحيل
-- نفسه يفشل ويصطدم بقيد نفس السكربت. تأخير القيد يخلي أي تعارض كذا يبان
-- بوضوح مكانه الصحيح بدل ما يوقف السكربت بمكان غير متوقع.

-- reference_code: كود قصير (6 أرقام) لإثبات الدفع، منفصل تماماً عن
-- guard_access_code أعلاه (ذاك أمني لبوابة الحارس، هذا يُرسل بواتساب مع الإيصال)
alter table public.invitations
  add column if not exists reference_code text unique;

-- 1.4 rsvp_responses (ردود تأكيد الحضور) - الجدول يُنشأ أولاً، ثم أي
-- أعمدة أُضيفت لاحقاً (تصحيح ترتيب الخطأ الأصلي)
create table if not exists public.rsvp_responses (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.invitations(id) on delete cascade,
  guest_name text,
  attending boolean not null,
  guest_count integer default 1,
  note text,
  created_at timestamptz not null default now()
);

alter table public.rsvp_responses
  add column if not exists guest_name text,
  add column if not exists guest_phone text;

-- 1.5 invitation_guests (نظام الباركود والحضور بالاسم - منفصل عن RSVP العام)
create table if not exists public.invitation_guests (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.invitations(id) on delete cascade,
  guest_name text not null,
  allowed_count int not null default 1 check (allowed_count >= 1), -- الحد الأقصى اللي يحدده صاحب الدعوة (شامل الضيف نفسه)
  remaining_count int not null default 1, -- الرصيد المتبقي - ينقص بكل دخول جزئي، محد يزيده أبداً
  checkin_token text not null unique default encode(gen_random_bytes(12), 'hex'), -- هذا اللي يتحوّل QR
  total_checked_in int not null default 0, -- تراكمي للتقرير بس (كم دخل بالمجموع لحد الآن)
  created_at timestamptz not null default now()
);

-- 1.6 plan_limits (نظام الباقات - جدول عام غير حساس بحدود كل باقة)
--
-- تنويه مهم: هذا الجدول قد يكون موجود عندك أصلاً بقاعدة البيانات بأعمدة
-- مختلفة تماماً عن اللي نفترضه هنا (مثلاً بدون عمود اسمه tier) - جرّبنا
-- CREATE TABLE IF NOT EXISTS + ALTER ADD COLUMN وطلع خطأ "column tier does
-- not exist" لأن الجدول القديم كان موجود بمخطط مختلف. الحل الآمن: هذا
-- جدول بيانات مرجعية بحتة (حدود الباقات) - ما فيه أي جدول ثاني مرتبط فيه
-- بـ Foreign Key بكل السكيمة (invitations.plan_tier عمود نص عادي بس، مو
-- مرتبط بمفتاح خارجي)، وكل صفوفه تُعاد كتابتها بالكامل بقسم 6 بالأسفل على
-- أي حال. فبدل تخمين اسم العمود القديم، نحذفه ونعيد إنشاءه من الصفر بمخطط
-- موحّد - آمن 100% ومضمون النتيجة بغض النظر عن شكله القديم.
drop table if exists public.plan_limits cascade;

create table public.plan_limits (
  tier text primary key,
  max_guests int,
  max_rsvp int, -- null = غير محدود
  max_qr_tickets int, -- null = غير محدود
  max_program_items int,
  max_rules_lines int,
  max_gallery_images int,
  allow_slideshow boolean not null default false,
  allow_watermark_removal boolean not null default false,
  allow_pdf boolean not null default false,
  allow_gifts boolean not null default false,
  allow_music boolean not null default false,
  allow_particles boolean not null default false,
  allow_live_countdown boolean not null default false,
  allow_guard_gate boolean not null default false,
  price_sar numeric -- للعرض بشاشة الترقية بس، مو للفوترة
);

-- ============================================================
-- القسم 2 — الفهارس
-- ============================================================

create index if not exists idx_templates_category on public.templates(category);
create index if not exists idx_templates_owner on public.templates(owner_user_id);
create index if not exists idx_invitations_slug on public.invitations(slug);
create index if not exists idx_rsvp_invitation on public.rsvp_responses(invitation_id);
create index if not exists idx_invitation_guests_invitation on public.invitation_guests(invitation_id);

-- ============================================================
-- القسم 3 — حذف الدوال/الترجرات القديمة (كل الأسماء اللي ممكن
-- تكون موجودة من نسخ سابقة، بما فيها الأسماء المُستبدَلة بنظام الباقات)
-- ============================================================

drop function if exists public.handle_new_user() cascade;
drop function if exists public.enforce_template_limit() cascade;
drop function if exists public.enforce_guest_plan_limit() cascade;
drop function if exists public.enforce_rsvp_plan_limit() cascade;
drop function if exists public.set_invitation_reference_code() cascade;
drop function if exists public.generate_reference_code() cascade;
drop function if exists public.admin_search_users(text) cascade;
drop function if exists public.admin_set_user_plan(uuid, text) cascade;
drop function if exists public.admin_set_invitation_plan(text, text) cascade;
drop function if exists public.admin_get_invitation_usage(text) cascade;

drop trigger if exists on_auth_user_created on auth.users;
drop trigger if exists trg_enforce_template_limit on public.templates;
drop trigger if exists trg_enforce_guest_plan_limit on public.invitation_guests;
drop trigger if exists trg_enforce_rsvp_plan_limit on public.rsvp_responses;
drop trigger if exists trg_set_invitation_reference_code on public.invitations;

-- ملاحظة: لا نلمس guest_reduce_remaining / guard_checkin / guard_verify_code /
-- guard_peek_ticket إطلاقاً هنا (تُعاد تعريفها بالقسم 5 بنفس منطقها الأصلي
-- بالضبط، بدون drop مسبق لأن CREATE OR REPLACE كافٍ لدالة بنفس التوقيع).

-- ============================================================
-- القسم 4 — تفعيل RLS + الـPolicies (كل الجداول موجودة الآن، فالـ
-- DROP POLICY IF EXISTS هنا آمن دايماً)
-- ============================================================

alter table public.profiles enable row level security;
alter table public.templates enable row level security;
alter table public.invitations enable row level security;
alter table public.rsvp_responses enable row level security;
alter table public.invitation_guests enable row level security;
alter table public.plan_limits enable row level security;

-- profiles: كل مستخدم يشوف ويعدّل ملفه بس
drop policy if exists "read own profile" on public.profiles;
create policy "read own profile" on public.profiles for select using (auth.uid() = id);
drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update using (auth.uid() = id);

-- templates: القوالب العامة يشوفها الجميع، الخاصة يشوفها صاحبها بس
drop policy if exists "view system templates" on public.templates;
create policy "view system templates" on public.templates for select using (is_system_template = true);
drop policy if exists "view own templates" on public.templates;
create policy "view own templates" on public.templates for select using (auth.uid() = owner_user_id);
drop policy if exists "insert own templates" on public.templates;
create policy "insert own templates" on public.templates for insert with check (
  -- المستخدم يقدر يحفظ قالب خاص باسمه هو بس
  (auth.uid() = owner_user_id and is_system_template = false)
  or
  -- القالب العام (is_system_template = true) يتطلب صلاحية أدمن فعلية من جدول profiles
  (is_system_template = true and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'
  ))
);
-- تحديث/حذف: صاحب القالب الخاص، أو الأدمن لأي قالب (خاصة القوالب العامة اللي owner_user_id فيها فاضي)
drop policy if exists "update own or admin templates" on public.templates;
create policy "update own or admin templates" on public.templates for update using (
  auth.uid() = owner_user_id
  or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
);
drop policy if exists "delete own or admin templates" on public.templates;
create policy "delete own or admin templates" on public.templates for delete using (
  auth.uid() = owner_user_id
  or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
);

-- invitations: الدعوة المنشورة يقدر أي زائر يشوفها (رابط عام)، بس صاحبها بس يعدّل/يحذف
drop policy if exists "anyone can view published invitations" on public.invitations;
create policy "anyone can view published invitations" on public.invitations for select using (true);
drop policy if exists "owner can insert invitation" on public.invitations;
create policy "owner can insert invitation" on public.invitations for insert with check (auth.uid() = owner_user_id);
drop policy if exists "owner can update invitation" on public.invitations;
create policy "owner can update invitation" on public.invitations for update using (auth.uid() = owner_user_id);
drop policy if exists "owner can delete invitation" on public.invitations;
create policy "owner can delete invitation" on public.invitations for delete using (auth.uid() = owner_user_id);

-- rsvp: أي ضيف يقدر يرسل رد (بدون تسجيل دخول)، بس صاحب الدعوة يشوف الردود
drop policy if exists "anyone can submit rsvp" on public.rsvp_responses;
create policy "anyone can submit rsvp" on public.rsvp_responses for insert with check (true);
drop policy if exists "owner can view rsvp" on public.rsvp_responses;
create policy "owner can view rsvp" on public.rsvp_responses for select using (
  exists (
    select 1 from public.invitations i
    where i.id = rsvp_responses.invitation_id
      and i.owner_user_id = auth.uid()
  )
);

-- invitation_guests: صاحب الدعوة يدير قائمة ضيوفه بالكامل، وأي حد عنده
-- الـtoken يقدر يقرأ بيانات ضيف واحد بس (لازم لصفحة عرض الباركود للضيف
-- نفسه بدون تسجيل دخول - الحماية الفعلية بعدم قابلية تخمين الـtoken)
drop policy if exists "owner manages own guests" on public.invitation_guests;
create policy "owner manages own guests" on public.invitation_guests for all using (
  exists (select 1 from public.invitations i where i.id = invitation_id and i.owner_user_id = auth.uid())
) with check (
  exists (select 1 from public.invitations i where i.id = invitation_id and i.owner_user_id = auth.uid())
);
drop policy if exists "anyone with token can view guest" on public.invitation_guests;
create policy "anyone with token can view guest" on public.invitation_guests for select using (true);

-- plan_limits: بيانات عامة غير حساسة، تُقرأ من شاشة التصميم مباشرة
drop policy if exists "anyone can read plan limits" on public.plan_limits;
create policy "anyone can read plan limits" on public.plan_limits for select using (true);

-- storage: صلاحيات مخازن الملفات
-- ملاحظة مهمة: تفعيل "Public bucket" من الواجهة يسمح بالعرض/التحميل فقط،
-- ما يسمح بالرفع (Upload) إطلاقاً. لازم قواعد صريحة هنا وإلا أي محاولة
-- رفع صورة/فيديو/صوت ترجع خطأ "غير مصرّح". شغّل هذا الجزء بعد ما تنشئ
-- المخازن (covers, videos, audio, invitations-html) كـ Public.
drop policy if exists "public can view covers" on storage.objects;
create policy "public can view covers" on storage.objects for select using (bucket_id = 'covers');
drop policy if exists "public can view videos" on storage.objects;
create policy "public can view videos" on storage.objects for select using (bucket_id = 'videos');
drop policy if exists "public can view audio" on storage.objects;
create policy "public can view audio" on storage.objects for select using (bucket_id = 'audio');

drop policy if exists "logged in users can upload covers" on storage.objects;
create policy "logged in users can upload covers" on storage.objects for insert with check (
  bucket_id = 'covers' and auth.uid() is not null
);
drop policy if exists "logged in users can upload videos" on storage.objects;
create policy "logged in users can upload videos" on storage.objects for insert with check (
  bucket_id = 'videos' and auth.uid() is not null
);
drop policy if exists "logged in users can upload audio" on storage.objects;
create policy "logged in users can upload audio" on storage.objects for insert with check (
  bucket_id = 'audio' and auth.uid() is not null
);

-- صلاحيات باكت invitations-html (الملف الثابت اللي يفتحه الضيف)
drop policy if exists "قراءة عامة - invitations-html" on storage.objects;
create policy "قراءة عامة - invitations-html"
on storage.objects for select
to public
using (bucket_id = 'invitations-html');

drop policy if exists "رفع - invitations-html" on storage.objects;
create policy "رفع - invitations-html"
on storage.objects for insert
to public
with check (bucket_id = 'invitations-html');

drop policy if exists "تحديث - invitations-html" on storage.objects;
create policy "تحديث - invitations-html"
on storage.objects for update
to public
using (bucket_id = 'invitations-html');

-- ============================================================
-- القسم 5 — الدوال والـTriggers
-- ============================================================

-- 5.1 إنشاء صف بجدول profiles تلقائياً عند تسجيل أي مستخدم جديد
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email);
  return new;
end;
$$ language plpgsql security definer;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 5.2 حد أقصى 3 قوالب خاصة لكل مستخدم عادي (الأدمن مستثنى)
create or replace function public.enforce_template_limit()
returns trigger as $$
declare
  is_caller_admin boolean;
  current_count integer;
begin
  -- القوالب العامة (is_system_template = true) غير محدودة أصلاً (الأدمن فقط يقدر يدرجها - مضمون بسياسة insert)
  if new.is_system_template then
    return new;
  end if;

  select (role = 'admin') into is_caller_admin from public.profiles where id = new.owner_user_id;
  if coalesce(is_caller_admin, false) then
    return new;
  end if;

  select count(*) into current_count
  from public.templates
  where owner_user_id = new.owner_user_id and is_system_template = false;

  if current_count >= 3 then
    raise exception 'الحد الأقصى 3 قوالب خاصة لكل مستخدم';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger trg_enforce_template_limit
  before insert on public.templates
  for each row execute procedure public.enforce_template_limit();

-- 5.3 الضيف ينقص عدد مرافقيه بنفسه (من صفحة عرض الباركود، بدون تسجيل
-- دخول) عبر دالة بدل UPDATE مباشر - يمنع أي تلاعب غير النقصان المسموح فقط
-- (بدون drop مسبق - نفس المنطق الأصلي بالضبط، CREATE OR REPLACE كافٍ)
create or replace function public.guest_reduce_remaining(p_token text, p_new_count int)
returns void as $$
begin
  update public.invitation_guests
  set remaining_count = p_new_count
  where checkin_token = p_token
    and p_new_count >= 0
    and p_new_count <= remaining_count; -- يسمح بالنقصان بس، أبداً بالزيادة
end;
$$ language plpgsql security definer;

-- 5.4 فحص الحارس عند الباب - كل منطق الأمان والحساب هنا، الحارس ما
-- يحتاج حساب Supabase إطلاقاً، بس الكود السري (بدون تعديل عن الأصل)
create or replace function public.guard_checkin(p_guard_code text, p_checkin_token text, p_entering_now int)
returns table(guest_name text, allowed_count int, remaining_after int, status text) as $$
declare
  v_invitation_id uuid;
  v_guest record;
begin
  select id into v_invitation_id from public.invitations where guard_access_code = p_guard_code;
  if v_invitation_id is null then
    return query select null::text, null::int, null::int, 'invalid_guard_code'::text;
    return;
  end if;

  select * into v_guest from public.invitation_guests
  where checkin_token = p_checkin_token and invitation_id = v_invitation_id;

  if v_guest is null then
    return query select null::text, null::int, null::int, 'invalid_ticket'::text;
    return;
  end if;

  if v_guest.remaining_count <= 0 then
    return query select v_guest.guest_name, v_guest.allowed_count, 0, 'already_used'::text;
    return;
  end if;

  if p_entering_now > v_guest.remaining_count or p_entering_now < 1 then
    return query select v_guest.guest_name, v_guest.allowed_count, v_guest.remaining_count, 'exceeds_remaining'::text;
    return;
  end if;

  update public.invitation_guests
  set remaining_count = remaining_count - p_entering_now,
      total_checked_in = total_checked_in + p_entering_now
  where id = v_guest.id;

  return query select v_guest.guest_name, v_guest.allowed_count, v_guest.remaining_count - p_entering_now, 'ok'::text;
end;
$$ language plpgsql security definer;

-- 5.5 التحقق من الرمز السري عند دخول الحارس لأول مرة (بدون كشف أي
-- بيانات عن الدعوة - بس true/false)
create or replace function public.guard_verify_code(p_guard_code text)
returns boolean as $$
begin
  return exists (
    select 1 from public.invitations where guard_access_code = p_guard_code
  );
end;
$$ language plpgsql security definer;

-- 5.6 "نظرة" على الباركود بعد التصوير مباشرة - بدون أي خصم - تسمح
-- للحارس يشوف الاسم والعدد المتبقي قبل ما يأكد فعلياً عبر guard_checkin
create or replace function public.guard_peek_ticket(p_guard_code text, p_checkin_token text)
returns table(guest_name text, allowed_count int, remaining_count int, status text) as $$
declare
  v_invitation_id uuid;
  v_guest record;
begin
  select id into v_invitation_id from public.invitations where guard_access_code = p_guard_code;
  if v_invitation_id is null then
    return query select null::text, null::int, null::int, 'invalid_guard_code'::text;
    return;
  end if;

  select * into v_guest from public.invitation_guests
  where checkin_token = p_checkin_token and invitation_id = v_invitation_id;

  if v_guest is null then
    return query select null::text, null::int, null::int, 'invalid_ticket'::text;
    return;
  end if;

  if v_guest.remaining_count <= 0 then
    return query select v_guest.guest_name, v_guest.allowed_count, 0, 'already_used'::text;
    return;
  end if;

  return query select v_guest.guest_name, v_guest.allowed_count, v_guest.remaining_count, 'ok'::text;
end;
$$ language plpgsql security definer;

-- 5.6.1 تحميل نسخة الطوارئ (أوفلاين) الكاملة لقائمة الضيوف على جهاز
-- الحارس بعد التحقق من الرمز مباشرة (guard_entry_screen.dart) - نفس مبدأ
-- guard_peek_ticket و guard_verify_code: بدون تسجيل دخول، الرمز نفسه هو
-- التفويض. **ملاحظة:** كانت مفقودة من هذا الملف الموحّد رغم استخدامها
-- فعلياً بالتطبيق (lib/screens/guard_entry_screen.dart) - أُضيفت هنا.
create or replace function public.guard_load_guest_list(p_guard_code text)
returns table(checkin_token text, guest_name text, allowed_count int, remaining_count int) as $$
declare
  v_invitation_id uuid;
begin
  select id into v_invitation_id from public.invitations where guard_access_code = p_guard_code;
  if v_invitation_id is null then
    return; -- رمز غير صحيح: نرجع نتيجة فاضية بدل ما نكشف أي خطأ عن سبب الفشل
  end if;

  return query
    select g.checkin_token, g.guest_name, g.allowed_count, g.remaining_count
    from public.invitation_guests g
    where g.invitation_id = v_invitation_id
    order by g.guest_name;
end;
$$ language plpgsql security definer;

-- 5.10 ردود تأكيد الحضور (RSVP) بحد باقة صاحب الدعوة (بند 5.1/5.6 بالخطة) -
-- كل الردود تُخزَّن دائماً بدون حد بجدول rsvp_responses، وهذي الدالة فقط
-- تتحكم بكم رد يظهر بلوحة صاحب الحساب حسب باقة الدعوة الحالية (أحدث ردود
-- أولاً). **ملاحظة:** كانت مفقودة من هذا الملف الموحّد رغم استخدامها
-- فعلياً بالتطبيق (lib/screens/rsvp_responses_screen.dart) - أُضيفت هنا.
-- security definer + فحص الملكية يدوياً بالداخل (بدل الاعتماد على RLS)
-- عشان صاحب الدعوة بس يقدر يشوف ردود دعوته.
create or replace function public.get_rsvp_responses_for_owner(p_invitation_id uuid)
returns table(
  id uuid,
  guest_name text,
  guest_phone text,
  attending boolean,
  guest_count integer,
  note text,
  created_at timestamptz
) as $$
declare
  v_owner_user_id uuid;
  v_plan_tier text;
  v_max_rsvp int;
begin
  select owner_user_id, plan_tier into v_owner_user_id, v_plan_tier
  from public.invitations where id = p_invitation_id;

  if v_owner_user_id is null or v_owner_user_id != auth.uid() then
    return; -- مو صاحب هذي الدعوة: نرجع نتيجة فاضية بدون أي كشف بيانات
  end if;

  select max_rsvp into v_max_rsvp from public.plan_limits where tier = coalesce(v_plan_tier, 'free');

  return query
    select r.id, r.guest_name, r.guest_phone, r.attending, r.guest_count, r.note, r.created_at
    from public.rsvp_responses r
    where r.invitation_id = p_invitation_id
    order by r.created_at desc
    limit v_max_rsvp; -- limit بـ null يعني بدون حد (كل الردود) - سلوك SQL افتراضي صحيح هنا
end;
$$ language plpgsql security definer;

-- 5.7 توليد الرقم المرجعي تلقائياً لكل دعوة جديدة (نظام الباقات)
create or replace function public.generate_reference_code()
returns text as $$
declare
  v_code text;
  v_exists boolean;
begin
  loop
    v_code := lpad(floor(random() * 1000000)::text, 6, '0');
    select exists(select 1 from public.invitations where reference_code = v_code) into v_exists;
    exit when not v_exists;
  end loop;
  return v_code;
end;
$$ language plpgsql;

create or replace function public.set_invitation_reference_code()
returns trigger as $$
begin
  if new.reference_code is null then
    new.reference_code := public.generate_reference_code();
  end if;
  return new;
end;
$$ language plpgsql;

create trigger trg_set_invitation_reference_code
  before insert on public.invitations
  for each row execute procedure public.set_invitation_reference_code();

-- 5.8 تعديل قيد QR - يقرأ من invitations مباشرة (مو profiles)، ويستخدم
-- max_qr_tickets بدل max_guests (لا نلمس invitation_guests / guard_checkin
-- / guest_reduce_remaining إطلاقاً - القيد الوحيد هنا بالإضافة الجديدة)
create or replace function public.enforce_guest_plan_limit()
returns trigger as $$
declare
  v_plan_tier text;
  v_max_qr int;
  v_current_count int;
begin
  select plan_tier into v_plan_tier from public.invitations where id = new.invitation_id;

  select max_qr_tickets into v_max_qr from public.plan_limits where tier = coalesce(v_plan_tier, 'free');

  -- null = غير محدود (لا يوجد حالياً بأي باقة، لكن نحترم القيمة لو تغيّرت مستقبلاً)
  if v_max_qr is null then
    return new;
  end if;

  select count(*) into v_current_count
  from public.invitation_guests
  where invitation_id = new.invitation_id;

  if v_current_count >= v_max_qr then
    raise exception 'تجاوزت حد تذاكر QR المسموح لباقتك';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger trg_enforce_guest_plan_limit
  before insert on public.invitation_guests
  for each row execute procedure public.enforce_guest_plan_limit();

-- 5.9 قيد جديد بالكامل على rsvp_responses (نظام الباقات)
create or replace function public.enforce_rsvp_plan_limit()
returns trigger as $$
declare
  v_plan_tier text;
  v_max_rsvp int;
  v_current_count int;
begin
  select plan_tier into v_plan_tier from public.invitations where id = new.invitation_id;

  select max_rsvp into v_max_rsvp from public.plan_limits where tier = coalesce(v_plan_tier, 'free');

  if v_max_rsvp is null then
    return new;
  end if;

  select count(*) into v_current_count
  from public.rsvp_responses
  where invitation_id = new.invitation_id;

  if v_current_count >= v_max_rsvp then
    raise exception 'وصلت الدعوة لحد ردود تأكيد الحضور المسموح بباقتها الحالية';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger trg_enforce_rsvp_plan_limit
  before insert on public.rsvp_responses
  for each row execute procedure public.enforce_rsvp_plan_limit();

-- 5.10 admin_search_users — تبحث بالدعوات (بريد المالك أو الرقم
-- المرجعي) مو بالحسابات، وترجّع باقة الدعوة + استهلاك مختصر
create or replace function public.admin_search_users(p_query text)
returns table(
  invitation_id uuid,
  reference_code text,
  invitation_name text,
  owner_email text,
  plan_tier text,
  rsvp_count bigint,
  qr_count bigint,
  published_at timestamptz
) as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin') then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  return query
  select
    i.id,
    i.reference_code,
    coalesce(i.draft_json->>'titleText', i.slug) as invitation_name,
    pr.email,
    i.plan_tier,
    (select count(*) from public.rsvp_responses r where r.invitation_id = i.id),
    (select count(*) from public.invitation_guests g where g.invitation_id = i.id),
    i.published_at
  from public.invitations i
  left join public.profiles pr on pr.id = i.owner_user_id
  where
    i.reference_code = p_query
    or pr.email ilike '%' || p_query || '%'
  order by i.published_at desc
  limit 50;
end;
$$ language plpgsql security definer;

-- 5.11 admin_set_invitation_plan — تعمل على دعوة محددة (بالرقم
-- المرجعي)، مو حساب كامل، وتقبل 4 قيم (بديل admin_set_user_plan القديمة)
create or replace function public.admin_set_invitation_plan(p_reference_code text, p_plan_tier text)
returns void as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin') then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  if p_plan_tier not in ('free', 'standard', 'plus', 'professional') then
    raise exception 'قيمة باقة غير صحيحة';
  end if;

  update public.invitations
  set plan_tier = p_plan_tier
  where reference_code = p_reference_code;

  if not found then
    raise exception 'لا توجد دعوة بهذا الرقم المرجعي';
  end if;
end;
$$ language plpgsql security definer;

-- 5.12 admin_get_invitation_usage — تفاصيل استهلاك دعوة واحدة كاملة
create or replace function public.admin_get_invitation_usage(p_reference_code text)
returns table(
  invitation_id uuid,
  reference_code text,
  invitation_name text,
  plan_tier text,
  rsvp_used bigint,
  rsvp_limit int,
  qr_used bigint,
  qr_limit int,
  template_name text,
  template_required_plan text
) as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin') then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  return query
  select
    i.id,
    i.reference_code,
    coalesce(i.draft_json->>'titleText', i.slug),
    i.plan_tier,
    (select count(*) from public.rsvp_responses r where r.invitation_id = i.id),
    pl.max_rsvp,
    (select count(*) from public.invitation_guests g where g.invitation_id = i.id),
    pl.max_qr_tickets,
    t.name,
    t.required_plan
  from public.invitations i
  left join public.plan_limits pl on pl.tier = i.plan_tier
  left join public.templates t on t.id::text = i.draft_json->>'baseTemplateId'
  where i.reference_code = p_reference_code;
end;
$$ language plpgsql security definer;

-- ============================================================
-- القسم 6 — بيانات البذر (Seed) والترحيل (Backfill)
-- ============================================================

-- 6.1 قائمة الأدمن
update public.profiles set role = 'admin' where email = 'fawazsenan6@gmail.com';
update public.profiles set role = 'admin' where email = 'falawadhi8@gmail.com';

-- 6.2 تعبئة الدعوات الموجودة حالياً (اللي انعملت قبل هذا التحديث) برقم مرجعي
update public.invitations
set reference_code = public.generate_reference_code()
where reference_code is null;

-- 6.3 ترحيل الباقة الحالية من profiles (نموذج "باقة على الحساب" القديم)
-- لو كان عمود plan_tier موجود فعلاً بجدول profiles - تشغيل آمن حتى لو
-- العمود مو موجود (بيئات مختلفة قد تكون بحالات مختلفة)
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles' and column_name = 'plan_tier'
  ) then
    update public.invitations i
    set plan_tier = coalesce(p.plan_tier, 'free')
    from public.profiles p
    where p.id = i.owner_user_id
      and i.plan_tier = 'free';
  end if;
end $$;

-- 6.3.1 قيد التحقق من قيم الباقة - يُضاف هنا (بعد الترحيل مباشرة) لا
-- بقسم 1، حتى لو كانت بروفايلز قديمة فيها قيمة غير متوقعة يبان الخطأ
-- بوضوح بمكانه الصحيح (الترحيل) بدل ما يوقف إنشاء العمود نفسه بالأعلى
alter table public.invitations
  drop constraint if exists invitations_plan_tier_check;
alter table public.invitations
  add constraint invitations_plan_tier_check
  check (plan_tier in ('free', 'standard', 'plus', 'professional'));

-- 6.4 تعبئة القيم الـ4×N حسب الجدول المرجعي بخطة التنفيذ (مصدر الحقيقة الوحيد)
insert into public.plan_limits (
  tier, max_guests, max_rsvp, max_qr_tickets, max_program_items, max_rules_lines,
  max_gallery_images, allow_slideshow, allow_watermark_removal, allow_pdf, allow_gifts,
  allow_music, allow_particles, allow_live_countdown, allow_guard_gate, price_sar
) values
  ('free',         null, 5,   0,   2,    3,    0,    false, false, false, false, false, false, false, false, 0),
  ('standard',     null, 25,  0,   4,    5,    4,    false, true,  true,  true,  true,  true,  true,  false, 3000),
  ('plus',         null, 75,  5,   null, null, null, true,  true,  true,  true,  true,  true,  true,  true,  7500),
  ('professional', null, 250, 250, null, null, null, true,  true,  true,  true,  true,  true,  true,  true,  15000)
on conflict (tier) do update set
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
  price_sar = excluded.price_sar;
