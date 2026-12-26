// صور الحروف الجاهزة لعنصر «حرف متحرك». ملف دارت صافي (بدون فلاتر) لأن
// مولّد صفحة الدعوة يستخدمه، ونسخته على الويب بدون فلاتر.
//
// الصور ملفات ثابتة على الموقع (public/letters/) وتنرفع مع `firebase deploy`،
// فما تزيد حجم التطبيق:
//   letters/<الأسلوب>/<كود الحرف>.webp        مثال: letters/gold/0645.webp (م)
//   letters/<الأسلوب>-tint/<كود الحرف>.webp   نسخة رمادية للتلوين

const String kLetterArtBaseUrl = 'https://azzamah.com/letters';

/// لون جاهز لأسلوب (له صور خاصة فيه).
class LetterArtVariant {
  final String id; // اسم مجلد الصور
  final String label;
  final int swatch; // لون الدائرة بقائمة الاختيار
  const LetterArtVariant(this.id, this.label, this.swatch);
}

class LetterArtStyle {
  final String id;
  final String label;

  /// يتلوّن بأي لون يختاره المستخدم (له نسخة رمادية -tint).
  final bool tintable;

  /// الألوان الجاهزة للأساليب اللي ما تتلوّن. أولها هو الأصلي.
  final List<LetterArtVariant> variants;

  /// مجموعة رسم أبيض (الحروف القديمة والإنجليزي الإضافي): مجلد واحد بدون نسخة
  /// ‎-tint، واللون ينضرب فيه مباشرة. الحرف يختاره المستخدم من صورته.
  final bool plain;

  /// أشكال المجموعة [plain] بالترتيب، وكل شكل اسمه حرفه.
  final String glyphs;

  const LetterArtStyle(this.id, this.label, {this.tintable = false, this.variants = const [], this.plain = false, this.glyphs = ''});

  const LetterArtStyle.plainSet(this.id, this.label, this.glyphs) : tintable = true, variants = const [], plain = true;

  bool get isEnglishSet => plain && id.startsWith('en-');
  bool get isOldFontSet => plain && id.startsWith('siraj');
}

const String _sirajArabic = 'ءآأؤإئابةتثجحخدذرزسشصضطظعغفقكلمنهوىي';
const String _latinUpper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

const List<LetterArtStyle> kLetterArtStyles = [
  LetterArtStyle('gold', 'ذهب ملكي', tintable: true),
  LetterArtStyle('wreath', 'إكليل ذهبي', tintable: true),
  LetterArtStyle('mihrab', 'محراب', variants: [
    LetterArtVariant('mihrab', 'عنابي', 0xFF5C0818),
    LetterArtVariant('mihrab-emerald', 'زمردي', 0xFF064634),
    LetterArtVariant('mihrab-navy', 'كحلي', 0xFF10204E),
    LetterArtVariant('mihrab-black', 'أسود', 0xFF1A1618),
  ]),
  LetterArtStyle('pearl', 'لؤلؤ وزخرفة', tintable: true),
  LetterArtStyle('seal', 'ختم شمعي', variants: [
    LetterArtVariant('seal', 'عنابي', 0xFF860E22),
    LetterArtVariant('seal-emerald', 'زمردي', 0xFF0A6046),
    LetterArtVariant('seal-navy', 'كحلي', 0xFF1A2E66),
    LetterArtVariant('seal-black', 'أسود', 0xFF262224),
  ]),
  // الحروف القديمة (من خطوط التطبيق). الأشكال الإضافية فيها كانت على مفاتيح
  // لاتينية، وهي حروف عربية مو إنجليزي.
  LetterArtStyle.plainSet('siraj1', 'الخط القديم 1', _sirajArabic),
  LetterArtStyle.plainSet('siraj2', 'الخط القديم 2', '${_sirajArabic}ABCDEFG'),
  LetterArtStyle.plainSet('siraj3', 'الخط القديم 3', '$_sirajArabic${_latinUpper}abc'),
  LetterArtStyle.plainSet('en-21', 'إنجليزي 21', _latinUpper),
  LetterArtStyle.plainSet('en-22', 'إنجليزي 22', _latinUpper),
  LetterArtStyle.plainSet('en-23', 'إنجليزي 23', _latinUpper),
  LetterArtStyle.plainSet('en-24', 'إنجليزي 24', _latinUpper),
  LetterArtStyle.plainSet('en-25', 'إنجليزي 25', _latinUpper),
  LetterArtStyle.plainSet('en-26', 'إنجليزي 26', _latinUpper),
  LetterArtStyle.plainSet('en-27', 'إنجليزي 27', _latinUpper),
  LetterArtStyle.plainSet('en-28', 'إنجليزي 28', _latinUpper),
  LetterArtStyle.plainSet('en-29', 'إنجليزي 29', _latinUpper),
  LetterArtStyle.plainSet('en-30', 'إنجليزي 30', _latinUpper),
  LetterArtStyle.plainSet('en-31', 'إنجليزي 31', _latinUpper),
  LetterArtStyle.plainSet('en-32', 'إنجليزي 32', _latinUpper),
];

