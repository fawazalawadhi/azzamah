import 'event_category.dart';
import 'gallery_layout.dart';
import 'overlay_element.dart';
import 'invitation_section.dart';
import 'program_item.dart';
import 'section_styles.dart';
import 'gate_shapes.dart';

/// يمثّل مسودة الدعوة كاملة أثناء التصميم: من صورة الغلاف إلى كل قسم
/// من أقسام صفحة التفاصيل. هذا الكائن بالكامل يُبث لحظياً لشاشة المعاينة
/// عبر DesignProvider، وهو نفسه اللي يُحفظ كـ"لقطة كاملة" عند حفظ التصميم كقالب.
///
/// البنية مبنية على 6 أقسام مدمجة (A-F) + تأكيد الحضور (بدل 15 قسم صغير
/// منفصل قديماً) - انظر lib/models/invitation_section.dart لشرح كل قسم.

class InvitationDraft {
  // -------- الغلاف (قبل الكشف) --------
  String titleText; // مثال: "أحمد و سارة" أو "بشرى مولود"

  // -------- تصميم زخرفي جاهز للعنوان الرئيسي (بديل عن titleText) --------
  // لو الاثنين معبّيين، titleDesignFontFamily/titleDesignChar لهم الأولوية
  // بالعرض (انظر lib/models/title_design_fonts.dart لشرح الفكرة كاملة).
  String? titleDesignFontFamily;
  String? titleDesignChar;
  // حجم خط تصميم العنوان الزخرفي (بعض التصاميم بالمعرض تطلع صغيرة عن
  // غيرها بنفس الحجم الافتراضي، فهذا يسمح بالتكبير/التصغير يدوياً).
  double titleDesignFontSize;

  EventCategory category;
  String? coverImagePath;
  String? backgroundImagePath; // صورة خلفية عامة تغطي كامل الدعوة
  String? revealVideoPath;

  /// غطاء الفتح (زر كبير بالنص فوق غلاف مغبّش، يضغطه الضيف فتنفتح الدعوة
  /// ويشتغل الفيديو والموسيقى). الدعوات الجديدة تبدأ فيه، والمنشورة قبله
  /// (ما عندها المفتاح) تبقى على فتحها القديم.
  bool openingGate;
  String gateShape; // انظر kGateShapeList (gate_shapes.dart)
  String? gateImagePath; // صورة تتغلف على الزر، فاضي = الأسماء

  /// كاميرا الفلتر للضيف (الباقات الكبيرة): صورة بإطار الدعوة تنحفظ بجواله
  /// بس. الدعوات الجديدة تبدأ فيها، والقديمة (بدون المفتاح) بدونها.
  bool filterCamera;

  /// غلاف بالصورة: الأسماء كبيرة فوق صورة الغلاف، وتحتها حتى 3 أسطر زجاجية
  /// يكتبها العميل. كل سطر {text, icon} والأيقونة: place/time/heart/ring أو ''.
  bool photoCover;
  List<Map<String, String>> photoCoverLines;

  /// حجم خط العنوان المكتوب (الأسماء على الغلاف/أول الدعوة).
  double titleFontSize;

  // ============================================================
  // قسم A: الترحيب والأسماء (العنوان + الشعر + يتشرف + العائلات + الحضور)
  // ============================================================
  String welcomeNoteText; // شعر / آية / عبارة
  // محاذاة نص الشعر/الآية/العبارة - إحدى القيم: 'right' | 'center' | 'left'
  // | 'justify'. افتراضياً 'center' (نفس السلوك القديم قبل إضافة الخيار).
  String welcomeNoteAlign;
  double welcomeNoteFontSize; // حجم خط الشعر/الآية/العبارة (افتراضي 16)
  String hostIntroText; // نص "يتشرف" حر - مثال: "يتشرف عائلة فلان بدعوتكم"
  double hostIntroFontSize; // حجم خط نص "يتشرف" (افتراضي 15)
  String hostFamilyLine1; // مثال: "عائلة الشيخ فلان"
  double hostFamilyLine1FontSize; // حجم خط اسم العائلة الأول (افتراضي 18)
  String hostFamilyLine2; // مثال: "عائلة فلان"
  double hostFamilyLine2FontSize; // حجم خط اسم العائلة الثاني (افتراضي 18)
  String attendanceNoteText; // نص حضور الحفل (مثال: "يسعدنا حضوركم")
  double attendanceNoteFontSize; // حجم خط نص حضور الحفل (افتراضي 14)

