// للأدمن وهو يصمم قالب لباقة معيّنة: وش المقفول بهذي الباقة وأي باقة
// تفتحه، ووش اللي بالتصميم أكبر من الباقة (لازم يتشال قبل حفظ القالب).
import 'invitation_draft.dart';
import 'invitation_section.dart';
import 'plan_limits.dart';
import 'section_styles.dart';

/// ميزة مقفولة بالباقة الحالية، و[unlockTier] أقل باقة تفتحها.
class LockedFeature {
  final String label;
  final String unlockTier;
  const LockedFeature(this.label, this.unlockTier);
}

/// المقفول بحدود [l]. الباقة اللي تفتح كل ميزة حسب جدول الأسعار
/// (security-fix/phase13_new_pricing.sql): الزفاف تفتح الوسائط والأشكال
/// والأعداد المفتوحة، والبوابة تفتح التذاكر والحارس.
List<LockedFeature> lockedFeatures(PlanLimits l) => [
      if (!l.allowVideo) const LockedFeature('فيديو الدعوة', 'plus'),
      if (!l.allowSlideshow) const LockedFeature('عرض الصور', 'plus'),
      if (!l.allowSectionStyles) const LockedFeature('أشكال الأقسام', 'plus'),
      if (!l.allowPdf) const LockedFeature('PDF وخلفيات الأقسام', 'plus'),
      if (l.maxProgramItems != null) LockedFeature('أكثر من ${l.maxProgramItems} فقرات بالبرنامج', 'plus'),
      if (l.maxRulesLines != null) LockedFeature('أكثر من ${l.maxRulesLines} تعليمات', 'plus'),
      if (l.maxGalleryImages != null) LockedFeature('أكثر من ${l.maxGalleryImages} صور بالمعرض', 'plus'),
      if (!l.allowMusic) const LockedFeature('الموسيقى', 'standard'),
      if (!l.allowParticles) const LockedFeature('التأثيرات المتساقطة', 'standard'),
      if (!l.allowGifts) const LockedFeature('الهدايا', 'standard'),
      if (!l.hasQrTickets || !l.allowGuardGate) const LockedFeature('تذاكر الباركود والحارس', 'professional'),
    ];

/// ملخص قصير لحدود الباقة يطلع بشريط المحرر.
String planLimitsSummary(PlanLimits l) {
  String n(int? v, String unit) => v == null ? '$unit بدون حد' : '$v $unit';
  return [
    n(l.maxGalleryImages, 'صور'),
    n(l.maxProgramItems, 'فقرات'),
    n(l.maxRulesLines, 'تعليمات'),
    l.allowVideo ? 'فيديو' : 'بدون فيديو',
  ].join(' · ');
}

/// اللي بالتصميم ومو مسموح بباقة [l]. فاضية = القالب مناسب للباقة.
List<String> featuresAbovePlan(InvitationDraft d, PlanLimits l) {
  bool enabled(SectionType t) => d.sections.any((s) => s.type == t && s.enabled);
  final out = <String>[];
  if (!l.allowVideo && (d.revealVideoPath ?? '').trim().isNotEmpty) out.add('فيديو الدعوة');
  if (!l.allowSlideshow && enabled(SectionType.sectionE) && d.slideshowImagePaths.isNotEmpty) out.add('عرض الصور');
  if (!l.allowSectionStyles &&
      d.sectionStyles.entries.any((e) {
        final g = SectionStyles.groups.where((g) => g.key == e.key);
        return g.isNotEmpty && g.first.isValid(e.value) && e.value != g.first.defaultId;
      })) {
    out.add('أشكال الأقسام (ترجع للشكل الأساسي)');
  }
  if (!l.allowPdf) {
    // صورة الخلفية العامة متاحة لكل الباقات، خلفيات الأقسام بس مدفوعة.
    if (d.sectionBackgroundImage.isNotEmpty) out.add('صور خلفيات الأقسام');
    if (d.showPdfButton) out.add('زر PDF');
  }
  final mp = l.maxProgramItems;
  if (mp != null && d.programItems.length > mp) out.add('البرنامج فيه ${d.programItems.length} فقرات والحد $mp');
  final mr = l.maxRulesLines;
  if (mr != null && d.rulesList.length > mr) out.add('التعليمات فيها ${d.rulesList.length} والحد $mr');
  final mg = l.maxGalleryImages;
  if (mg != null && d.galleryImagePaths.length > mg) out.add('المعرض فيه ${d.galleryImagePaths.length} صور والحد $mg');
  if (!l.allowMusic && d.backgroundAudioEnabled && (d.backgroundAudioPath ?? '').isNotEmpty) out.add('الموسيقى');
  if (!l.allowParticles && d.fallingAnimationEnabled) out.add('التأثيرات المتساقطة');
  if (!l.allowGifts && (d.giftAccountsText ?? '').trim().isNotEmpty) out.add('الهدايا');
  return out;
}
