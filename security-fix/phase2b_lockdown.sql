-- =====================================================================
-- عزامة - إصلاحات الأمان: المرحلة 2 (ب) - قفل القراءة المفتوحة
-- =====================================================================
-- شغّلها فقط بعد:
--   1) تشغيل phase2a_functions.sql
--   2) نشر نسخة الويب الجديدة (اللي تستخدم الدوال الجديدة) والتأكد إنها
--      شغالة: فتح دعوة، إرسال رد حضور، دخول الحارس، صفحة تذكرة الضيف.
--
-- وش تسوي:
--   - جدول الضيوف: ما عاد أحد يقدر يقرأه إلا صاحب الدعوة. التذكرة
--     والحارس يشتغلون عبر الدوال (guest_get_ticket و guard_*).
--   - جدول الدعوات:
--       * المسجّل يشوف دعواته هو بس (والمدير يشوف الكل).
--       * الزائر بدون تسجيل ما يقدر يقرأ إلا عمودين: id و slug. هذا عشان
--         صفحات الدعوات القديمة المنشورة (HTML) تبقى تقدر ترسل ردود
--         الحضور، وعداد الدعوات بالصفحة الرئيسية يبقى شغال.
--       * رمز الحارس، محتوى الدعوة، الباقة، المالك: ما عاد ينقرأ.
-- =====================================================================

begin;

-- 1) جدول الضيوف: إلغاء القراءة المفتوحة للجميع
drop policy if exists "anyone with token can view guest" on public.invitation_guests;

-- 2) جدول الدعوات
drop policy if exists "anyone can view published invitations" on public.invitations;

-- المسجّل: دعواته، أو الكل لو مدير
drop policy if exists "owner or admin can view invitations" on public.invitations;
create policy "owner or admin can view invitations"
  on public.invitations for select
  to authenticated
  using (owner_user_id = auth.uid() or public.is_admin());

-- الزائر: صفوف مسموحة لكن أعمدة محدودة (الأعمدة تتحدد بالصلاحيات تحت)
drop policy if exists "anon can look up invitation id by slug" on public.invitations;
create policy "anon can look up invitation id by slug"
  on public.invitations for select
  to anon
  using (true);

revoke select on public.invitations from anon;
grant select (id, slug) on public.invitations to anon;

commit;

-- =====================================================================
-- تحقق (قراءة فقط) - شغّلها بعد التنفيذ:
-- =====================================================================
-- لازم يطلع صفين للدعوات (المالك/المدير، والزائر) وما فيه شي للضيوف غير المالك:
-- select tablename, policyname, roles, cmd from pg_policies
-- where schemaname = 'public' and tablename in ('invitations','invitation_guests')
-- order by 1, 2;

-- =====================================================================
-- تراجع (يرجع الوضع زي ما كان قبل هذا الملف):
-- =====================================================================
-- begin;
-- drop policy if exists "owner or admin can view invitations" on public.invitations;
-- drop policy if exists "anon can look up invitation id by slug" on public.invitations;
-- grant select on public.invitations to anon;
-- create policy "anyone can view published invitations" on public.invitations for select using (true);
-- create policy "anyone with token can view guest" on public.invitation_guests for select using (true);
-- commit;
