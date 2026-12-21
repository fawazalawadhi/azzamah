-- =====================================================================
-- عزامة - تنظيف قالب «دبل تو A010» (اختياري)
-- =====================================================================
-- القالب فيه بيانات دعوة وحدة بعينها (العائلة والقاعة واسم الختام ورابط
-- الخريطة ورقم واتساب عزّامة). هذا يفضّيها، فالعميل يبدأ بخانات فاضية
-- وتطلع له الأمثلة الرمادية. ما يلمس التصميم ولا الصور ولا الألوان.
--
-- شغّل أول سطر select تشوف القالب، وبعدين شغّل الباقي.
-- برنامج الحفل (فيه أوقات 05:00 ص و07:00 ص) ما ينلمس هنا: عدّله من
-- شاشة القوالب بالتطبيق لو تبي.
-- =====================================================================

-- 1) شوف القالب قبل
select id, name,
       draft_json ->> 'hostFamilyLine1' as family,
       draft_json ->> 'locationText' as hall,
       draft_json ->> 'closingNamesText' as closing,
       draft_json ->> 'whatsappNumber' as whatsapp
from public.templates
where name like '%A010%';

-- 2) فضّي البيانات الشخصية
update public.templates
   set draft_json = draft_json || jsonb_build_object(
         'hostFamilyLine1', '',
         'hostFamilyLine2', '',
         'locationText', '',
         'locationMapUrl', '',
         'closingNamesText', '',
         'whatsappNumber', ''
       )
 where name like '%A010%'
   and coalesce(is_system_template, false);
