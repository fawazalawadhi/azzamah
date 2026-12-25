/// نوع محتوى العنصر المتحرك: نص، صورة PNG (بخلفية شفافة عادةً)، أو أحرف
/// (مونوغرام العروس/العريس، بخط من [lettersFontFamilies]).
/// ملاحظة مهمة: كل عنصر "أحرف" يحمل حرف واحد بس (شوف [lettersMaxLength]
/// و[lettersMaxCount] بالأسفل) - المونوغرام المكوّن من حرفين يتكوّن من
/// عنصرين مستقلّين تماماً من هذا النوع، مو عنصر واحد بحقل نص يقبل حرفين.
enum OverlayElementType { text, image, letters }

/// الخط الافتراضي لعنصر "الأحرف" (أول عنصر جديد يُنشأ به) - أبقيناه كثابت
/// منفصل لأن أماكن كثيرة بالكود كانت تفترض خط واحد ثابت. بعد إضافة أكثر
/// من خط، هذا هو الخط الافتراضي فقط، والمستخدم يقدر يغيّره من قائمة
/// [lettersFontFamilies] لكل عنصر أحرف على حدة (حقل [OverlayElement.fontFamily]
/// العادي نفسه، مو حقل جديد).
const String lettersFontFamily = 'SirajLetters';

/// كل الخطوط الحصرية المتاحة لعنصر "الأحرف" (مونوغرام) - غير معروضة بقائمة
/// اختيار الخطوط العامة (AppFonts.available)، مسجَّلة بـ pubspec.yaml مباشرة.
/// الثلاثة مصمَّمة خصيصاً لحروف المونوغرام وتدعم الأحرف العربية والإنجليزية
/// معاً بنفس ملف الخط (نفس التصميم الزخرفي لحروف اللغتين).
/// مهم: أي مكان يعرض أحد هذه الخطوط (AppFonts.style مثلاً) لازم يتعرف
/// عليه صراحة، وإلا بيرجع بصمت لخط افتراضي مختلف بدل ما يكسر أو ينبّه.
const List<String> lettersFontFamilies = [
  lettersFontFamily, // 'SirajLetters' - الخط الأصلي
  'SirajLetters2', // خط إضافي (Hrof 2026-1) - يدعم العربي والإنجليزي
  'SirajLetters3', // خط إضافي (Hrof 2026-2) - يدعم العربي والإنجليزي
];

/// الحد الأقصى لعدد الأحرف داخل عنصر "أحرف" واحد - حرف واحد بس، لأن كل
/// حرف صار عنصراً مستقلاً بذاته (موقعه وحركته وتوقيته وقلبه وظله وميلانه
/// كلها منفصلة تماماً عن الحرف الثاني).
const int lettersMaxLength = 1;

/// الحد الأقصى لعدد عناصر "الأحرف" المسموح إضافتها سوا فوق الفيديو
/// (حرفا المونوغرام: العروس والعريس مثلاً) - هذا هو الاستثناء الوحيد
/// لقاعدة "عنصر متحرك واحد بس"؛ لو النوع نص أو صورة يفضل الحد الأقصى واحد.
const int lettersMaxCount = 2;

