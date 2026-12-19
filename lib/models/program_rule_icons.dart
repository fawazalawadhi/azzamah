// أيقونات برنامج الحفل وقواعد الحفل: مصدر واحد للكلمات المفتاحية.
//
// صفحة الضيف (invitation_html_generator.dart) تحوّل النوع لأيقونة SVG،
// والمحرر بالتطبيق يحوّله لأيقونة Flutter بنفس الشكل تقريباً، فاللي يشوفه
// صاحب الدعوة بالاقتراحات هو نفسه اللي يطلع للضيف.

/// أنواع أيقونات البرنامج.
enum ProgramIconKind {
  reception,
  zaffa,
  dinner,
  cake,
  gifts,
  coffee,
  speech,
  shabka,
  farewell,
  prayer,
  poetry,
  music,
}

/// أنواع أيقونات القواعد.
enum RuleIconKind { smoking, photo, phone, children, dress, time, parking, general }

/// اقتراحات جاهزة لبرنامج الحفل (بالترتيب المعتاد).
const kProgramSuggestions = <String>[
  'الاستقبال',
  'كلمة الترحيب',
  'الشبكة',
  'الزفة',
  'العشاء',
  'قطع الكيك',
  'فقرة شعرية',
  'صلاة العشاء',
  'الوداع',
];

/// اقتراحات جاهزة لقواعد وتعليمات الحفل.
const kRuleSuggestions = <String>[
  'يمنع التدخين',
  'يمنع اصطحاب الأطفال',
  'نرجو الالتزام بالموعد',
  'يمنع التصوير',
  'اللباس الرسمي',
  'إغلاق الجوال',
  'المواقف متوفرة',
];

/// نوع أيقونة عنصر البرنامج من كلمات وصفه. null = ما فيه تطابق.
ProgramIconKind? programIconKind(String label) {
  final l = label.trim();
  if (l.isEmpty) return null;
  if (l.contains('شعر') || l.contains('قصيد')) return ProgramIconKind.poetry;
  if (l.contains('كلمة') || l.contains('ترحيب') || l.contains('خطبة') || l.contains('كلمه')) return ProgramIconKind.speech;
  if (l.contains('شبكة') || l.contains('شبكه') || l.contains('خاتم') || l.contains('دبل') || l.contains('ملكة')) {
    return ProgramIconKind.shabka;
  }
  if (l.contains('وداع') || l.contains('انصراف') || l.contains('ختام')) return ProgramIconKind.farewell;
  if (l.contains('صلاة') || l.contains('صلاه') || l.contains('أذان') || l.contains('اذان')) return ProgramIconKind.prayer;
  if (l.contains('استقبال')) return ProgramIconKind.reception;
  if (l.contains('زفة') || l.contains('زفه') || l.contains('عرس') || l.contains('زواج')) return ProgramIconKind.zaffa;
  if (l.contains('عشاء') || l.contains('غداء') || l.contains('طعام') || l.contains('أكل') || l.contains('بوفيه')) {
    return ProgramIconKind.dinner;
  }
  if (l.contains('كيك') || l.contains('تورت')) return ProgramIconKind.cake;
  if (l.contains('هداي') || l.contains('هدية')) return ProgramIconKind.gifts;
  if (l.contains('ضياف') || l.contains('قهوة') || l.contains('شاي')) return ProgramIconKind.coffee;
  if (l.contains('فقر') || l.contains('عرض') || l.contains('فرقة') || l.contains('موسيقى') || l.contains('غناء') || l.contains('شيلات')) {
    return ProgramIconKind.music;
  }
  return null;
}

/// نوع أيقونة القاعدة من كلماتها، و[no] = قاعدة منع (تطلع عليها شارة حمراء).
({RuleIconKind kind, bool no}) ruleIconKind(String rule) {
  final r = rule.trim();
  final no = r.contains('يمنع') || r.contains('ممنوع') || r.contains('عدم') || r.startsWith('لا ');
  if (r.contains('تدخين') || r.contains('شيشة')) return (kind: RuleIconKind.smoking, no: no);
  if (r.contains('تصوير') || r.contains('كاميرا')) return (kind: RuleIconKind.photo, no: no);
  if (r.contains('جوال') || r.contains('الهاتف') || r.contains('موبايل')) return (kind: RuleIconKind.phone, no: no);
  if (r.contains('أطفال') || r.contains('اطفال') || r.contains('الصغار')) return (kind: RuleIconKind.children, no: no);
  if (r.contains('لبس') || r.contains('ملابس') || r.contains('اللباس') || r.contains('الزي')) {
    return (kind: RuleIconKind.dress, no: no);
  }
  if (r.contains('موقف') || r.contains('مواقف') || r.contains('سيارات')) return (kind: RuleIconKind.parking, no: no);
  if (r.contains('موعد') || r.contains('وقت') || r.contains('الساعة') || r.contains('الحضور')) {
    return (kind: RuleIconKind.time, no: no);
  }
  return (kind: RuleIconKind.general, no: false);
}

/// الاقتراحات اللي تناسب اللي ينكتب الحين (أو كلها لو الحقل فاضي)، بدون
/// اللي انضاف قبل.
List<String> matchingSuggestions(List<String> all, String typed, {Iterable<String> exclude = const []}) {
  final used = exclude.map((e) => e.trim()).toSet();
  final t = typed.trim();
  final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => w.replaceFirst(RegExp(r'^ال'), ''));
  return all.where((s) {
    if (used.contains(s)) return false;
    if (t.isEmpty) return true;
    if (s == t) return false;
    return words.every((w) => s.contains(w));
  }).toList();
}