  // ============================================================
  // قسم B: اسم/أسماء صاحب المناسبة (العروسين أو اسم واحد) + نص اختياري
  // ============================================================
  String closingNamesText; // مثال: "محمد & فاطمة"
  double closingNamesFontSize; // حجم خط اسم العروس والعريس (افتراضي 22)
  String extraNoteText; // نص اختياري تحت الأسماء
  double extraNoteFontSize; // حجم خط النص الإضافي (افتراضي 14)

  // ============================================================
  // قسم C: الموعد والقاعة
  // ============================================================
  String? venueSectionNoteText; // نص تعريفي قصير اختياري
  String? locationText; // اسم القاعة/الموقع
  String? locationMapUrl;
  DateTime? eventDate;

  // ============================================================
  // قسم D: برنامج الحفل وقواعده
  // ============================================================
  List<ProgramItem> programItems;
  List<String> rulesList;

  // ============================================================
  // قسم E: نص + عرض شرائح صور
  // ============================================================
  String slideshowCaptionText;
  List<String> slideshowImagePaths;

  // ============================================================
  // قسم F: معرض صور (حتى 4) + العداد التنازلي (يعتمد على eventDate)
  // ============================================================
  List<String> galleryImagePaths;
  GalleryLayout galleryLayout;
  // طريقة العرض تنطبق فعلياً فقط لما يختارها صاحب الدعوة بنفسه. قبل هذا
  // الإعداد كانت كل الدعوات (والقوالب) تنعرض شبكة 2×2 مهما كانت القيمة
  // المحفوظة (والافتراضي المحفوظ "جنب بعض")، فلو طبقناها مباشرة بيتغير
  // شكل كل الدعوات القديمة. لذلك: بدون اختيار صريح = شبكة كما كانت.
  bool galleryLayoutChosen;

  /// طريقة العرض الفعلية للمعرض (المعاينة وصفحة الضيف).
  GalleryLayout get effectiveGalleryLayout => galleryLayoutChosen ? galleryLayout : GalleryLayout.grid;

  // ============================================================
  // أزرار عائمة (مو أقسام سكرول): الهدايا + واتساب + الموقع
  // ============================================================
  String? giftAccountsText;
  String? whatsappNumber; // بصيغة دولية بدون +، مثال: 9665xxxxxxxx

  // -------- قسم: تأكيد الحضور (RSVP) --------
  bool rsvpAllowGuestCount;
  String? rsvpNote;
  // دفتر التهاني: خانة اختيارية بنموذج تأكيد الحضور يكتب فيها الضيف تهنئة
  // قصيرة. مقفل افتراضياً عشان الدعوات القديمة تبقى كما هي.
  bool rsvpAllowWish;

  // -------- خلفية صوتية --------
  String? backgroundAudioPath;
  bool backgroundAudioEnabled;

  // -------- تأثير العناصر المتساقطة --------
  bool fallingAnimationEnabled;
  List<String> fallingParticles;
  String? fallingParticleImagePath;
  int fallingAnimationDurationSeconds;

  // -------- الألوان --------
  int primaryColorValue;
  int secondaryColorValue;

  /// true بس لما المستخدم يختار اللون الثانوي بنفسه. قبل كذا كان اللون
  /// محفوظ وما يستخدمه شي، فالدعوات القديمة تبقى بلون واحد زي ما هي.
  bool secondaryColorChosen;

  /// لون اللمسات (عناوين الأقسام الصغيرة، الأيقونات، البرنامج، العداد،
  /// نقاط المعرض): الثانوي لو اختاره المستخدم، وإلا الأساسي.
  int get accentDetailColorValue => secondaryColorChosen ? secondaryColorValue : primaryColorValue;
  int backgroundColorValue;
  // لون عام لكل النصوص اللي ما إلها لون مخصص (الوصف، تفاصيل القاعة،
  // برنامج الحفل، ملاحظة تأكيد الحضور...) - قبل هذا الحقل كانت هذي
  // النصوص بلون ثابت بالكود (أسود تقريباً) بدون أي تحكم من المستخدم.
  int textColorValue;
  // لون التسميات الصغيرة/الثانوية (تسميات العد التنازلي، "عدد الحضور
  // المتوقع"...) - قبل هذا الحقل كانت هذي التسميات بلون رمادي ثابت
  // بالكود، بدون أي تحكم من المستخدم.
  int mutedTextColorValue;

