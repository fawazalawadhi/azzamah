import 'package:flutter/material.dart';

/// صف شرائح (Chips) لعرض اقتراحات نصية جاهزة (نصائح أو عبارات ترحيبية)،
/// وتعبئتها بضغطة وحدة لو [selectable] فعّالة.
class SuggestionChips extends StatelessWidget {
  final List<String> suggestions;
  final IconData icon;
  final void Function(String) onTap;
  final bool selectable;
  const SuggestionChips({super.key, required this.suggestions, required this.icon, required this.onTap, this.selectable = true});

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: suggestions.map((s) {
        return ActionChip(
          avatar: Icon(icon, size: 16),
          label: Text(s.length > 34 ? '${s.substring(0, 34)}...' : s, style: const TextStyle(fontSize: 12)),
          onPressed: selectable ? () => onTap(s) : () {},
        );
      }).toList(),
    );
  }
}
