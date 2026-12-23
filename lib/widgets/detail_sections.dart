import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../models/invitation_draft.dart';
import '../models/gallery_layout.dart';
import '../models/invitation_section.dart';
import '../models/plan_limits.dart';
import '../models/program_item.dart';
import '../services/supabase_config.dart';
import '../theme/app_fonts.dart';
import 'scroll_reveal.dart';
import 'smart_image.dart';

/// يحوّل مفتاح المحاذاة المحفوظ بالـJSON ('right'|'center'|'left'|'justify')
/// إلى TextAlign فعلي - أي قيمة غير معروفة (بيانات قديمة تالفة مثلاً)
/// ترجع بأمان لـcenter بدل ما تكسر العرض.
TextAlign _textAlignFromKey(String key) {
  switch (key) {
    case 'right':
      return TextAlign.right;
    case 'left':
      return TextAlign.left;
    case 'justify':
      return TextAlign.justify;
    case 'center':
    default:
      return TextAlign.center;
  }
}

/// يبني الويدجت المناسب لكل قسم من الأقسام الستة المدمجة (A-F) + تأكيد
/// الحضور. يُستدعى لكل قسم مفعّل بالترتيب المحدد من المستخدم.
/// [revealOnScroll] لو false يلغي حركة الدخول (Fade+Slide) تماماً ويعرض
/// المحتوى ظاهر بالكامل فوراً - يُستخدم وقت تصدير الدعوة كـ PDF (التقاط
/// خارج الشاشة ما يقدر يفعّل VisibilityDetector أبداً، فبدون هذا الخيار
/// كانت الأقسام تطلع شفافة بالصورة الملتقطة).
Widget buildSectionWidget(SectionType type, InvitationDraft draft, Color accent,
    {String? invitationId, bool revealOnScroll = true, PlanLimits? limits}) {
  // آمن افتراضياً: أي مستدعي قديم ما مرّر limits بعد لسه (لو نُسي بمكان
  // ما) يرجع لحدود المجانية الأكثر تقييداً بدل ما يفترض باقة مفتوحة.
  final effectiveLimits = limits ?? PlanLimits.free();
  Widget child;
  switch (type) {
    case SectionType.sectionA:
      child = _SectionAContent(draft: draft, accent: accent);
      break;
    case SectionType.sectionB:
      child = _SectionBContent(draft: draft, accent: accent);
      break;
    case SectionType.sectionC:
      child = _SectionCContent(draft: draft, accent: accent);
      break;
    case SectionType.sectionD:
      child = _SectionDContent(draft: draft, accent: accent);
      break;
    case SectionType.sectionE:
    // قسم عرض الشرائح: يختفي بالكامل لو الباقة الحالية ما تسمح فيه -
    // حتى لو المستخدم كانت باقته أعلى وقت الإضافة ثم انخفضت (فجوة
    // اكتُشفت أثناء التنفيذ - راجع خطة التنفيذ، المرحلة 2).
      child = effectiveLimits.allowSlideshow ? _SectionEContent(draft: draft, accent: accent) : const SizedBox.shrink();
      break;
    case SectionType.sectionF:
      // في الالتقاط الثابت (PDF) نعرض الشبكة دايماً: السلايدر والتمرير
      // الأفقي يحتاجون Scrollable وهو مو متوفر خارج الشاشة، والشبكة تطبع
      // كل الصور.
      child = _SectionFContent(draft: draft, accent: accent, limits: effectiveLimits, printable: !revealOnScroll);
      break;
    case SectionType.rsvp:
      child = _RsvpSection(draft: draft, accent: accent, invitationId: invitationId, limits: effectiveLimits);
      break;
  // قيم قديمة من قبل دمج الـ15 قسم لـ6 أقسام - نتجاهلها بأمان (لا شيء
  // يُعرض) بدل ما نكراش على أي دعوة قديمة لسه فيها مفتاح قسم قديم
  // بالـJSON المحفوظ. نفس مبدأ arabicLabel بملف invitation_section.dart
  // و_renderSection بمولّد الـHTML (اللي أصلاً كان يتعامل معها بأمان).
    case SectionType.rules:
    case SectionType.location:
    case SectionType.gallery:
    case SectionType.hostNames:
    case SectionType.dateTime:
    case SectionType.whatsappContact:
    case SectionType.countdown:
    case SectionType.gifts:
      child = const SizedBox.shrink();
      break;
  }

  // الحركة (Fade+Slide) تُطبّق على المحتوى نفسه فقط، قبل ما ينحط فوق
  // الخلفية - عشان الخلفية تضل ثابتة طول الوقت وما تدخل في الانبثاق.
  final revealedChild = revealOnScroll ? ScrollRevealSection(revealKey: type.name, child: child) : child;

  final bgPath = draft.sectionBackgroundImage[type.name];
  // صورة خلفية القسم ميزة مدفوعة (allowPdf) - لا تُعرض للمجانية حتى لو
  // كانت محفوظة أصلاً بالمسودة (مثلاً بعد تخفيض باقة الدعوة لاحقاً).
  if (bgPath == null || bgPath.isEmpty || !effectiveLimits.allowPdf) return revealedChild;
  return _SectionBackgroundWrapper(
      imagePath: bgPath, repeat: draft.sectionBackgroundRepeats(type.name), child: revealedChild);
}

/// يبني قائمة الأقسام جاهزة للعرض بالترتيب اللي حدده المستخدم. حركة
/// الدخول (Fade+Slide) متضمّنة مسبقاً داخل buildSectionWidget وتطبّق
/// على المحتوى فقط، فالخلفية (إن وجدت) تبقى ثابتة بدون أي حركة.
List<Widget> buildDetailSections(InvitationDraft draft, Color accent,
    {String? invitationId, bool revealOnScroll = true, PlanLimits? limits}) {
  final sections = draft.enabledSectionsInOrder;
  return [
    for (final s in sections)
      buildSectionWidget(s.type, draft, accent,
          invitationId: invitationId, revealOnScroll: revealOnScroll, limits: limits),
  ];
}

/// صورة خلفية خاصة بقسم معيّن (اختيارية، مختلفة عن صورة خلفية الدعوة
/// العامة) - تُعرض كاملة بدون قص (BoxFit.contain) بارتفاع أدنى مريح.
class _SectionBackgroundWrapper extends StatelessWidget {
  final String imagePath;
  final Widget child;