  // يتحكم بظهور زر "تحميل/طباعة PDF" العائم فوق الدعوة (للمصمم وللضيف
  // على حد سواء) - مفعّل افتراضياً.
  bool showPdfButton;

  // -------- الخطوط --------
  String namesFontFamily;
  String titlesFontFamily;
  String bodyFontFamily;

  // -------- إعدادات الأقسام: التفعيل والترتيب --------
  List<SectionConfig> sections;

  // -------- عناصر متحركة تظهر فوق الفيديو أثناء تشغيله --------
  List<OverlayElement> overlayElements;

  // -------- صورة خلفية مخصصة لكل قسم على حدة: SectionType.name -> رابط --------
  Map<String, String> sectionBackgroundImage;

  /// طريقة عرض صورة خلفية القسم: SectionType.name -> 'cover' تعني الطريقة
  /// القديمة (الصورة تغطي القسم كامل). غير موجود (الافتراضي لكل القوالب
  /// والدعوات، القديمة والجديدة) = الصورة تنرسم بعرض القسم بنسبتها الأصلية
  /// وتتكرر طولياً، فتطلع بنفس العرض والمكان بكل الأقسام وتتصل ببعض.
  Map<String, String> sectionBackgroundFit;

  /// شكل كل جزء من صفحة الدعوة (مفتاح المجموعة ← معرّف الخيار) - انظر
  /// lib/models/section_styles.dart. فاضية = كل الأشكال الافتراضية.
  Map<String, String> sectionStyles;

  /// الشكل المحفوظ لمجموعة [key]، أو الافتراضي لو ما فيه اختيار صالح.
  /// [allowChoice] = false (الباقة البسيطة) يرجّع الافتراضي دائماً.
  String styleOf(String key, {bool allowChoice = true}) {
    final group = SectionStyles.group(key);
    final chosen = sectionStyles[key];
    if (!allowChoice || !group.isValid(chosen)) return group.defaultId;
    return chosen!;
  }

  // -------- ربط/نشر --------
  String? baseTemplateId;
  String? slug;
  bool isPublished;

  InvitationDraft({
    this.titleText = '',
    this.titleDesignFontFamily,
    this.titleDesignChar,
    this.titleDesignFontSize = 60,
    this.category = EventCategory.general,
    this.coverImagePath,
    this.backgroundImagePath,
    this.revealVideoPath,
    this.openingGate = true,
    this.gateShape = 'heart',
    this.gateImagePath,
    this.filterCamera = true,
    this.photoCover = false,
    List<Map<String, String>>? photoCoverLines,
    this.titleFontSize = 30,
    this.welcomeNoteText = '',
    this.welcomeNoteAlign = 'center',
    this.welcomeNoteFontSize = 16,
    this.hostIntroText = '',
    this.hostIntroFontSize = 15,
    this.hostFamilyLine1 = '',
    this.hostFamilyLine1FontSize = 18,
    this.hostFamilyLine2 = '',
    this.hostFamilyLine2FontSize = 18,
    this.attendanceNoteText = '',
    this.attendanceNoteFontSize = 14,
    this.closingNamesText = '',
    this.closingNamesFontSize = 22,
    this.extraNoteText = '',
    this.extraNoteFontSize = 14,
    this.venueSectionNoteText,
    this.locationText,
    this.locationMapUrl,
    this.eventDate,
    List<ProgramItem>? programItems,
    List<String>? rulesList,
    this.slideshowCaptionText = '',
    List<String>? slideshowImagePaths,
    List<String>? galleryImagePaths,
    this.galleryLayout = GalleryLayout.sideBySide,
    this.galleryLayoutChosen = false,
    this.giftAccountsText,
    this.whatsappNumber,
    this.rsvpAllowGuestCount = true,
    this.rsvpNote,
    this.rsvpAllowWish = false,
    this.backgroundAudioPath,
    this.backgroundAudioEnabled = false,
    this.fallingAnimationEnabled = false,
    List<String>? fallingParticles,
    this.fallingParticleImagePath,
    this.fallingAnimationDurationSeconds = 8,
    required this.primaryColorValue,
    required this.secondaryColorValue,
    this.secondaryColorChosen = false,
    required this.backgroundColorValue,
    this.textColorValue = 0xFF2D2D2D,
    this.mutedTextColorValue = 0xFF757575,
    this.showPdfButton = true,
    this.namesFontFamily = 'Tajawal',
    this.titlesFontFamily = 'Tajawal',
    this.bodyFontFamily = 'Tajawal',
    List<SectionConfig>? sections,
    List<OverlayElement>? overlayElements,
    Map<String, String>? sectionBackgroundImage,
    Map<String, String>? sectionBackgroundFit,
    Map<String, String>? sectionStyles,
    this.baseTemplateId,
    this.slug,
    this.isPublished = false,
  })  : programItems = programItems ?? [],
        rulesList = rulesList ?? [],
        slideshowImagePaths = slideshowImagePaths ?? [],
        galleryImagePaths = galleryImagePaths ?? [],
        fallingParticles = fallingParticles ?? [],
        photoCoverLines = photoCoverLines ?? [],
        sections = sections ?? SectionConfig.defaults(),
        overlayElements = overlayElements ?? [],
        sectionBackgroundImage = sectionBackgroundImage ?? {},
        sectionBackgroundFit = sectionBackgroundFit ?? {},
        sectionStyles = sectionStyles ?? {};

