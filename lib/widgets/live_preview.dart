import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../models/invitation_draft.dart';
import '../models/overlay_element.dart';
import '../models/plan_limits.dart';
import '../providers/design_provider.dart';
import '../theme/app_fonts.dart';
import 'detail_sections.dart';
import 'falling_particles.dart';
import 'invitation_pdf_export.dart';
import 'overlay_elements_layer.dart';
import 'plan_watermark.dart';
import 'scroll_reveal.dart';
import 'smart_image.dart';
import 'video_surface.dart';

/// شاشة المعاينة الحية (توضع على يسار شاشة التصميم).
/// تعرض شكل الدعوة كاملاً كصفحة واحدة قابلة للسكرول الطبيعي:
/// غلاف (صورة/فيديو) في الأعلى، وتحته مباشرة كل أقسام التفاصيل
/// المفعّلة بالترتيب اللي حدده المستخدم - بدون أي زر أو سهم "ينقل" للأسفل،
/// المستخدم يسحب بإصبعه/الماوس زي أي صفحة عادية.
class LivePreview extends StatefulWidget {
  // لو true (الافتراضي) - حركة كشف الغلاف (Fade + Scale) تشتغل عادي، وهذا
  // هو المطلوب بصفحة الدعوة الفعلية اللي يفتحها الضيف. لو false - الكشف
  // يصير فوري بدون أي حركة، وهذا المطلوب بمعاينة شاشة التصميم (تعاد
  // بناؤها باستمرار مع كل تعديل، فتشغيل الحركة هناك مكلف بدون أي فايدة
  // فعلية للمستخدم أثناء التصميم).
  final bool animateReveal;
  const LivePreview({super.key, this.animateReveal = true});

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> with TickerProviderStateMixin {
  bool _revealed = false;
  VideoPlayerController? _videoController;
  String? _loadedVideoPath;
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _loadedAudioPath;
  // يتتبع مقدار السكرول عشان نحرّك صورة الخلفية معه بسرعة أبطأ من النص
  // (تأثير Parallax خفيف) بدل ما تكون صورة واقفة تماماً.
  final ScrollController _scrollController = ScrollController();

  // تتبع الوقت المنقضي منذ بداية العرض - يُستخدم لتوقيت العناصر المتحركة فوق
  // الفيديو. مقصوداً ValueNotifier وليس setState: التحديث يصير 60 مرة
  // بالثانية، ولو كان عبر setState على الـ State الرئيسي كان راح يعيد بناء
  // كل شجرة LivePreview (كل الأقسام + السكرول + البلور بالتذييل) في كل
  // فريم، وهذا هو اللي كان يسبب تقطيع السكرول التلقائي - لأنه يتنافس مع
  // حركة animateTo على نفس الفريمات. بالـ ValueNotifier، بس الويدجت اللي
  // مستمعة فعلاً (OverlayElementsLayer) هي اللي تعيد بناء نفسها.
  Ticker? _overlayTicker;
  final Stopwatch _overlayStopwatch = Stopwatch();
  final ValueNotifier<double> _elapsedSeconds = ValueNotifier<double>(0);

  void _ensureVideoController(String? path) {
    // على الويب الفيديو يُعرض بـ WebVideoSurface مباشرة (شوف _CoverHeader)،
    // فما نحتاج مشغّل video_player هناك.
    if (kIsWeb) return;
    // انلغى الفيديو: نشيل المشغّل القديم، وإلا تبقى المعاينة تعرضه.
    if (path == null || path.isEmpty) {
      _videoController?.dispose();
      _videoController = null;
      _loadedVideoPath = null;
      return;
    }
    if (path == _loadedVideoPath) return;
    _videoController?.dispose();
    _loadedVideoPath = path;
    // على الويب، image_picker يرجّع مسار "blob:" يُعامل كرابط شبكة
    _videoController = (kIsWeb || path.startsWith('http'))
        ? VideoPlayerController.networkUrl(Uri.parse(path))
        : VideoPlayerController.file(File(path));
    _videoController!.initialize().then((_) {
      // تشخيص مؤقت: يطبع أبعاد الفيديو المُبلَّغة فعلياً بعد التهيئة - يساعد
      // نتأكد هل السبب هو مشكلة "rotation correction" المعروفة بحزمة
      // video_player (أبعاد صفرية/مقلوبة لفيديو عمودي). احذفه بعد التأكد.
      assert(() {
        debugPrint(
          '[video debug] path=$path size=${_videoController?.value.size} '
              'aspectRatio=${_videoController?.value.aspectRatio}',
        );
        return true;
      }());
      if (mounted) setState(() {});
    });
  }

  Future<void> _playBackgroundAudio(String? path, bool enabled) async {
    if (!enabled || path == null || path.isEmpty || path == _loadedAudioPath) return;
    _loadedAudioPath = path;
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      if (kIsWeb || path.startsWith('http')) {
        await _audioPlayer.play(UrlSource(path));
      } else {
        await _audioPlayer.play(DeviceFileSource(path));
      }
    } catch (_) {
      // تشغيل الصوت ليس حرجاً - لو فشل نتجاهله بصمت في وضع المعاينة
    }
  }

