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
  late bool _english = !(letterArtStyleOf(widget.element.letterArt)?.plain ?? false) &&
      kEnglishArtLetters.contains(letterArtGlyph(widget.element.text));

  static const _labelStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mulberryDeep);
  static const _dark = Color(0xFF3A1A2A);

  void _setStyle(LetterArtStyle style) {
    final from = letterArtStyleOf(widget.element.letterArt);
    widget.onUpdate((e) {
      e.letterArt = style.variants.isEmpty ? style.id : style.variants.first.id;
      if (!style.tintable) e.letterTint = null;
      e.text = letterArtTextFor(e.text, from, style, english: _english);
    });
  }

  /// صف أساليب يتمرر أفقياً. كل مربع يعرض الحرف الحالي لو المجموعة فيها شكله.
  Widget _styleRow(String title, List<LetterArtStyle> styles, LetterArtStyle? selected) {
    final el = widget.element;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: _labelStyle),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in styles)
                _StyleTile(
                  label: s.label,
                  url: letterArtUrl(
                    identical(s, selected) ? el.letterArt! : (s.variants.isEmpty ? s.id : s.variants.first.id),
                    letterArtTextFor(el.text, selected, s, english: _english),
                  )!,
                  selected: identical(s, selected),
                  onTap: () => _setStyle(s),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  /// أشكال المجموعة البيضاء كصور، كل حرف لحاله.
  Widget _glyphGrid(LetterArtStyle style) {
    final current = letterArtGlyph(widget.element.text, style.id);
    return Directionality(
      textDirection: style.isEnglishSet ? TextDirection.ltr : TextDirection.rtl,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final rune in style.glyphs.runes)
            InkWell(
              key: ValueKey('glyph-${style.id}-$rune'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => widget.onUpdate((e) => e.text = String.fromCharCode(rune)),
              child: Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: _dark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: String.fromCharCode(rune) == current ? AppColors.goldLogo : Colors.transparent, width: 2.5),
                ),
                child: SmartImage(
                  path: letterArtUrl(style.id, String.fromCharCode(rune))!,
                  fit: BoxFit.contain,
                  errorBuilder: (_) => const Icon(Icons.image_not_supported_outlined, color: Colors.white38, size: 18),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// أزرار الحروف (عربي/إنجليزي) للأساليب الملوّنة.
  Widget _letterButtons() {
    final el = widget.element;
    final letters = _english ? kEnglishArtLetters : kArabicArtLetters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // زرين بدل الشريط المقسّم عشان يلتفون على الشاشات الضيقة.
        Wrap(
          spacing: 8,
          children: [
            for (final (value, label) in const [(false, 'عربي'), (true, 'English')])
              ChoiceChip(label: Text(label), selected: _english == value, onSelected: (_) => setState(() => _english = value)),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final el = widget.element;
    final style = letterArtStyleOf(el.letterArt);
    final plain = style?.plain ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (style == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('هذا الحرف بالخط القديم. اختر أسلوب صورة بداله.', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
        _styleRow('الأسلوب', [for (final s in kLetterArtStyles) if (!s.plain) s], style),
        _styleRow('الحروف القديمة', [for (final s in kLetterArtStyles) if (s.isOldFontSet) s], style),
        _styleRow('إنجليزي', [for (final s in kLetterArtStyles) if (s.isEnglishSet) s], style),
        if (style != null) ...[
          const SizedBox(height: 4),
          const Text('الحرف', style: _labelStyle),
          const SizedBox(height: 6),
          if (plain) _glyphGrid(style) else _letterButtons(),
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
                  label: Text(plain ? 'أبيض' : 'الأصلي'),
                  selected: el.letterTint == null,
                  onSelected: (_) => widget.onUpdate((e) => e.letterTint = null),
                ),
                for (final tint in plain ? kPlainLetterTints : kLetterArtTints)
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
