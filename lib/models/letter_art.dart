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

  const LetterArtStyle(this.id, this.label, {this.tintable = false, this.variants = const []});
}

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
String? letterArtGlyph(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  var c = String.fromCharCode(t.runes.first);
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

/// رابط صورة الحرف. [tinted] = النسخة الرمادية اللي تنضرب باللون.
String? letterArtUrl(String folder, String text, {bool tinted = false}) {
  final glyph = letterArtGlyph(text);
  final style = letterArtStyleOf(folder);
  if (glyph == null || style == null) return null;
  final hex = glyph.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0');
  final dir = tinted && style.tintable ? '$folder-tint' : folder;
  return '$kLetterArtBaseUrl/$dir/$hex.webp';
}
