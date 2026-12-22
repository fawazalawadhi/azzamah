-- =====================================================================
-- عزّامة - المرحلة 26: سعر إضافة البوابة حسب الباقة
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- الترتيب: بعد phase23 (الأسعار والعروض) و phase25 (البوابة إضافة).
--
-- وش يسوي:
--   1) عمودين جديدين في plan_limits على صف الباقة الأساسية:
--        gate_addon_yer   : سعر إضافة البوابة بالريال اليمني القديم
--        gate_addon_saudi : سعر إضافة البوابة بالريال السعودي
--      البسيطة (standard): +3,000 يمني · +25 سعودي (مع 50 تذكرة)
--      الزفاف  (plus)    : +5,000 يمني · +40 سعودي (مع 300 تذكرة)
--      الموقع والتطبيق يقرونها من plan_limits مثل باقي الأسعار.
--   2) صف professional (الزفاف + البوابة) يبقى مطابق تلقائياً:
--      سعره = سعر الزفاف الرسمي + إضافة الزفاف (8,000 + 5,000 = 13,000،
--      و 60 + 40 = 100 سعودي). تريغر يحدّثه لما يتغيّر سعر الزفاف أو إضافته.
--   3) admin_set_gate_addon: الأدمن يعدّل سعر الإضافة لكل باقة من لوحة
--      الأسعار في التطبيق.
--
-- ما تغيّر: سعر البسيطة والزفاف والعروض وحدود الباقات والدعوات.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.azz_is_admin()') is null then
    raise exception 'شغّل phase6_pages_payments_sounds.sql قبل هذا الملف';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'plan_limits' and column_name = 'price_saudi') then
    raise exception 'شغّل phase22_admin_plan_social_prices.sql قبل هذا الملف';
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- 1) أعمدة سعر الإضافة
-- ---------------------------------------------------------------------
alter table public.plan_limits add column if not exists gate_addon_yer int;
alter table public.plan_limits add column if not exists gate_addon_saudi int;

comment on column public.plan_limits.gate_addon_yer is 'سعر إضافة البوابة على هذي الباقة (ريال يمني قديم)';
comment on column public.plan_limits.gate_addon_saudi is 'سعر إضافة البوابة على هذي الباقة (ريال سعودي)';

update public.plan_limits set gate_addon_yer = 3000, gate_addon_saudi = 25
 where tier = 'standard' and (gate_addon_yer is distinct from 3000 or gate_addon_saudi is distinct from 25);
update public.plan_limits set gate_addon_yer = 5000, gate_addon_saudi = 40
 where tier = 'plus' and (gate_addon_yer is distinct from 5000 or gate_addon_saudi is distinct from 40);

-- ---------------------------------------------------------------------
-- 2) الزفاف + البوابة = الزفاف + إضافة الزفاف (دايماً)
-- ---------------------------------------------------------------------
create or replace function public.azz_sync_professional_price()
returns void
language sql
security definer
set search_path = public
as $$
  update public.plan_limits pro
     set price_sar = p.price_sar + p.gate_addon_yer,
         price_saudi = p.price_saudi + p.gate_addon_saudi
    from public.plan_limits p
   where pro.tier = 'professional' and p.tier = 'plus'
     and p.gate_addon_yer is not null and p.gate_addon_saudi is not null
     and (pro.price_sar is distinct from p.price_sar + p.gate_addon_yer
          or pro.price_saudi is distinct from p.price_saudi + p.gate_addon_saudi);
$$;

revoke all on function public.azz_sync_professional_price() from public, anon, authenticated;

create or replace function public.azz_trg_sync_professional_price()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.tier = 'plus' then
    perform public.azz_sync_professional_price();
  end if;
  return null;
end;
$$;

drop trigger if exists trg_sync_professional_price on public.plan_limits;
create trigger trg_sync_professional_price
  after insert or update of price_sar, price_saudi, gate_addon_yer, gate_addon_saudi on public.plan_limits
  for each row execute function public.azz_trg_sync_professional_price();

select public.azz_sync_professional_price();

-- ---------------------------------------------------------------------
-- 3) الأدمن يعدّل سعر الإضافة
-- ---------------------------------------------------------------------
create or replace function public.admin_set_gate_addon(p_base text, p_yer int, p_saudi int)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح';
  end if;
  if p_base not in ('standard', 'plus') then
    raise exception 'الباقة لازم البسيطة أو الزفاف';
  end if;
  if p_yer is null or p_yer < 1 or p_saudi is null or p_saudi < 1 then
    raise exception 'اكتب سعر الإضافة بالعملتين';
  end if;
  update public.plan_limits set gate_addon_yer = p_yer, gate_addon_saudi = p_saudi where tier = p_base;
end;
$$;

revoke all on function public.admin_set_gate_addon(text, int, int) from public, anon;
grant execute on function public.admin_set_gate_addon(text, int, int) to authenticated;

commit;

-- ---------------------------------------------------------------------
-- للتأكد بعد التشغيل (لازم: standard 3000/25، plus 5000/40، professional 13000/100):
-- select tier, price_sar, price_saudi, gate_addon_yer, gate_addon_saudi
--   from public.plan_limits order by price_sar;
-- ---------------------------------------------------------------------
