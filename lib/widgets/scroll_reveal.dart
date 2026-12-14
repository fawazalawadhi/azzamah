import 'package:flutter/material.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// يغلف أي قسم بحركة "دخول" لطيفة (تلاشي + انزلاق بسيط للأعلى) أول ما
/// يدخل مجال الرؤية أثناء السكرول. تشتغل مرة وحدة بس لكل قسم (ما تتكرر
/// لو المستخدم رجع سكرول لفوق وتحت)، والـ AnimationController يتوقف
/// تلقائياً بعد ما تخلص الحركة - أقل استهلاك ممكن، بدون أي مراقبة
/// مستمرة للسكرول نفسه (الاعتماد كامل على VisibilityDetector).
class ScrollRevealSection extends StatefulWidget {
  final Widget child;
  /// لازم يكون فريد لكل قسم بنفس الصفحة (مثلاً اسم نوع القسم بالإنجليزي)
  final String revealKey;
  const ScrollRevealSection({super.key, required this.child, required this.revealKey});

  @override
  State<ScrollRevealSection> createState() => _ScrollRevealSectionState();
}

class _ScrollRevealSectionState extends State<ScrollRevealSection> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  bool _played = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key('reveal-${widget.revealKey}'),
      onVisibilityChanged: (info) {
        if (!_played && info.visibleFraction > 0.15) {
          _played = true;
          _controller.forward();
        }
      },
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      ),
    );
  }
}