  void _reveal(DesignProvider design) {
    setState(() => _revealed = true);
    _videoController?.play();
    // تشغيل الموسيقى الخلفية مرتبط بنفس لفتة الضغط (متطلب المتصفحات لتشغيل صوت تلقائي).
    // allowMusic مضافة هنا (لا بمكان تفعيل الحقل بشاشة التصميم فقط) عشان
    // دعوة كانت مفعّلة بها الموسيقى بباقة أعلى ثم انخفضت باقتها ما تشغّلها
    // للضيف - نفس فجوة "محتوى محفوظ فوق حد الباقة الحالية" المذكورة بالخطة.
    _playBackgroundAudio(design.draft.backgroundAudioPath, design.draft.backgroundAudioEnabled && design.planLimits.allowMusic);
    _startOverlayTicker(design.draft.overlayElements);
    // (تم حذف النزول التلقائي بعد الكشف نهائياً بناءً على الطلب)
  }

  void _startOverlayTicker(List<OverlayElement> overlayElements) {
    if (overlayElements.isEmpty) return;
    // نوقف المؤقت تلقائياً بعد ما تخلص كل العناصر حركتها - لتفادي أي استهلاك إضافي بدون داعي
    final maxTime = overlayElements
        .map((e) => e.startDelaySeconds + e.durationSeconds)
        .fold<double>(0, (a, b) => a > b ? a : b) +
        0.3;
    _overlayStopwatch
      ..reset()
      ..start();
    _overlayTicker?.dispose();
    _overlayTicker = createTicker((_) {
      final seconds = _overlayStopwatch.elapsedMilliseconds / 1000.0;
      // بدون setState هنا عمداً - شوف التعليق عند تعريف _elapsedSeconds.
      _elapsedSeconds.value = seconds;
      if (seconds > maxTime) _overlayTicker?.stop();
    })
      ..start();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _audioPlayer.dispose();
    _overlayTicker?.dispose();
    _scrollController.dispose();
    _elapsedSeconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DesignProvider>(
      builder: (context, design, _) {
        final draft = design.draft;
        // فيديو الكشف مقفول على البسيطة (allowVideo) - نفس شرط المولّد
        final allowVideo = design.planLimits.allowVideo;
        _ensureVideoController(allowVideo ? draft.revealVideoPath : null);
        final accent = Color(draft.primaryColorValue);
        final sections = draft.enabledSectionsInOrder;

        return Container(
          decoration: BoxDecoration(
            color: Color(draft.backgroundColorValue),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 24, offset: const Offset(0, 10)),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: 9 / 16,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final frameHeight = constraints.maxHeight;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // المحتوى القابل للسكرول: الغلاف بارتفاع كامل الإطار، ثم الأقسام أسفله
                    SingleChildScrollView(
                      controller: _scrollController,
                      physics: const ClampingScrollPhysics(),
                      child: Stack(
                        // صورة الخلفية العامة (لو محددة) تتمدد تلقائياً لتغطي كامل
                        // ارتفاع المحتوى مهما طال (بدل ارتفاع ثابت بمقاس الإطار
                        // فقط) - عشان ما يبين أي فراغ أو لون خام تحت المحتوى لو
                        // الأقسام صارت أطول من شاشة وحدة. الـ Stack هنا يتحدد
                        // حجمه تلقائياً حسب Column (آخر عنصر غير Positioned)،
                        // وصورة الخلفية (Positioned.fill) تتمدد لنفس الارتفاع بالضبط.
                        children: [
                          // صورة الخلفية العامة ميزة مدفوعة (allowPdf - نفس مجموعة
                          // "الإضافات" بالجدول المرجعي) - لا تُعرض للباقة المجانية
                          // حتى لو كانت محفوظة أصلاً بالمسودة (مثلاً بعد تخفيض باقة).
                          if (draft.backgroundImagePath != null && draft.backgroundImagePath!.isNotEmpty)
                            Positioned.fill(child: _CoverImage(path: draft.backgroundImagePath)),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: frameHeight,
                                child: _CoverHeader(
                                  draft: draft,
                                  revealed: _revealed,
                                  controller: _videoController,
                                  allowVideo: allowVideo,
                                  onTap: () => _reveal(design),
                                  hasMoreBelow: sections.isNotEmpty,
                                  elapsedSeconds: _elapsedSeconds,
                                  overlayElements: draft.overlayElements,
                                  animate: widget.animateReveal,
                                  // ^ ValueNotifier<double> - راجع تعريفه أعلاه
                                ),
                              ),
                              if (sections.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 1),
                                  child: Column(
                                    children: [
                                      // const SizedBox(height: 20),
                                      ...buildDetailSections(draft, accent, invitationId: design.viewingInvitationId, limits: design.planLimits),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          // العلامة الإجبارية لكل الباقات بلا استثناء - "عائمة"
                          // فوق آخر محتوى بالدعوة (آخر قسم مفعّل، أو الغلاف نفسه
                          // لو ما فيه أقسام) بدل ما تاخذ مساحة مستقلة بالعمود.
                          // لا تختفي مع أي باقة، حتى المدفوعة منها.
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 10,
                            child: buildPlanWatermark(design.planLimits),
                          ),
                        ],
                      ),
                    ),

                    // طبقة الأنيميشن المتساقط - ثابتة فوق المحتوى، ما تتحرك مع السكرول.
                    // allowParticles هنا لنفس سبب allowMusic أعلاه: تأثير محفوظ
                    // بدعوة انخفضت باقتها لازم يتوقف عن الظهور للضيف.
                    if (draft.fallingAnimationEnabled && draft.fallingParticles.isNotEmpty && design.planLimits.allowParticles)
                      Positioned.fill(
                        child: FallingParticles(
                          emojis: draft.fallingParticles,
                          imagePath: draft.fallingParticleImagePath,
                          durationSeconds: draft.fallingAnimationDurationSeconds,
                          accent: Color(draft.primaryColorValue),
                          accent2: Color(draft.accentDetailColorValue),
                        ),
                      ),

                    // أزرار عائمة ثابتة (هدايا + واتساب) - ما تتحرك مع السكرول.
                    // ملاحظة: ما ربطناها بـ _revealed (كشف الغلاف) لأنها أزرار
                    // وصول سريع يفترض تكون متاحة فوراً، مو محتوى الدعوة نفسه.
                    Positioned(
                      left: 14,
                      bottom: 18,
                      child: SafeArea(
                        top: false,
                        child: _FloatingActionButtons(
                          draft: draft,
                          accent: accent,
                          invitationId: design.viewingInvitationId,
                          limits: design.planLimits,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// رأس الغلاف: صورة يُضغط عليها فتشتغل الفيديو فوق الاسم، وتلميح سكرول
/// خفيف (زخرفي فقط - مو زر) لو فيه أقسام تحت.
class _CoverHeader extends StatelessWidget {
  final dynamic draft;
  final bool revealed;
  final VideoPlayerController? controller;
  final VoidCallback onTap;
  final bool hasMoreBelow;
  final bool allowVideo;
  final ValueNotifier<double> elapsedSeconds;
  final List<OverlayElement> overlayElements;
  // يتحكم بحركة الفيد+التكبير عند كشف الغلاف - انظر توضيح animateReveal
  // بتعريف LivePreview أعلاه.
  final bool animate;

  const _CoverHeader({
    required this.draft,
    required this.revealed,
    required this.controller,
    required this.onTap,
    required this.hasMoreBelow,
    required this.elapsedSeconds,
    required this.overlayElements,
    this.allowVideo = true,
    this.animate = true,
  });

  String? get _webVideoPath {
    if (!kIsWeb || !revealed || !allowVideo) return null;
    final String? path = draft.revealVideoPath;
    return (path == null || path.isEmpty) ? null : path;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          // animate == false (معاينة شاشة التصميم): مدة صفر تخلي التبديل
          // فوري بدون أي حركة، بدل الفيد+التكبير اللي ملوش داعي هناك وتعاد
          // بلا فايدة مع كل إعادة بناء بسبب التعديل المستمر بالحقول.
          duration: animate ? const Duration(milliseconds: 500) : Duration.zero,
          // بدون هذا، AnimatedSwitcher يستخدم Stack غير ممدود داخلياً، فيحجّم
          // الفيديو/الصورة حسب أبعادها الطبيعية بدل ما تملأ الإطار كامل.
          layoutBuilder: (currentChild, previousChildren) => Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [...previousChildren, if (currentChild != null) currentChild],
          ),
          transitionBuilder: (child, animation) {
            if (!animate) return child;
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.0)
                    .animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
                child: child,
              ),
            );
          },
          child: _webVideoPath != null
              // على الويب: فيديو المتصفح نفسه يملأ إطار الغلاف ويقصّ الزوائد
              // بنفس طريقة صورة الغلاف بالضبط. الطريقة القديمة (تكبير/تصغير
              // مشغّل video_player داخل FittedBox) كانت تطلّع الفيديو مزاح
              // عن مكانه بالمعاينة. صورة الغلاف تبقى تحته لين يجهز الفيديو.
              ? SizedBox.expand(
            key: const ValueKey('video'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _CoverImage(path: draft.coverImagePath),
                WebVideoSurface(path: _webVideoPath!, autoplay: true, muted: false),
              ],
            ),
          )
              : (revealed &&
              controller != null &&
              controller!.value.isInitialized &&
              // فيديوهات مصوّرة عمودياً (بورتريه) من الجوال أحياناً ترجّع
              // controller.value.size بأبعاد خاطئة/صفرية على الويب (خلل
              // معروف بحزمة video_player مرتبط بميتاداتا "تدوير" الفيديو
              // - rotation correction). لو صار كذا، FittedBox يحسب مقياس
              // تحجيم هائل على عرض شبه صفري، فتطلع الدعوة "منزاحة"
              // لليسار وفارغة تقريباً بدل عرض الفيديو. الحل: تجاهل حالة
              // الفيديو المعطوبة والرجوع لصورة الغلاف بدل عرض شيء مكسور.
              controller!.value.size.width > 0 &&
              controller!.value.size.height > 0)
              ? SizedBox.expand(
            key: const ValueKey('video'),
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller!.value.size.width,
                  height: controller!.value.size.height,
                  child: VideoPlayer(controller!),
                ),
              ),
            ),
          )
              : SizedBox.expand(
            key: const ValueKey('cover'),
            child: GestureDetector(
              onTap: onTap,
              child: _CoverImage(path: draft.coverImagePath),
            ),
          ),
        ),
        if (revealed)
          Positioned.fill(
            // ValueListenableBuilder يحصر إعادة البناء بهالطبقة بس (60 مرة
            // بالثانية) بدل ما تنعاد شجرة LivePreview كاملة كل فريم - هذا
            // هو التعديل اللي حل تقطيع السكرول التلقائي.
            child: ValueListenableBuilder<double>(
              valueListenable: elapsedSeconds,
              builder: (context, elapsed, _) =>
                  OverlayElementsLayer(elements: overlayElements, elapsedSeconds: elapsed),
            ),
          ),
        Positioned(
          bottom: 32,
          left: 16,
          right: 16,
          child: Column(
            children: [
              /*firebase deployText(
                draft.titleText.isEmpty ? 'اسم المناسبة هنا' : draft.titleText,
                textAlign: TextAlign.center,
                style: AppFonts.style(draft.namesFontFamily, fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)
                    .copyWith(shadows: const [Shadow(blurRadius: 12, color: Colors.black45)]),
              ),*/
              if (!revealed)
                const Padding(padding: EdgeInsets.only(top: 14), child: _TapHint()),
              if (revealed && hasMoreBelow)
                const Padding(padding: EdgeInsets.only(top: 14), child: _ScrollHint()),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverImage extends StatelessWidget {
  final String? path;
  const _CoverImage({required this.path});

  @override
  Widget build(BuildContext context) {
    if (path == null || path!.isEmpty) {
      return Container(
        color: const Color(0xFFEADFC8),
        child: const Center(child: Icon(Icons.image_outlined, size: 56, color: Colors.white70)),
      );
    }
    return SmartImage(
      path: path,
      fit: BoxFit.cover,
      errorBuilder: (_) => _missingImagePlaceholder(),
    );
  }

  Widget _missingImagePlaceholder() {
    return Container(
      color: const Color(0xFFEADFC8),
      child: const Center(child: Icon(Icons.broken_image_outlined, size: 40, color: Colors.white70)),
    );
  }
}

class _TapHint extends StatefulWidget {
  const _TapHint();

  @override
  State<_TapHint> createState() => _TapHintState();
}

class _TapHintState extends State<_TapHint> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.scale(
          scale: 1.0 + (_controller.value * 0.12),
          child: Opacity(opacity: 0.75 + (_controller.value * 0.25), child: child),
        ),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white.withOpacity(0.28), shape: BoxShape.circle),
          child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

/// تلميح زخرفي بسيط (سهم ينبض) يشير إن فيه محتوى تحت - غير قابل للضغط،
/// المستخدم يسحب بنفسه، هذا مجرد إشارة بصرية.
class _ScrollHint extends StatefulWidget {
  const _ScrollHint();

  @override
  State<_ScrollHint> createState() => _ScrollHintState();
}

class _ScrollHintState extends State<_ScrollHint> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, _controller.value * 6),
          child: child,
        ),
        child: const Icon(Icons.keyboard_arrow_down, color: Colors.white70, size: 26),
      ),
    );
  }
}