  /// تكرار طولي بعرض القسم (أعمدة/إطار متصل) بدل تغطية القسم كامل.
  final bool repeat;
  const _SectionBackgroundWrapper({required this.imagePath, required this.child, this.repeat = false});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 280),
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: Container(
                color: Colors.black.withOpacity(0.03),
                child: repeat
                    ? SmartImage(
                        path: imagePath,
                        fit: BoxFit.fitWidth,
                        alignment: Alignment.topCenter,
                        repeat: ImageRepeat.repeatY,
                      )
                    : SmartImage(path: imagePath, fit: BoxFit.cover),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// بطاقة معلومات موحّدة (أيقونة + تسمية صغيرة + قيمة بارزة).
class _EventInfoCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  /// لون الأيقونة والتسمية (اللون الثانوي لو اختاره المستخدم).
  final Color? detailAccent;
  final String fontFamily;
  final Color textColor;
  const _EventInfoCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    this.detailAccent,
    required this.fontFamily,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final detail = detailAccent ?? accent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: detail.withOpacity(0.14), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: detail),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: detail.withOpacity(0.85), fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(value, style: AppFonts.style(fontFamily, fontSize: 14.5, fontWeight: FontWeight.w600, color: textColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// غلاف موحّد لكل قسم: يصير "زجاج مصنفر" شفاف يطفو فوق صورة خلفية الدعوة
/// العامة لو موجودة، وإلا بس مسافة بسيطة حوالين المحتوى.
class _SectionShell extends StatelessWidget {
  final Widget child;
  final String? headerLabel;
  final InvitationDraft draft;
  final Color accent;
  const _SectionShell({required this.child, required this.draft, required this.accent, this.headerLabel});

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (headerLabel != null) ...[
          Text(
            headerLabel!,
            style: AppFonts.style(draft.titlesFontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: Color(draft.accentDetailColorValue)),
          ),
          const SizedBox(height: 10),
        ],
        child,
      ],
    );

    // المربع الزجاجي (Blur + شفافية) صار يظهر دايماً لكل قسم، بغض النظر
    // عن وجود صورة خلفية عامة موحّدة للدعوة أو عدمها - قبل كان يظهر بس
    // لو فيه صورة خلفية محددة.
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.25), width: 1),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// قسم A: العنوان (نص أو تصميم زخرفي جاهز) + صورة اختيارية + الشعر/العبارة
/// + نص "يتشرف" + أسماء العائلتين + نص حضور الحفل. كل جزء فاضي يُتجاهل
/// تماماً بدون ما يسيب فراغ مكانه - "مسافات مرنة" حسب طول المحتوى الفعلي.
class _SectionAContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _SectionAContent({required this.draft, required this.accent});

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];

    // 1) العنوان الرئيسي
    final hasTitleDesign = (draft.titleDesignFontFamily ?? '').isNotEmpty && (draft.titleDesignChar ?? '').isNotEmpty;
    if (hasTitleDesign) {
      blocks.add(Text(
        draft.titleDesignChar!,
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: draft.titleDesignFontFamily, fontSize: draft.titleDesignFontSize, color: accent),
      ));
    } else if (draft.titleText.trim().isNotEmpty) {
      blocks.add(Text(
        draft.titleText,
        textAlign: TextAlign.center,
        style: AppFonts.style(draft.namesFontFamily, fontSize: 24, fontWeight: FontWeight.bold, color: accent),
      ));
    }

    // 2) شعر / آية / عبارة
    if (draft.welcomeNoteText.trim().isNotEmpty) {
      blocks.add(SizedBox(
        // لازم عرض كامل (double.infinity) هنا وإلا الـText يتقلّص لحجم
        // سطره الأقصر ويصير الـtextAlign بلا أثر مرئي (Column الأب
        // بيوسّط كل block ككتلة كاملة بغض النظر عن محاذاة النص بداخله).
        width: double.infinity,
        child: Text(
          draft.welcomeNoteText,
          // محاذاة قابلة للتخصيص (يمين/وسط/يسار/ضبط) بدل التوسيط الثابت
          // القديم - راجع InvitationDraft.welcomeNoteAlign. كذلك أُزيل
          // الميلان (FontStyle.italic) القديم لأن الخط صار يُعرض بشكل
          // مستقيم احترافي بدل المائل.
          textAlign: _textAlignFromKey(draft.welcomeNoteAlign),
          style: AppFonts.style(draft.bodyFontFamily, fontSize: draft.welcomeNoteFontSize, fontWeight: FontWeight.w400)
              .copyWith(height: 1.6, color: Color(draft.textColorValue)),
        ),
      ));
    }

    // 3) نص "يتشرف" حر
    if (draft.hostIntroText.trim().isNotEmpty) {
      blocks.add(Text(
        draft.hostIntroText,
        textAlign: TextAlign.center,
        style: AppFonts.style(draft.bodyFontFamily, fontSize: draft.hostIntroFontSize, fontWeight: FontWeight.w400).copyWith(color: Color(draft.textColorValue)),
      ));
    }

    // 4) أسماء العائلتين
    final hasFamily1 = draft.hostFamilyLine1.trim().isNotEmpty;
    final hasFamily2 = draft.hostFamilyLine2.trim().isNotEmpty;
    if (hasFamily1 || hasFamily2) {
      blocks.add(Column(
        children: [
          // أسماء العائلتين تُعتبر نص بارز (زي العنوان) فتاخذ اللون
          // الأساسي (accent) بدل لون النص العام - قبل كانت تاخذ
          // textColorValue رغم إنها بصرياً أهم نص بالقسم.
          if (hasFamily1)
            Text(draft.hostFamilyLine1,
                textAlign: TextAlign.center,
                style: AppFonts.style(draft.namesFontFamily, fontSize: draft.hostFamilyLine1FontSize, fontWeight: FontWeight.w700, color: accent)),
          if (hasFamily1 && hasFamily2)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('&', style: AppFonts.style(draft.namesFontFamily, fontSize: 16, color: accent)),
            ),
          if (hasFamily2)
            Text(draft.hostFamilyLine2,
                textAlign: TextAlign.center,
                style: AppFonts.style(draft.namesFontFamily, fontSize: draft.hostFamilyLine2FontSize, fontWeight: FontWeight.w700, color: accent)),
        ],
      ));
    }

    // 5) نص حضور الحفل
    if (draft.attendanceNoteText.trim().isNotEmpty) {
      blocks.add(Text(
        draft.attendanceNoteText,
        textAlign: TextAlign.center,
        style: AppFonts.style(draft.bodyFontFamily, fontSize: draft.attendanceNoteFontSize, fontWeight: FontWeight.w400).copyWith(height: 1.6, color: Color(draft.textColorValue)),
      ));
    }

    if (blocks.isEmpty) return const SizedBox.shrink();

    return _SectionShell(
      draft: draft,
      accent: accent,
      child: Column(
        children: [
          for (int i = 0; i < blocks.length; i++) ...[
            blocks[i],
            if (i != blocks.length - 1) const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

/// قسم B: اسم/أسماء صاحب المناسبة (العروسين أو اسم واحد) - بارز زي العنوان،
/// + نص اختياري تحته.
class _SectionBContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _SectionBContent({required this.draft, required this.accent});

  @override
  Widget build(BuildContext context) {
    if (draft.closingNamesText.trim().isEmpty) return const SizedBox.shrink();
    return Center(                                 //اسم العريس
      child: _SectionShell(
        draft: draft,
        accent: accent,
        child: Column(
          children: [
            Text(
              draft.closingNamesText,
              textAlign: TextAlign.center,
              style: AppFonts.style(draft.namesFontFamily, fontSize: draft.closingNamesFontSize, fontWeight: FontWeight.bold, color: accent),
            ),
            if (draft.extraNoteText.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                draft.extraNoteText,
                textAlign: TextAlign.center,
                style: AppFonts.style(draft.bodyFontFamily, fontSize: draft.extraNoteFontSize, fontWeight: FontWeight.w400)
                    .copyWith(height: 1.6, color: Color(draft.textColorValue)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// قسم C: نص تعريفي قصير + اسم القاعة (مع زر خريطة) + التاريخ والوقت.
class _SectionCContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _SectionCContent({required this.draft, required this.accent});

  Future<void> _openMap(BuildContext context) async {
    final url = draft.locationMapUrl?.trim() ?? '';
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null || !await canLaunchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رابط الخريطة غير صحيح')));
      }
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final hasVenue = (draft.locationText ?? '').trim().isNotEmpty;
    final hasDate = draft.eventDate != null;
    final hasNote = (draft.venueSectionNoteText ?? '').trim().isNotEmpty;
    if (!hasVenue && !hasDate && !hasNote) return const SizedBox.shrink();

    return _SectionShell(
      draft: draft,
      accent: accent,
      child: Column(
        children: [
          if (hasNote) ...[
            Text(
              draft.venueSectionNoteText!,
              textAlign: TextAlign.center,
              style: AppFonts.style(draft.bodyFontFamily, fontSize: 14).copyWith(height: 1.6, color: Color(draft.textColorValue)),
            ),
            const SizedBox(height: 16),
          ],
          if (hasVenue) ...[
            _EventInfoCard(icon: Icons.location_on_outlined, label: 'القاعة', value: draft.locationText!, accent: accent, detailAccent: Color(draft.accentDetailColorValue), fontFamily: draft.bodyFontFamily, textColor: Color(draft.textColorValue)),
            if ((draft.locationMapUrl ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton.icon(
                  onPressed: () => _openMap(context),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('فتح الموقع على الخريطة'),
                ),
              ),
            if (hasDate) const SizedBox(height: 10),
          ],
          if (hasDate) ...[
            _EventInfoCard(
              icon: Icons.calendar_today_outlined,
              label: 'التاريخ',
              value: DateFormat('EEEE d MMMM yyyy', 'ar').format(draft.eventDate!),
              accent: accent,
              detailAccent: Color(draft.accentDetailColorValue),
              fontFamily: draft.bodyFontFamily,
              textColor: Color(draft.textColorValue),
            ),
            const SizedBox(height: 10),
            _EventInfoCard(
              icon: Icons.access_time_outlined,
              label: 'الوقت',
              value: DateFormat('hh:mm a', 'ar').format(draft.eventDate!),
              accent: accent,
              detailAccent: Color(draft.accentDetailColorValue),
              fontFamily: draft.bodyFontFamily,
              textColor: Color(draft.textColorValue),
            ),
          ],
        ],
      ),
    );
  }
}

/// قسم D: برنامج الحفل (خط زمني) + قواعد وتعليمات الحفل.
class _SectionDContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _SectionDContent({required this.draft, required this.accent});

  @override
  Widget build(BuildContext context) {
    final items = draft.programItems.where((e) => e.time.trim().isNotEmpty || e.label.trim().isNotEmpty).toList();
    final rules = draft.rulesList.where((r) => r.trim().isNotEmpty).toList();
    if (items.isEmpty && rules.isEmpty) return const SizedBox.shrink();

    return _SectionShell(
      draft: draft,
      accent: accent,
      headerLabel: items.isNotEmpty ? 'برنامج الحفل' : 'قواعد وتعليمات الحفل',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isNotEmpty)
            _ProgramTimeline(items: items, accent: Color(draft.accentDetailColorValue), fontFamily: draft.bodyFontFamily, textColor: Color(draft.textColorValue)),
          if (items.isNotEmpty && rules.isNotEmpty) const SizedBox(height: 24),
          if (rules.isNotEmpty)
            for (int i = 0; i < rules.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == rules.length - 1 ? 0 : 10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accent.withOpacity(0.25), width: 1),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_outline, size: 18, color: Color(draft.accentDetailColorValue)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          rules[i],
                          textAlign: TextAlign.start,
                          style: AppFonts.style(draft.bodyFontFamily, fontSize: 14, fontWeight: FontWeight.w400)
                              .copyWith(height: 1.5, color: Color(draft.textColorValue)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// يحاول إيجاد أيقونة مناسبة من نص الفقرة (استقبال / زفة / عشاء / كيك ...).
/// إذا ما لقى أي كلمة مطابقة يرجع null، وحينها تُعرض نقطة ذهبية بسيطة فقط.
IconData? _iconForLabel(String label) {
  final l = label;
  if (l.contains('استقبال')) return Icons.celebration_outlined;
  if (l.contains('زفة') || l.contains('عرس') || l.contains('زواج')) return Icons.favorite_outline;
  if (l.contains('عشاء') || l.contains('غداء') || l.contains('طعام') || l.contains('أكل')) {
    return Icons.restaurant_outlined;
  }
  if (l.contains('كيك') || l.contains('قص الكيك')) return Icons.cake_outlined;
  if (l.contains('هداي')) return Icons.card_giftcard_outlined;
  if (l.contains('ضياف') || l.contains('قهوة') || l.contains('شاي')) return Icons.local_cafe_outlined;
  if (l.contains('فقر') || l.contains('عرض') || l.contains('فرقة') || l.contains('موسيقى') || l.contains('غناء')) {
    return Icons.music_note_outlined;
  }
  return null;
}

/// الخط الزمني الكامل: يشتغل مرة وحدة أول ما يدخل مجال الرؤية وينفّذ
/// تسلسلاً متتابعاً محطة بمحطة: رسم القطعة → وميض/تكبير النقطة → ظهور
/// البطاقة (Fade + Slide + Scale + ظل). كل محطة تظهر بالتناوب يمين/يسار.
class _ProgramTimeline extends StatefulWidget {
  final List<ProgramItem> items;
  final Color accent;
  final String fontFamily;
  final Color textColor;
  const _ProgramTimeline({required this.items, required this.accent, required this.fontFamily, required this.textColor});

  @override
  State<_ProgramTimeline> createState() => _ProgramTimelineState();
}

class _ProgramTimelineState extends State<_ProgramTimeline> with TickerProviderStateMixin {
  // مدد الحركة: رسم كل قطعة خط، ظهور كل بطاقة، نبضة وصول النقطة،
  // والتأخير البسيط بين محطة والتالية - كلها EaseOut/EaseInOut لإحساس ناعم.
  static const _lineSegmentDuration = Duration(milliseconds: 650);
  static const _stationDuration = Duration(milliseconds: 550);
  static const _pulseDuration = Duration(milliseconds: 500);
  static const _staggerDelay = Duration(milliseconds: 320);

  // ملاحظة مهمة: هذي القوائم لازم تُعاد بناؤها كل ما يتغيّر عدد العناصر
  // (widget.items.length) - عشان كذا هي مو "late final" بعد الحين، وفيه
  // دالة _setupControllers تُستدعى من initState ومن didUpdateWidget كمان.
  int _n = 0;
  List<AnimationController> _lineControllers = [];
  List<Animation<double>> _lineAnims = [];
  List<AnimationController> _stationControllers = [];
  List<Animation<double>> _stationFade = [];
  List<Animation<double>> _stationScale = [];
  List<Animation<Offset>> _stationSlide = [];
  List<AnimationController> _pulseControllers = [];
  // كنترولر واحد مستمر (repeat) يُغذّي لمعان الخط المتحرك على طول القطع
  // المرسومة فعلاً - نفس الكنترولر يُمرَّر لكل القطع فيوفر أداء أفضل.
  // هذا واحد بس لكل الويدجت، ما يتغيّر مع عدد العناصر فيبقى late final عادي.
  late final AnimationController _shimmerController =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  bool _played = false;

  void _disposeControllers() {
    for (final c in _lineControllers) {
      c.dispose();
    }
    for (final c in _stationControllers) {
      c.dispose();
    }
    for (final c in _pulseControllers) {
      c.dispose();
    }
  }

  /// يبني كل الـ AnimationController حسب عدد العناصر الحالي فعلياً
  /// (widget.items.length) - يُستدعى أول مرة بـ initState، وبعدها كل
  /// ما يتغيّر عدد العناصر (إضافة/حذف) عبر didUpdateWidget.
  void _setupControllers() {
    _n = widget.items.length;

    _lineControllers = List.generate(
      _n > 0 ? _n - 1 : 0,
          (_) => AnimationController(vsync: this, duration: _lineSegmentDuration),
    );
    _lineAnims = _lineControllers.map((c) => CurvedAnimation(parent: c, curve: Curves.easeInOutCubic)).toList();

    _stationControllers = List.generate(_n, (_) => AnimationController(vsync: this, duration: _stationDuration));
    _stationFade = _stationControllers.map((c) => CurvedAnimation(parent: c, curve: Curves.easeOut)).toList();
    _stationScale = _stationControllers
        .map((c) => Tween<double>(begin: 0.78, end: 1.0).animate(CurvedAnimation(parent: c, curve: Curves.easeOutBack)))
        .toList();
    _stationSlide = List.generate(_n, (i) {
      final fromRight = i.isEven; // تناوب يمين / يسار بين محطة وأخرى
      final begin = Offset(fromRight ? 0.18 : -0.18, 0);
      return Tween<Offset>(begin: begin, end: Offset.zero)
          .animate(CurvedAnimation(parent: _stationControllers[i], curve: Curves.easeOutCubic));
    });

    _pulseControllers = List.generate(_n, (_) => AnimationController(vsync: this, duration: _pulseDuration));
  }

  @override
  void initState() {
    super.initState();
    _setupControllers();
  }

  @override
  void didUpdateWidget(covariant _ProgramTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    // لو عدد عناصر البرنامج تغيّر (إضافة/حذف عنصر أثناء التصميم) نعيد بناء
    // كل الكنترولرات على العدد الجديد ونعيد تشغيل الحركة من جديد - وإلا
    // الحلقة كانت تضل واقفة على العدد القديم (نفس مشكلة "يظهر أول عنصر بس").
    if (widget.items.length != oldWidget.items.length) {
      _disposeControllers();
      _setupControllers();
      _played = false;
      // لو القسم ظاهر أصلاً بالشاشة، VisibilityDetector ما راح يطلق
      // onVisibilityChanged تاني (لأن الظهور نفسه ما تغيّر)، فنشغّل الحركة
      // يدوياً بعد ما يخلص الفريم الحالي.
      WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    }
  }

  @override
  void dispose() {
    _disposeControllers();
    _shimmerController.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (_played || _n == 0) return;
    _played = true;
    for (int i = 0; i < _n; i++) {
      if (!mounted) return;
      // ارسم القطعة اللي توصل لهذه المحطة (أول محطة تظهر مباشرة بدون خط قبلها).
      if (i > 0) {
        await _lineControllers[i - 1].forward();
      }
      if (!mounted) return;
      // نبضة الوصول: النقطة تكبر وتضيء ثم ترجع لحجمها الطبيعي.
      _pulseControllers[i].forward();
      _stationControllers[i].forward();
      if (i < _n - 1) {
        await Future.delayed(_staggerDelay);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: const Key('reveal-program-timeline'),
      onVisibilityChanged: (info) {
        if (!_played && info.visibleFraction > 0.15) _play();
      },
      child: Column(
        children: [
          for (int i = 0; i < _n; i++)
            _TimelineStationRow(
              item: widget.items[i],
              accent: widget.accent,
              fontFamily: widget.fontFamily,
              textColor: widget.textColor,
              isLast: i == _n - 1,
              alignRight: i.isEven,
              lineProgress: i < _n - 1 ? _lineAnims[i] : null,
              shimmerController: _shimmerController,
              dotAnim: _stationFade[i],
              pulseController: _pulseControllers[i],
              contentFade: _stationFade[i],
              contentSlide: _stationSlide[i],
              contentScale: _stationScale[i],
            ),
        ],
      ),
    );
  }
}

/// صف محطة واحدة: نقطة مركزية (بأيقونة تلقائية أو نقطة ذهبية) + خط حي
/// يصلها بالمحطة التالية، وبطاقة زجاجية (وقت + وصف) تظهر بالتناوب
/// يمين/يسار حول العمود المركزي.
class _TimelineStationRow extends StatelessWidget {
  final ProgramItem item;
  final Color accent;
  final String fontFamily;
  final Color textColor;
  final bool isLast;
  final bool alignRight; // true = البطاقة على اليمين، false = على اليسار
  final Animation<double>? lineProgress;
  final AnimationController shimmerController;
  final Animation<double> dotAnim;
  final AnimationController pulseController;
  final Animation<double> contentFade;
  final Animation<Offset> contentSlide;
  final Animation<double> contentScale;

  const _TimelineStationRow({
    required this.item,
    required this.accent,
    required this.fontFamily,
    required this.textColor,
    required this.isLast,
    required this.alignRight,
    required this.lineProgress,
    required this.shimmerController,
    required this.dotAnim,
    required this.pulseController,
    required this.contentFade,
    required this.contentSlide,
    required this.contentScale,
  });

  IconData? get _icon => _iconForLabel(item.label);

  @override
  Widget build(BuildContext context) {
    final pulseScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.55).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.55, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 60),
    ]).animate(pulseController);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // العمود الأيسر: تظهر فيه البطاقة لو التناوب على اليسار
          Expanded(
            child: !alignRight
                ? Align(alignment: Alignment.centerRight, child: _buildCard(context))
                : const SizedBox.shrink(),
          ),
          // العمود المركزي: النقطة/الأيقونة + الخط الحي
          SizedBox(
            width: 46,
            child: Column(
              children: [
                RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([dotAnim, pulseController]),
                    builder: (context, _) {
                      final glow = 10 + pulseScale.value * 14;
                      return Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          // حلقة وميض تتوسّع وتخفت وقت ظهور النقطة (نبضة ضوء).
                          Opacity(
                            opacity: (1 - dotAnim.value).clamp(0.0, 1.0) * dotAnim.value * 2.4,
                            child: Container(
                              width: 16 + (dotAnim.value * 20),
                              height: 16 + (dotAnim.value * 20),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withOpacity(0.35)),
                            ),
                          ),
                          Opacity(
                            opacity: dotAnim.value,
                            child: Transform.scale(
                              scale: pulseScale.value,
                              child: Container(
                                width: 30,
                                height: 30,
                                margin: const EdgeInsets.only(top: 3),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accent,
                                  boxShadow: [
                                    BoxShadow(color: accent.withOpacity(0.6), blurRadius: glow, spreadRadius: 2),
                                  ],
                                ),
                                child: _icon != null
                                    ? Icon(_icon, size: 15, color: Colors.white)
                                    : Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: RepaintBoundary(
                      child: Stack(
                        children: [
                          // خط باهت ثابت كدليل خلفي بسيط.
                          Positioned.fill(child: Center(child: Container(width: 3, color: accent.withOpacity(0.10)))),
                          // الخط الذهبي "الحي": يُرسم تدريجياً (top-reveal) مع
                          // لمعان متحرك مستمر فوق الجزء المرسوم فقط.
                          if (lineProgress != null)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: _GlowingLine(accent: accent, revealAnim: lineProgress!, shimmerAnim: shimmerController),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // العمود الأيمن: تظهر فيه البطاقة لو التناوب على اليمين
          Expanded(
            child: alignRight
                ? Align(alignment: Alignment.centerLeft, child: _buildCard(context))
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: isLast ? 0 : 30, // مسافة أكبر وتنفس أكثر بين المحطات
        left: alignRight ? 10 : 0,
        right: alignRight ? 0 : 10,
      ),
      child: AnimatedBuilder(
        animation: contentFade,
        builder: (context, child) {
          return Opacity(
            opacity: contentFade.value,
            child: Transform.translate(
              offset: Offset(contentSlide.value.dx * 60, 0),
              child: Transform.scale(
                scale: contentScale.value,
                alignment: alignRight ? Alignment.centerLeft : Alignment.centerRight,
                child: child,
              ),
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: AnimatedBuilder(
              animation: contentFade,
              builder: (context, _) {
                return Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: accent.withOpacity(0.25), width: 1),
                    boxShadow: [
                      // الظل يظهر تدريجياً مع اكتمال ظهور البطاقة.
                      BoxShadow(
                        color: accent.withOpacity(0.18 * contentFade.value),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.time.trim().isNotEmpty) _TimeBadge(time: item.time, accent: accent, fontFamily: fontFamily),
                      if (item.label.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.label,
                          textAlign: alignRight ? TextAlign.end : TextAlign.start,
                          style: AppFonts.style(fontFamily, fontSize: 14.5, fontWeight: FontWeight.w500)
                              .copyWith(color: textColor, height: 1.4),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// وقت المحطة معروض كـ Badge بيضاوي بلون Accent بدل نص عادي.
class _TimeBadge extends StatelessWidget {
  final String time;
  final Color accent;
  final String fontFamily;
  const _TimeBadge({required this.time, required this.accent, required this.fontFamily});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.14),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: accent.withOpacity(0.4),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.18),
            blurRadius: 22,
            spreadRadius: 5,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text(
        time,
        style: AppFonts.style(
          fontFamily,
          fontSize: 12.5,
          fontWeight: FontWeight.bold,
          color: accent,
        ),
      ),
    );
  }
}

/// الخط الذهبي "الحي": يُقص من الأعلى حسب [revealAnim] (نفس أسلوب
/// _TopRevealClipper السابق - قص بصري بدون أي إعادة قياس)، وفوق الجزء
/// المرسوم يتحرك تدرّج لوني (لمعان) بشكل مستمر حسب [shimmerAnim] المتكرر،
/// فيعطي إحساس أن الخط "حي" ويرشد الضيف بدل ما يكون مجرد خط ثابت.
class _GlowingLine extends StatelessWidget {
  final Color accent;
  final Animation<double> revealAnim;
  final Animation<double> shimmerAnim;
  const _GlowingLine({required this.accent, required this.revealAnim, required this.shimmerAnim});

  @override
  Widget build(BuildContext context) {
    final highlight = Color.lerp(accent, Colors.white, 0.75) ?? accent;
    return AnimatedBuilder(
      animation: Listenable.merge([revealAnim, shimmerAnim]),
      builder: (context, _) {
        final reveal = revealAnim.value.clamp(0.0, 1.0);
        // مركز اللمعان يتحرك من -0.3 إلى 1.3 بشكل متكرر عبر ارتفاع القطعة.
        final center = -0.3 + (shimmerAnim.value * 1.6);
        return ClipRect(
          clipper: _TopRevealClipper(reveal),
          child: Center(
            child: Container(
              width: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                boxShadow: [
                  BoxShadow(color: accent.withOpacity(0.55), blurRadius: 6, spreadRadius: 0.5),
                ],
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [accent, highlight, accent],
                  stops: [
                    (center - 0.25).clamp(0.0, 1.0),
                    center.clamp(0.0, 1.0),
                    (center + 0.25).clamp(0.0, 1.0),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// يقص المستطيل من الأعلى فقط حسب [fraction] (0 = ما يبين شي، 1 = يبين
/// كامل الارتفاع) - بدون تغيير عن النسخة الأصلية.
class _TopRevealClipper extends CustomClipper<Rect> {
  final double fraction;
  const _TopRevealClipper(this.fraction);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, size.height * fraction);

  @override
  bool shouldReclip(covariant _TopRevealClipper oldClipper) => oldClipper.fraction != fraction;
}

/// قسم E: نص تسمية اختياري + عرض شرائح صور متحركة (تلاشي ناعم تلقائي).
class _SectionEContent extends StatefulWidget {
  final InvitationDraft draft;
  final Color accent;
  const _SectionEContent({required this.draft, required this.accent});

  @override
  State<_SectionEContent> createState() => _SectionEContentState();
}

class _SectionEContentState extends State<_SectionEContent> {
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // المؤقت يشتغل دايماً، ويتجاهل الدورة لو الصور أقل من ثنتين: كذا
    // الصور اللي تنضاف بعد فتح المعاينة تتقلّب، وحذف كل الصور ما يسبب قسمة
    // على صفر.
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      final count = widget.draft.slideshowImagePaths.length;
      if (count < 2) return;
      setState(() => _index = (_index + 1) % count);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.draft.slideshowImagePaths;
    if (images.isEmpty) return const SizedBox.shrink();
    final fallback = Container(color: Colors.grey.shade300, child: const Icon(Icons.broken_image_outlined, color: Colors.white));
    final safeIndex = _index < images.length ? _index : 0;

    return _SectionShell(
      draft: widget.draft,
      accent: widget.accent,
      child: Column(
        children: [
          if (widget.draft.slideshowCaptionText.trim().isNotEmpty) ...[
            Text(
              widget.draft.slideshowCaptionText,
              textAlign: TextAlign.center,
              style: AppFonts.style(widget.draft.bodyFontFamily, fontSize: 15, fontWeight: FontWeight.w600, color: widget.accent),
            ),
            const SizedBox(height: 14),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 700),
                child: SmartImage(
                  key: ValueKey(images[safeIndex]),
                  path: images[safeIndex],
                  fit: BoxFit.cover,
                  errorBuilder: (_) => fallback,
                ),
              ),
            ),
          ),
          if (images.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(images.length, (i) {
                final active = i == safeIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? Color(widget.draft.accentDetailColorValue) : Color(widget.draft.accentDetailColorValue).withOpacity(0.25),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

/// قسم F: معرض صور (حتى 4 صور - أي زيادة تُقتطع تلقائياً) + العداد
/// التنازلي للمناسبة بعده مباشرة.
class _SectionFContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  final PlanLimits limits;
  final bool printable;
  const _SectionFContent({required this.draft, required this.accent, required this.limits, this.printable = false});

  Widget _img(String path) {
    final fallback = Container(color: Colors.grey.shade300, child: const Icon(Icons.broken_image_outlined, color: Colors.white));
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SmartImage(path: path, fit: BoxFit.cover, errorBuilder: (_) => fallback),
    );
  }

  /// شبكة صور بعمودين بدون أي اعتماد على Scrollable/GridView - مبنية
  /// بـ Wrap عادي. سبب التغيير: GridView (حتى مع NeverScrollableScrollPhysics)
  /// يحتاج داخلياً View بالشجرة عبر Scrollable، وهذا مو متوفر وقت التقاط
  /// الدعوة كـ PDF (خارج الشاشة تماماً) فكان يطيح بخطأ "View.of() was
  /// called with a context that does not contain a View widget". الـ Wrap
  /// ما يحتاج أي شيء من هذا، ونفس الشكل البصري بالضبط.
  Widget _buildGrid(List<String> images) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final itemWidth = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final p in images) SizedBox(width: itemWidth, height: itemWidth, child: _img(p))],
        );
      },
    );
  }

  /// طريقة العرض المختارة: شبكة (الافتراضي لأي دعوة ما اختار صاحبها
  /// طريقة)، أو سلايدر صورة كاملة وحدة كل مرة، أو صف أفقي يتمرر.
  /// مطابق لـ _sectionFInner بصفحة الضيف.
  Widget _buildGallery(List<String> images) {
    if (printable) return _buildGrid(images);
    switch (draft.effectiveGalleryLayout) {
      case GalleryLayout.grid:
        return _buildGrid(images);
      case GalleryLayout.stacked:
        return _GallerySlider(images: images, accent: Color(draft.accentDetailColorValue), imageBuilder: _img);
      case GalleryLayout.sideBySide:
        return LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth * 0.62;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < images.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    SizedBox(width: itemWidth, height: itemWidth, child: _img(images[i])),
                  ],
                ],
              ),
            );
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // maxGalleryImages == null يعني "غير محدود" لهذه الباقة (بلس/برو) -
    // كان هذا مقتطعاً بـ 4 دايماً بدون اعتبار الباقة (خطأ صحّح أثناء
    // إكمال بند 9/الفجوة المكتشفة، راجع خطة التنفيذ).
    final cap = limits.maxGalleryImages;
    final images = (cap == null ? draft.galleryImagePaths : draft.galleryImagePaths.take(cap)).toList();
    final hasCountdown = draft.eventDate != null;
    if (images.isEmpty && !hasCountdown) return const SizedBox.shrink();

    return _SectionShell(
      draft: draft,
      accent: accent,
      child: Column(
        children: [
          if (images.isNotEmpty) ...[
            _buildGallery(images),
            if (hasCountdown) const SizedBox(height: 28),
          ],
          if (hasCountdown)
            limits.allowLiveCountdown
                ? _CountdownContent(draft: draft, accent: accent)
                : _StaticEventDateContent(draft: draft, accent: Color(draft.accentDetailColorValue)),
        ],
      ),
    );
  }
}

/// معرض بطريقة "فوق بعض (سلايدر)": صورة مربعة كاملة العرض وحدة كل مرة
/// تتغير بالسحب، ونقاط تحتها توضح مكانك.
class _GallerySlider extends StatefulWidget {
  final List<String> images;
  final Color accent;
  final Widget Function(String path) imageBuilder;
  const _GallerySlider({required this.images, required this.accent, required this.imageBuilder});

  @override
  State<_GallerySlider> createState() => _GallerySliderState();
}

class _GallerySliderState extends State<_GallerySlider> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final index = _index.clamp(0, images.length - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: PageView.builder(
            itemCount: images.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => widget.imageBuilder(images[i]),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < images.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  width: i == index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == index ? widget.accent : widget.accent.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// محتوى العداد التنازلي (بدون كرت خارجي) - يُستخدم داخل قسم F.
class _CountdownContent extends StatefulWidget {
  final InvitationDraft draft;
  final Color accent;
  const _CountdownContent({required this.draft, required this.accent});

  @override
  State<_CountdownContent> createState() => _CountdownContentState();
}

class _CountdownContentState extends State<_CountdownContent> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || widget.draft.eventDate == null) return;
    final diff = widget.draft.eventDate!.difference(DateTime.now());
    setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final days = _remaining.inDays;
    final hours = _remaining.inHours % 24;
    final minutes = _remaining.inMinutes % 60;
    final seconds = _remaining.inSeconds % 60;

    Widget unit(String value, String label) => Column(
      children: [
        Container(
          width: 56,
          height: 70,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Color(widget.draft.accentDetailColorValue).withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
          child: Text(value, style: AppFonts.style(widget.draft.bodyFontFamily, fontSize: 20, fontWeight: FontWeight.bold, color: Color(widget.draft.accentDetailColorValue))),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 11, color: Color(widget.draft.mutedTextColorValue))),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'الوقت المتبقي حتى نلتقي',
          textAlign: TextAlign.center,
          style: AppFonts.style(
            widget.draft.bodyFontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(widget.draft.textColorValue) ,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            unit('$days', 'يوم'),
            unit(hours.toString().padLeft(2, '0'), 'ساعة'),
            unit(minutes.toString().padLeft(2, '0'), 'دقيقة'),
            unit(seconds.toString().padLeft(2, '0'), 'ثانية'),
          ],
        ),
      ],
    );
  }
}

/// بديل ثابت للعداد التنازلي (بند 7 - المرحلة 2): يُستخدم بدل
/// `_CountdownContent` لو `allowLiveCountdown == false` بباقة الدعوة
/// الحالية (المجانية/الأساسية). نفس بنية بطاقات الوحدات بصرياً لكن تعرض
/// نص التاريخ/الوقت بدل أرقام تتحدّث حية.
class _StaticEventDateContent extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  const _StaticEventDateContent({required this.draft, required this.accent});

  @override
  Widget build(BuildContext context) {
    final date = draft.eventDate!;

    Widget box(String value, String label) => Column(
      children: [
        Container(
          constraints: const BoxConstraints(minWidth: 56),
          height: 70,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: accent.withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: AppFonts.style(draft.bodyFontFamily, fontSize: 15, fontWeight: FontWeight.bold, color: accent),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 11, color: Color(draft.mutedTextColorValue))),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'موعد المناسبة',
          textAlign: TextAlign.center,
          style: AppFonts.style(draft.bodyFontFamily, fontSize: 16, fontWeight: FontWeight.w600, color: Color(draft.textColorValue)),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            box(DateFormat('EEEE d MMMM', 'ar').format(date), 'التاريخ'),
            box(DateFormat('yyyy', 'ar').format(date), 'السنة'),
            box(DateFormat('hh:mm a', 'ar').format(date), 'الوقت'),
          ],
        ),
      ],
    );
  }
}

// ملاحظة: قسمي الهدايا وواتساب صارا أزرار عائمة ثابتة فوق الدعوة كاملة
// (بدل قسم مضمّن بالسكرول) - شوف _FloatingActionButtons في live_preview.dart.

/// ============================================================
/// قسم "تأكيد الحضور" — تجربة سينمائية فاخرة (Glassmorphism)
/// ============================================================
/// دورة الحياة: loading -> form (اختيار الحضور + الحقول المتتابعة) ->
/// success (نجاح + كونفيتي) -> saved (بطاقة تأكيد قابلة للتعديل).
/// يُحفظ رد الضيف محلياً (SharedPreferences) بمعرف الدعوة، فلو رجع
/// لنفس الدعوة على نفس الجهاز ما يشوف النموذج من جديد - يشوف بطاقة
/// التأكيد مباشرة مع إمكانية تعديل بياناته (تُحدَّث نفس الصف بقاعدة
/// البيانات بدل ما يتكرر).
enum _RsvpPhase { loading, form, success, saved }

class _RsvpSection extends StatefulWidget {
  final InvitationDraft draft;
  final Color accent;
  final String? invitationId;
  // حدود باقة الدعوة (لا صاحب الجهاز الحالي) - تُستخدم فقط لتمييز رسالة
  // "وصلت الدعوة لحد ردود التأكيد" عن خطأ الاتصال العام وقت الإرسال
  // (راجع بند "ملاحظة تحقق QA" بخطة تنفيذ نظام الباقات، المرحلة 6:
  // الودجت كانت ما توصل لها limits إطلاقاً، فأي رفض من trg_enforce_rsvp_plan_limit
  // كان يظهر للضيف كـ"تأكد من اتصالك بالإنترنت" رغم إنه ما له علاقة بالشبكة).
  final PlanLimits limits;
  const _RsvpSection({required this.draft, required this.accent, this.invitationId, required this.limits});

  @override
  State<_RsvpSection> createState() => _RsvpSectionState();
}

class _RsvpSectionState extends State<_RsvpSection> with TickerProviderStateMixin {
  _RsvpPhase _phase = _RsvpPhase.loading;
  bool _entered = false; // هل شُغّلت الحركة السينمائية للدخول؟ (مرة وحدة بس)

  bool _attending = true;
  bool _choiceMade = false;
  int _guestCount = 1;
  bool _guestIncreasing = true;
  String? _savedRowId;
  bool _submitting = false;
  String? _errorMessage;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _wishController = TextEditingController();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _wishFocus = FocusNode();
  bool _nameValid = false;
  bool _phoneValid = false;

  bool _showChoice = false;
  bool _showName = false;
  bool _showPhone = false;
  bool _showGuests = false;
  bool _showSubmit = false;

  late final AnimationController _entranceCtrl =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final Animation<double> _cardFade =
  CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0, 0.7, curve: Curves.easeOut));
  late final Animation<double> _cardScale =
  Tween(begin: .92, end: 1.0).animate(CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOutCubic));
  late final Animation<Offset> _cardSlide = Tween<Offset>(begin: const Offset(0, .12), end: Offset.zero)
      .animate(CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOutCubic));
  late final Animation<double> _blurPulse = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 6.0), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 6.0, end: 0.0), weight: 60),
  ]).animate(CurvedAnimation(parent: _entranceCtrl, curve: const Interval(0, 0.65, curve: Curves.easeInOut)));

  late final AnimationController _breatheCtrl =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat(reverse: true);
  late final AnimationController _shakeCtrl =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 400));

  ScrollHoldController? _scrollHold;

  String get _prefsKey => 'rsvp_saved_${widget.invitationId}';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (widget.invitationId == null) {
      // وضع المعاينة بالتصميم (بدون دعوة منشورة فعلياً) - نعرض التجربة
      // كاملة بدون حفظ حقيقي، حتى يشوف صاحب الدعوة شكلها النهائي.
      if (!mounted) return;
      setState(() => _phase = _RsvpPhase.form);
      if (_entered) _revealChoice();
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (!mounted) return;
        setState(() {
          _savedRowId = data['id'] as String?;
          _nameController.text = (data['name'] as String?) ?? '';
          _phoneController.text = (data['phone'] as String?) ?? '';
          _attending = (data['attending'] as bool?) ?? true;
          _guestCount = (data['guestCount'] as int?) ?? 1;
          _wishController.text = (data['wish'] as String?) ?? '';
          _nameValid = _validateName(_nameController.text);
          _phoneValid = _validatePhone(_phoneController.text);
          _phase = _RsvpPhase.saved;
        });
        return;
      }
    } catch (_) {
      // تعذّر القراءة المحلية؟ نكمل بنموذج جديد بدون ما نكسر الواجهة
    }
    if (!mounted) return;
    setState(() => _phase = _RsvpPhase.form);
    if (_entered) _revealChoice();
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _breatheCtrl.dispose();
    _shakeCtrl.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _wishController.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _wishFocus.dispose();
    _scrollHold?.cancel();
    super.dispose();
  }

  bool _validateName(String v) => v.trim().length >= 2;

  bool _validatePhone(String v) {
    final t = v.trim();
    if (t.length < 7 || t.length > 15) return false;
    return RegExp(r'^[0-9+\s-]+$').hasMatch(t);
  }

  // -------- الحركة السينمائية عند وصول المستخدم للقسم --------
  void _onVisible(VisibilityInfo info) {
    if (_entered || info.visibleFraction < 0.2) return;
    _entered = true;
    _entranceCtrl.forward();
    _pauseScrollBriefly();
    if (_phase == _RsvpPhase.form) _revealChoice();
  }

  /// يوقف زخم التمرير (الـ fling) للحظة بسيطة وقت وصول القسم، بأسلوب
  /// Flutter الرسمي (ScrollPosition.hold) بدون أي قفل قسري أو التأثير
  /// على تجربة السكرول بعدها - يُلغى تلقائياً بعد جزء من الثانية.
  void _pauseScrollBriefly() {
    try {
      final position = Scrollable.of(context).position;
      _scrollHold = position.hold(() {});
      Future.delayed(const Duration(milliseconds: 260), () {
        _scrollHold?.cancel();
        _scrollHold = null;
      });
    } catch (_) {
      // ما فيه Scrollable أب؟ نتجاهل بأمان، الحركة الأساسية تكمل عادي.
    }
  }

  void _revealChoice() => setState(() => _showChoice = true);

  void _selectAttending(bool value) {
    if (_submitting) return;
    final alreadyRevealed = _showName;
    setState(() {
      _attending = value;
      _choiceMade = true;
      if (!value) _showGuests = false;
    });
    if (!alreadyRevealed) {
      _revealFieldsSequentially();
    } else if (value && widget.draft.rsvpAllowGuestCount && !_showGuests) {
      setState(() => _showGuests = true);
    }
  }

  Future<void> _revealFieldsSequentially() async {
    await Future.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    setState(() => _showName = true);
    await Future.delayed(const Duration(milliseconds: 160));
    if (!mounted) return;
    setState(() => _showPhone = true);
    await Future.delayed(const Duration(milliseconds: 160));
    if (!mounted) return;
    if (_attending && widget.draft.rsvpAllowGuestCount) {
      setState(() => _showGuests = true);
      await Future.delayed(const Duration(milliseconds: 160));
      if (!mounted) return;
    }
    setState(() => _showSubmit = true);
  }

  void _changeGuests(int delta) {
    final next = _guestCount + delta;
    if (next < 1 || next > 20) {
      _shakeCtrl.forward(from: 0);
      return;
    }
    setState(() {
      _guestIncreasing = delta > 0;
      _guestCount = next;
    });
  }

  void _startEdit() {
    setState(() {
      _phase = _RsvpPhase.form;
      _showChoice = true;
      _choiceMade = true;
      _showName = true;
      _showPhone = true;
      _showGuests = _attending && widget.draft.rsvpAllowGuestCount;
      _showSubmit = true;
      _errorMessage = null;
      _nameValid = _validateName(_nameController.text);
      _phoneValid = _validatePhone(_phoneController.text);
    });
  }

  Future<void> _submit() async {
    if (_submitting || !_nameValid || !_phoneValid) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final canPersist = widget.invitationId != null;
    try {
      if (canPersist) {
        // دالة submit_rsvp (المرحلة 2 من إصلاحات الأمان) تضيف الرد أول
        // مرة وتعدّله بعدين بنفس المعرّف. قبلها كان الإرسال من التطبيق
        // يفشل لأن الزائر ما يقدر يقرأ الصف بعد إضافته (select بعد insert).
        final params = <String, dynamic>{
          'p_invitation_id': widget.invitationId,
          'p_response_id': _savedRowId,
          'p_attending': _attending,
          'p_guest_count': (_attending && widget.draft.rsvpAllowGuestCount) ? _guestCount : null,
          'p_guest_name': _nameController.text.trim(),
          'p_guest_phone': _phoneController.text.trim(),
        };
        // التهنئة تنرسل فقط لو صاحب الدعوة فعّل دفتر التهاني. نص فاضي
        // يمسح تهنئة سابقة عند التعديل.
        if (widget.draft.rsvpAllowWish) params['p_note'] = _wishController.text.trim();
        Object? savedId;
        try {
          savedId = await supabase.rpc('submit_rsvp', params: params);
        } on PostgrestException catch (e) {
          // قاعدة بيانات لسه ما فيها تحديث دفتر التهاني (المرحلة 6): نحفظ
          // الرد نفسه بدون التهنئة بدل ما يفشل كله.
          if (!params.containsKey('p_note') || e.code != 'PGRST202') rethrow;
          params.remove('p_note');
          savedId = await supabase.rpc('submit_rsvp', params: params);
        }
        _savedRowId = savedId as String?;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefsKey,
          jsonEncode({
            'id': _savedRowId,
            'name': _nameController.text.trim(),
            'phone': _phoneController.text.trim(),
            'attending': _attending,
            'guestCount': _guestCount,
            'wish': _wishController.text.trim(),
          }),
        );
      } else {
        await Future.delayed(const Duration(milliseconds: 500));
      }
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _phase = _RsvpPhase.success;
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() => _phase = _RsvpPhase.saved);
      });
    } on PostgrestException catch (e) {
      // trg_enforce_rsvp_plan_limit (المرحلة 1) يرفض الإدراج برسالة عربية
      // ثابتة لما تصل الدعوة لحد ردودها (max_rsvp) - نميّزها عن أي خطأ
      // اتصال عام عشان ما نوهم الضيف إن المشكلة بشبكته وهو يعيد المحاولة
      // بلا فايدة (اكتُشف بمراجعة QA بالمرحلة 6، راجع خطة التنفيذ).
      if (!mounted) return;
      final atRsvpLimit = e.message.contains('وصلت الدعوة لحد ردود تأكيد الحضور');
      setState(() {
        _submitting = false;
        _errorMessage = atRsvpLimit
            ? 'وصل عدد ردود تأكيد الحضور لهذه الدعوة لحده الأقصى حالياً، تواصل مع صاحب الدعوة مباشرة.'
            : 'تعذّر إرسال ردك، تأكد من اتصالك بالإنترنت وحاول مرة أخرى.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = 'تعذّر إرسال ردك، تأكد من اتصالك بالإنترنت وحاول مرة أخرى.';
      });
    }
  }

  Widget _buildContent() {
    switch (_phase) {
      case _RsvpPhase.loading:
        return const SizedBox(
          height: 40,
          child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
        );
      case _RsvpPhase.form:
        return _buildForm();
      case _RsvpPhase.success:
        return _RsvpSuccessView(accent: widget.accent, bodyFontFamily: widget.draft.bodyFontFamily);
      case _RsvpPhase.saved:
        return _RsvpSavedCard(
          accent: widget.accent,
          bodyFontFamily: widget.draft.bodyFontFamily,
          name: _nameController.text,
          phone: _phoneController.text,
          attending: _attending,
          guestCount: _guestCount,
          showGuestCount: widget.draft.rsvpAllowGuestCount,
          textColor: Color(widget.draft.textColorValue),
          mutedTextColor: Color(widget.draft.mutedTextColorValue),
          onEdit: _startEdit,
        );
    }
  }

  Widget _buildForm() {
    final bodyFont = widget.draft.bodyFontFamily;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((widget.draft.rsvpNote ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              widget.draft.rsvpNote!,
              textAlign: TextAlign.center,
              style: AppFonts.style(bodyFont, fontSize: 13, color: Colors.grey.shade700),
            ),
          ),
        _RsvpRevealFade(
          show: _showChoice,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _RsvpChoiceCard(
                label: 'سأحضر',
                icon: Icons.celebration_rounded,
                selected: _choiceMade && _attending,
                color: widget.accent,
                onTap: _submitting ? null : () => _selectAttending(true),
              ),
              const SizedBox(width: 12),
              _RsvpChoiceCard(
                label: 'أعتذر',
                icon: Icons.event_busy_rounded,
                selected: _choiceMade && !_attending,
                color: Colors.grey.shade500,
                onTap: _submitting ? null : () => _selectAttending(false),
              ),
            ],
          ),
        ),
        _RsvpRevealFade(
          show: _showName,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _LuxuryField(
              controller: _nameController,
              focusNode: _nameFocus,
              label: 'الاسم',
              icon: Icons.person_outline_rounded,
              accent: widget.accent,
              enabled: !_submitting,
              valid: _nameValid,
              keyboardType: TextInputType.name,
              onChanged: (v) => setState(() => _nameValid = _validateName(v)),
            ),
          ),
        ),
        _RsvpRevealFade(
          show: _showPhone,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _LuxuryField(
              controller: _phoneController,
              focusNode: _phoneFocus,
              label: 'رقم الهاتف',
              icon: Icons.phone_iphone_rounded,
              accent: widget.accent,
              enabled: !_submitting,
              valid: _phoneValid,
              keyboardType: TextInputType.phone,
              onChanged: (v) => setState(() => _phoneValid = _validatePhone(v)),
            ),
          ),
        ),
        if (widget.draft.rsvpAllowWish)
          _RsvpRevealFade(
            show: _showPhone,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _LuxuryField(
                controller: _wishController,
                focusNode: _wishFocus,
                label: 'اكتب تهنئة (اختياري)',
                icon: Icons.favorite_border_rounded,
                accent: widget.accent,
                enabled: !_submitting,
                valid: true,
                keyboardType: TextInputType.multiline,
                maxLines: 3,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        if (widget.draft.rsvpAllowGuestCount)
          _RsvpRevealFade(
            show: _showGuests,
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: _RsvpGuestStepper(
                count: _guestCount,
                increasing: _guestIncreasing,
                accent: widget.accent,
                mutedTextColor: Color(widget.draft.mutedTextColorValue),
                shakeCtrl: _shakeCtrl,
                enabled: !_submitting,
                onChanged: _changeGuests,
              ),
            ),
          ),
        _RsvpRevealFade(
          show: _showSubmit,
          child: Padding(
            padding: const EdgeInsets.only(top: 20),
            child: _RsvpSubmitButton(
              accent: widget.accent,
              enabled: _nameValid && _phoneValid && !_submitting,
              submitting: _submitting,
              breatheCtrl: _breatheCtrl,
              onTap: _submit,
            ),
          ),
        ),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key('rsvp-cinematic-${widget.invitationId ?? "preview"}'),
      onVisibilityChanged: _onVisible,
      child: _RsvpCinematicShell(
        entranceCtrl: _entranceCtrl,
        cardFade: _cardFade,
        cardScale: _cardScale,
        cardSlide: _cardSlide,
        blurPulse: _blurPulse,
        accent: widget.accent,
        titleFontFamily: widget.draft.titlesFontFamily,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: KeyedSubtree(key: ValueKey(_phase), child: _buildContent()),
        ),
      ),
    );
  }
}

