import 'template_model.dart' show planTierLabel;

/// يمثّل حدود باقة واحدة (كما تُقرأ من جدول public.plan_limits) - انظر
/// الجدول المرجعي بخطة تنفيذ نظام الباقات. أي قيمة null بحدود العدد
/// (max...) تعني "غير محدود" لهذه الباقة.
/// أقصى عدد صور لمعرض الصور ولعرض الشرائح، بكل الباقات.
const kMaxGalleryImages = 4;
const kMaxSlideshowImages = 4;

class PlanLimits {
  final String tier;
  final int? maxRsvp;

  /// حد قائمة الضيوف (عمود max_guests، المرحلة 13). منفصل عن تذاكر
  /// الباركود: البسيطة والزفاف عندهم قائمة ضيوف للتصدير بدون تذاكر.
  /// null = نرجع لـ[maxQrTickets] (السلوك القديم قبل المرحلة 13).
  final int? maxGuests;
  final int? maxQrTickets;
  final int? maxProgramItems;
  final int? maxRulesLines;
  final int? maxGalleryImages;
  final bool allowSlideshow;

  /// **غير مُستخدَم لأي قرار فعلي بالتطبيق.** أُبقي بالموديل فقط لمطابقة
  /// شكل صف public.plan_limits بقاعدة البيانات. علامة "صنع بواسطة عزّامة"
  /// إجبارية بكل الباقات بلا استثناء (انظر lib/widgets/plan_watermark.dart
  /// و_buildFooter بـ lib/services/html_export/invitation_html_generator.dart)
  /// وهذا الحقل لا يُقرأ بأي منهما بعد الآن. الإخفاء الوحيد الممكن هو
  /// تخصيص الأدمن لدعوة معيّنة ([hideWatermark]).
  final bool allowWatermarkRemoval;
  final bool allowPdf;
  final bool allowGifts;
  final bool allowMusic;
  final bool allowParticles;
  final bool allowLiveCountdown;
  final bool allowGuardGate;

  /// فيديو الكشف على الغلاف (عمود allow_video، المرحلة 13). مقفول على
  /// البسيطة بس. افتراضياً مسموح، عشان قاعدة بيانات ما انشغّل عليها ملف
  /// المرحلة 13 تبقى على سلوكها القديم.
  final bool allowVideo;

  /// اختيار شكل أقسام صفحة الدعوة (عمود allow_section_styles، المرحلة 14 -
  /// security-fix/phase14_section_styles.sql). البسيطة تطلع بشكل واحد ثابت
  /// (الأشكال الافتراضية بـ lib/models/section_styles.dart)، والباقات
  /// الأعلى تختار بحرية.
  final bool allowSectionStyles;

  /// إخفاء "صنع بواسطة عزّامة" لهذي الدعوة بس. ما يجي من plan_limits (العلامة
  /// إجبارية بكل الباقات)، يجي من تخصيص الأدمن للدعوة نفسها
  /// (invitations.hide_watermark، ملف phase22). انظر [withInvitationOverrides].
  final bool hideWatermark;

  const PlanLimits({
    required this.tier,
    this.maxRsvp,
    this.maxGuests,
    this.maxQrTickets,
    this.maxProgramItems,
    this.maxRulesLines,
    this.maxGalleryImages,
    this.allowSlideshow = false,
    this.allowWatermarkRemoval = false,
    this.allowPdf = false,
    this.allowGifts = false,
    this.allowMusic = false,
    this.allowParticles = false,
    this.allowLiveCountdown = false,
    this.allowGuardGate = false,
    this.allowVideo = true,
    this.allowSectionStyles = true,
    this.hideWatermark = false,
  });

  /// حدود الباقة بعد تخصيص الأدمن لدعوة وحدة (phase22):
  /// [qrTickets] عدد التذاكر/الضيوف لهذي الدعوة بدل حد الباقة (null = حسب
  /// الباقة)، ولو أكبر من صفر تنفتح التذاكر والحارس حتى لو الباقة ما فيها.
  /// [hideWatermark] يشيل "صنع بواسطة عزّامة" من هذي الدعوة.
  /// نفس القواعد يطبّقها السيرفر (azz_invitation_qr_cap وأخواتها).
  PlanLimits withInvitationOverrides({int? qrTickets, bool hideWatermark = false}) {
    if (qrTickets == null && !hideWatermark) return this;
    final q = qrTickets;
    return PlanLimits(
      tier: tier,
      maxRsvp: maxRsvp,
      maxGuests: q ?? maxGuests,
      maxQrTickets: q ?? maxQrTickets,
      maxProgramItems: maxProgramItems,
      maxRulesLines: maxRulesLines,
      maxGalleryImages: maxGalleryImages,
      allowSlideshow: allowSlideshow,
      allowWatermarkRemoval: allowWatermarkRemoval,
      allowPdf: allowPdf,
      allowGifts: allowGifts,
      allowMusic: allowMusic,
      allowParticles: allowParticles,
      allowLiveCountdown: allowLiveCountdown,
      allowGuardGate: allowGuardGate || (q != null && q > 0),
      allowVideo: allowVideo,
      allowSectionStyles: allowSectionStyles,
      hideWatermark: hideWatermark,
    );
  }

