/// أشكال التأثير المتساقط: رسومات بسيطة بألوان الدعوة بدل الإيموجي.
///
/// كل شكل طبقات، كل طبقة مسار SVG بمربع 100×100 (أوامر M L C Z فقط عشان
/// تنرسم بنفس المسار بالمعاينة بفلاتر وبصفحة الضيف) ولون من ألوان الدعوة:
/// accent (اللون الأساسي)، accent2 (لون التفاصيل)، gold، white، sage، أو
/// mix (لون عشوائي من الألوان لكل قطعة، للقصاصات).
///
/// وفيه أشكال وهج مرسومة كصور شفافة صغيرة (WebP من [kParticleImages]) بدل
/// المسارات: تلمع (نبض خفيف بالحجم والشفافية) وهي تنزل.
library;

import 'particle_images.dart';

class ParticleLayer {
  final String d;
  final String color;
  final double opacity;
  const ParticleLayer(this.d, this.color, [this.opacity = 1]);
}

class ParticleShape {
  final String id;
  final String label;
  final List<ParticleLayer> layers;

  /// يدور وهو ينزل (البتلات والقصاصات)، أو يتمايل بس (القلب والنجمة).
  final bool spins;

  /// معرّف صورة من [kParticleImages] لأشكال الوهج (بدل [layers]).
  final String? image;

  /// تكبير الشكل عن الحجم العادي (الوهج يحتاج مساحة أكبر عشان يبان).
  final double scale;

  /// هالة دافئة خفيفة حول الصور البيضاء عشان تبان على الخلفيات الفاتحة.
  final bool warmGlow;

  const ParticleShape(this.id, this.label, this.layers,
      {this.spins = true, this.image, this.scale = 1, this.warmGlow = false});

  /// صورة الشكل كـ data URI (لأشكال الوهج فقط).
  String? get imageUri => image == null ? null : kParticleImages[image];

  /// يلمع وهو ينزل (أشكال الوهج).
  bool get twinkles => image != null;
}

const _petal = 'M50 4 C78 22 88 52 70 78 C61 92 39 92 30 78 C12 52 22 22 50 4 Z';
const _petalIn = 'M50 22 C64 34 68 52 58 68 C54 75 46 75 42 68 C32 52 36 34 50 22 Z';
const _flower =
    'M50 50 C36 38 36 10 50 6 C64 10 64 38 50 50Z M50 50 C57.1 33 83.7 24.3 91.8 36.4 C92.4 51 65.7 59.6 50 50Z '
    'M50 50 C68.4 51.5 84.8 74.1 75.9 85.6 C62.2 90.6 45.7 67.9 50 50Z M50 50 C54.3 67.9 37.8 90.6 24.1 85.6 C15.2 74.1 31.6 51.5 50 50Z '
    'M50 50 C34.3 59.6 7.6 51 8.2 36.4 C16.3 24.3 42.9 33 50 50Z';
const _flowerIn =
    'M50 50 C47.6 40.1 56.7 27.7 64.2 30.4 C69.2 36.7 60.1 49.2 50 50Z M50 50 C58.7 44.7 73.3 49.5 73 57.5 C68.5 64.1 53.9 59.4 50 50Z '
    'M50 50 C57.7 56.6 57.7 72 50 74.2 C42.3 72 42.3 56.6 50 50Z M50 50 C46.1 59.4 31.5 64.1 27 57.5 C26.7 49.5 41.3 44.7 50 50Z '
    'M50 50 C39.9 49.2 30.8 36.7 35.8 30.4 C43.3 27.7 52.4 40.1 50 50Z';
