import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/gallery_layout.dart';
import '../../../providers/design_provider.dart';

/// محرر "معرض الصور" (حتى 4 صور) مع اختيار شكل العرض (Layout).
class GalleryEditor extends StatelessWidget {
  final VoidCallback onPickImage;
  const GalleryEditor({super.key, required this.onPickImage});

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final draft = context.watch<DesignProvider>().draft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('معرض الصور (حتى 4 صور)', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in draft.galleryImagePaths)
              Stack(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade300,
                    ),
                    child: const Icon(Icons.image, color: Colors.white70),
                  ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: GestureDetector(
                      onTap: () => design.removeGalleryImage(path),
                      child: const CircleAvatar(radius: 11, backgroundColor: Colors.redAccent, child: Icon(Icons.close, size: 14, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            if (draft.galleryImagePaths.length < 4)
              InkWell(
                onTap: onPickImage,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.add),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: GalleryLayout.values.map((l) {
            return ChoiceChip(label: Text(l.arabicLabel), selected: draft.effectiveGalleryLayout == l, onSelected: (_) => design.setGalleryLayout(l));
          }).toList(),
        ),
      ],
    );
  }
}
