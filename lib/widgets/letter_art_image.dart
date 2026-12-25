import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/letter_art.dart';
import '../models/overlay_element.dart';
import 'smart_image.dart';

/// صورة الحرف الجاهزة لعنصر «الأحرف»، بضلع [side]. نفس رسم صفحة الضيف
/// (invitation_html_generator.dart): التلوين ضرب اللون بالنسخة الرمادية،
/// والظل نسخة مغبّشة من شكل الصورة خلفها.
class LetterArtImage extends StatelessWidget {
  final OverlayElement element;
  final double side;
  final double fontScale;

  const LetterArtImage({super.key, required this.element, required this.side, this.fontScale = 1});

  @override
  Widget build(BuildContext context) {
    final folder = element.letterArt;
    final tint = element.letterTint;
    final tinted = tint != null && (letterArtStyleOf(folder)?.tintable ?? false);
    final url = folder == null ? null : letterArtUrl(folder, element.text, tinted: tinted);
    if (url == null) return SizedBox(width: side, height: side);

    Widget image = SmartImage(path: url, width: side, height: side, fit: BoxFit.contain);
    if (tinted) {
      image = ColorFiltered(colorFilter: ColorFilter.mode(Color(tint), BlendMode.modulate), child: image);
    }
    if (!element.shadowEnabled) return image;
    final sigma = element.shadowBlur * fontScale / 2;
    return Stack(
      alignment: Alignment.center,
      children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal),
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(Color(element.shadowColorValue), BlendMode.srcIn),
            child: SmartImage(path: url, width: side, height: side, fit: BoxFit.contain),
          ),
        ),
        image,
      ],
    );
  }
}