/// عمود الأزرار العائمة (هدايا + واتساب) - ثابت فوق الدعوة، ما يتحرك مع
/// السكرول. كل زر يظهر بس لو المستخدم عبّى بياناته الفعلية بشاشة التصميم.
class _FloatingActionButtons extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  final String? invitationId;
  final PlanLimits limits;
  const _FloatingActionButtons({required this.draft, required this.accent, required this.limits, this.invitationId});

  @override
  Widget build(BuildContext context) {
    // allowGifts/allowPdf مضافتان هنا (لا بشرط شاشة التصميم فقط) لنفس
    // سبب allowMusic/allowParticles أعلاه: محتوى محفوظ فوق حد الباقة
    // الحالية ما لازم يظهر للضيف بعد انخفاض الباقة.
    final hasGifts = (draft.giftAccountsText ?? '').trim().isNotEmpty && limits.allowGifts;
    final hasWhatsapp = (draft.whatsappNumber ?? '').trim().isNotEmpty;
    final hasPdf = draft.showPdfButton && limits.allowPdf;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasWhatsapp) ...[_WhatsappFab(draft: draft, accent: accent), const SizedBox(height: 12)],
        if (hasGifts) ...[_GiftsFab(draft: draft, accent: accent), const SizedBox(height: 12)],
        if (hasPdf) _PdfExportFab(draft: draft, accent: accent, invitationId: invitationId, limits: limits),
      ],
    );
  }
}