/// عرض مرجعي (بالبكسل المنطقي/CSS) يُستخدم لتحجيم [OverlayElement.fontSize]
/// و[OverlayElement.shadowBlur] نسبةً لعرض إطار الغلاف الفعلي أينما ظهر
/// العنصر. **سبب وجوده:** fontSize يُخزَّن كرقم بكسل مطلق، لكن إطار الغلاف
/// اللي يُعرض فيه العنصر يختلف عرضه الفعلي باختلاف مكان العرض - لوحة
/// المعاينة/التعديل داخل تطبيق التصميم (حجمها يتغيّر حسب نافذة المستخدم)
/// مقابل صفحة الدعوة المنشورة فعلياً (`.cover` بعرض 100% من جهاز الزائر
/// الحقيقي). بدون تحجيم نسبي، نفس رقم fontSize يطلع بحجم مختلف تماماً
/// بكل مكان، فيبين للمستخدم إن الحرف "تحرك" أو تغيّر حجمه بعد النشر رغم
/// إنه نفس الرقم المحفوظ. الحل: كل مكان يعرض عنصر متحرك (المعاينة الحية،
/// محرر السحب التفاعلي، وتصدير HTML) يجب يحسب عامل تحجيم = العرض الفعلي
/// للإطار وقت العرض ÷ هذا الثابت، ويطبّقه على fontSize وshadowBlur قبل
/// الرسم - بدل تطبيقهم كأرقام مطلقة مباشرة.
///
/// **القيمة = 480 وليست رقماً عشوائياً**: تطابق بالضبط
/// `.page { max-width: 480px }` بملف invitation_html_generator.dart -
/// وهو السقف الفعلي لعرض بطاقة الدعوة المنشورة على أي شاشة (الجوال يطلع
/// بعرضه الحقيقي عادة أقل من هذا، لكن أي شاشة أعرض من 480 [حاسوب مكتبي
/// مثلاً] تتوقف عند 480 بالضبط بفضل هذا القيد). فلو كانت هذي القيمة غير
/// مطابقة لـ480 بالضبط، أي معاينة على شاشة عريضة (حاسوب) كانت بتطلع بحجم
/// خط مختلف بشكل واضح عن المعاينة داخل تطبيق التصميم - وهذا بالضبط اللي
/// كان يصير قبل ما تتضبط القيمة هنا. لو غيّرت `.page { max-width }`
/// بالتصدير لازم تغيّر هذا الثابت معاه بنفس القيمة بالضبط.
const double overlayFontReferenceWidth = 480;

/// ضلع صورة الحرف الجاهزة = fontSize × هذا الرقم (الصورة مربعة وفيها زخرفة
/// حول الحرف، فتحتاج مساحة أكبر من حرف الخط بنفس الحجم).
const double letterArtSideFactor = 2.2;

/// أنواع الأنيميشن المتاحة لكل عنصر متحرك فوق الفيديو
enum OverlayAnimationType { fade, slideUp, slideDown, scale, zoom }

extension OverlayAnimationTypeLabel on OverlayAnimationType {
  String get arabicLabel {
    switch (this) {
      case OverlayAnimationType.fade:
        return 'ظهور تدريجي (Fade)';
      case OverlayAnimationType.slideUp:
        return 'انزلاق للأعلى';
      case OverlayAnimationType.slideDown:
        return 'انزلاق للأسفل';
      case OverlayAnimationType.scale:
        return 'تكبير تدريجي (Scale)';
      case OverlayAnimationType.zoom:
        return 'تقريب (Zoom)';
    }
  }

  static OverlayAnimationType fromKey(String key) =>
      OverlayAnimationType.values.firstWhere((e) => e.name == key, orElse: () => OverlayAnimationType.fade);
}

/// عنصر متحرك يظهر فوق الفيديو أثناء تشغيله (اسم العريس، شعار، زخرفة...).
/// كل عنصر مستقل بتوقيته وحركته وموقعه.
class OverlayElement {
  final String id;
  OverlayElementType type;

  // محتوى نصي (لو type == text)
  String text;
  String fontFamily;
  double fontSize;
  int colorValue;

  // محتوى صورة (لو type == image) - يفضّل PNG بخلفية شفافة
  String? imagePath;

  // عنصر «الأحرف» بصورة جاهزة (lib/models/letter_art.dart): اسم مجلد الصور،
  // والحرف في [text]. null = الحرف بخط من [lettersFontFamilies] (الأقدم).
  String? letterArt;

  /// لون تلوين صورة الحرف (للأساليب اللي تتلوّن). null = لونها الأصلي.
  int? letterTint;

  bool get isLetterArt => type == OverlayElementType.letters && letterArt != null;