const _heart = 'M50 88 C20 66 6 48 6 32 C6 18 17 8 30 8 C40 8 46 14 50 22 C54 14 60 8 70 8 C83 8 94 18 94 32 C94 48 80 66 50 88 Z';
const _sparkle = 'M50 2 C54 34 66 46 98 50 C66 54 54 66 50 98 C46 66 34 54 2 50 C34 46 46 34 50 2 Z';
const _star = 'M50 4 L61.2 34.6 L93.7 35.8 L68.1 55.9 L77 87.2 L50 69 L23 87.2 L31.9 55.9 L6.3 35.8 L38.8 34.6Z';
const _confetti = 'M30 38 L70 30 L74 58 L34 66 Z';
const _leaf = 'M10 90 C10 40 40 10 90 10 C90 60 60 90 10 90 Z';
const _leafVein = 'M14 86 L86 14 L88 16 L16 88 Z';
const _snow =
    'M50 50 L53 30 L50 4 L47 30Z M50 26 L62 16 L64 19 L52 29Z M50 26 L38 16 L36 19 L48 29Z M50 50 L68.8 42.6 L89.8 27 L65.8 37.4Z '
    'M70.8 38 L85.4 43.4 L83.8 46.6 L69.2 41.2Z M70.8 38 L73.4 22.6 L69.8 22.4 L67.2 37.8Z M50 50 L65.8 62.6 L89.8 73 L68.8 57.4Z '
    'M70.8 62 L73.4 77.4 L69.8 77.6 L67.2 62.2Z M70.8 62 L85.4 56.6 L83.8 53.4 L69.2 58.8Z M50 50 L47 70 L50 96 L53 70Z '
    'M50 74 L38 84 L36 81 L48 71Z M50 74 L62 84 L64 81 L52 71Z M50 50 L31.2 57.4 L10.2 73 L34.2 62.6Z '
    'M29.2 62 L14.6 56.6 L16.2 53.4 L30.8 58.8Z M29.2 62 L26.6 77.4 L30.2 77.6 L32.8 62.2Z M50 50 L34.2 37.4 L10.2 27 L31.2 42.6Z '
    'M29.2 38 L26.6 22.6 L30.2 22.4 L32.8 37.8Z M29.2 38 L14.6 43.4 L16.2 46.6 L30.8 41.2Z';

const kParticleShapes = <ParticleShape>[
  ParticleShape('petal', 'بتلات', [ParticleLayer(_petal, 'accent', .55), ParticleLayer(_petalIn, 'white', .35)]),
  ParticleShape('flower', 'زهور', [ParticleLayer(_flower, 'accent', .8), ParticleLayer(_flowerIn, 'white', .4), ParticleLayer('M44 50 C44 42 56 42 56 50 C56 58 44 58 44 50 Z', 'gold')]),
  ParticleShape('glitter', 'لمعة ذهبية', [ParticleLayer(_sparkle, 'gold')], spins: false),
  ParticleShape('star', 'نجوم', [ParticleLayer(_star, 'gold', .9)], spins: false),
  ParticleShape('heart', 'قلوب', [ParticleLayer(_heart, 'accent', .7)], spins: false),
  ParticleShape('confetti', 'قصاصات', [ParticleLayer(_confetti, 'mix')]),
  ParticleShape('leaf', 'أوراق', [ParticleLayer(_leaf, 'sage', .8), ParticleLayer(_leafVein, 'white', .35)]),
  ParticleShape('snow', 'ثلج', [ParticleLayer(_snow, 'white', .95)], spins: true),
  ParticleShape('rays', 'شعاع أبيض', [], image: 'rays', scale: 1.7, warmGlow: true),
  ParticleShape('flare', 'وهج ذهبي', [], image: 'flare', scale: 1.5),
  ParticleShape('cream_star', 'نجمة كريمية', [], image: 'cream_star', scale: 1.5, spins: false, warmGlow: true),
];

/// الإيموجي القديمة المحفوظة بدعوات سابقة، وش يقابلها من الأشكال الجديدة.
const kLegacyParticleEmoji = <String, String>{
  '🌹': 'flower',
  '🌸': 'petal',
  '❤️': 'heart',
  '❤': 'heart',
  '✨': 'glitter',
  '🎉': 'confetti',
  '❄️': 'snow',
  '❄': 'snow',
  '🕊️': 'leaf',
  '🕊': 'leaf',
};

/// معرّف الشكل من قيمة محفوظة (معرّف جديد أو إيموجي قديمة)، أو null.
String? particleIdFor(String value) {
  if (kParticleShapes.any((s) => s.id == value)) return value;
  return kLegacyParticleEmoji[value];
}

ParticleShape? particleShapeFor(String value) {
  final id = particleIdFor(value);
  if (id == null) return null;
  for (final s in kParticleShapes) {
    if (s.id == id) return s;
  }
  return null;
}

/// المعرّفات المختارة بدون تكرار (بعد تحويل الإيموجي القديمة).
List<String> normalizeParticleIds(Iterable<String> values) {
  final out = <String>[];
  for (final v in values) {
    final id = particleIdFor(v);
    if (id != null && !out.contains(id)) out.add(id);
  }
  return out;
}