/// الغلاف الزجاجي الفاخر لقسم تأكيد الحضور تحديداً: نفس هوية Glassmorphism
/// المستخدمة بباقي الأقسام (_SectionShell) + حركة دخول أغنى (رفعة من
/// الأسفل + تكبير + توهج Blur يهدأ تدريجياً) وعنوان بلمعة ذهبية تمر فوقه.
class _RsvpCinematicShell extends StatelessWidget {
  final AnimationController entranceCtrl;
  final Animation<double> cardFade;
  final Animation<double> cardScale;
  final Animation<Offset> cardSlide;
  final Animation<double> blurPulse;
  final Color accent;
  final String titleFontFamily;
  final Widget child;

  const _RsvpCinematicShell({
    required this.entranceCtrl,
    required this.cardFade,
    required this.cardScale,
    required this.cardSlide,
    required this.blurPulse,
    required this.accent,
    required this.titleFontFamily,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final cardContent = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withOpacity(0.28), width: 1.2),
        boxShadow: [BoxShadow(color: accent.withOpacity(0.18), blurRadius: 26, offset: const Offset(0, 12))],
      ),
      child: Column(
        children: [
          _RsvpShimmerTitle(accent: accent, fontFamily: titleFontFamily),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );

    final animatedCard = FadeTransition(
      opacity: cardFade,
      child: SlideTransition(
        position: cardSlide,
        child: ScaleTransition(scale: cardScale, child: cardContent),
      ),
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: AnimatedBuilder(
          animation: blurPulse,
          builder: (context, staticChild) => BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12 + blurPulse.value, sigmaY: 12 + blurPulse.value),
            child: staticChild,
          ),
          child: animatedCard,
        ),
      ),
    );
  }
}