  // -------- خصائص خاصة بعنصر "الأحرف" (مونوغرام) --------
  // قلب رأسي (رأس على عقب) وقلب أفقي (اتجاه معاكس/مرآة)
  bool flipVertical;
  bool flipHorizontal;
  // ظل خلف الأحرف
  bool shadowEnabled;
  int shadowColorValue;
  double shadowBlur;

  // الموقع: Alignment قياسي (-1..1 لكل محور)، افتراضياً في المنتصف
  double positionX;
  double positionY;

  // الحجم كنسبة من عرض إطار الفيديو (0.1 - 1.0)
  double widthFraction;

  // الميلان/التدوير بالدرجات (0-360) - يُطبَّق بمحرر المعاينة المباشرة
  // (سحب + تكبير + تدوير بمقابض) وبالتصدير النهائي أيضاً.
  double rotationDegrees;

  // الشفافية النهائية بعد اكتمال الحركة (0-1)
  double opacity;

  // التوقيت
  double startDelaySeconds; // وقت بداية الظهور بعد بداية تشغيل الفيديو
  double durationSeconds; // مدة حركة الظهور نفسها

  OverlayAnimationType animationType;

  OverlayElement({
    required this.id,
    required this.type,
    this.text = '',
    this.fontFamily = 'Tajawal',
    this.fontSize = 22,
    this.colorValue = 0xFFFFFFFF,
    this.imagePath,
    this.letterArt,
    this.letterTint,
    this.flipVertical = false,
    this.flipHorizontal = false,
    this.shadowEnabled = false,
    this.shadowColorValue = 0x99000000,
    this.shadowBlur = 8,
    this.positionX = 0,
    this.positionY = 0,
    this.widthFraction = 0.5,
    this.rotationDegrees = 0,
    this.opacity = 1,
    this.startDelaySeconds = 0,
    this.durationSeconds = 1,
    this.animationType = OverlayAnimationType.fade,
  });

  OverlayElement copy() => OverlayElement.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'text': text,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'colorValue': colorValue,
        'imagePath': imagePath,
        'letterArt': letterArt,
        'letterTint': letterTint,
        'flipVertical': flipVertical,
        'flipHorizontal': flipHorizontal,
        'shadowEnabled': shadowEnabled,
        'shadowColorValue': shadowColorValue,
        'shadowBlur': shadowBlur,
        'positionX': positionX,
        'positionY': positionY,
        'widthFraction': widthFraction,
        'rotationDegrees': rotationDegrees,
        'opacity': opacity,
        'startDelaySeconds': startDelaySeconds,
        'durationSeconds': durationSeconds,
        'animationType': animationType.name,
      };

  factory OverlayElement.fromJson(Map<String, dynamic> json) => OverlayElement(
        id: json['id'] as String,
        type: OverlayElementType.values.firstWhere((e) => e.name == json['type'], orElse: () => OverlayElementType.text),
        text: json['text'] as String? ?? '',
        fontFamily: json['fontFamily'] as String? ?? 'Tajawal',
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 22,
        colorValue: json['colorValue'] as int? ?? 0xFFFFFFFF,
        imagePath: json['imagePath'] as String?,
        letterArt: json['letterArt'] as String?,
        letterTint: (json['letterTint'] as num?)?.toInt(),
        flipVertical: json['flipVertical'] as bool? ?? false,
        flipHorizontal: json['flipHorizontal'] as bool? ?? false,
        shadowEnabled: json['shadowEnabled'] as bool? ?? false,
        shadowColorValue: json['shadowColorValue'] as int? ?? 0x99000000,
        shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 8,
        positionX: (json['positionX'] as num?)?.toDouble() ?? 0,
        positionY: (json['positionY'] as num?)?.toDouble() ?? 0,
        widthFraction: (json['widthFraction'] as num?)?.toDouble() ?? 0.5,
        rotationDegrees: (json['rotationDegrees'] as num?)?.toDouble() ?? 0,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
        startDelaySeconds: (json['startDelaySeconds'] as num?)?.toDouble() ?? 0,
        durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 1,
        animationType: OverlayAnimationTypeLabel.fromKey(json['animationType'] as String? ?? 'fade'),
      );
}