  /// هل صورة خلفية هذا القسم تتكرر طولياً بعرض ثابت؟ نعم دايماً إلا لو
  /// انطفى الخيار لهذا القسم ('cover').
  bool sectionBackgroundRepeats(String sectionName) => sectionBackgroundFit[sectionName] != 'cover';

  /// ترتيب الأقسام المفعّلة فقط، جاهزة للعرض بالترتيب الصحيح
  List<SectionConfig> get enabledSectionsInOrder {
    final list = sections.where((s) => s.enabled).toList();
    list.sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  /// توافق رجعي: أي دعوة قديمة محفوظة قبل هذا التحديث ما راح تكون كل
  /// الأقسام الجديدة موجودة بقائمتها - نضيفها هنا تلقائياً.
  static List<SectionConfig> _parseSections(List? raw) {
    final list = raw?.map((e) => SectionConfig.fromJson(e as Map<String, dynamic>)).toList();
    if (list == null || list.isEmpty) return SectionConfig.defaults();
    for (final defaultConfig in SectionConfig.defaults()) {
      if (!list.any((s) => s.type == defaultConfig.type)) {
        list.add(defaultConfig);
      }
    }
    return list;
  }

  InvitationDraft copy() => InvitationDraft.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'titleText': titleText,
    'titleDesignFontFamily': titleDesignFontFamily,
    'titleDesignChar': titleDesignChar,
    'titleDesignFontSize': titleDesignFontSize,
    'category': category.name,
    'coverImagePath': coverImagePath,
    'backgroundImagePath': backgroundImagePath,
    'revealVideoPath': revealVideoPath,
    'openingGate': openingGate,
    'gateShape': gateShape,
    'gateImagePath': gateImagePath,
    'filterCamera': filterCamera,
    'photoCover': photoCover,
    'photoCoverLines': photoCoverLines,
    'titleFontSize': titleFontSize,
    'welcomeNoteText': welcomeNoteText,
    'welcomeNoteAlign': welcomeNoteAlign,
    'welcomeNoteFontSize': welcomeNoteFontSize,
    'hostIntroText': hostIntroText,
    'hostIntroFontSize': hostIntroFontSize,
    'hostFamilyLine1': hostFamilyLine1,
    'hostFamilyLine1FontSize': hostFamilyLine1FontSize,
    'hostFamilyLine2': hostFamilyLine2,
    'hostFamilyLine2FontSize': hostFamilyLine2FontSize,
    'attendanceNoteText': attendanceNoteText,
    'attendanceNoteFontSize': attendanceNoteFontSize,
    'closingNamesText': closingNamesText,
    'closingNamesFontSize': closingNamesFontSize,
    'extraNoteText': extraNoteText,
    'extraNoteFontSize': extraNoteFontSize,
    'venueSectionNoteText': venueSectionNoteText,
    'locationText': locationText,
    'locationMapUrl': locationMapUrl,
    'eventDate': eventDate?.toIso8601String(),
    'programItems': programItems.map((e) => e.toJson()).toList(),
    'rulesList': rulesList,
    'slideshowCaptionText': slideshowCaptionText,
    'slideshowImagePaths': slideshowImagePaths,
    'galleryImagePaths': galleryImagePaths,
    'galleryLayout': galleryLayout.name,
    'galleryLayoutChosen': galleryLayoutChosen,
    'giftAccountsText': giftAccountsText,
    'whatsappNumber': whatsappNumber,
    'rsvpAllowGuestCount': rsvpAllowGuestCount,
    'rsvpNote': rsvpNote,
    'rsvpAllowWish': rsvpAllowWish,
    'backgroundAudioPath': backgroundAudioPath,
    'backgroundAudioEnabled': backgroundAudioEnabled,
    'fallingAnimationEnabled': fallingAnimationEnabled,
    'fallingParticles': fallingParticles,
    'fallingParticleImagePath': fallingParticleImagePath,
    'fallingAnimationDurationSeconds': fallingAnimationDurationSeconds,
    'primaryColorValue': primaryColorValue,
    'secondaryColorValue': secondaryColorValue,
    'secondaryColorChosen': secondaryColorChosen,
    'backgroundColorValue': backgroundColorValue,
    'textColorValue': textColorValue,
    'mutedTextColorValue': mutedTextColorValue,
    'showPdfButton': showPdfButton,
    'namesFontFamily': namesFontFamily,
    'titlesFontFamily': titlesFontFamily,
    'bodyFontFamily': bodyFontFamily,
    'sections': sections.map((s) => s.toJson()).toList(),
    'overlayElements': overlayElements.map((e) => e.toJson()).toList(),
    'sectionBackgroundImage': sectionBackgroundImage,
    'sectionBackgroundFit': sectionBackgroundFit,
    'sectionStyles': sectionStyles,
    'baseTemplateId': baseTemplateId,
    'slug': slug,
    'isPublished': isPublished,
  };

