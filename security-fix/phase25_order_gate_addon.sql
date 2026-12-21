-- =====================================================================
-- عزّامة - المرحلة 25: رحلة طلب وحدة، والبوابة إضافة على أي باقة
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- الترتيب: بعد phase12 (فتح الدعوة) و phase22 (تخصيص التذاكر).
--
-- وش يسوي:
--   1) invitations.requested_gate: العميل أضاف بوابة الحارس على البسيطة.
--      (الزفاف مع البوابة ينحفظ مثل قبل: requested_plan_tier = 'professional').
--   2) invitations.upgrade_requested_at: العميل طلب ترقية دعوة مدفوعة
--      (من البسيطة للزفاف، أو إضافة البوابة). الأدمن يشوفها بقائمة
--      "بانتظار الدفع والترقيات" ويفعّلها بعد ما يوصل الفرق.
--   3) admin_activate_order: الأدمن يفعّل الطلب بالباقة والبوابة بخطوة وحدة:
--        البسيطة            -> standard، بدون تذاكر
--        البسيطة + البوابة   -> standard + تخصيص 50 تذكرة (والحارس)
--        الزفاف             -> plus، بدون تذاكر
--        الزفاف + البوابة    -> professional (300 تذكرة)
--      ويفعّل الدفع، ويمسح طلب الترقية، ويسجّل بسجل الفتح.
--   4) التصميم ما ينحذف لما تنزل الباقة: تريغرات phase14 و phase15 كانت
--      تشيل أشكال الأقسام وزر PDF من draft_json لو الباقة ما تسمح. الحين
--      القالب واحد والباقة تحدد شكله، فالتصميم ينحفظ كامل وصفحة الضيف
--      تخفي اللي فوق الباقة (التطبيق والموقع يولّدونها بحدود الباقة).
--      لو العميل رقّى للزفاف، يرجع كل شي مثل ما صممه.
--
--   5) سعر إضافة البوابة 5,000 ريال يمني قديم (+50 سعودي): سعر الإضافة
--      = سعر professional ناقص سعر plus، فالزفاف مع البوابة يصير
--      13,000 يمني (110 سعودي يبقى). البسيطة مع البوابة 3,500 + 5,000.
--
-- ما تغيّر: حدود الباقات والقوالب وأسعار البسيطة والزفاف والعروض.
-- لو غيّرت سعر الزفاف بعدين من لوحة الأسعار، عدّل سعر professional
-- معه عشان تبقى الإضافة 5,000.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1) و 2) الأعمدة الجديدة (العميل يقدر يكتبها على دعوته، مثل
--    requested_plan_tier؛ الباقة الفعلية والتذاكر يحددها الأدمن بس).
-- ---------------------------------------------------------------------
alter table public.invitations add column if not exists requested_gate boolean;
alter table public.invitations add column if not exists upgrade_requested_at timestamptz;

comment on column public.invitations.requested_gate is 'العميل أضاف بوابة الحارس والتذاكر على البسيطة';
comment on column public.invitations.upgrade_requested_at is 'العميل طلب ترقية دعوة مدفوعة، والأدمن لسه ما فعّلها';

-- ---------------------------------------------------------------------
-- 3) تفعيل الطلب (أول دفع أو ترقية)
-- ---------------------------------------------------------------------
create or replace function public.admin_activate_order(p_reference_code text, p_base text, p_gate boolean)
returns table(invitation_id uuid, slug text, plan_tier text, max_qr_tickets_override int)
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_slug text;
  v_tier text;
  v_current int;
  v_tickets int;
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط';
  end if;

  if p_base is null or p_base not in ('standard', 'plus') then
    raise exception 'اختر البسيطة أو الزفاف';
  end if;

  v_tier := case when p_base = 'plus' and coalesce(p_gate, false) then 'professional' else p_base end;

  select i.id, i.slug, i.max_qr_tickets_override into v_id, v_slug, v_current
  from public.invitations i
  where i.reference_code = trim(p_reference_code)
  for update;

  if v_id is null then
    raise exception 'لا توجد دعوة بهذا الرقم المرجعي';
  end if;

  -- التذاكر: البسيطة مع البوابة = حد ضيوف البسيطة (50) أو تخصيص الأدمن
  -- الأكبر لو موجود. بدون بوابة = بدون تذاكر. الزفاف مع البوابة: باقة
  -- professional فيها 300، ونبقي تخصيص الأدمن لو كان معطيها أكثر.
  if coalesce(p_gate, false) and p_base = 'standard' then
    select coalesce(pl.max_guests, 50) into v_tickets from public.plan_limits pl where pl.tier = 'standard';
    v_tickets := greatest(coalesce(v_tickets, 50), coalesce(v_current, 0));
  elsif coalesce(p_gate, false) then
    v_tickets := v_current;
  else
    v_tickets := null;
  end if;

  -- الباقة أولاً (تريغر phase6 يفعّل الدفع)، وبعدها نتأكد من الحالة نفسها.
  update public.invitations i
     set plan_tier = v_tier,
         max_qr_tickets_override = v_tickets,
         upgrade_requested_at = null,
         requested_plan_tier = v_tier,
         requested_gate = coalesce(p_gate, false)
   where i.id = v_id;
  begin
    execute 'update public.invitations set payment_status = ''active'' where id = $1' using v_id;
  exception when undefined_column then
    null;
  end;

  insert into public.invitation_open_log(invitation_id, reference_code, plan_tier, opened_by)
  values (v_id, trim(p_reference_code), v_tier || case when coalesce(p_gate, false) and p_base = 'standard' then '+gate' else '' end, auth.uid());

  return query select v_id, v_slug, v_tier, v_tickets;
end;
$$;

revoke all on function public.admin_activate_order(text, text, boolean) from public, anon;
grant execute on function public.admin_activate_order(text, text, boolean) to authenticated;

-- ---------------------------------------------------------------------
-- 4) التصميم يبقى كامل لما تنزل الباقة (الصفحة تخفي، ما تحذف)
-- ---------------------------------------------------------------------
drop trigger if exists trg_d_section_styles on public.invitations;
drop trigger if exists trg_e_pdf_by_plan on public.invitations;

-- ---------------------------------------------------------------------
-- 5) سعر إضافة البوابة: 5,000 يمني (الزفاف 8,000 + 5,000 = 13,000)
-- ---------------------------------------------------------------------
update public.plan_limits
   set price_sar = 13000, price_saudi = 110
 where tier = 'professional'
   and (price_sar is distinct from 13000 or price_saudi is distinct from 110);

commit;

-- ---------------------------------------------------------------------
-- للتأكد بعد التشغيل:
-- select tier, price_sar, price_saudi from public.plan_limits order by price_sar;
-- select column_name from information_schema.columns
--  where table_name = 'invitations' and column_name in ('requested_gate', 'upgrade_requested_at');
-- select proname from pg_proc where proname = 'admin_activate_order';
--
-- للتراجع (يرجع حذف الأشكال وزر PDF من التصميم بالسيرفر):
-- شغّل ملفي phase14_section_styles.sql و phase15_pdf_by_plan.sql من جديد.
-- drop function if exists public.admin_activate_order(text, text, boolean);
-- ---------------------------------------------------------------------