/// عنوان "تأكيد الحضور" بخط زخرفي وتحته خط فاصل متدرّج - بدون أي
/// تأثير لمعان على النص (أُزيل بناءً على طلب صريح).
class _RsvpShimmerTitle extends StatelessWidget {
  final Color accent;
  final String fontFamily;
  const _RsvpShimmerTitle({required this.accent, required this.fontFamily});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'تأكيد الحضور',
          style: AppFonts.style(fontFamily, fontSize: 19, fontWeight: FontWeight.w800, color: accent),
        ),
        const SizedBox(height: 8),
        Container(
          width: 54,
          height: 2.4,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent.withOpacity(0), accent, accent.withOpacity(0)]),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

/// تغليف "كشف تدريجي" (Fade + Slide Up + توسيع الارتفاع بسلاسة) لأي عنصر
/// بالنموذج - يُستخدم لإظهار عناصر RSVP بالتتابع بدل ما تطلع دفعة واحدة.
class _RsvpRevealFade extends StatelessWidget {
  final bool show;
  final Widget child;
  const _RsvpRevealFade({required this.show, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: show ? 1 : 0,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOut,
        child: AnimatedSlide(
          offset: show ? Offset.zero : const Offset(0, 0.15),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          child: show ? child : const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// بطاقتا "سأحضر / أعتذر" الأنيقتان (بديل الأزرار العادية).
class _RsvpChoiceCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;
  const _RsvpChoiceCard({required this.label, required this.icon, required this.selected, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.14) : Colors.white.withOpacity(0.35),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? color : Colors.white.withOpacity(0.5), width: selected ? 1.6 : 1),
          boxShadow: selected ? [BoxShadow(color: color.withOpacity(0.25), blurRadius: 14, offset: const Offset(0, 4))] : const [],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

/// حقل إدخال فاخر: يكبر قليلاً + توهج عند التركيز، وعلامة صح متحركة عند
/// صحة الإدخال. الـ Placeholder العائم والألوان موروثة من ثيم التطبيق
/// (InputDecorationTheme بـ app_theme.dart) حتى يبقى متجانساً تماماً.
class _LuxuryField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final IconData icon;
  final Color accent;
  final bool enabled;
  final bool valid;
  final TextInputType keyboardType;
  final ValueChanged<String> onChanged;
  final int maxLines;
  final int? maxLength;

  const _LuxuryField({
    this.maxLines = 1,
    this.maxLength,
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.icon,
    required this.accent,
    required this.enabled,
    required this.valid,
    required this.keyboardType,
    required this.onChanged,
  });

  @override
  State<_LuxuryField> createState() => _LuxuryFieldState();
}

class _LuxuryFieldState extends State<_LuxuryField> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
  }

  void _onFocus() {
    if (!mounted) return;
    setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.trim().isNotEmpty;
    return AnimatedScale(
      scale: _focused ? 1.02 : 1.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: _focused ? [BoxShadow(color: widget.accent.withOpacity(0.32), blurRadius: 16, spreadRadius: 1)] : const [],
        ),
        child: TextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          enabled: widget.enabled,
          keyboardType: widget.keyboardType,
          textAlign: TextAlign.right,
          onChanged: widget.onChanged,
          minLines: 1,
          maxLines: widget.maxLines,
          maxLength: widget.maxLength,
          decoration: InputDecoration(
            labelText: widget.label,
            floatingLabelBehavior: FloatingLabelBehavior.auto,
            prefixIcon: Icon(widget.icon, size: 20, color: _focused ? widget.accent : Colors.grey),
            suffixIcon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
              child: (hasText && widget.valid)
                  ? Icon(Icons.check_circle_rounded, color: Colors.green.shade500, key: const ValueKey('ok'))
                  : const SizedBox.shrink(key: ValueKey('empty')),
            ),
          ),
        ),
      ),
    );
  }
}

