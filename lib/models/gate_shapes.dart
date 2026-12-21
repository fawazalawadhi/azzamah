/// أشكال زر غطاء الفتح. مصدر واحد لصفحة الضيف (مسار SVG بمربع ١٠٠×١٠٠)
/// ولمعاينة المحرر (نفس المسار يتحوّل لـ Path بفلاتر).
class GateShape {
  final String id;
  final String label;

  /// مسار SVG مطلق (M L C A H V Z) بمربع ١٠٠×١٠٠.
  final String svgPath;

  const GateShape(this.id, this.label, this.svgPath);
}

const kGateShapeList = <GateShape>[
  GateShape('heart', 'قلب',
      'M50 90 C22 70 4 54 4 33 C4 18 15 8 29 8 C38 8 45 13 50 21 C55 13 62 8 71 8 C85 8 96 18 96 33 C96 54 78 70 50 90 Z'),
  GateShape('circle', 'دائرة', 'M50 4 A46 46 0 0 1 50 96 A46 46 0 0 1 50 4 Z'),
  GateShape('square', 'مربع',
      'M24 5 H76 A19 19 0 0 1 95 24 V76 A19 19 0 0 1 76 95 H24 A19 19 0 0 1 5 76 V24 A19 19 0 0 1 24 5 Z'),
  GateShape('arch', 'قوس', 'M14 96 V46 A36 36 0 0 1 86 46 V96 Z'),
  GateShape('oval', 'بيضاوي', 'M50 3 A36 47 0 0 1 50 97 A36 47 0 0 1 50 3 Z'),
  GateShape('seal', 'ختم',
      'M50 10 A9.6 9.6 0 0 1 67.4 14 A9.6 9.6 0 0 1 81.3 25.1 A9.6 9.6 0 0 1 89 41.1 A9.6 9.6 0 0 1 89 58.9 '
          'A9.6 9.6 0 0 1 81.3 74.9 A9.6 9.6 0 0 1 67.4 86 A9.6 9.6 0 0 1 50 90 A9.6 9.6 0 0 1 32.6 86 '
          'A9.6 9.6 0 0 1 18.7 74.9 A9.6 9.6 0 0 1 11 58.9 A9.6 9.6 0 0 1 11 41.1 A9.6 9.6 0 0 1 18.7 25.1 '
          'A9.6 9.6 0 0 1 32.6 14 A9.6 9.6 0 0 1 50 10 Z'),
  GateShape('star', 'نجمة',
      'M50 2 L64.5 14.9 L83.9 16.1 L85.1 35.5 L98 50 L85.1 64.5 L83.9 83.9 L64.5 85.1 L50 98 L35.5 85.1 '
          'L16.1 83.9 L14.9 64.5 L2 50 L14.9 35.5 L16.1 16.1 L35.5 14.9 Z'),
];

final kGateShapeIds = {for (final s in kGateShapeList) s.id};

GateShape gateShapeById(String? id) =>
    kGateShapeList.firstWhere((s) => s.id == id, orElse: () => kGateShapeList.first);
