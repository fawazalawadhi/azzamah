import 'package:flutter/material.dart';
import '../../../theme/app_fonts.dart';

/// قائمة منسدلة لاختيار خط من [AppFonts.available]، مع معاينة كل خط بشكله
/// الفعلي داخل القائمة نفسها.
class FontDropdown extends StatelessWidget {
  final String label;
  final String value;
  final void Function(String) onChanged;
  const FontDropdown({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: AppFonts.available
          .map((f) => DropdownMenuItem(value: f, child: Text(f, style: AppFonts.style(f, fontSize: 15))))
          .toList(),
      onChanged: (v) => onChanged(v!),
    );
  }
}
