-- =====================================================================
-- عزّامة: جدول إعدادات تحديث التطبيق (APK)
-- يُشغَّل مرة وحدة في Supabase -> SQL Editor.
-- آمن مع الويب والتطبيق الحالي: جدول جديد، ما يلمس أي جدول موجود.
-- =====================================================================
begin;

create table if not exists public.app_config (
  id                     int  primary key default 1 check (id = 1),
  -- أقل رقم بناء (الرقم بعد + في pubspec.yaml) مسموح يفتح التطبيق.
  -- أي نسخة أقدم منه تطلع لها شاشة "حدّث التطبيق" وما تقدر تكمل.
  android_min_build      int  not null default 0,
  -- أحدث رقم بناء منشور. النسخ الأقدم منه تشوف تنبيه تحديث تقدر تتجاوزه.
  android_latest_build   int  not null default 0,
  -- رابط تحميل الـ APK اللي ترسله للناس (لازم يبدأ بـ https://)
  android_download_url   text check (android_download_url is null or android_download_url like 'https://%'),
  update_message         text check (update_message is null or char_length(update_message) <= 300),
  updated_at             timestamptz not null default now()
);

insert into public.app_config (id) values (1) on conflict (id) do nothing;

alter table public.app_config enable row level security;

-- القراءة للجميع (التطبيق يقرأها قبل تسجيل الدخول).
-- ما فيه أي سياسة كتابة: التعديل فقط من لوحة Supabase أو SQL Editor.
drop policy if exists "anyone can read app config" on public.app_config;
create policy "anyone can read app config"
  on public.app_config for select
  to anon, authenticated
  using (true);

revoke insert, update, delete on public.app_config from anon, authenticated;
grant select on public.app_config to anon, authenticated;

commit;

-- للتحقق:
-- select * from public.app_config;

-- ---------------------------------------------------------------------
-- الاستخدام لاحقاً (لا تشغّله الحين):
-- 1) لما تنشر نسخة جديدة رقم بنائها مثلاً 2، وتبي تنبيه اختياري:
--    update public.app_config set android_latest_build = 2,
--      android_download_url = 'https://رابط-التحميل', updated_at = now() where id = 1;
-- 2) لما تبي تجبر الكل على التحديث (قبل المرحلة الثانية مثلاً):
--    update public.app_config set android_min_build = 2, updated_at = now() where id = 1;
-- 3) للتراجع (إيقاف الإجبار فوراً):
--    update public.app_config set android_min_build = 0 where id = 1;
-- ---------------------------------------------------------------------
