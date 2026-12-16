-- =====================================================================
-- عزامة - المرحلة 11: ما فيه نشر مجاني
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين.
--
-- وش يسوي:
--   1) أي دعوة جديدة من التطبيق أو الموقع بدون باقة مدفوعة تنحفظ
--      "بانتظار الدفع" بالباقة المطلوبة (أقلها الأساسية)، حتى لو التطبيق
--      القديم أرسلها بدون هالحالة. الشريك يبقى ياخذ باقته فوراً (phase9)،
--      والأدمن ما يتأثر.
--   2) رفع أو تحديث صفحة الضيف (مخزن invitations-html) ممنوع لأي دعوة
--      بانتظار الدفع. لما الأدمن يعطيها باقة (شاشة الباقات)، حالتها تصير
--      مفعّلة (phase6)، وصاحبها يضغط نشر وينفتح رابطها.
--      حذف الصفحة يبقى لصاحبها مثل قبل.
--
-- الدعوات المجانية القديمة (انتشرت قبل هذا الملف):
--   تبقى شغّالة لضيوفها، وصاحبها يقدر يعدّلها، بحدود المجانية نفسها.
--   ما ينضاف أي جديد. لو تبي تقفل تعديلها بعد (تبقى مفتوحة للضيوف بس
--   صاحبها ما يقدر يحدّثها إلا بعد ما يدفع)، شيل علامة التعليق من السطر
--   المكتوب عليه [قفل القديم] تحت.
--
-- الأسماء والأسعار والحدود ما تتغير. صف 'free' في plan_limits يبقى لأن
-- الدعوات القديمة تعتمد عليه.
--
-- الترتيب: بعد phase1 و phase6 و phase9. التطبيق القديم يبقى يشتغل:
-- النشر الجديد منه ينحفظ بانتظار الدفع بدل ما ينفتح مجاناً.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1) الدعوة الجديدة بدون باقة مدفوعة = بانتظار الدفع
-- ---------------------------------------------------------------------
-- بدون security definer عمداً، عشان is_client_request() تعرف إن الطلب
-- جاي من التطبيق (نفس أسلوب phase1 و phase9). الاسم يبدأ بـ trg_c عشان
-- يشتغل بعد trg_a (حماية الأعمدة) و trg_b (باقة الشريك).
create or replace function public.azz_no_free_invitation()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_requested text;
begin
  if not public.is_client_request() then
    return new; -- من SQL Editor أو دوال الأدمن: بدون تدخل
  end if;

  if public.azz_is_admin() then
    return new; -- الأدمن يحدد باقة العميل من شاشة الباقات
  end if;

  if coalesce(new.plan_tier, 'free') <> 'free' then
    return new; -- باقة مدفوعة (مثلاً شريك)
  end if;

  v_requested := to_jsonb(new) ->> 'requested_plan_tier';
  if v_requested is null or v_requested not in ('standard', 'plus', 'professional') then
    v_requested := 'standard';
  end if;

  new := jsonb_populate_record(new, jsonb_build_object(
    'payment_status', 'pending',
    'requested_plan_tier', v_requested
  ));
  return new;
end;
$$;

drop trigger if exists trg_c_no_free_invitation on public.invitations;
create trigger trg_c_no_free_invitation
  before insert on public.invitations
  for each row execute function public.azz_no_free_invitation();

-- ---------------------------------------------------------------------
-- 2) صفحة الضيف ما تنرفع لدعوة بانتظار الدفع
-- ---------------------------------------------------------------------
create or replace function public.can_publish_page_file(p_name text)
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
             -- بانتظار الدفع = ما فيه صفحة للضيوف
             and not (
               coalesce(to_jsonb(i) ->> 'payment_status', '') = 'pending'
               and coalesce(i.plan_tier, 'free') = 'free'
             )
             -- [قفل القديم] شيل "--" من السطر الجاي عشان المجانية القديمة ما تنعدّل:
             -- and coalesce(i.plan_tier, 'free') <> 'free'
         )
       )
     );
$$;
revoke all on function public.can_publish_page_file(text) from public;
grant execute on function public.can_publish_page_file(text) to authenticated;

drop policy if exists "رفع صفحة الدعوة - صاحبها" on storage.objects;
create policy "رفع صفحة الدعوة - صاحبها"
on storage.objects for insert
to authenticated
with check (bucket_id = 'invitations-html' and public.can_publish_page_file(name));

drop policy if exists "تحديث صفحة الدعوة - صاحبها" on storage.objects;
create policy "تحديث صفحة الدعوة - صاحبها"
on storage.objects for update
to authenticated
using (bucket_id = 'invitations-html' and public.can_publish_page_file(name))
with check (bucket_id = 'invitations-html' and public.can_publish_page_file(name));

-- سياسة الحذف "حذف صفحة الدعوة - صاحبها" من phase6 تبقى كما هي.

commit;

-- =====================================================================
-- للاطلاع بس (ما يغيّر شي): كم دعوة مجانية قديمة منشورة الحين؟
-- شغّله بعد الملف أو قبله.
-- =====================================================================
-- select
--   count(*) filter (where coalesce(plan_tier, 'free') = 'free'
--                      and coalesce(to_jsonb(i) ->> 'payment_status', '') <> 'pending') as free_live,
--   count(*) filter (where coalesce(to_jsonb(i) ->> 'payment_status', '') = 'pending'
--                      and coalesce(plan_tier, 'free') = 'free') as awaiting_payment,
--   count(*) filter (where coalesce(plan_tier, 'free') <> 'free') as paid
-- from public.invitations i;

-- =====================================================================
-- التراجع (لو احتجت ترجع النشر المجاني):
-- =====================================================================
-- drop trigger if exists trg_c_no_free_invitation on public.invitations;
-- drop policy if exists "رفع صفحة الدعوة - صاحبها" on storage.objects;
-- create policy "رفع صفحة الدعوة - صاحبها" on storage.objects for insert to authenticated
--   with check (bucket_id = 'invitations-html' and public.can_write_page_file(name));
-- drop policy if exists "تحديث صفحة الدعوة - صاحبها" on storage.objects;
-- create policy "تحديث صفحة الدعوة - صاحبها" on storage.objects for update to authenticated
--   using (bucket_id = 'invitations-html' and public.can_write_page_file(name))
--   with check (bucket_id = 'invitations-html' and public.can_write_page_file(name));
