import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// الشريط المنقوش (Ribbon) — بصمة الهوية البصرية المتكررة لعزّامة،
/// نفس النقشة المستخدمة أعلى وأسفل الموقع التسويقي (`.ribbon` بملف CSS).
///
/// شريط رفيع بخمس ألوان متكررة (خمري، ذهبي، زيتي، كريمي، وردي) يُستخدم
/// كفاصل زخرفي بين الأقسام — مثلاً أعلى شاشة السبلاش، أو بين قسمين
/// بشاشة "من نحن"، أو أعلى/أسفل بطاقة دعوة مطبوعة.
///
/// مثال:
/// ```dart
/// Column(
///   children: [
///     const WovenRibbon(),
///     Expanded(child: ...),
///   ],
/// )
/// ```
class WovenRibbon extends StatelessWidget {
  final double height;

  const WovenRibbon({super.key, this.height = 8});

  static const List<Color> _sequence = [
    AppColors.maroon,
    AppColors.gold,
    AppColors.olive,
    AppColors.cream,
    AppColors.rose,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const segmentWidth = 26.0;
          final segmentCount = (constraints.maxWidth / segmentWidth).ceil();
          return Row(
            children: List.generate(segmentCount, (i) {
              return Container(
                width: segmentWidth,
                height: height,
                color: _sequence[i % _sequence.length],
              );
            }),
          );
        },
      ),
    );
  }
}
