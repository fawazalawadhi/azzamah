import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// مشهد "المبخرة والدخان المتصاعد" المتحرك — نفس عنصر الهيرو بالموقع
/// التسويقي (`.smoke-scene`)، يُستخدم بشاشة السبلاش أو أي مكان يحتاج
/// إبراز هوية عزّامة بحركة هادئة بدل صورة ثابتة.
///
/// ثلاث خيوط دخان شفافة تتصاعد وتتلاشى بتوقيت متداخل بشكل مستمر
/// (loop)، فوق شكل مبخرة بسيط مرسوم مباشرة (بدون الحاجة لصورة خارجية).
///
/// مثال:
/// ```dart
/// const SizedBox(
///   width: 200, height: 260,
///   child: SmokeRiseWidget(),
/// )
/// ```
class SmokeRiseWidget extends StatefulWidget {
  final Color burnerColor;
  final List<Color> smokeColors;

  const SmokeRiseWidget({
    super.key,
    this.burnerColor = AppColors.goldDeep,
    this.smokeColors = const [AppColors.gold, AppColors.goldDeep, AppColors.rose],
  });

  @override
  State<SmokeRiseWidget> createState() => _SmokeRiseWidgetState();
}

class _SmokeRiseWidgetState extends State<SmokeRiseWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 4500))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return CustomPaint(
          painter: _SmokePainter(
            progress: _controller.value,
            burnerColor: widget.burnerColor,
            smokeColors: widget.smokeColors,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _SmokePainter extends CustomPainter {
  final double progress; // 0..1 تدور باستمرار
  final Color burnerColor;
  final List<Color> smokeColors;

  _SmokePainter({required this.progress, required this.burnerColor, required this.smokeColors});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final burnerTop = size.height * 0.62;

    // ── المبخرة (شكل مبسّط) ──
    final burnerPaint = Paint()..color = burnerColor;
    final base = Rect.fromCenter(center: Offset(cx, size.height * 0.92), width: size.width * 0.42, height: size.height * 0.05);
    canvas.drawOval(base, burnerPaint);
    final body = Path()
      ..moveTo(cx - size.width * 0.16, size.height * 0.92)
      ..lineTo(cx - size.width * 0.11, burnerTop)
      ..quadraticBezierTo(cx, burnerTop - size.height * 0.03, cx + size.width * 0.11, burnerTop)
      ..lineTo(cx + size.width * 0.16, size.height * 0.92)
      ..close();
    canvas.drawPath(body, burnerPaint);
    canvas.drawCircle(Offset(cx, burnerTop - size.height * 0.05), size.width * 0.025, burnerPaint);

    // ── ثلاث خيوط دخان متداخلة التوقيت ──
    for (var i = 0; i < 3; i++) {
      final localT = (progress + i / 3) % 1.0;
      _drawSmokeThread(canvas, size, cx, burnerTop, localT, smokeColors[i % smokeColors.length]);
    }
  }

  void _drawSmokeThread(Canvas canvas, Size size, double cx, double startY, double t, Color color) {
    // يظهر ويتلاشى بمنحنى: يبدأ خفيف، يقوى، ثم يخفت مع الصعود لأعلى
    final opacity = (sin(t * pi).clamp(0.0, 1.0)) * 0.75;
    if (opacity <= 0.02) return;

    final riseHeight = size.height * 0.55 * t;
    final sway = sin(t * pi * 2.4) * size.width * 0.09;

    final path = Path()..moveTo(cx, startY);
    final segments = 4;
    for (var s = 1; s <= segments; s++) {
      final segT = s / segments;
      final y = startY - riseHeight * segT;
      final x = cx + sway * sin(segT * pi * 1.6) * segT;
      path.lineTo(x, y);
    }

    final paint = Paint()
      ..color = color.withOpacity(opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SmokePainter oldDelegate) => oldDelegate.progress != progress;
}
