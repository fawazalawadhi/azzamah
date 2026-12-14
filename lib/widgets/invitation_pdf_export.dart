import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:screenshot/screenshot.dart';

import '../models/invitation_draft.dart';
import '../models/plan_limits.dart';
import 'detail_sections.dart';
import 'plan_watermark.dart';
import 'smart_image.dart';

/// نسخة "ثابتة" من محتوى الدعوة - نفس التصميم بالضبط (خطوط، ألوان،
/// خلفيات، صور الأقسام) لكن بدون أي عنصر متحرك أو تفاعلي: الفيديو
/// يُستبدل بصورة الغلاف الثابتة، وحركة الانبثاق (ScrollRevealSection)
/// تُعطّل بالكامل (revealOnScroll: false) عشان يطلع كل شيء ظاهر فوراً،
/// لأن الالتقاط يصير خارج الشاشة ولن يشغّل VisibilityDetector أبداً.
class PrintableInvitation extends StatelessWidget {
  final InvitationDraft draft;
  final Color accent;
  final String? invitationId;
  final double width;
  final PlanLimits limits;

  const PrintableInvitation({
    super.key,
    required this.draft,
    required this.accent,
    required this.width,
    required this.limits,
    this.invitationId,
  });

  @override
  Widget build(BuildContext context) {
    final hasCover = (draft.coverImagePath ?? '').trim().isNotEmpty;
    // صورة الخلفية العامة ميزة مدفوعة (allowPdf) - لا تُصدَّر بملف PDF
    // للباقة المجانية حتى لو كانت محفوظة أصلاً بالمسودة.
    final hasBg = limits.allowPdf && (draft.backgroundImagePath ?? '').trim().isNotEmpty;
    final sections = draft.enabledSectionsInOrder;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Stack(
        children: [
          Container(
            width: width,
            color: Color(draft.backgroundColorValue),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasCover)
                  SizedBox(
                    width: width,
                    height: width * 16 / 9,
                    child: SmartImage(path: draft.coverImagePath, fit: BoxFit.cover),
                  ),
                if (sections.isNotEmpty)
                  Stack(
                    children: [
                      if (hasBg) Positioned.fill(child: SmartImage(path: draft.backgroundImagePath, fit: BoxFit.cover)),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: buildDetailSections(draft, accent,
                            invitationId: invitationId, revealOnScroll: false, limits: limits),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          // العلامة الإجبارية للباقة المجانية (بند 9) تنسحب على ملف الـPDF
          // المُصدَّر أيضاً، مو بس المعاينة داخل التطبيق - وإلا كانت طريقة
          // سهلة للتحايل عليها (تصدير PDF بدل فتح رابط الدعوة). شارة واحدة
          // أسفل المحتوى (نفس تصميم المعاينة الحية)، مو نمط يغطي الصفحة.
          Positioned(left: 0, right: 0, bottom: 10, child: buildPlanWatermark(limits)),
        ],
      ),
    );
  }
}

/// يحمّل صورة وحدة كاملةً بذاكرة الصور (نفس منطق [SmartImage] بالضبط،
/// أصل محلي / رابط شبكي / data-uri) وينتظر اكتمالها فعلياً. فشل صورة
/// وحدة (رابط ميت مثلاً) ما يوقف بقية العملية - بس تطلع تلك الصورة
/// فاضية بالنتيجة النهائية.
Future<void> _precacheOne(BuildContext context, String? path) async {
  final p = path?.trim();
  if (p == null || p.isEmpty) return;
  try {
    if (p.startsWith('assets/')) {
      await precacheImage(AssetImage(p), context);
    } else if (p.startsWith('data:') || p.startsWith('blob:')) {
      await precacheImage(NetworkImage(p), context);
    } else if (kIsWeb || p.startsWith('http')) {
      await precacheImage(CachedNetworkImageProvider(p), context);
    } else {
      await precacheImage(FileImage(File(p)), context);
    }
  } catch (_) {
    // نتجاهل عمداً - أفضل نطبع البقية بدل ما نوقف التصدير كامل.
  }
}

/// يجمع كل مسارات الصور المستخدمة فعلياً بالدعوة (الغلاف، الخلفية العامة،
/// خلفيات الأقسام، صور المعرض) ويحمّلها كلها بالتوازي *قبل* الالتقاط.
/// هذا هو الإصلاح الأساسي لمشكلة "الطباعة ناقصة/مقطوعة": كنا نعتمد على
/// تأخير ثابت بس (كان يكفي غالباً بس مو دايماً)، والحين ننتظر كل صورة
/// فعلياً لين تخلص قبل ما يبدأ الالتقاط.
Future<void> _precacheAllDraftImages(BuildContext context, InvitationDraft draft) async {
  final paths = <String?>{
    draft.coverImagePath,
    draft.backgroundImagePath,
    ...draft.galleryImagePaths,
    ...draft.sectionBackgroundImage.values,
  };
  await Future.wait(paths.map((p) => _precacheOne(context, p)));
}

/// يلتقط [PrintableInvitation] كصورة عالية الدقة (خارج الشاشة تماماً -
/// المستخدم ما يشوف أي شيء أثناء الالتقاط)، يحطها بصفحة PDF واحدة بنفس
/// نسبة أبعادها، ثم يفتح نافذة الطباعة/الحفظ الجاهزة من نظام التشغيل
/// (تدعم iOS/Android/الويب/سطح المكتب بنفس الكود).
///
/// [context] لازم يكون من شجرة فيها Directionality/Theme سارية (أي شاشة
/// عادية بالتطبيق) - يُستخدم فقط لتمرير نفس الثيم للـ widget الملتقط،
/// وما يُلمس أو يتغيّر أثناء العملية.
Future<void> exportInvitationAsPdf(
    BuildContext context, {
      required InvitationDraft draft,
      required Color accent,
      required PlanLimits limits,
      String? invitationId,
    }) async {
  const double captureWidth = 900;

  // الخطوة الحاسمة: ننتظر كل صور الدعوة تتحمل فعلياً بالذاكرة قبل أي
  // شيء ثاني - قبل هذا التعديل كنا نعتمد على تأخير ثابت بس، وكان يخلّي
  // الطباعة "تلحق" جزء من المحتوى ويطلع الباقي فاضي.
  await _precacheAllDraftImages(context, draft);

  final controller = ScreenshotController();
  final imageBytes = await controller.captureFromLongWidget(
    InheritedTheme.captureAll(
      context,
      Material(
        color: Colors.transparent,
        child: PrintableInvitation(
            draft: draft, accent: accent, width: captureWidth, invitationId: invitationId, limits: limits),
      ),
    ),
    // مهلة قصيرة بس - كل الصور أصلاً جاهزة بالذاكرة من precache فوق،
    // هذا التأخير بس لإعطاء فريم واحد يرسم فيه كل شيء بعد التحميل.
    delay: const Duration(milliseconds: 150),
    // تقليل من 2.0 إلى 1.5: يقلل حجم الصورة الناتجة (وبالتالي وقت
    // الترميز/التحويل لـ PDF) بشكل ملحوظ مع بقاء جودة كافية للطباعة.
    pixelRatio: 1.5,
    context: context,
    constraints: const BoxConstraints(maxWidth: captureWidth, maxHeight: 30000),
  );

  // نحتاج أبعاد الصورة الحقيقية (بالبكسل) عشان نبني صفحة PDF بنفس
  // نسبتها بالضبط بدل ما تنمط أو تنقص.
  final codec = await ui.instantiateImageCodec(imageBytes);
  final frame = await codec.getNextFrame();
  final imgWidth = frame.image.width.toDouble();
  final imgHeight = frame.image.height.toDouble();
  frame.image.dispose();

  final pageWidthPt = PdfPageFormat.a4.width; // عرض صفحة قياسي (595 نقطة)
  final pageHeightPt = pageWidthPt * (imgHeight / imgWidth);
  final pageFormat = PdfPageFormat(pageWidthPt, pageHeightPt, marginAll: 0);

  final image = pw.MemoryImage(imageBytes);
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: pageFormat,
      build: (ctx) => pw.Image(image, fit: pw.BoxFit.fill),
    ),
  );

  final bytes = await doc.save();
  final safeTitle = draft.titleText.trim().isEmpty ? 'دعوتي' : draft.titleText.trim();
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: '$safeTitle.pdf');
}