/// زر تصدير الدعوة كملف PDF - عائم دائماً (بعكس واتساب/الهدايا اللي
/// تظهر بس لو المستخدم عبّى بياناتها) لأنه ينفع لأي دعوة بأي حالة.
/// يظهر تلقائياً بمعاينة التصميم *وبرابط الدعوة اللي يفتحه الضيف* لأن
/// الاثنين يستخدمان نفس LivePreview.
class _PdfExportFab extends StatefulWidget {
  final InvitationDraft draft;
  final Color accent;
  final String? invitationId;
  final PlanLimits limits;
  const _PdfExportFab({required this.draft, required this.accent, required this.limits, this.invitationId});

  @override
  State<_PdfExportFab> createState() => _PdfExportFabState();
}

class _PdfExportFabState extends State<_PdfExportFab> {
  bool _exporting = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      await exportInvitationAsPdf(context,
          draft: widget.draft, accent: widget.accent, invitationId: widget.invitationId, limits: widget.limits);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر إنشاء ملف PDF، جرّب مرة ثانية')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_exporting) {
      return Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: widget.accent, boxShadow: [BoxShadow(color: widget.accent.withOpacity(0.45), blurRadius: 14)]),
        child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
      );
    }
    return _ThemedFab(
      glowColor: widget.accent,
      backgroundColor: const Color(0xFF2D2D2D),
      icon: Icons.picture_as_pdf_outlined,
      tooltip: 'تحميل / طباعة PDF',
      onTap: _export,
    );
  }
}

