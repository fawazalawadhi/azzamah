-- =====================================================================
-- عزّامة - المرحلة 26: سعر إضافة البوابة (الباركود) 40 ريال سعودي
-- =====================================================================
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- الترتيب: بعد phase22 (عمود price_saudi) و phase25 (البوابة إضافة).
--
-- سعر الإضافة = سعر professional (الزفاف + البوابة) ناقص سعر plus (الزفاف).
-- الموقع والتطبيق يحسبونه من هالجدول، فيكفي نعدّل سعر professional:
--   professional بالسعودي = سعر الزفاف بالسعودي + 40  (يعني 100 لو الزفاف 60)
--
-- ما تغيّر: الريال اليمني (الإضافة تبقى 5,000، والزفاف مع البوابة 13,000)،
-- وأسعار البسيطة والزفاف والعروض.
-- لو تبي تغيّر اليمني بعدين: عدّل price_sar حق professional من لوحة الأسعار
-- (الإضافة = professional ناقص plus).
-- =====================================================================

begin;

update public.plan_limits p
set price_saudi = plus.price_saudi + 40
from public.plan_limits plus
where p.tier = 'professional'
  and plus.tier = 'plus'
  and plus.price_saudi is not null
  and p.price_saudi is distinct from plus.price_saudi + 40;

-- لو فيه عرض مفعّل على professional بالسعودي، نخليه بنفس الفرق (40 فوق
-- سعر الزفاف الحالي، بالعرض لو الزفاف عليه عرض).
update public.plan_limits p
set offer_price_saudi =
      case when plus.offer_active is true and plus.offer_price_saudi is not null
           then plus.offer_price_saudi else plus.price_saudi end + 40
from public.plan_limits plus
where p.tier = 'professional'
  and plus.tier = 'plus'
  and p.offer_active is true
  and p.offer_price_saudi is not null;

commit;

-- تأكد: لازم يطلع addon_saudi = 40 و addon_yer = 5000
select pro.price_saudi as wedding_gate_saudi,
       pro.price_saudi - plus.price_saudi as addon_saudi,
       pro.price_sar - plus.price_sar as addon_yer
from public.plan_limits pro, public.plan_limits plus
where pro.tier = 'professional' and plus.tier = 'plus';
