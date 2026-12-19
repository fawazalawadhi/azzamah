import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/invitation_draft.dart';
import '../providers/design_provider.dart';
import '../services/pending_upload_cache.dart';
import '../theme/app_theme.dart';
import 'smart_image.dart';

/// أشكال غطاء الفتح بنفس ترتيب ظهورها بالمحرر. القيم نفسها اللي يقرأها
/// مولّد صفحة الضيف (heart / circle / square).
const kGateShapes = <String, String>{
  'heart': 'قلب',
  'circle': 'دائرة',
  'square': 'مربع',
};

/// حروف الأسماء اللي تظهر داخل الشكل لو ما فيه صورة: "سالم وريم" -> "س & ر".
/// نفس منطق المولّد عشان المعاينة بالمحرر تطابق صفحة الضيف.
String gateInitials(InvitationDraft d) {
  final raw = (d.closingNamesText.trim().isNotEmpty ? d.closingNamesText : d.titleText).trim();
  final parts = raw
      .split(RegExp(r'\s*&\s*|\s*،\s*|\s*,\s*|\s+و(?=\S)'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  String first(String p) {
    final t = p.replaceFirst(RegExp(r'^ال'), '');
    return t.isEmpty ? p.substring(0, 1) : t.substring(0, 1);
  }

  return parts.length >= 2 ? '${first(parts[0])} & ${first(parts[1])}' : first(parts[0]);
}

/// يقص أي ودجت على شكل الغطاء (نفس مسارات المولّد بمربع ١٠٠×١٠٠).
class GateShapeClipper extends CustomClipper<Path> {
  final String shape;
  const GateShapeClipper(this.shape);

  @override
  Path getClip(Size size) => gateShapePath(shape, size);

  @override
  bool shouldReclip(GateShapeClipper oldClipper) => oldClipper.shape != shape;
}

Path gateShapePath(String shape, Size size) {
  final sx = size.width / 100, sy = size.height / 100;
  final p = Path();
  switch (shape) {
    case 'circle':
      p.addOval(Rect.fromLTWH(4 * sx, 4 * sy, 92 * sx, 92 * sy));
      break;
    case 'square':
      p.addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(5 * sx, 5 * sy, 90 * sx, 90 * sy),
        Radius.circular(19 * sx),
      ));
      break;
    default: // heart
      p
        ..moveTo(50 * sx, 90 * sy)
        ..cubicTo(22 * sx, 70 * sy, 4 * sx, 54 * sy, 4 * sx, 33 * sy)
        ..cubicTo(4 * sx, 18 * sy, 15 * sx, 8 * sy, 29 * sx, 8 * sy)
        ..cubicTo(38 * sx, 8 * sy, 45 * sx, 13 * sy, 50 * sx, 21 * sy)
        ..cubicTo(55 * sx, 13 * sy, 62 * sx, 8 * sy, 71 * sx, 8 * sy)
        ..cubicTo(85 * sx, 8 * sy, 96 * sx, 18 * sy, 96 * sx, 33 * sy)
        ..cubicTo(96 * sx, 54 * sy, 78 * sx, 70 * sy, 50 * sx, 90 * sy)
        ..close();
  }
  return p;
}

/// معاينة الشكل نفسه: الصورة مقصوصة على الشكل، أو تدرّج بلون الدعوة
/// مع حروف الأسماء.
class GateShapePreview extends StatelessWidget {
  final String shape;
  final String? imagePath;
  final String initials;
  final Color color1;
  final Color color2;
  final double size;

  const GateShapePreview({
    super.key,
    required this.shape,
    required this.imagePath,
    required this.initials,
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
                    alignment: Alignment(0, shape == 'heart' ? -0.12 : 0),
                    child: Text(
                      initials,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.2),
                    ),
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
    final initials = gateInitials(d);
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
            'الضيف يشوف الغلاف مغبّش وبالنص شكل، ويوم يضغط عليه تنفتح الدعوة ويشتغل الفيديو والموسيقى بالصوت',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSoft),
          ),
        ),
        if (d.openingGate) ...[
          const SizedBox(height: 8),
          const Text('شكل الغطاء', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final e in kGateShapes.entries) ...[
                Expanded(
                  child: _ShapeTile(
                    key: ValueKey('gate-shape-${e.key}'),
                    label: e.value,
                    selected: d.gateShape == e.key,
                    onTap: () => design.setGateShape(e.key),
                    child: GateShapePreview(
                      shape: e.key,
                      imagePath: d.gateImagePath,
                      initials: initials,
                      color1: c1,
                      color2: c2,
                    ),
                  ),
                ),
                if (e.key != kGateShapes.keys.last) const SizedBox(width: 10),
              ],
            ],
          ),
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
                : 'بدون صورة يظهر أول حرف من كل اسم داخل الشكل.',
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