/// غلاف موحّد لأي زر عائم دائري: نفس روح "الزجاج المصنفر" المستخدمة بباقي
/// الدعوة (ظل ناعم بلون accent + حلقة بيضاء خفيفة) عشان يتناسق الشكل حتى
/// لو الأيقونة/اللون الداخلي يختلف بين زر وزر.
class _ThemedFab extends StatelessWidget {
  final Color glowColor;
  final Color backgroundColor;
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _ThemedFab({
    required this.glowColor,
    required this.backgroundColor,
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: CircleBorder(side: BorderSide(color: Colors.white.withOpacity(0.55), width: 1.5)),
        elevation: 0,
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: glowColor.withOpacity(0.45), blurRadius: 14, spreadRadius: 1, offset: const Offset(0, 4))],
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

/// زر واتساب العائم - يفتح محادثة واتساب مباشرة على الرقم المُدخل.
/// نبقي أخضر واتساب المعروف (تعرّف بصري فوري للضيف) لكن بنفس حلقة/ظل
/// باقي الأزرار عشان يبين جزء من نفس الثيم لا عنصر غريب مزروع فوق الدعوة.
class _WhatsappFab extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _WhatsappFab({required this.draft, required this.accent});

  Future<void> _openWhatsapp(BuildContext context) async {
    final digitsOnly = (draft.whatsappNumber ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return;
    final uri = Uri.parse('https://wa.me/$digitsOnly');
    if (!await canLaunchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
      }
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return _ThemedFab(
      glowColor: const Color(0xFF25D366),
      backgroundColor: const Color(0xFF25D366),
      icon: Icons.chat,
      tooltip: 'تواصل عبر واتساب',
      onTap: () => _openWhatsapp(context),
    );
  }
}

/// زر الهدايا العائم - يفتح نافذة سفلية (Bottom Sheet) بنفس الطابع الزجاجي
/// لباقي أقسام الدعوة (Blur + شفافية بيضاء + حدود accent) تعرض حسابات
/// الهدايا مع زر نسخ سريع.
class _GiftsFab extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _GiftsFab({required this.draft, required this.accent});

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _GiftsSheet(draft: draft, accent: accent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ThemedFab(
      glowColor: accent,
      backgroundColor: accent,
      icon: Icons.card_giftcard,
      tooltip: 'حسابات الهدايا',
      onTap: () => _openSheet(context),
    );
  }
}

