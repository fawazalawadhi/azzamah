import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

/// يفتح نافذة اختيار لون كامل (Hue/Saturation wheel) وينادي [onSelected]
/// باللون النهائي لو المستخدم ضغط "استخدام هذا اللون". استُخدمت بدل تكرار
/// نفس منطق showDialog بكل مكان يحتاج اختيار لون حر بشاشة التصميم.
void showColorPickerDialog(BuildContext context, Color currentColor, void Function(Color) onSelected) {
  showDialog(
    context: context,
    builder: (ctx) => FullColorPickerDialog(initialColor: currentColor, onSelected: onSelected),
  );
}

/// دائرة لون مصمتة قابلة للضغط (تُستخدم لعرض اللون الأساسي/الثانوي/الخلفية
/// الحاليين وفتح [showColorPickerDialog] عليها).
class ColorDot extends StatelessWidget {
  final Color color;
  final VoidCallback onTap;
  const ColorDot({super.key, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 6)]),
      ),
    );
  }
}

/// دائرة لون صغيرة للعرض فقط (تُستخدم داخل معاينة الثيمات الجاهزة).
class PresetSwatchDot extends StatelessWidget {
  final Color color;
  final bool bordered;
  const PresetSwatchDot({super.key, required this.color, this.bordered = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: bordered ? Colors.grey.shade300 : Colors.transparent, width: 1),
      ),
    );
  }
}

class FullColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final void Function(Color) onSelected;
  const FullColorPickerDialog({super.key, required this.initialColor, required this.onSelected});

  @override
  State<FullColorPickerDialog> createState() => _FullColorPickerDialogState();
}

class _FullColorPickerDialogState extends State<FullColorPickerDialog> {
  late Color _current = widget.initialColor;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('اختر أي لون تحبه'),
      content: SingleChildScrollView(
        child: ColorPicker(
          pickerColor: _current,
          onColorChanged: (c) => setState(() => _current = c),
          enableAlpha: false,
          displayThumbColor: true,
          portraitOnly: true,
          pickerAreaHeightPercent: 0.7,
          labelTypes: const [ColorLabelType.rgb, ColorLabelType.hsv],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: () {
            widget.onSelected(_current);
            Navigator.pop(context);
          },
          child: const Text('استخدام هذا اللون'),
        ),
      ],
    );
  }
}