  /// يقرأ تخصيص الأدمن من صف دعوة (أعمدة phase22) ويطبّقه. صف ما فيه
  /// الأعمدة (قبل تشغيل الملف) يرجّع نفس الحدود.
  PlanLimits withOverridesFromRow(Map? row) {
    if (row == null) return this;
    final q = row['max_qr_tickets_override'];
    return withInvitationOverrides(
      qrTickets: q is num ? q.toInt() : null,
      hideWatermark: row['hide_watermark'] == true,
    );
  }

  /// الحد الفعلي لقائمة الضيوف: [maxGuests] لو موجود، وإلا عدد التذاكر.
  int? get guestListCap => maxGuests ?? maxQrTickets;

  /// هل الباقة فيها تذاكر باركود للضيوف؟ (null = بدون حد = فيها)
  bool get hasQrTickets => (maxQrTickets ?? 1) > 0;

  /// القيم الافتراضية للباقة المجانية - تُستخدم كحد أدنى آمن قبل ما يوصل
  /// رد فعلي من قاعدة البيانات (مثلاً أول فتح لشاشة التصميم)، وكخط دفاع
  /// أخير لو فشل الاتصال. مطابقة تماماً للجدول المرجعي بخطة التنفيذ.
  factory PlanLimits.free() => const PlanLimits(
        tier: 'free',
        maxRsvp: 5,
        maxQrTickets: 0,
        maxProgramItems: 2,
        maxRulesLines: 3,
        maxGalleryImages: 0,
        allowSlideshow: false,
        allowWatermarkRemoval: false,
        allowPdf: false,
        allowGifts: false,
        allowMusic: false,
        allowParticles: false,
        allowLiveCountdown: false,
        allowGuardGate: false,
        allowSectionStyles: false,
      );

  /// أعلى باقة (كل شيء مفتوح/غير محدود) - مطابقة تماماً لصف 'professional'
  /// بالجدول المرجعي. تُستخدم فقط لتوليد صفحات معاينة القوالب العامة
  /// (TemplateProvider) اللي ما ترتبط بمستخدم/باقة فعلية بالأساس - الهدف
  /// عرض إمكانيات القالب كاملة بصفحة المعاينة التسويقية، مو تطبيق قيود
  /// باقة معيّنة.
  factory PlanLimits.professional() => const PlanLimits(
        tier: 'professional',
        maxRsvp: 300,
        maxGuests: 300,
        maxQrTickets: 300,
        maxProgramItems: null,
        maxRulesLines: null,
        maxGalleryImages: null,
        allowSlideshow: true,
        allowWatermarkRemoval: false,
        allowPdf: true,
        allowGifts: true,
        allowMusic: true,
        allowParticles: true,
        allowLiveCountdown: true,
        allowGuardGate: true,
        allowVideo: true,
        allowSectionStyles: true,
      );

  factory PlanLimits.fromJson(Map<String, dynamic> json) => PlanLimits(
        tier: json['tier'] as String? ?? 'free',
        maxRsvp: json['max_rsvp'] as int?,
        maxGuests: json['max_guests'] as int?,
        maxQrTickets: json['max_qr_tickets'] as int?,
        maxProgramItems: json['max_program_items'] as int?,
        maxRulesLines: json['max_rules_lines'] as int?,
        maxGalleryImages: json['max_gallery_images'] as int?,
        allowSlideshow: json['allow_slideshow'] as bool? ?? false,
        allowWatermarkRemoval: json['allow_watermark_removal'] as bool? ?? false,
        allowPdf: json['allow_pdf'] as bool? ?? false,
        allowGifts: json['allow_gifts'] as bool? ?? false,
        allowMusic: json['allow_music'] as bool? ?? false,
        allowParticles: json['allow_particles'] as bool? ?? false,
        allowLiveCountdown: json['allow_live_countdown'] as bool? ?? false,
        allowGuardGate: json['allow_guard_gate'] as bool? ?? false,
        allowVideo: json['allow_video'] as bool? ?? true,
        // قاعدة بيانات ما انشغّل عليها ملف المرحلة 14: نقفلها على البسيطة
        // (والمجانية القديمة) ونفتحها لما فوقها، نفس اللي يسويه الملف.
        allowSectionStyles: json['allow_section_styles'] as bool? ??
            !const {'free', 'standard'}.contains(json['tier'] as String? ?? 'free'),
      );

  // اسم الباقة بالعربي انتقل لـkPlanTierLabels/planTierLabel() الموحّدة
  // بtemplate_model.dart - كانت هذي خريطة محلية مطابقة تماماً، أُبقيت هنا
  // فقط كواجهة getter مختصرة (PlanLimits.arabicLabel) بدل حذفها بالكامل
  // من كل أماكن استخدامها.
  String get arabicLabel => planTierLabel(tier);
}
