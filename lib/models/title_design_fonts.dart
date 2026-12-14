/// خطوط زخرفية جاهزة (Dingbat Fonts) خاصة بـ"تصميم العنوان الرئيسي".
///
/// الفكرة: كل خط من هذي الخطوط فيه 52 حرف إنجليزي (a-z ثم A-Z)، وكل حرف
/// مربوط داخل ملف الخط نفسه بتصميم عربي كامل مرسوم بالكامل (كلمة أو عبارة
/// زي "أهلاً وسهلاً" أو "دعوة زواج") - مو حرف عربي متغيّر. يعني التصميم
/// المختار = (اسم عائلة الخط + الحرف) فقط، والعبارة نفسها ثابتة جوّه الخط.
///
/// هذا الملف لا علاقة له بـ AppFonts (lib/theme/app_fonts.dart) اللي فيها
/// خطوط عادية للنصوص الحرة (الأسماء، العناوين، الفقرات) - هذي هنا فقط لمعرض
/// "اختر تصميم للعنوان".
///
/// -------- كيف تضيف خط زخرفي جديد وصلك --------
/// 1) حط ملف الخط داخل: assets/fonts/title_designs/<اسم-الخط>/Regular.ttf
///    (أو .otf - نفس أسلوب باقي الخطوط المحلية بالمشروع)
/// 2) سجّله بـ pubspec.yaml تحت قسم fonts: بنفس أسلوب الخطوط المحلية
///    الموجودة حالياً (مثال: Safwan، Al-Awwal...)، بس بعائلة اسمها مميز
///    زي: TitleDesign1, TitleDesign2... (لازم يطابق family اللي بتحطه هنا)
/// 3) ضيف سطر جديد بقائمة [TitleDesignFonts.sections] بالأسفل، وحط له
///    عنوان قسم واضح بالعربي (يظهر بالمعرض) + اسم العائلة اللي سجّلته بالخطوة 2.
/// 4) لو الخط ما يغطي كل الـ52 حرف (بعض الخطوط الزخرفية أقل)، مرّر
///    availableGlyphs بنفس الـTitleDesignFontSection بدل الاعتماد على
///    القائمة الافتراضية الكاملة.
class TitleDesignFontSection {
  /// عنوان القسم كما يظهر بالمعرض (مثال: "تصاميم 1"، "تصاميم أهلاً وسهلاً"...)
  final String label;

  /// اسم عائلة الخط كما هو مسجّل بالضبط بـ pubspec.yaml
  final String fontFamily;

  /// الحروف المتاحة فعلياً بهذا الخط (افتراضياً كل الـ52: a-z ثم A-Z).
  /// لو خط معيّن ما يغطي كلها، مرّر قائمة أقصر هنا.
  final List<String> availableGlyphs;

  const TitleDesignFontSection({
    required this.label,
    required this.fontFamily,
    this.availableGlyphs = TitleDesignFontSection.allGlyphs,
  });

  /// كل الحروف الـ52 بالترتيب: a-z ثم A-Z
  static const List<String> allGlyphs = [
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
    'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];
}

class TitleDesignFonts {
  TitleDesignFonts._();

  /// كل عنصر هنا = ملف خط زخرفي واحد = قسم مستقل بمعرض "اختر تصميم للعنوان".
  /// ضيف أي خط جديد يوصل لاحقاً بنفس الطريقة الموضحة بالتعليق أعلى الملف.

  /// خط "شهادات شكر وتقدير" فيه رسومات فعلية بس للحروف a-x الصغيرة
  /// (تأكدت بفحص ملف الخط مباشرة) - y وz وكل الحروف الكبيرة فاضية بالخط
  /// نفسه، فمستبعدة هنا عشان ما تطلع خانة فاضية بالمعرض.
  static const List<String> _shukrGlyphs = [
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
    'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x',
  ];

  static const List<TitleDesignFontSection> sections = [
    TitleDesignFontSection(label: 'بسملة', fontFamily: 'TitleDesignBasmala'),
    TitleDesignFontSection(label: 'شهادات شكر وتقدير', fontFamily: 'TitleDesignShukr', availableGlyphs: _shukrGlyphs),
    TitleDesignFontSection(label: 'مناسبات - هنادي', fontFamily: 'TitleDesignHanadi'),
    TitleDesignFontSection(label: 'مناسبات - سحابة مطر', fontFamily: 'TitleDesignSahabatMatar'),
    TitleDesignFontSection(label: 'مناسبات - خلود', fontFamily: 'TitleDesignKholood'),
  ];

  /// يبحث عن قسم بعينه بالاسم (تُستخدم وقت عرض التصميم المختار بمكانه الفعلي
  /// بالدعوة، للتأكد إن الخط لسا موجود ضمن القائمة الحالية).
  static TitleDesignFontSection? sectionByFontFamily(String? fontFamily) {
    if (fontFamily == null) return null;
    for (final s in sections) {
      if (s.fontFamily == fontFamily) return s;
    }
    return null;
  }
}
