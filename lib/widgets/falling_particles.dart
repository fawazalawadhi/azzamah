import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../models/particle_shapes.dart';
import 'opening_gate_editor.dart' show svgPathToFlutter;
import 'smart_image.dart';

/// تأثير بصري بسيط: مجموعة إيموجي (وردة، قلب، نجمة...) أو صورة PNG مخصصة
/// تتساقط باستمرار من أعلى الشاشة لأسفلها بحركة وسرعة عشوائية خفيفة،
/// فوق محتوى الدعوة. مصمم ليكون decorative فقط (IgnorePointer) بحيث ما
/// يعيق التفاعل تحته.
class FallingParticles extends StatefulWidget {
  final List<String> emojis; // مثال: ['🌹','✨'] - يُستخدم لو ما فيه صورة مخصصة
  final String? imagePath; // صورة PNG مخصصة - لو محددة تُستخدم بدل الإيموجي
  final int count;
  final int durationSeconds; // "المؤقت": مدة دورة التساقط الكاملة (كل ما قلّت، صارت أسرع)
  final Color accent;
  final Color accent2;

  const FallingParticles({
    super.key,
    required this.emojis,
    this.imagePath,
    this.count = 14,
    this.durationSeconds = 8,
    this.accent = const Color(0xFF6B1F4F),
    this.accent2 = const Color(0xFFCFA75A),
  });

  @override
  State<FallingParticles> createState() => _FallingParticlesState();
}

class _FallingParticlesState extends State<FallingParticles> with TickerProviderStateMixin {
  late AnimationController _controller;
  final _random = Random();
  late List<_Particle> _particles;
  List<String> get _ids => normalizeParticleIds(widget.emojis);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration(seconds: widget.durationSeconds))..repeat();
    _particles = List.generate(widget.count, (_) => _spawn());
  }

  _Particle _spawn() {
    return _Particle(
      emoji: _ids.isEmpty ? '' : _ids[_random.nextInt(_ids.length)],
      mix: _random.nextInt(3),
      spin: (_random.nextDouble() - .5) * 4,
      xFraction: _random.nextDouble(),
      startDelay: _random.nextDouble(),
      speedFactor: 0.6 + _random.nextDouble() * 0.8,
      size: 16 + _random.nextDouble() * 14,
      swayFactor: _random.nextDouble() * 20,
      twinklePhase: _random.nextDouble(),
      twinkleSpeed: 3 + _random.nextDouble() * 3,
    );
  }

  @override
  void didUpdateWidget(covariant FallingParticles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.durationSeconds != widget.durationSeconds) {
      _controller.dispose();
      _controller = AnimationController(vsync: this, duration: Duration(seconds: widget.durationSeconds))..repeat();
    }
    if (oldWidget.emojis.join() != widget.emojis.join() ||
        oldWidget.count != widget.count ||
        oldWidget.imagePath != widget.imagePath) {
      _particles = List.generate(widget.count, (_) => _spawn());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _particleVisual(_Particle p) {
    if (widget.imagePath != null && widget.imagePath!.isNotEmpty) {
      return SmartImage(path: widget.imagePath, width: p.size, height: p.size);
    }
    final shape = particleShapeFor(p.emoji);
    if (shape == null) return const SizedBox.shrink();
    return ParticleGlyph(shape, size: p.size * shape.scale, accent: widget.accent, accent2: widget.accent2, mix: p.mix);
  }

  /// لمعة أشكال الوهج: نبض بالحجم والشفافية (نفس fallTwinkle بصفحة الضيف).
  Widget _twinkle(_Particle p, double progress, Widget child) {
    final t = 0.5 + 0.5 * sin((progress * p.twinkleSpeed + p.twinklePhase) * 2 * pi);
    return Opacity(
      opacity: .62 + .38 * t,
      child: Transform.scale(scale: .82 + .26 * t, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.imagePath != null && widget.imagePath!.isNotEmpty;
    if (!hasImage && _ids.isEmpty) return const SizedBox.shrink();

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: _particles.map((p) {
                  // تقدّم كل جسيم دورة كاملة (0 -> 1) بسرعة مختلفة قليلاً،
                  // مع تأخير بداية عشوائي لتفادي كل الجسيمات تتساقط بنفس التوقيت
                  final progress = ((_controller.value * p.speedFactor) + p.startDelay) % 1.0;
                  final y = progress * (constraints.maxHeight + 40) - 20;
                  final sway = sin(progress * 2 * pi * 2) * p.swayFactor;
                  final x = p.xFraction * constraints.maxWidth + sway;
                  final opacity = (1 - (progress - 0.85).clamp(0, 0.15) / 0.15).clamp(0.0, 1.0);
                  final shape = particleShapeFor(p.emoji);
                  final glow = !hasImage && (shape?.twinkles ?? false);
                  // الوهج يدور أبطأ بكثير من البتلات.
                  final turn = glow ? progress * p.spin * .5 * pi : progress * p.spin * pi;
                  Widget visual = Transform.rotate(
                    angle: (shape?.spins ?? false) ? turn : sin(progress * 2 * pi) * .25,
                    child: _particleVisual(p),
                  );
                  if (glow) visual = _twinkle(p, progress, visual);
                  return Positioned(
                    left: x.clamp(0, constraints.maxWidth - 20),
                    top: y,
                    child: Opacity(opacity: opacity.toDouble(), child: visual),
                  );
                }).toList(),
              );
            },
          );
        },
      ),
    );
  }
}

