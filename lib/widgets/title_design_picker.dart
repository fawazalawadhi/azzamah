import 'package:flutter/material.dart';
import '../models/title_design_fonts.dart';
import '../providers/design_provider.dart';
import '../theme/app_theme.dart';

/// يفتح معرض "اختر تصميم للعنوان": شاشة سفلية (Bottom Sheet) فيها كل الخطوط
/// الزخرفية مقسّمة أقسام (كل خط = قسم مستقل بعنوانه)، وكل قسم شبكة 4 أعمدة
/// تعرض الـ52 تصميم (حرف واحد بكل خانة، معروض بحجم كبير بنفس الخط الزخرفي).
/// عند اختيار خانة والضغط "استخدم هذا التصميم"، يُحفظ التصميم بالمزود
/// (DesignProvider.setTitleDesign) ويقفل المعرض.
Future<void> showTitleDesignPicker(BuildContext context, DesignProvider design) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TitleDesignSheet(design: design),
  );
}

class _TitleDesignSheet extends StatefulWidget {
  final DesignProvider design;
  const _TitleDesignSheet({required this.design});

  @override
  State<_TitleDesignSheet> createState() => _TitleDesignSheetState();
}

class _TitleDesignSheetState extends State<_TitleDesignSheet> {
  String? _selectedFontFamily;
  String? _selectedChar;

  @override
  void initState() {
    super.initState();
    // لو فيه تصميم مختار مسبقاً بالدعوة، يبين محدد بالمعرض من البداية.
    _selectedFontFamily = widget.design.draft.titleDesignFontFamily;
    _selectedChar = widget.design.draft.titleDesignChar;
  }

  void _select(String fontFamily, String char) {
    setState(() {
      _selectedFontFamily = fontFamily;
      _selectedChar = char;
    });
  }

  void _confirm() {
    if (_selectedFontFamily == null || _selectedChar == null) return;
    widget.design.setTitleDesign(_selectedFontFamily!, _selectedChar!);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final sections = TitleDesignFonts.sections;
    final hasSelection = _selectedFontFamily != null && _selectedChar != null;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'اختر تصميم للعنوان',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.textDark),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              if (sections.isEmpty)
                const Expanded(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'ما فيه تصاميم متاحة بعد.\nراح تظهر هنا تلقائياً بمجرد إضافة الخطوط الزخرفية.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54, height: 1.6),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    itemCount: sections.length,
                    itemBuilder: (context, sectionIndex) {
                      final section = sections[sectionIndex];
                      return _DesignSection(
                        section: section,
                        selectedFontFamily: _selectedFontFamily,
                        selectedChar: _selectedChar,
                        onSelect: _select,
                      );
                    },
                  ),
                ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: hasSelection ? _confirm : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.blueDeep,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('استخدم هذا التصميم', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DesignSection extends StatelessWidget {
  final TitleDesignFontSection section;
  final String? selectedFontFamily;
  final String? selectedChar;
  final void Function(String fontFamily, String char) onSelect;

  const _DesignSection({
    required this.section,
    required this.selectedFontFamily,
    required this.selectedChar,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 10),
          child: Text(
            section.label,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.blueDeep),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: section.availableGlyphs.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.82,
          ),
          itemBuilder: (context, i) {
            final char = section.availableGlyphs[i];
            final isSelected = selectedFontFamily == section.fontFamily && selectedChar == char;
            return _DesignTile(
              fontFamily: section.fontFamily,
              char: char,
              isSelected: isSelected,
              onTap: () => onSelect(section.fontFamily, char),
            );
          },
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _DesignTile extends StatelessWidget {
  final String fontFamily;
  final String char;
  final bool isSelected;
  final VoidCallback onTap;

  const _DesignTile({
    required this.fontFamily,
    required this.char,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFFDFBF6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? AppColors.blueDeep : Colors.black12,
                  width: isSelected ? 2.4 : 1,
                ),
                boxShadow: isSelected
                    ? [BoxShadow(color: AppColors.blueDeep.withOpacity(0.18), blurRadius: 8, offset: const Offset(0, 3))]
                    : null,
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.contain,
                child: Text(
                  char,
                  style: TextStyle(fontFamily: fontFamily, fontSize: 34, color: AppColors.textDark),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? AppColors.blueDeep : Colors.transparent,
              border: Border.all(color: isSelected ? AppColors.blueDeep : Colors.black26, width: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