/// أداة تحكم عدد الحضور المتوقع (بدل حقل نصي): زرا (+/-) مع رقم بالمنتصف
/// يتحرك بحركة "Rolling" عند التغيير، واهتزاز خفيف عند تجاوز الحد.
class _RsvpGuestStepper extends StatelessWidget {
  final int count;
  final bool increasing;
  final Color accent;
  final Color mutedTextColor;
  final AnimationController shakeCtrl;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _RsvpGuestStepper({
    required this.count,
    required this.increasing,
    required this.accent,
    required this.mutedTextColor,
    required this.shakeCtrl,
    required this.enabled,
    required this.onChanged,
  });

  Widget _stepBtn(IconData icon, VoidCallback? onTap) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withOpacity(0.12), border: Border.all(color: accent.withOpacity(0.4))),
          child: Icon(icon, color: accent, size: 18),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text('عدد الحضور المتوقع', style: TextStyle(fontSize: 12.5, color: mutedTextColor, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        AnimatedBuilder(
          animation: shakeCtrl,
          builder: (context, child) {
            final t = shakeCtrl.value;
            final dx = sin(t * pi * 6) * (1 - t) * 8;
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _stepBtn(Icons.remove_rounded, enabled ? () => onChanged(-1) : null),
              SizedBox(
                width: 64,
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (child, anim) {
                      final offsetAnim = Tween<Offset>(begin: Offset(0, increasing ? 0.7 : -0.7), end: Offset.zero).animate(anim);
                      return ClipRect(child: SlideTransition(position: offsetAnim, child: FadeTransition(opacity: anim, child: child)));
                    },
                    child: Text(
                      '$count',
                      key: ValueKey(count),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: accent),
                    ),
                  ),
                ),
              ),
              _stepBtn(Icons.add_rounded, enabled ? () => onChanged(1) : null),
            ],
          ),
        ),
      ],
    );
  }
}