const String kDefaultLetterArt = 'gold';

/// ألوان تلوين جاهزة (null بالعنصر = لون الصورة الأصلي).
const List<int> kLetterArtTints = [
  0xFFFFFFFF, // فضي/أبيض
  0xFFE8A598, // ذهبي وردي
  0xFF3FA37A, // زمردي
  0xFF4A6FD0, // أزرق ملكي
  0xFFB03060, // توتي
  0xFF8A6BD1, // بنفسجي
];

/// ألوان المجموعات البيضاء (null = أبيض).
const List<int> kPlainLetterTints = [
  0xFFCCA24E, // ذهبي
  0xFF5C0818, // عنابي
  0xFF000000, // أسود
  0xFFE8A598,
  0xFF3FA37A,
  0xFF4A6FD0,
];

const List<String> kArabicArtLetters = [
  'ا', 'أ', 'إ', 'ب', 'ت', 'ث', 'ج', 'ح', 'خ', 'د', 'ذ', 'ر', 'ز', 'س', 'ش', 'ص', //
  'ض', 'ط', 'ظ', 'ع', 'غ', 'ف', 'ق', 'ك', 'ل', 'م', 'ن', 'ه', 'و', 'ي',
];

const List<String> kEnglishArtLetters = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
];

/// أشكال الهمزة (غير أ و إ) والتاء المربوطة والألف المقصورة تاخذ صورة حرفها الأساسي،
/// والإنجليزي الصغير ياخذ صورة الكبير. null لو الحرف ما له صورة.
/// المجموعات البيضاء ([folder]) عندها أشكالها كما هي (a غير A في الخط القديم).
String? letterArtGlyph(String text, [String? folder]) {
  final t = text.trim();
  if (t.isEmpty) return null;
  var c = String.fromCharCode(t.runes.first);
  final style = letterArtStyleOf(folder);
  if (style != null && style.plain) {
    if (style.glyphs.contains(c)) return c;
    final upper = c.toUpperCase();
    return style.isEnglishSet && style.glyphs.contains(upper) ? upper : null;
  }
  const same = {'آ': 'ا', 'ٱ': 'ا', 'ة': 'ه', 'ى': 'ي', 'ئ': 'ي', 'ؤ': 'و'};
  c = same[c] ?? c.toUpperCase();
  return kArabicArtLetters.contains(c) || kEnglishArtLetters.contains(c) ? c : null;
}

/// الأسلوب اللي يتبعه مجلد صور معيّن (mihrab-navy ← mihrab).
LetterArtStyle? letterArtStyleOf(String? folder) {
  if (folder == null) return null;
  for (final s in kLetterArtStyles) {
    if (s.id == folder || s.variants.any((v) => v.id == folder)) return s;
  }
  return null;
}

/// كل أسماء المجلدات المقبولة بحقل letterArt.
List<String> get kLetterArtFolders => [
      for (final s in kLetterArtStyles)
        if (s.variants.isEmpty) s.id else ...s.variants.map((v) => v.id),
    ];

/// الحرف اللي يبقى لما ينتقل العنصر من أسلوب [from] إلى [to]. الأشكال اللي على
/// مفاتيح لاتينية في الخط القديم حروف عربية، فما تتحول لإنجليزي ولا العكس.
String letterArtTextFor(String text, LetterArtStyle? from, LetterArtStyle to, {bool english = false}) {
  final fallback = to.isEnglishSet || (english && !to.isOldFontSet) ? 'A' : 'ح';
  final t = text.trim();
  if (t.isEmpty) return fallback;
  final c = String.fromCharCode(t.runes.first);
  final latin = RegExp('[A-Za-z]').hasMatch(c);
  final oldToNew = (from?.isOldFontSet ?? false) && !to.isOldFontSet;
  final newToOld = !(from?.isOldFontSet ?? false) && to.isOldFontSet;
  if (latin && (oldToNew || newToOld)) return fallback;
  return letterArtGlyph(c, to.variants.isEmpty ? to.id : to.variants.first.id) == null ? fallback : c;
}

/// رابط صورة الحرف. [tinted] = النسخة الرمادية اللي تنضرب باللون.
String? letterArtUrl(String folder, String text, {bool tinted = false}) {
  final glyph = letterArtGlyph(text, folder);
  final style = letterArtStyleOf(folder);
  if (glyph == null || style == null) return null;
  final hex = glyph.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0');
  final dir = tinted && style.tintable && !style.plain ? '$folder-tint' : folder;
  return '$kLetterArtBaseUrl/$dir/$hex.webp';
}