class _Particle {
  final String emoji;
  final double xFraction;
  final double startDelay;
  final double speedFactor;
  final double size;
  final double swayFactor;
  final int mix;
  final double spin;
  final double twinklePhase;
  final double twinkleSpeed;

  _Particle({
    required this.emoji,
    required this.mix,
    required this.spin,
    required this.xFraction,
    required this.startDelay,
    required this.speedFactor,
    required this.size,
    required this.swayFactor,
    required this.twinklePhase,
    required this.twinkleSpeed,
  });
}

final _imageBytes = <String, Uint8List>{};

Uint8List? _bytesFor(ParticleShape shape) {
  final uri = shape.imageUri;
  if (uri == null) return null;
  return _imageBytes.putIfAbsent(shape.id, () => base64Decode(uri.substring(uri.indexOf(',') + 1)));
}

/// رسمة شكل واحد: مسارات بألوان الدعوة، أو صورة الوهج لأشكال الوهج.
class ParticleGlyph extends StatelessWidget {
  final ParticleShape shape;
  final double size;
  final Color accent;
  final Color accent2;
  final int mix;
  const ParticleGlyph(this.shape,
      {super.key, required this.size, this.accent = const Color(0xFF6B1F4F), this.accent2 = const Color(0xFFCFA75A), this.mix = 0});

  @override
  Widget build(BuildContext context) {
    final bytes = _bytesFor(shape);
    if (bytes != null) {
      final img = Image.memory(bytes, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium);
      if (!shape.warmGlow) return img;
      // هالة دافئة خفيفة (مثل drop-shadow بصفحة الضيف) عشان الأبيض يبان على الفاتح.
      return SizedBox.square(
        dimension: size,
        child: Stack(children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
            child: Image.memory(bytes, width: size, height: size, color: const Color(0x80BE913C), colorBlendMode: BlendMode.srcIn, gaplessPlayback: true),
          ),
          img,
        ]),
      );
    }
    return CustomPaint(size: Size.square(size), painter: ParticlePainter(shape, accent: accent, accent2: accent2, mix: mix));
  }
}


/// يرسم شكل من [kParticleShapes] بألوان الدعوة (نفس رسم صفحة الضيف).
class ParticlePainter extends CustomPainter {
  final ParticleShape shape;
  final Color accent;
  final Color accent2;
  final int mix;
  ParticlePainter(this.shape, {required this.accent, required this.accent2, this.mix = 0});

  Color _color(String role) {
    switch (role) {
      case 'accent':
        return accent;
      case 'accent2':
        return accent2;
      case 'gold':
        return const Color(0xFFD4AF62);
      case 'sage':
        return const Color(0xFF8FA383);
      case 'white':
        return Colors.white;
      default:
        return [accent, const Color(0xFFD4AF62), accent2][mix % 3];
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in shape.layers) {
      final paint = Paint()..color = _color(l.color).withValues(alpha: l.opacity);
      canvas.drawPath(svgPathToFlutter(l.d, size), paint);
    }
  }

  @override
  bool shouldRepaint(covariant ParticlePainter old) =>
      old.shape != shape || old.accent != accent || old.accent2 != accent2 || old.mix != mix;
}