  factory InvitationDraft.fromJson(Map<String, dynamic> json) => InvitationDraft(
    titleText: json['titleText'] as String? ?? '',
    titleDesignFontFamily: json['titleDesignFontFamily'] as String?,
    titleDesignChar: json['titleDesignChar'] as String?,
    titleDesignFontSize: (json['titleDesignFontSize'] as num?)?.toDouble() ?? 60,
    category: EventCategoryLabel.fromKey(json['category'] as String? ?? 'general'),
    coverImagePath: json['coverImagePath'] as String?,
    backgroundImagePath: json['backgroundImagePath'] as String?,
    revealVideoPath: json['revealVideoPath'] as String?,
    // مسودة قديمة بدون المفتاح = دعوة قبل الغطاء، تبقى بدونه.
    openingGate: json['openingGate'] as bool? ?? false,
    gateShape: kGateShapeIds.contains(json['gateShape']) ? json['gateShape'] as String : 'heart',
    gateImagePath: json['gateImagePath'] as String?,
    filterCamera: json['filterCamera'] as bool? ?? false,
    photoCover: json['photoCover'] as bool? ?? false,
    photoCoverLines: (json['photoCoverLines'] as List?)
            ?.whereType<Map>()
            .map((m) => {'text': '${m['text'] ?? ''}', 'icon': '${m['icon'] ?? ''}'})
            .take(3)
            .toList() ??
        [],
    titleFontSize: (json['titleFontSize'] as num?)?.toDouble() ?? 24,
    welcomeNoteText: json['welcomeNoteText'] as String? ?? '',
    welcomeNoteAlign: json['welcomeNoteAlign'] as String? ?? 'center',
    welcomeNoteFontSize: (json['welcomeNoteFontSize'] as num?)?.toDouble() ?? 16,
    hostIntroText: json['hostIntroText'] as String? ?? '',
    hostIntroFontSize: (json['hostIntroFontSize'] as num?)?.toDouble() ?? 15,
    hostFamilyLine1: json['hostFamilyLine1'] as String? ?? '',
    hostFamilyLine1FontSize: (json['hostFamilyLine1FontSize'] as num?)?.toDouble() ?? 18,
    hostFamilyLine2: json['hostFamilyLine2'] as String? ?? '',
    hostFamilyLine2FontSize: (json['hostFamilyLine2FontSize'] as num?)?.toDouble() ?? 18,
    attendanceNoteText: json['attendanceNoteText'] as String? ?? '',
    attendanceNoteFontSize: (json['attendanceNoteFontSize'] as num?)?.toDouble() ?? 14,
    closingNamesText: json['closingNamesText'] as String? ?? '',
    closingNamesFontSize: (json['closingNamesFontSize'] as num?)?.toDouble() ?? 22,
    extraNoteText: json['extraNoteText'] as String? ?? '',
    extraNoteFontSize: (json['extraNoteFontSize'] as num?)?.toDouble() ?? 14,
    venueSectionNoteText: json['venueSectionNoteText'] as String?,
    locationText: json['locationText'] as String?,
    locationMapUrl: json['locationMapUrl'] as String?,
    eventDate: json['eventDate'] != null ? DateTime.parse(json['eventDate'] as String) : null,
    programItems: (json['programItems'] as List?)
        ?.map((e) => ProgramItem.fromJson(e as Map<String, dynamic>))
        .toList() ??
        [],
    rulesList: (json['rulesList'] as List?)?.map((e) => e as String).toList() ?? [],
    slideshowCaptionText: json['slideshowCaptionText'] as String? ?? '',
    slideshowImagePaths: (json['slideshowImagePaths'] as List?)?.map((e) => e as String).toList() ?? [],
    galleryImagePaths: (json['galleryImagePaths'] as List?)?.map((e) => e as String).toList() ?? [],
    galleryLayout: GalleryLayoutLabel.fromKey(json['galleryLayout'] as String? ?? 'sideBySide'),
    galleryLayoutChosen: json['galleryLayoutChosen'] as bool? ?? false,
    giftAccountsText: json['giftAccountsText'] as String?,
    whatsappNumber: json['whatsappNumber'] as String?,
    rsvpAllowGuestCount: json['rsvpAllowGuestCount'] as bool? ?? true,
    rsvpNote: json['rsvpNote'] as String?,
    rsvpAllowWish: json['rsvpAllowWish'] as bool? ?? false,
    backgroundAudioPath: json['backgroundAudioPath'] as String?,
    backgroundAudioEnabled: json['backgroundAudioEnabled'] as bool? ?? false,
    fallingAnimationEnabled: json['fallingAnimationEnabled'] as bool? ?? false,
    fallingParticles: (json['fallingParticles'] as List?)?.map((e) => e as String).toList() ?? [],
    fallingParticleImagePath: json['fallingParticleImagePath'] as String?,
    fallingAnimationDurationSeconds: json['fallingAnimationDurationSeconds'] as int? ?? 8,
    primaryColorValue: json['primaryColorValue'] as int,
    secondaryColorValue: json['secondaryColorValue'] as int,
    secondaryColorChosen: json['secondaryColorChosen'] as bool? ?? false,
    backgroundColorValue: json['backgroundColorValue'] as int,
    textColorValue: json['textColorValue'] as int? ?? 0xFF2D2D2D,
    mutedTextColorValue: json['mutedTextColorValue'] as int? ?? 0xFF757575,
    showPdfButton: json['showPdfButton'] as bool? ?? true,
    namesFontFamily: json['namesFontFamily'] as String? ?? 'Tajawal',
    titlesFontFamily: json['titlesFontFamily'] as String? ?? 'Tajawal',
    bodyFontFamily: json['bodyFontFamily'] as String? ?? 'Tajawal',
    sections: _parseSections(json['sections'] as List?),
    overlayElements: (json['overlayElements'] as List?)
        ?.map((e) => OverlayElement.fromJson(e as Map<String, dynamic>))
        .toList() ??
        [],
    sectionBackgroundImage:
    (json['sectionBackgroundImage'] as Map?)?.map((k, v) => MapEntry(k as String, v as String)) ?? {},
    sectionBackgroundFit:
    (json['sectionBackgroundFit'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? {},
    sectionStyles:
    (json['sectionStyles'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? {},
    baseTemplateId: json['baseTemplateId'] as String?,
    slug: json['slug'] as String?,
    isPublished: json['isPublished'] as bool? ?? false,
  );
}