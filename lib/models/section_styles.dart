/// أشكال أقسام صفحة الدعوة اللي يختار منها صاحب الدعوة (تبويب "المظهر" ←
/// "شكل الأقسام"). كل مجموعة تخص جزء من الصفحة، وأول خيار فيها هو الشكل
/// الافتراضي. نفس القائمة يقرأها المحرر (عشان يعرض الخيارات) ومولّد صفحة
/// الضيف (عشان يرسم الشكل المختار)، فما فيه خيار بالمحرر ما له أثر بالصفحة.
///
/// الاختيار محفوظ بـ InvitationDraft.sectionStyles (خريطة: مفتاح المجموعة ←
/// معرّف الخيار). مفتاح غير موجود أو قيمة غير معروفة = الشكل الافتراضي، فالدعوات
/// القديمة تطلع بنفس شكلها.
///
/// الباقة البسيطة (PlanLimits.allowSectionStyles = false) تطلع بالأشكال
/// الافتراضية دائماً، حتى لو كان فيه اختيار محفوظ من باقة أعلى.
library;

class SectionStyleOption {
  final String id;
  final String label;
  final String hint;
  const SectionStyleOption(this.id, this.label, this.hint);
}

class SectionStyleGroup {
  final String key;
  final String title;
  final String subtitle;
  final List<SectionStyleOption> options;
  const SectionStyleGroup({required this.key, required this.title, required this.subtitle, required this.options});

  String get defaultId => options.first.id;

  bool isValid(String? id) => id != null && options.any((o) => o.id == id);
}

class SectionStyles {
  SectionStyles._();

  static const welcome = 'welcome';
  static const venue = 'venue';
  static const countdown = 'countdown';
  static const program = 'program';
  static const rules = 'rules';
  static const rsvp = 'rsvp';
  static const buttons = 'buttons';
  static const icons = 'icons';

  static const List<SectionStyleGroup> groups = [
    SectionStyleGroup(
      key: welcome,
      title: 'الترحيب والأسماء',
      subtitle: 'أول قسم بعد الغلاف',
      options: [
        SectionStyleOption('classic', 'بسيط', 'بطاقة زجاجية بدون إطار'),
        SectionStyleOption('framed', 'مزخرف', 'إطار بخط ذهبي وزخرفة فوق وتحت'),
      ],
    ),
    SectionStyleGroup(
      key: venue,
      title: 'الموعد والقاعة',
      subtitle: 'التاريخ والوقت والموقع',
      options: [
        SectionStyleOption('classic', 'بطاقات', 'سطر لكل معلومة وزر الخريطة تحتها'),
        SectionStyleOption('ticket', 'تذكرة', 'اليوم بخط كبير مثل تذكرة حفل'),
        SectionStyleOption('tiles', 'مربعات', 'اليوم والتاريخ والوقت جنب بعض'),
      ],
    ),
    SectionStyleGroup(
      key: countdown,
      title: 'العد التنازلي',
      subtitle: 'الوقت المتبقي حتى المناسبة',
      options: [
        SectionStyleOption('classic', 'مربعات', 'أربع خانات صغيرة'),
        SectionStyleOption('rings', 'حلقات', 'دوائر تمتلي مع مرور الوقت'),
        SectionStyleOption('digits', 'أرقام كبيرة', 'أرقام كبيرة بينها نقطتين'),
      ],
    ),
    SectionStyleGroup(
      key: program,
      title: 'برنامج الحفل',
      subtitle: 'فقرات الحفل بالوقت',
      options: [
        SectionStyleOption('classic', 'خط متعرج', 'الفقرات يمين ويسار خط زمني'),
        SectionStyleOption('rail', 'قائمة بالوقت', 'الوقت جنب كل فقرة على خط واحد'),
        SectionStyleOption('cards', 'بطاقات تتقلب', 'بطاقة لكل فقرة يقلبها الضيف بإصبعه'),
        SectionStyleOption('agenda', 'مختصر', 'سطر قصير لكل فقرة'),
        SectionStyleOption('rose', 'ورد', 'نقاط وردة على غصن متموّج بأوراق'),
        SectionStyleOption('diamond', 'ماسة', 'نقاط ماسية بلمعة ذهبية على خط منقّط'),
        SectionStyleOption('arch', 'قوس', 'نقاط على شكل قوس على خط متعرّج ناعم'),
        SectionStyleOption('star', 'نجمة', 'ختم بثمان رؤوس على خط ذهبي مزدوج'),
        SectionStyleOption('wave', 'موجة', 'نقاط دائرية تنبض على خط موجي'),
      ],
    ),
    SectionStyleGroup(
      key: rules,
      title: 'قواعد الحفل',
      subtitle: 'التعليمات تحت البرنامج',
      options: [
        SectionStyleOption('classic', 'قائمة', 'سطر لكل قاعدة بعلامة صح'),
        SectionStyleOption('grid', 'مربعات بأيقونات', 'مربعين بكل سطر مع أيقونة لكل قاعدة'),
      ],
    ),
    SectionStyleGroup(
      key: rsvp,
      title: 'تأكيد الحضور',
      subtitle: 'زرين سأحضر وأعتذر',
      options: [
        SectionStyleOption('classic', 'زرين صغار', 'زرين زجاجيين جنب بعض'),
        SectionStyleOption('cards', 'بطاقتين كبار', 'بطاقتين كبار بأيقونة'),
        SectionStyleOption('wide', 'زرين عريضة', 'زر ملوّن عريض وتحته زر الاعتذار'),
        SectionStyleOption('question', 'سؤال', 'سؤال بخط جميل ومفتاح نعم أو لا'),
      ],
    ),
    SectionStyleGroup(
      key: buttons,
      title: 'أزرار واتساب والهدايا',
      subtitle: 'الأزرار الثابتة على الشاشة',
      options: [
        SectionStyleOption('bar', 'شريط تحت', 'شريط واحد بأسفل الشاشة ما يغطي الأزرار'),
        SectionStyleOption('single', 'زر واحد', 'زر واحد بالزاوية يفتح الخيارات'),
        SectionStyleOption('classic', 'عمود جانبي', 'دوائر فوق بعض على اليسار'),
      ],
    ),
    // مجموعة "الأيقونات" (خطوط/إيموجي) انشالت: الصفحة كلها بأيقونات مرسومة
    // بلون الدعوة. المفتاح [icons] باقي بس عشان الدعوات القديمة.
  ];

  static SectionStyleGroup group(String key) => groups.firstWhere((g) => g.key == key);

  /// أشكال الأزرار الثابتة المسموحة للباقة: الشريط تحت للزفاف وأعلى
  /// (اللي فيها اختيار الأشكال)، والبسيطة عمود جانبي أو زر واحد.
  static List<String> buttonIdsFor({required bool barAllowed}) =>
      barAllowed ? const ['bar', 'single', 'classic'] : const ['single', 'classic'];

  /// شكل الأزرار الفعلي: اختيار صاحب الدعوة لو مسموح لباقته، وإلا الافتراضي
  /// (الشريط للزفاف وأعلى، والعمود الجانبي للبسيطة).
  static String buttonsFor(String? chosen, {required bool barAllowed}) {
    final ids = buttonIdsFor(barAllowed: barAllowed);
    return ids.contains(chosen) ? chosen! : (barAllowed ? 'bar' : 'classic');
  }
}
