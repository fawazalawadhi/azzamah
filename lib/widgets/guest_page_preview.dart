import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/invitation_draft.dart';
import '../providers/design_provider.dart';
import '../services/html_export/invitation_html_generator.dart';
import 'html_preview_frame.dart';

/// معاينة شاشة التصميم: تعرض صفحة الضيف نفسها (نفس ملف الـ HTML اللي
/// يُرفع عند النشر، بنفس المولّد ونفس حدود الباقة) بدل رسم نسخة ثانية
/// بفلاتر. كذا اللي يشوفه صاحب الدعوة وهو يصمم هو بالضبط اللي يشوفه
/// الضيف - مستحيل يختلفوا لأنهم نفس الصفحة.
///
/// كل تعديل يعيد توليد الصفحة بعد توقف قصير عن الكتابة، وترجع لنفس
/// موضع السكرول. تأكيد الحضور داخل المعاينة ما يُرسل شي لقاعدة البيانات.
class GuestPagePreview extends StatefulWidget {
  /// true = يملا المساحة كلها بدون إطار الجوال (شاشة "معاينة الدعوة"
  /// بملء الشاشة). false = إطار بنسبة جوال بزوايا دائرية (العرض الجانبي
  /// بالشاشات العريضة).
  final bool fullScreen;

  const GuestPagePreview({super.key, this.fullScreen = false});

  @override
  State<GuestPagePreview> createState() => _GuestPagePreviewState();
}

class _GuestPagePreviewState extends State<GuestPagePreview> {
  static const _debounce = Duration(milliseconds: 350);
  static const _radius = 28.0;

  DesignProvider? _design;
  Timer? _timer;
  String? _html;
  double _scrollY = 0;
  bool _generating = false;
  bool _dirty = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final design = context.read<DesignProvider>();
    if (!identical(design, _design)) {
      _design?.removeListener(_onDesignChanged);
      _design = design..addListener(_onDesignChanged);
      _regenerate();
    }
  }

  void _onDesignChanged() {
    _timer?.cancel();
    _timer = Timer(_debounce, _regenerate);
  }

  Future<void> _regenerate() async {
    final design = _design;
    if (design == null) return;
    if (_generating) {
      _dirty = true;
      return;
    }
    _generating = true;
    try {
      final first = _html == null;
      final html = await generateInvitationHtml(
        _previewDraft(design.draft),
        limits: design.planLimits,
        preview: true,
        previewScrollY: first ? 0 : _scrollY,
        previewInstant: !first,
      );
      if (mounted && html != _html) setState(() => _html = html);
    } catch (e) {
      debugPrint('preview generation failed: $e');
    } finally {
      _generating = false;
      if (_dirty && mounted) {
        _dirty = false;
        _regenerate();
      }
    }
  }

  /// نسخة من المسودة للمعاينة فقط. على الجوال الملفات اللي لسه ما
  /// انرفعت مسارات محلية بالجهاز، والصفحة تحتاجها كروابط file://.
  /// على الويب هي روابط blob: وتشتغل كما هي.
  InvitationDraft _previewDraft(InvitationDraft source) {
    final draft = source.copy();
    if (kIsWeb) return draft;
    String? local(String? path) {
      if (path == null || path.isEmpty || !path.startsWith('/')) return path;
      return Uri.file(path).toString();
    }

    draft.coverImagePath = local(draft.coverImagePath);
    draft.backgroundImagePath = local(draft.backgroundImagePath);
    draft.revealVideoPath = local(draft.revealVideoPath);
    draft.backgroundAudioPath = local(draft.backgroundAudioPath);
    draft.fallingParticleImagePath = local(draft.fallingParticleImagePath);
    for (var i = 0; i < draft.galleryImagePaths.length; i++) {
      draft.galleryImagePaths[i] = local(draft.galleryImagePaths[i])!;
    }
    for (var i = 0; i < draft.slideshowImagePaths.length; i++) {
      draft.slideshowImagePaths[i] = local(draft.slideshowImagePaths[i])!;
    }
    for (final key in draft.sectionBackgroundImage.keys.toList()) {
      draft.sectionBackgroundImage[key] = local(draft.sectionBackgroundImage[key])!;
    }
    for (final overlay in draft.overlayElements) {
      overlay.imagePath = local(overlay.imagePath);
    }
    return draft;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _design?.removeListener(_onDesignChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final background = Color(context.select<DesignProvider, int>((d) => d.draft.backgroundColorValue));
    if (widget.fullScreen) {
      return ColoredBox(
        color: background,
        child: _html == null
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : HtmlPreviewFrame(html: _html!, onScroll: (y) => _scrollY = y),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 9 / 16,
        child: _html == null
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : HtmlPreviewFrame(
                html: _html!,
                borderRadius: _radius,
                onScroll: (y) => _scrollY = y,
              ),
      ),
    );
  }
}
