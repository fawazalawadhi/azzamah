-- =====================================================================
-- عزامة - المرحلة 10: علامة "صنع بواسطة عزّامة" إجبارية بكل الباقات
-- =====================================================================
-- الفكرة:
--   * ما فيه أي باقة تشيل العلامة. قبل هذا الملف كانت الباقات المدفوعة
--     (الأساسية، بلس، برو) مسجّلة بأنها تسمح بإزالتها.
--   * هذا الملف يقفل الخيار في كل الباقات، ويضيف قيد يمنع رجوعه لاحقاً
--     من أي مكان.
--
-- التطبيق يشتغل قبل وبعد هذا الملف (التطبيق نفسه صار يطلّع العلامة
-- دائماً بغض النظر عن القيمة).
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- =====================================================================

begin;

update public.plan_limits
   set allow_watermark_removal = false
 where allow_watermark_removal is distinct from false;

alter table public.plan_limits
  drop constraint if exists plan_limits_watermark_always;
alter table public.plan_limits
  add constraint plan_limits_watermark_always
  check (allow_watermark_removal = false);

commit;

-- تحقق (اختياري): لازم يطلع كل الباقات false
-- select tier, allow_watermark_removal from public.plan_limits order by price_sar;