/// زر "تأكيد الحضور": نبض هادئ أثناء الانتظار، ثم يتقلص لدائرة تحميل
/// عند الضغط (بدل Ripple + Loading Spinner)، مع تعطيل الإدخال بالتزامن.
class _RsvpSubmitButton extends StatelessWidget {
  final Color accent;
  final bool enabled;
  final bool submitting;
  final AnimationController breatheCtrl;
  final VoidCallback onTap;

  const _RsvpSubmitButton({
    required this.accent,
    required this.enabled,
    required this.submitting,
    required this.breatheCtrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: breatheCtrl,
      builder: (context, child) {
        final breathe = submitting ? 1.0 : (1.0 + breatheCtrl.value * 0.035);
        return Transform.scale(scale: breathe, child: child);
      },
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOut,
          width: submitting ? 52 : double.infinity,
          height: 52,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent, accent.withOpacity(0.75)]),
            borderRadius: BorderRadius.circular(submitting ? 26 : 16),
            boxShadow: [BoxShadow(color: accent.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(submitting ? 26 : 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(submitting ? 26 : 16),
              onTap: enabled && !submitting ? onTap : null,
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: submitting
                      ? const SizedBox(
                    key: ValueKey('spin'),
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                      : const Text('تأكيد الحضور', key: ValueKey('label'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة النجاح: علامة صح متحركة + كونفيتي خفيف غير مبالغ فيه + رسالة شكر.
class _RsvpSuccessView extends StatefulWidget {
  final Color accent;
  final String bodyFontFamily;
  const _RsvpSuccessView({required this.accent, required this.bodyFontFamily});

  @override
  State<_RsvpSuccessView> createState() => _RsvpSuccessViewState();
}

class _RsvpSuccessViewState extends State<_RsvpSuccessView> with TickerProviderStateMixin {
  late final AnimationController _confettiCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  late final List<_ConfettiParticle> _particles = _buildParticles();

  List<_ConfettiParticle> _buildParticles() {
    final rand = Random();
    final colors = [widget.accent, const Color(0xFFE9C46A), Colors.white, widget.accent.withOpacity(0.6)];
    return List.generate(20, (_) {
      final angle = -pi / 2 + (rand.nextDouble() - 0.5) * pi * 0.9;
      final speed = 90 + rand.nextDouble() * 80;
      return _ConfettiParticle(
        angle: angle,
        speed: speed,
        size: 5 + rand.nextDouble() * 5,
        color: colors[rand.nextInt(colors.length)],
        spin: (rand.nextDouble() - 0.5) * 8,
      );
    });
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 210,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 30,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confettiCtrl,
                builder: (context, _) {
                  final t = _confettiCtrl.value;
                  const g = 260.0;
                  return SizedBox(
                    width: 260,
                    height: 150,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: _particles.map((p) {
                        final x = cos(p.angle) * p.speed * t;
                        final y = sin(p.angle) * p.speed * t + 0.5 * g * t * t;
                        final opacity = (1 - t).clamp(0.0, 1.0);
                        return Positioned(
                          left: 130 + x,
                          top: y,
                          child: Opacity(
                            opacity: opacity,
                            child: Transform.rotate(
                              angle: p.spin * t * pi,
                              child: Container(width: p.size, height: p.size * 0.55, color: p.color),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 46,
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.elasticOut,
                  builder: (context, v, child) => Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.accent.withOpacity(0.14),
                      border: Border.all(color: widget.accent, width: 2),
                    ),
                    child: Icon(Icons.check_rounded, color: widget.accent, size: 42),
                  ),
                ),
                const SizedBox(height: 18),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  builder: (context, v, child) => Opacity(opacity: v, child: Transform.scale(scale: 0.9 + v * 0.1, child: child)),
                  child: Text(
                    'تم تأكيد حضوركم، شكراً لكم',
                    textAlign: TextAlign.center,
                    style: AppFonts.style(widget.bodyFontFamily, fontSize: 15.5, fontWeight: FontWeight.w700, color: widget.accent),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiParticle {
  final double angle;
  final double speed;
  final double size;
  final Color color;
  final double spin;
  _ConfettiParticle({required this.angle, required this.speed, required this.size, required this.color, required this.spin});
}

/// بطاقة تأكيد الحضور النهائية (بعد الإرسال، أو عند العودة للدعوة لاحقاً):
/// تعرض الاسم ورقم الهاتف وعدد الحضور المتوقع + زر تعديل البيانات.
class _RsvpSavedCard extends StatelessWidget {
  final Color accent;
  final String bodyFontFamily;
  final String name;
  final String phone;
  final bool attending;
  final int guestCount;
  final bool showGuestCount;
  final Color textColor;
  final Color mutedTextColor;
  final VoidCallback onEdit;

  const _RsvpSavedCard({
    required this.accent,
    required this.bodyFontFamily,
    required this.name,
    required this.phone,
    required this.attending,
    required this.guestCount,
    required this.showGuestCount,
    required this.textColor,
    required this.mutedTextColor,
    required this.onEdit,
  });

  Widget _row(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: mutedTextColor),
        const SizedBox(width: 8),
        Text('$label: ', style: TextStyle(fontSize: 13, color: mutedTextColor, fontWeight: FontWeight.w600)),
        Expanded(child: Text(value, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: textColor))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: child)),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withOpacity(0.12)),
                child: Icon(attending ? Icons.check_circle_rounded : Icons.event_busy_rounded, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  attending ? 'تم تأكيد حضورك' : 'تم استلام اعتذارك',
                  style: AppFonts.style(bodyFontFamily, fontSize: 14.5, fontWeight: FontWeight.w700, color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _row(Icons.person_outline_rounded, 'الاسم', name.trim().isEmpty ? '—' : name),
          const SizedBox(height: 10),
          _row(Icons.phone_iphone_rounded, 'رقم الهاتف', phone.trim().isEmpty ? '—' : phone),
          if (attending && showGuestCount) ...[
            const SizedBox(height: 10),
            _row(Icons.groups_2_outlined, 'عدد الحضور المتوقع', '$guestCount'),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(foregroundColor: accent, side: BorderSide(color: accent)),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('تعديل البيانات'),
          ),
        ],
      ),
    );
  }
}