import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/gate_shapes.dart';
import '../providers/design_provider.dart';
import '../services/pending_upload_cache.dart';
import '../theme/app_theme.dart';
import 'smart_image.dart';

/// يقص أي ودجت على شكل الغطاء (نفس مسارات المولّد بمربع ١٠٠×١٠٠).
class GateShapeClipper extends CustomClipper<Path> {
  final String shape;
  const GateShapeClipper(this.shape);

  @override
  Path getClip(Size size) => gateShapePath(shape, size);

  @override
  bool shouldReclip(GateShapeClipper oldClipper) => oldClipper.shape != shape;
}

Path gateShapePath(String shape, Size size) => svgPathToFlutter(gateShapeById(shape).svgPath, size);

/// يحوّل مسار SVG مطلق (M L H V C A Z) بمربع ١٠٠×١٠٠ لـ Path بالحجم المطلوب.
/// يكفي لأشكال kGateShapeList.
Path svgPathToFlutter(String d, Size size) {
  final sx = size.width / 100, sy = size.height / 100;
  final tokens = RegExp(r'[MLHVCAZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  final p = Path();
  var i = 0;
  var cmd = '';
  var cx = 0.0, cy = 0.0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final t = tokens[i];
    if (RegExp(r'^[MLHVCAZ]$').hasMatch(t)) {
      cmd = t;
      i++;
      if (cmd == 'Z') {
        p.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        cx = n();
        cy = n();
        p.moveTo(cx * sx, cy * sy);
        cmd = 'L';
        break;
      case 'L':
        cx = n();
        cy = n();
        p.lineTo(cx * sx, cy * sy);
        break;
      case 'H':
        cx = n();
        p.lineTo(cx * sx, cy * sy);
        break;
      case 'V':
        cy = n();
        p.lineTo(cx * sx, cy * sy);
        break;
      case 'C':
        final x1 = n(), y1 = n(), x2 = n(), y2 = n();
        cx = n();
        cy = n();
        p.cubicTo(x1 * sx, y1 * sy, x2 * sx, y2 * sy, cx * sx, cy * sy);
        break;
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n(), sweep = n();
        cx = n();
        cy = n();
        p.arcToPoint(Offset(cx * sx, cy * sy),
            radius: Radius.elliptical(rx * sx, ry * sy), rotation: rot, largeArc: large != 0, clockwise: sweep != 0);
        break;
      default:
        i++; // رمز غير معروف: نتخطاه
    }
  }
  return p;
}

/// معاينة الشكل نفسه: الصورة مقصوصة على الشكل، أو تدرّج بلون الدعوة
/// مع حروف الأسماء.
class GateShapePreview extends StatelessWidget {
  final String shape;
  final String? imagePath;
  final Color color1;
  final Color color2;
  final double size;

  const GateShapePreview({
    super.key,
    required this.shape,
    required this.imagePath,
    required this.color1,
    required this.color2,
    this.size = 64,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = (imagePath ?? '').isNotEmpty;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        foregroundPainter: _OutlinePainter(shape),
        child: ClipPath(
          clipper: GateShapeClipper(shape),
          child: hasImage
              ? SmartImage(path: imagePath, width: size, height: size, fit: BoxFit.cover)
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [color1, color2],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment(0, shape == 'heart' ? -0.2 : (shape == 'arch' ? 0.16 : 0)),
                    child: Icon(Icons.mail_outline_rounded, color: Colors.white.withValues(alpha: 0.92), size: size * 0.3),
                  ),
                ),
        ),
      ),
    );
  }
}

class _OutlinePainter extends CustomPainter {
  final String shape;
  _OutlinePainter(this.shape);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      gateShapePath(shape, size),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter oldDelegate) => oldDelegate.shape != shape;
}

/// بطاقة "غطاء الفتح" بالمحرر: تشغيل/إيقاف، اختيار الشكل، وصورة داخل الشكل.
class OpeningGateEditor extends StatelessWidget {
  final VoidCallback onPickImage;
  const OpeningGateEditor({super.key, required this.onPickImage});

  @override
  Widget build(BuildContext context) {
    final design = context.watch<DesignProvider>();
    final d = design.draft;
    final c1 = Color(d.primaryColorValue);
    final c2 = Color(d.accentDetailColorValue);
    final hasImage = (d.gateImagePath ?? '').isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: d.openingGate,
          onChanged: design.setOpeningGate,
          title: const Text('تفعيل غطاء الفتح', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            'الضيف يشوف الدعوة ورا زجاج وبالنص شكل، ويوم يضغط ينفتح الزجاج مثل الستارة ويشتغل الفيديو والموسيقى بالصوت',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSoft),
          ),
        ),
        if (d.openingGate) ...[
          const SizedBox(height: 8),
          const Text('شكل الغطاء', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            // أربعة بالسطر، والباقي ينزل تحت.
            final w = (box.maxWidth - 3 * 10) / 4;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final sh in kGateShapeList)
                  SizedBox(
                    width: w,
                    child: _ShapeTile(
                      key: ValueKey('gate-shape-${sh.id}'),
                      label: sh.label,
                      selected: d.gateShape == sh.id,
                      onTap: () => design.setGateShape(sh.id),
                      child: GateShapePreview(
                        shape: sh.id,
                        imagePath: d.gateImagePath,
                        color1: c1,
                        color2: c2,
                        size: w < 72 ? w - 16 : 56,
                      ),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('gate-pick-image'),
                  onPressed: onPickImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(hasImage ? 'تغيير الصورة' : 'صورة داخل الشكل'),
                ),
              ),
              if (hasImage) ...[
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'إزالة الصورة',
                  onPressed: () {
                    PendingUploadCache.discard(d.gateImagePath);
                    design.setGateImage(null);
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hasImage
                ? 'الصورة تتقص على الشكل تلقائياً، وتنضغط مثل باقي صور الدعوة.'
                : 'بدون صورة يظهر الشكل بلون الدعوة وبنصه أيقونة ظرف.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSoft),
          ),
        ],
      ],
    );
  }
}

class _ShapeTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _ShapeTile({super.key, required this.label, required this.selected, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final border = selected ? AppColors.pinkDeep : AppColors.textSoft.withValues(alpha: 0.25);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: selected ? 2 : 1),
            color: selected ? AppColors.pinkDeep.withValues(alpha: 0.06) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              child,
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}
