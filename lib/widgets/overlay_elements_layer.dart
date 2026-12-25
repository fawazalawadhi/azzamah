import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/overlay_element.dart';
import '../theme/app_fonts.dart';
import 'letter_art_image.dart';
import 'smart_image.dart';

/// يعرض كل العناصر المتحركة (نص/صورة) فوق الفيديو، بالاعتماد على
/// [elapsedSeconds] المنقضي منذ بداية تشغيل الفيديو. كل عنصر يبدأ حركته
/// عند [OverlayElement.startDelaySeconds] وتستغرق [OverlayElement.durationSeconds].
class OverlayElementsLayer extends StatelessWidget {
  final List<OverlayElement> elements;
  final double elapsedSeconds;

  const OverlayElementsLayer({super.key, required this.elements, required this.elapsedSeconds});

  @override
  Widget build(BuildContext context) {
    if (elements.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        // عامل تحجيم fontSize/shadowBlur نسبةً للعرض الفعلي للإطار هنا -
        // شوف تعليق [overlayFontReferenceWidth] لسبب الحاجة له: بدونه، نفس
        // رقم fontSize المحفوظ يطلع بحجم مختلف كل ما اختلف عرض الإطار
        // (هنا مقابل التصدير النهائي).
        final fontScale = constraints.maxWidth / overlayFontReferenceWidth;
        return IgnorePointer(
          child: Stack(
            children: elements.map((e) => _buildElement(e, fontScale, constraints.biggest)).toList(),
          ),
        );
      },
    );
  }

  Widget _buildElement(OverlayElement el, double fontScale, Size frameSize) {
    final localElapsed = elapsedSeconds - el.startDelaySeconds;
    if (localElapsed < 0) return const SizedBox.shrink(); // لسا ما جا وقت ظهوره

    final rawProgress = el.durationSeconds <= 0 ? 1.0 : (localElapsed / el.durationSeconds).clamp(0.0, 1.0);
    final curved = Curves.easeOut.transform(rawProgress);

    final opacity = (curved * el.opacity).clamp(0.0, 1.0);
    double scale = 1.0;
    Offset translate = Offset.zero;

    switch (el.animationType) {
      case OverlayAnimationType.fade:
        break;
      case OverlayAnimationType.slideUp:
        translate = Offset(0, (1 - curved) * 40);
        break;
      case OverlayAnimationType.slideDown:
        translate = Offset(0, (1 - curved) * -40);
        break;
      case OverlayAnimationType.scale:
        scale = 0.7 + curved * 0.3;
        break;
      case OverlayAnimationType.zoom:
        scale = 0.3 + curved * 0.7;
        break;
    }

    final artSide = el.fontSize * letterArtSideFactor * fontScale;
    Widget content;
    if (el.isLetterArt) {
      content = LetterArtImage(element: el, side: artSide, fontScale: fontScale);
    } else if (el.type == OverlayElementType.text) {
      content = Text(
        el.text,
        textAlign: TextAlign.center,
        style: AppFonts.style(el.fontFamily, fontSize: el.fontSize * fontScale, fontWeight: FontWeight.w700, color: Color(el.colorValue)),
      );
    } else if (el.type == OverlayElementType.letters) {
      content = Text(
        el.text,
        textAlign: TextAlign.center,
        style: AppFonts.style(
          // كل عنصر "أحرف" يختار خطه بنفسه من lettersFontFamilies (شوف
          // el.fontFamily) - قبل كان مثبّت دائماً على lettersFontFamily
          // الأصلي بغض النظر عمّا اختاره المستخدم فعلياً بنافذة التعديل.
          el.fontFamily,
          fontSize: el.fontSize * fontScale,
          fontWeight: FontWeight.w700,
          color: Color(el.colorValue),
        ).copyWith(
          shadows: el.shadowEnabled
              ? [Shadow(color: Color(el.shadowColorValue), blurRadius: el.shadowBlur * fontScale)]
              : null,
        ),
      );
    } else {
      content = _OverlayImage(path: el.imagePath);
    }

    // قلب الاتجاه (رأسي/أفقي) - خاص بعنصر "الأحرف" حالياً، لكن مطبَّق
    // بشكل عام هنا لأنه بلا أثر على الأنواع الأخرى (قيمه الافتراضية false).
    if (el.flipVertical || el.flipHorizontal) {
      content = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(el.flipHorizontal ? -1.0 : 1.0, el.flipVertical ? -1.0 : 1.0, 1.0),
        child: content,
      );
    }

    // الموضع: نقطة (positionX, positionY) تمثّل *مركز* العنصر مباشرة، كنسبة
    // خطّية من -1..1 لعرض/ارتفاع الإطار - بغض النظر عن حجم العنصر نفسه.
    // هذا **يطابق بالضبط** صيغة التموضع بتصدير HTML (`left = (x+1)/2 * 100%`
    // + `transform: translate(-50%, -50%)`), وهو سبب استبدال Align هنا: كان
    // Align يوزّع الموقع بالاعتماد على حجم العنصر نفسه (يسحبه للداخل كل ما
    // كبر)، بصيغة مختلفة تماماً عن صيغة الـHTML البسيطة - فكان نفس الموقع
    // المحفوظ يطلع بمكان مختلف قليلاً بالمعاينة داخل التطبيق عن الصفحة
    // المنشورة فعلياً، خصوصاً بالعناصر الكبيرة أو القريبة من الحواف.
    final leftPx = (el.positionX + 1) / 2 * frameSize.width;
    final topPx = (el.positionY + 1) / 2 * frameSize.height;
    return Positioned(
      left: leftPx,
      top: topPx,
      width: el.isLetterArt ? artSide : el.widthFraction * frameSize.width,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: translate,
            child: Transform.rotate(
              angle: el.rotationDegrees * math.pi / 180,
              child: Transform.scale(scale: scale, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverlayImage extends StatelessWidget {
  final String? path;
  const _OverlayImage({required this.path});

  @override
  Widget build(BuildContext context) {
    if (path == null || path!.isEmpty) return const SizedBox.shrink();
    return SmartImage(path: path);
  }
}
