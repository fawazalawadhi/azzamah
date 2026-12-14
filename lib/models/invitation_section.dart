/// أقسام صفحة تفاصيل الدعوة - البنية الجديدة المدمجة (بدل 15 قسم صغير
/// منفصل، صارت 6 أقسام كبيرة مدمجة + تأكيد الحضور). كل قسم له خيار خلفية
/// واحد بس (مو لكل جزء بداخله على حدة).
enum SectionType {
  sectionA, // العنوان + الشعر + "يتشرف" + أسماء العائلتين + نص الحضور
  sectionB, // اسم/أسماء العروسين (أو صاحب المناسبة) + نص اختياري تحته
  sectionC, // نص تعريفي + اسم القاعة + التاريخ والوقت
  sectionD, // برنامج الحفل (خط زمني) + قواعد وتعليمات الحفل
  sectionE, // نص + عرض شرائح صور
  sectionF, // معرض صور (حتى 4) + العداد التنازلي
  rsvp, rules, location, gallery, hostNames, dateTime, whatsappContact, countdown, gifts, // تأكيد الحضور
}

extension SectionTypeLabel on SectionType {
  String get arabicLabel {
    switch (this) {
      case SectionType.sectionA:
        return 'الترحيب والأسماء';
      case SectionType.sectionB:
        return 'اسم/أسماء صاحب المناسبة';
      case SectionType.sectionC:
        return 'الموعد والقاعة';
      case SectionType.sectionD:
        return 'برنامج الحفل وقواعده';
      case SectionType.sectionE:
        return 'عرض الصور';
      case SectionType.sectionF:
        return 'معرض الصور والعداد';
      case SectionType.rsvp:
        return 'تأكيد الحضور (RSVP)';
      // القيم الثمانية التالية من البنية القديمة (قبل دمج الـ15 قسم
      // لـ6 أقسام كبيرة) - محتفظين فيها بتعريف الـ enum بس عشان أي دعوة
      // قديمة محفوظة بسوبابيس بمفتاح قسم قديم (مثلاً "gallery") ما يفشل
      // تحليلها بـ SectionTypeLabel.fromKey. **تصحيح فجوة:** كانت ترمي
      // UnimplementedError هنا، فأي دعوة قديمة كذا تكراش فوراً بمجرد ما
      // تُفتح بشاشة التصميم (design_screen.dart يستدعي arabicLabel لكل
      // قسم بالقائمة). نرجع تسمية عامة بدل الكراش - نفس مبدأ
      // buildSectionWidget بالأسفل و_renderSection بمولّد الـHTML.
      case SectionType.rules:
      case SectionType.location:
      case SectionType.gallery:
      case SectionType.hostNames:
      case SectionType.dateTime:
      case SectionType.whatsappContact:
      case SectionType.countdown:
      case SectionType.gifts:
        return 'قسم قديم (غير مدعوم)';
    }
  }

  static SectionType fromKey(String key) =>
      SectionType.values.firstWhere((e) => e.name == key, orElse: () => SectionType.sectionA);
}

/// إعداد قسم واحد داخل الدعوة: هل هو مفعّل، وترتيبه بين باقي الأقسام.
class SectionConfig {
  final SectionType type;
  bool enabled;
  int order;

  SectionConfig({required this.type, this.enabled = true, required this.order});

  SectionConfig copy() => SectionConfig(type: type, enabled: enabled, order: order);

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'enabled': enabled,
        'order': order,
      };

  factory SectionConfig.fromJson(Map<String, dynamic> json) => SectionConfig(
        type: SectionTypeLabel.fromKey(json['type'] as String),
        enabled: json['enabled'] as bool,
        order: json['order'] as int,
      );

  /// الترتيب الافتراضي عند بدء تصميم جديد - بنفس ترتيب الخطة المتفق عليها.
  static List<SectionConfig> defaults() => [
        SectionConfig(type: SectionType.sectionA, order: 0),
        SectionConfig(type: SectionType.sectionB, order: 1),
        SectionConfig(type: SectionType.sectionC, order: 2),
        SectionConfig(type: SectionType.sectionD, order: 3, enabled: false),
        SectionConfig(type: SectionType.sectionE, order: 4, enabled: false),
        SectionConfig(type: SectionType.sectionF, order: 5),
        SectionConfig(type: SectionType.rsvp, order: 6),
      ];
}