class _GiftsSheet extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _GiftsSheet({required this.draft, required this.accent});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.55),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: accent.withOpacity(0.25), width: 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(color: accent.withOpacity(0.3), borderRadius: BorderRadius.circular(4)),
                  ),
                  Row(
                    children: [
                      Icon(Icons.card_giftcard, color: accent, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'حسابات الهدايا',
                        style: AppFonts.style(draft.titlesFontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: accent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withOpacity(0.2)),
                    ),
                    child: SelectableText(
                      draft.giftAccountsText ?? '',
                      textAlign: TextAlign.center,
                      style: AppFonts.style(draft.bodyFontFamily, fontSize: 14).copyWith(height: 1.6, color: Color(draft.textColorValue)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: draft.giftAccountsText ?? ''));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ بيانات الحساب')));
                      },
                      style: OutlinedButton.styleFrom(foregroundColor: accent, side: BorderSide(color: accent.withOpacity(0.5))),
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      label: const Text('نسخ'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ملاحظة: تذييل "صنع بواسطة عزّامة" (الشارة الإجبارية لكل الباقات بلا
/// استثناء) انتقل لملف مشترك `plan_watermark.dart` (`buildPlanWatermark`)
/// عشان يُستخدم بنفس التصميم بكل من المعاينة الحية هنا وتصدير PDF، ولا
/// يختفي مع أي باقة.