import 'package:flutter/material.dart';

import '../models/letter_art.dart';
import '../models/overlay_element.dart';
import '../theme/app_theme.dart';
import 'smart_image.dart';

/// اختيار صورة الحرف الجاهزة: الأسلوب، ثم الحرف (عربي أو إنجليزي)، ثم اللون.
class LetterArtPicker extends StatefulWidget {
  final OverlayElement element;
  final void Function(void Function(OverlayElement el) change) onUpdate;

  /// يفتح منتقي الألوان الكامل للون مخصص.
  final void Function(int current, void Function(int value) onSelected) pickCustomColor;

  const LetterArtPicker({super.key, required this.element, required this.onUpdate, required this.pickCustomColor});

  @override
  State<LetterArtPicker> createState() => _LetterArtPickerState();
}

class _LetterArtPickerState extends State<LetterArtPicker> {
  late bool _english = kEnglishArtLetters.contains(letterArtGlyph(widget.element.text));

  static const _labelStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mulberryDeep);

  void _setStyle(LetterArtStyle style) {
    widget.onUpdate((e) {
      e.letterArt = style.variants.isEmpty ? style.id : style.variants.first.id;
      if (!style.tintable) e.letterTint = null;
      if (letterArtGlyph(e.text) == null) e.text = _english ? 'A' : 'ح';
    });
  }

  @override
  Widget build(BuildContext context) {
    final el = widget.element;
    final style = letterArtStyleOf(el.letterArt);
    final glyph = letterArtGlyph(el.text) ?? (_english ? 'A' : 'ح');
    final letters = _english ? kEnglishArtLetters : kArabicArtLetters;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (style == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('هذا الحرف بالخط القديم. اختر أسلوب صورة بداله.', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
        const Text('الأسلوب', style: _labelStyle),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in kLetterArtStyles)
                _StyleTile(
                  label: s.label,
                  url: letterArtUrl(identical(s, style) ? el.letterArt! : s.id, glyph)!,
                  selected: identical(s, style),
                  onTap: () => _setStyle(s),
                ),
            ],
          ),
        ),
        if (style != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: Text('الحرف', style: _labelStyle)),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('عربي')),
                  ButtonSegment(value: true, label: Text('English')),
                ],
                selected: {_english},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _english = v.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: _english ? TextDirection.ltr : TextDirection.rtl,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in letters)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => widget.onUpdate((e) => e.text = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c == letterArtGlyph(el.text) ? AppColors.mulberry : AppColors.mulberryTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        c,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c == letterArtGlyph(el.text) ? Colors.white : AppColors.mulberryDeep,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text('اللون', style: _labelStyle),
          const SizedBox(height: 8),
          if (style.tintable)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('الأصلي'),
                  selected: el.letterTint == null,
                  onSelected: (_) => widget.onUpdate((e) => e.letterTint = null),
                ),
                for (final tint in kLetterArtTints)
                  _Swatch(color: tint, selected: el.letterTint == tint, onTap: () => widget.onUpdate((e) => e.letterTint = tint)),
                IconButton(
                  tooltip: 'لون آخر',
                  icon: const Icon(Icons.palette_outlined, color: AppColors.mulberry),
                  onPressed: () => widget.pickCustomColor(el.letterTint ?? 0xFFFFFFFF, (v) => widget.onUpdate((e) => e.letterTint = v)),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in style.variants)
                  ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: Color(v.swatch)),
                    label: Text(v.label),
                    selected: el.letterArt == v.id,
                    showCheckmark: false,
                    onSelected: (_) => widget.onUpdate((e) => e.letterArt = v.id),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

class _StyleTile extends StatelessWidget {
  final String label;
  final String url;
  final bool selected;
  final VoidCallback onTap;
  const _StyleTile({required this.label, required this.url, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A1A2A),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: selected ? AppColors.goldLogo : Colors.transparent, width: 2.5),
                ),
                padding: const EdgeInsets.all(3),
                child: SmartImage(
                  path: url,
                  fit: BoxFit.contain,
                  errorBuilder: (_) => const Icon(Icons.image_not_supported_outlined, color: Colors.white38),
                ),
              ),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final int color;
  final bool selected;
  final VoidCallback onTap;
  const _Swatch({required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Color(color),
          shape: BoxShape.circle,
          border: Border.all(color: selected ? AppColors.mulberryDeep : Colors.black12, width: selected ? 3 : 1),
        ),
      ),
    );
  }
}
