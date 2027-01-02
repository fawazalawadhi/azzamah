import 'dart:convert';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../../models/gallery_layout.dart';
import '../../models/invitation_draft.dart';
import '../../models/invitation_section.dart';
import '../../models/letter_art.dart';
import '../../models/overlay_element.dart';
import '../../models/plan_limits.dart';
import '../../models/gate_shapes.dart';
import '../../models/program_item.dart';
import '../../models/program_rule_icons.dart';
import '../../models/particle_shapes.dart';
import '../../models/section_styles.dart';
import '../../theme/font_catalog.dart';
import '../public_endpoints.dart';
import 'local_font_loader.dart';

part 'invitation_camera_cover.dart';
part 'invitation_section_styles.dart';
part 'invitation_program_path.dart';

/// يحوّل [InvitationDraft] إلى صفحة HTML كاملة جاهزة للرفع على Supabase
/// Storage وفتحها من أي متصفح بدون أي حاجة لفلاتر إطلاقاً.
///
/// === تحديث "المطابقة الكاملة" ===
/// المرجع الوحيد للتصميم والسلوك هو كود فلاتر الفعلي:
/// lib/widgets/live_preview.dart (الغلاف + الكشف + الأزرار العائمة +
/// التذييل + العناصر المتحركة فوق الفيديو + التساقط) و
/// lib/widgets/detail_sections.dart (الأقسام A-F + RSVP).
///
/// الإصلاحات/الإضافات بهذا التحديث (كانت ناقصة أو خاطئة سابقاً):
/// 1. ترتيب/تفعيل الأقسام صار يتبع `draft.enabledSectionsInOrder` الفعلي
///    (كان الترتيب ثابت بالكود A,B,C,D,F,RSVP بدون احترام تفعيل/ترتيب
///    المستخدم الحقيقي، وقسم E كان مفقوداً تماماً).
/// 2. قسم E (نص + عرض شرائح صور) أُضيف من الصفر - كان غير موجود إطلاقاً.
/// 3. صورة خلفية خاصة لكل قسم (`sectionBackgroundImage`) أُضيفت - كانت
///    غير موجودة إطلاقاً.
/// 4. صورة الخلفية العامة للدعوة (`backgroundImagePath`، تمتد خلف كل
///    المحتوى) أُضيفت - كانت غير موجودة إطلاقاً.
/// 5. فيديو الكشف (`revealVideoPath`) + الضغط على الغلاف لتشغيله + تلميح
///    الضغط النابض + تلميح السكرول + السكرول التلقائي بعد ٨ ثواني، كلها
///    أُضيفت - كانت غير موجودة إطلاقاً (الغلاف كان صورة ثابتة فقط).
/// 6. العناصر المتحركة فوق الفيديو (`overlayElements`) أُضيفت.
/// 7. تأثير التساقط (`fallingAnimationEnabled`/`fallingParticles`/
///    `fallingParticleImagePath`) أُضيف.
/// 8. الموسيقى الخلفية (`backgroundAudioPath`/`backgroundAudioEnabled`)
///    أُضيفت (تُشغَّل بنفس لفتة الضغط لفتح الغلاف، بسبب سياسة المتصفحات).
/// 9. تذييل "صنع بواسطة عزّامة" الإجباري أُضيف - كان غير موجود إطلاقاً.
/// 10. إصلاح خطأ: `titleDesignFontSize` كان مُتجاهَل تماماً (حجم الخط
///     ثابت 60px بالـ CSS بدل قيمة `draft` الفعلية).
/// 11. نصوص RSVP صُححت لتطابق فلاتر حرفياً: أزرار الاختيار "سأحضر"/
///     "أعتذر" (كانت "سيسعدنا الحضور"/"يؤسفنا الاعتذار")، رسالة النجاح
///     "تم تأكيد حضوركم، شكراً لكم"، وبطاقة "تم الحفظ" صارت تعرض
///     الاسم/الهاتف/عدد الحضور + زر "تعديل البيانات" (كانت جملة واحدة
///     فقط + زر "تعديل الرد").
/// 12. نافذة الهدايا صارت تستخدم نفس تأثير الزجاج المصنفر (blur 16 +
///     شفافية 0.55) بدل خلفية شبه معتمة بدون Blur.
/// 13. حركة الخط الزمني الحية (القسم D): كل محطة تُرسم تدريجياً
///     (الخط يمتد من 0->100% مع توهج/لمعان مستمر بعد اكتمال الرسم عبر
///     IntersectionObserver + CSS keyframes)، مع نبضة ضوئية على النقطة
///     عند وصولها وتكشّف تدريجي لبطاقة الوقت/الوصف - يشتغل أول مرة
///     تدخل الخط الزمني منطقة الرؤية أثناء السكرول.
/// 14. الحركة السينمائية الكاملة لـ RSVP: لمعان يمرّ مرة واحدة على
///     العنوان عند ظهور القسم، كشف تدريجي للحقول واحداً تلو الآخر بعد
///     اختيار الحضور/الاعتذار (اسم -> هاتف -> [عدد الحضور] -> زر
///     الإرسال)، نبض تنفّس هادئ لزر الإرسال أثناء الانتظار، كونفيتي
///     بسيط + ارتداد لأيقونة النجاح عند التأكيد.
///
/// === تم إلغاؤها بطلبك (بند رقم 1 بالمحادثة) ===
/// - زر تصدير PDF العائم (`showPdfButton`) - غير منقول لـ HTML لأن
///   آلية فلاتر (التقاط الشجرة كصورة) غير قابلة للنقل مباشرة لصفحة
///   ثابتة، ولم تُطلب أي بديلة له.
///
/// === وضع المعاينة داخل التطبيق ([preview] = true) ===
/// شاشة التصميم تعرض هذي الصفحة نفسها (بدل رسم نسخة ثانية بفلاتر) عشان
/// اللي يشوفه صاحب الدعوة وهو يصمم يكون نفس اللي يشوفه الضيف حرفياً.
/// الفروق بهذا الوضع سلوكية فقط ولا تغيّر أي شكل:
/// - تأكيد الحضور ما يُرسل لقاعدة البيانات (رد وهمي ناجح) ولا يُحفظ
///   بذاكرة المتصفح.
/// - [previewScrollY] يرجّع الصفحة لنفس موضع السكرول بعد كل تحديث،
///   و[previewInstant] يُظهر الأقسام مباشرة بدون حركة الدخول (عشان ما
///   تومض مع كل حرف يكتبه المستخدم).
/// - موضع السكرول يُبلَّغ للتطبيق (قناة AzPreview على الجوال، أو
///   postMessage للنافذة الأم على الويب).
Future<String> generateInvitationHtml(
  InvitationDraft draft, {
  required PlanLimits limits,
  bool preview = false,
  double previewScrollY = 0,
  bool previewInstant = false,
}) async {
  final title = draft.titleText.isEmpty ? 'دعوة' : draft.titleText;
  final accent = _toHex(draft.primaryColorValue);
  // لون اللمسات: الثانوي لو اختاره المستخدم، وإلا نفس الأساسي (الدعوات
  // القديمة تطلع بنفس ألوانها بالضبط).
  final accent2 = _toHex(draft.accentDetailColorValue);
  final bgColor = _toHex(draft.backgroundColorValue);
  final textColor = _toHex(draft.textColorValue);
  // النص الصغير (التسميات) من لون النص نفسه بشفافية، بدل لون مستقل.
  final mutedColor = _accentRgba(draft.textColorValue, 0.62);
  // فيديو الكشف مقفول على البسيطة (allowVideo، المرحلة 13): فيديو محفوظ
  // بالمسودة من باقة أعلى ما يطلع للضيف، نفس مبدأ hasFalling/hasBgAudio.
  final hasVideo = limits.allowVideo && (draft.revealVideoPath ?? '').trim().isNotEmpty;
  final hasSectionsBelow = draft.enabledSectionsInOrder.isNotEmpty;
  final hasOverlay = draft.overlayElements.isNotEmpty;
  // allowParticles/allowMusic هنا لنفس سبب تعليقهما بـ live_preview.dart:
  // تأثير/صوت محفوظ بالدعوة فوق حد الباقة الحالية (بعد انخفاضها) ما لازم
  // يظهر/يشتغل للضيف - بند 9، خطة تنفيذ نظام الباقات.
  final hasFalling = draft.fallingAnimationEnabled &&
      (draft.fallingParticles.isNotEmpty || (draft.fallingParticleImagePath ?? '').isNotEmpty) &&
      limits.allowParticles;
  final hasBgAudio = draft.backgroundAudioEnabled &&
      (draft.backgroundAudioPath ?? '').trim().isNotEmpty &&
      limits.allowMusic;
  // صورة الخلفية العامة ميزة مدفوعة (allowPdf) - نفس مبدأ hasFalling/hasBgAudio
  // أعلاه: محفوظة بالمسودة لا يكفي، لازم الباقة الحالية تسمح فيها فعلياً.
  // صورة الخلفية العامة متاحة لكل الباقات (البسيطة كمان). خلفيات الأقسام بس
  // تبقى ميزة مدفوعة (allowPdf).
  final hasGeneralBg = (draft.backgroundImagePath ?? '').trim().isNotEmpty;
  // خطوط محلية (غير متوفرة على Google Fonts) مستخدمة فعلياً بهذي الدعوة
  // (الأسماء/العناوين/النصوص) - تُضمَّن كـ base64 مباشرة بالـ HTML، لأنها
  // غير مستضافة على أي CDN، تماماً متل ما فلاتر يشحنها مرفقة بالتطبيق.
  final localFontFaceCss = await _localFontFacesCss(draft);
  // أشكال الأقسام المختارة (بعد حدود الباقة) - invitation_section_styles.dart.
  final st = _Sty.of(draft, limits);
  final floatingButtons = _buildFloatingButtons(draft, limits, st);
  // بطاقة الطباعة: نفس شرط زر PDF (hasPdf).
  final hasPrintCard = draft.showPdfButton && limits.allowPdf;
  // غطاء الفتح: بالمعاينة وقت الكتابة (instant) ما نعرضه عشان ما يغطي
  // اللي يعدّله صاحب الدعوة مع كل حرف.
  final showGate = draft.openingGate && !(preview && previewInstant);
  final bodyClass = floatingButtons.isEmpty
      ? ''
      : ' class="has-fab-${st.buttons == 'classic' ? 'col' : st.buttons}"';

  return '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${_esc(title)}</title>
  ${_socialPreviewTags(draft, title)}
  ${_googleFontsLinkTag(draft)}
  <style>
    ${_titleDesignFontFaceCss(draft)}
    $localFontFaceCss
    :root {
      --accent: $accent;
      --accent2: $accent2;
      --bg: $bgColor;
      --text: $textColor;
      --muted: $mutedColor;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      background: var(--bg);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      color: var(--text);
    }
    body { min-height: 100vh; overflow-x: hidden; }
    .page { max-width: 480px; margin: 0 auto; position: relative; }

    /* -------- صورة خلفية عامة للدعوة: ثابتة بحجم الشاشة خلف المحتوى --------
       كانت تتمدّد على طول الصفحة كلها (آلاف البكسلات) فتتكبّر وتطلع مغبّشة.
       الحين بحجم الشاشة فتطلع بدقتها، والمحتوى يمرّ فوقها. */
    .page-bg { position: fixed; top: 0; bottom: 0; left: 50%; width: 100%; max-width: 480px; transform: translateX(-50%); z-index: 0; pointer-events: none; }
    .page-bg img { width: 100%; height: 100%; object-fit: cover; display: block; }

    /* -------- الغلاف -------- */
    .cover {
      position: relative;
      width: 100%;
      height: 100vh;
      min-height: 480px;
      overflow: hidden;
      background: #EADFC8;
    }
    .cover-img, .cover-video {
      position: absolute;
      inset: 0;
      width: 100%;
      height: 100%;
      object-fit: cover;
      display: block;
      transition: opacity .5s ease;
    }
    .cover-video { opacity: 0; pointer-events: none; }
    .cover.revealed .cover-video.is-ready { opacity: 1; }
    .cover.revealed .cover-video.is-ready + .cover-img { opacity: 0; }
    .cover-tap-area { position: absolute; inset: 0; z-index: 2; cursor: pointer; background: transparent; border: none; padding: 0; }
    .cover.revealed .cover-tap-area { cursor: default; }

    .tap-hint {
      position: absolute; left: 50%; bottom: 46px; transform: translateX(-50%);
      width: 44px; height: 44px; border-radius: 999px;
      background: rgba(255,255,255,.28); display: flex; align-items: center; justify-content: center;
      animation: tapPulse 1s ease-in-out infinite alternate; z-index: 3;
    }
    .tap-hint svg { width: 24px; height: 24px; color: #fff; }
    @keyframes tapPulse { from { transform: translateX(-50%) scale(1); opacity: .75; } to { transform: translateX(-50%) scale(1.12); opacity: 1; } }
    .cover.revealed .tap-hint { display: none; }

    .scroll-hint {
      position: absolute; left: 50%; bottom: 46px; transform: translateX(-50%);
      display: none; animation: scrollBounce 1.2s ease-in-out infinite alternate; z-index: 3;
    }
    .scroll-hint svg { width: 26px; height: 26px; color: rgba(255,255,255,.7); }
${_photoCoverCss(draft)}
    @keyframes scrollBounce { from { transform: translateX(-50%) translateY(0); } to { transform: translateX(-50%) translateY(6px); } }
    .cover.revealed.has-more .scroll-hint { display: block; }

    .overlay-layer { position: absolute; inset: 0; z-index: 4; pointer-events: none; }
    .overlay-el { position: absolute; opacity: 0; text-align: center; white-space: pre-line; }

    /* -------- قسم A (وأي قسم لاحق يستخدم نفس البطاقة الزجاجية) -------- */
    /* ترتيب أهدأ: مسافة أكبر بين الأقسام وداخلها، وحدود أخف. */
    .section-shell {
      position: relative;
      margin: 34px 18px;
      padding: 34px 26px;
      border-radius: 26px;
      background: rgba(255, 255, 255, 0.14);
      border: 1px solid rgba(255, 255, 255, 0.18);
      backdrop-filter: blur(12px);
      -webkit-backdrop-filter: blur(12px);
      text-align: center;
      /* حركة "انبثاق" القسم عند دخوله منطقة الرؤية أثناء السكرول (تلاشي +
         انزلاق بسيط للأعلى) - مطابقة لـ ScrollRevealSection بفلاتر. تُطبَّق
         على البطاقة نفسها فقط، أما الخلفية (section-bg-img/page-bg) فتبقى
         ثابتة بدون أي حركة دايماً - نفس سلوك buildSectionWidget بفلاتر
         بالضبط (الحركة تُلف حول child قبل ما يوضع فوق الخلفية). */
      opacity: 0;
      transform: translateY(24px);
      transition: opacity .9s ease-out, transform .9s ease-out;
    }
    .section-shell.revealed { opacity: 1; transform: translateY(0); }
    .section-shell > * + * { margin-top: 26px; }

    /* -------- صورة خلفية خاصة بقسم واحد -------- */
    .section-bg-wrapper {
      position: relative;
      min-height: 280px;
      width: 100%;
      display: flex;
      flex-direction: column;
      justify-content: center;
    }
    .section-bg-img { position: absolute; inset: 0; background: rgba(0,0,0,0.03); overflow: hidden; }
    .section-bg-img img { width: 100%; height: 100%; object-fit: cover; display: block; }
    /* تكرار طولي بعرض ثابت (أعمدة/إطار): الصورة بعرض القسم ونسبتها الأصلية
       وتتكرر لتحت، فالأعمدة بنفس العرض والمكان بكل قسم. السكربت تحت يزيح
       بداية التكرار حسب مكان القسم بالصفحة عشان النقش يكمل بين الأقسام. */
    .section-bg-img.sbg-rep { background-repeat: repeat-y; background-size: 100% auto; background-position: center 0; }

    .title-decorative { color: var(--accent); }
    .title-plain {
      font-family: ${_cssFontStack(draft.namesFontFamily)};
      font-size: min(${draft.titleFontSize}px, 18vw);
      line-height: 1.25;
      font-weight: 700;
      color: var(--accent);
      max-width: 100%;
      overflow-wrap: break-word;
    }
    .welcome-note {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: ${draft.welcomeNoteFontSize}px;
      /* أُزيل font-style: italic القديم - الخط يُعرض الآن بشكل مستقيم
         احترافي. المحاذاة (يمين/وسط/يسار/ضبط) تُحقن Inline حسب
         draft.welcomeNoteAlign - شوف _sectionAInner بالأسفل. */
      line-height: 1.6;
      color: var(--text);
      white-space: pre-line;
      display: block;
      width: 100%;
    }
    .host-intro {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: ${draft.hostIntroFontSize}px;
      color: var(--text);
      white-space: pre-line;
    }
    .family-names {
      line-height: 1.3;
      max-width: 100%;
      overflow-wrap: break-word;
      font-family: ${_cssFontStack(draft.namesFontFamily)};
      font-size: ${draft.hostFamilyLine1FontSize}px;
      font-weight: 700;
      color: var(--accent);
    }
    .family-names .amp { font-size: 16px; margin: 6px 0; display: block; }
    .family-names .line2 { font-size: ${draft.hostFamilyLine2FontSize}px; }
    .attendance-note {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: ${draft.attendanceNoteFontSize}px;
      line-height: 1.6;
      color: var(--text);
      white-space: pre-line;
    }

    /* -------- قسم B: اسم/أسماء صاحب المناسبة -------- */
    .closing-names {
      line-height: 1.3;
      max-width: 100%;
      overflow-wrap: break-word;
      font-family: ${_cssFontStack(draft.namesFontFamily)};
      font-size: ${draft.closingNamesFontSize}px;
      font-weight: 700;
      color: var(--accent);
    }
    .extra-note {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: ${draft.extraNoteFontSize}px;
      line-height: 1.6;
      color: var(--text);
      white-space: pre-line;
    }

    /* -------- قسم C: الموعد والقاعة -------- */
    .venue-note {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      line-height: 1.6;
      color: var(--text);
      white-space: pre-line;
    }
    .event-info-card {
      display: flex;
      align-items: center;
      gap: 12px;
      width: 100%;
      padding: 14px 16px;
      border-radius: 14px;
      background: ${_accentRgba(draft.primaryColorValue, 0.06)};
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.18)};
      text-align: right;
    }
    .event-info-card .info-icon {
      flex: none;
      width: 42px;
      height: 42px;
      display: flex;
      align-items: center;
      justify-content: center;
      border-radius: 999px;
      background: ${_accentRgba(draft.accentDetailColorValue, 0.14)};
      color: var(--accent2);
    }
    .event-info-card .info-icon svg { width: 20px; height: 20px; }
    .event-info-card .info-text { flex: 1; min-width: 0; }
    .event-info-card .info-label {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 11px;
      font-weight: 600;
      color: ${_accentRgba(draft.accentDetailColorValue, 0.85)};
    }
    .event-info-card .info-value {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14.5px;
      font-weight: 600;
      color: var(--text);
      margin-top: 2px;
    }
    .map-button {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      gap: 8px;
      width: 100%;
      margin-top: 10px;
      padding: 10px 16px;
      border-radius: 12px;
      border: 1px solid var(--accent);
      color: var(--accent);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      font-weight: 600;
      text-decoration: none;
    }
    .map-button svg { width: 18px; height: 18px; flex: none; }
    .map-button { white-space: nowrap; }
    .add-to-calendar { margin-top: 10px; }
    /* -------- التاريخ كورقة رزنامة -------- */
    .cal-page { position: relative; width: min(240px, 78%); margin: 18px auto 24px; perspective: 900px;
      filter: drop-shadow(0 16px 22px ${_accentRgba(draft.primaryColorValue, 0.2)}); }
    .cal-top { position: relative; height: 56px; border-radius: 18px 18px 0 0; display: flex; align-items: center; justify-content: center;
      background-color: var(--accent); background-image: linear-gradient(135deg, rgba(255,255,255,.12), rgba(0,0,0,.25));
      color: #fff; font-family: ${_cssFontStack(draft.titlesFontFamily)}; font-size: 18px; font-weight: 700; }
    .cal-ring { position: absolute; top: -11px; z-index: 2; width: 11px; height: 26px; border-radius: 8px;
      background: linear-gradient(#f4eef1, #b9a8b2); box-shadow: inset 0 -2px 0 rgba(0,0,0,.15); }
    .cal-ring-a { right: 24%; } .cal-ring-b { left: 24%; }
    .cal-body { position: relative; z-index: 1; padding: 12px 10px 30px; background: #fff; text-align: center;
      transform-origin: top center; backface-visibility: hidden;
      -webkit-mask: linear-gradient(#000, #000) top / 100% calc(100% - 10px) no-repeat, radial-gradient(circle at 50% 100%, transparent 6px, #000 6.5px) bottom / 16px 10px repeat-x;
      mask: linear-gradient(#000, #000) top / 100% calc(100% - 10px) no-repeat, radial-gradient(circle at 50% 100%, transparent 6px, #000 6.5px) bottom / 16px 10px repeat-x; }
    .cal-day { font-family: ${_cssFontStack(draft.titlesFontFamily)}; font-size: 84px; font-weight: 800; line-height: 1.05; color: var(--accent); }
    .cal-wd { margin-top: 4px; font-family: ${_cssFontStack(draft.bodyFontFamily)}; font-size: 18px; font-weight: 700; color: var(--text); }
    .cal-tm { display: inline-flex; align-items: center; gap: 6px; margin-top: 12px; padding: 6px 14px; border-radius: 999px;
      background: ${_accentRgba(draft.primaryColorValue, 0.08)}; color: var(--accent); font-family: ${_cssFontStack(draft.bodyFontFamily)}; font-size: 14px; font-weight: 700; }
    .cal-tm svg { width: 16px; height: 16px; }
    .cal-under { position: absolute; left: 8px; right: 8px; bottom: -8px; height: 22px; border-radius: 0 0 14px 14px; background: ${_accentRgba(draft.primaryColorValue, 0.08)}; z-index: 0; }
    .section-shell .cal-body { transform: rotateX(-78deg); opacity: .2; transition: transform 1s cubic-bezier(.2,.9,.3,1.25) .25s, opacity .5s ease .25s; }
    .section-shell.revealed .cal-body { transform: none; opacity: 1; }
    .cal-hint { margin-top: 10px; text-align: center; font-size: 12.5px; color: var(--muted, #8a7682); }
    @media (prefers-reduced-motion: reduce) { .section-shell .cal-body { transform: none; opacity: 1; transition: none; } }
    @media print { .section-shell .cal-body { transform: none !important; opacity: 1 !important; } }

    /* -------- قسم D: عنوان القسم + برنامج الحفل + قواعد وتعليمات -------- */
    .section-header-label {
      font-family: ${_cssFontStack(draft.titlesFontFamily)};
      font-size: 13px;
      font-weight: 600;
      color: var(--accent2);
      margin-bottom: 16px;
      letter-spacing: .3px;
    }
    .section-shell > .section-header-label + * { margin-top: 0 !important; }
    .section-shell > .timeline + .rules-list { margin-top: 24px; }

    .timeline { width: 100%; }
    .timeline-row { display: flex; align-items: flex-start; width: 100%; }
    .timeline-side { flex: 1; min-width: 0; display: flex; }
    .timeline-side.side-a { justify-content: flex-end; }
    .timeline-side.side-b { justify-content: flex-start; }
    .timeline-center {
      flex: none;
      width: 46px;
      display: flex;
      flex-direction: column;
      align-items: center;
      align-self: stretch;
    }
    .timeline-dot {
      flex: none;
      width: 30px;
      height: 30px;
      margin-top: 3px;
      border-radius: 999px;
      background: var(--accent2);
      color: #fff;
      display: flex;
      align-items: center;
      justify-content: center;
      opacity: 0;
      transform: scale(.4);
      transition: opacity .5s ease-out, transform .5s ease-out;
      box-shadow: 0 0 14px ${_accentRgba(draft.accentDetailColorValue, 0.5)};
    }
    .timeline-dot.revealed { opacity: 1; transform: scale(1); }
    .timeline-dot.pulse { animation: tlDotPulse .5s ease-out; }
    @keyframes tlDotPulse { 0% { box-shadow: 0 0 14px ${_accentRgba(draft.accentDetailColorValue, 0.5)}; } 45% { box-shadow: 0 0 0 10px ${_accentRgba(draft.accentDetailColorValue, 0.28)}; } 100% { box-shadow: 0 0 14px ${_accentRgba(draft.accentDetailColorValue, 0.5)}; } }
    .timeline-dot svg { width: 15px; height: 15px; }
    .timeline-dot .dot-plain {
      width: 7px;
      height: 7px;
      border-radius: 999px;
      background: #fff;
      display: block;
    }
    /* الخط الزمني: يُرسم تدريجياً من الأعلى للأسفل (طول 0 -> 100%) مع
       توهج/لمعان متحرك مستمر بعد اكتمال الرسم - مطابق لـ _GlowingLine
       بفلاتر (draw-in + shimmer). */
    .timeline-line-wrap {
      flex: 1;
      min-height: 30px;
      width: 3px;
      margin: 4px 0;
      position: relative;
      border-radius: 2px;
      overflow: hidden;
    }
    .timeline-line-bg {
      position: absolute; inset: 0; border-radius: 2px;
      background: ${_accentRgba(draft.accentDetailColorValue, 0.12)};
    }
    .timeline-line-fill {
      position: absolute; left: 0; top: 0; width: 100%; height: 0%;
      border-radius: 2px;
      background: linear-gradient(${_accentRgba(draft.accentDetailColorValue, 0.55)}, rgba(255,255,255,.95), ${_accentRgba(draft.accentDetailColorValue, 0.55)});
      background-size: 100% 260%;
      box-shadow: 0 0 8px ${_accentRgba(draft.accentDetailColorValue, 0.55)};
      transition: height 1s cubic-bezier(.33,1,.68,1);
    }
    .timeline-line-fill.revealed { height: 100%; animation: tlLineShimmer 1.8s linear infinite; }
    @keyframes tlLineShimmer { from { background-position: 0 -160%; } to { background-position: 0 160%; } }
    /* الفقرة نص بجنب النقطة بدون بطاقة: الوقت صغير بلون الدعوة فوق اسم الفقرة. */
    .timeline-card {
      --tl-dir: 1;
      max-width: 170px;
      margin-bottom: 34px;
      padding: 2px 4px;
      opacity: 0;
      transform: translateX(calc(var(--tl-dir) * 18px));
      transition: opacity .8s ease-out, transform .8s cubic-bezier(.22,.9,.32,1.18);
    }
    .timeline-card.revealed { opacity: 1; transform: scale(1) translateX(0); }
    .timeline-row:last-child .timeline-card { margin-bottom: 0; }
    .timeline-card.align-start { text-align: right; }
    .timeline-card.align-end { text-align: left; }
    .time-badge {
      display: inline-block;
      color: var(--accent2);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 13px;
      font-weight: 800;
      letter-spacing: .3px;
    }
    .timeline-label {
      margin-top: 3px;
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 16px;
      font-weight: 600;
      line-height: 1.4;
      color: var(--text);
    }

    .rules-list { display: flex; flex-direction: column; gap: 14px; width: 100%; }
    .rule-item {
      display: flex;
      align-items: center;
      gap: 10px;
      width: 100%;
      padding: 12px 16px;
      border-radius: 14px;
      background: ${_accentRgba(draft.primaryColorValue, 0.08)};
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.25)};
      text-align: right;
    }
    .rule-item .rule-icon {
      position: relative; flex: none; width: 40px; height: 40px; border-radius: 999px;
      display: flex; align-items: center; justify-content: center;
      background: ${_accentRgba(draft.primaryColorValue, 0.10)}; color: var(--accent2);
    }
    .rule-item .rule-icon svg { width: 20px; height: 20px; display: block; }
    .rule-item .rule-icon svg.no-ic { width: 26px; height: 26px; }
    .rule-item .rule-text {
      flex: 1;
      min-width: 0;
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      line-height: 1.5;
      color: var(--text);
    }

    /* -------- قسم E: نص + عرض شرائح صور -------- */
    .slideshow-caption {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 15px;
      font-weight: 600;
      color: var(--accent);
    }
    .slideshow-frame {
      position: relative;
      width: 100%;
      aspect-ratio: 4 / 3;
      border-radius: 16px;
      overflow: hidden;
    }
    .slideshow-img {
      position: absolute;
      inset: 0;
      width: 100%;
      height: 100%;
      object-fit: cover;
      opacity: 0;
      transition: opacity .7s ease;
    }
    .slideshow-img.active { opacity: 1; }
    .slideshow-dots { display: flex; justify-content: center; gap: 3px; margin-top: 10px; }
    .slideshow-dot {
      width: 6px; height: 6px; border-radius: 3px;
      background: ${_accentRgba(draft.accentDetailColorValue, 0.25)};
      transition: width .3s ease, background .3s ease;
    }
    .slideshow-dot.active { width: 18px; background: var(--accent2); }

    /* -------- قسم F: معرض الصور + العداد التنازلي -------- */
    .gallery-grid {
      display: grid;
      grid-template-columns: repeat(2, 1fr);
      gap: 8px;
      width: 100%;
    }
    .gallery-grid img {
      width: 100%;
      aspect-ratio: 1 / 1;
      object-fit: cover;
      border-radius: 12px;
      display: block;
    }
    .section-shell > .gallery-grid + .countdown { margin-top: 28px; }
    /* طريقتا العرض الأخريان (لما يختارها صاحب الدعوة): سلايدر صورة وحدة
       كل مرة، أو صف أفقي يتمرر. */
    .gallery-slider, .gallery-row {
      display: flex;
      gap: 8px;
      width: 100%;
      overflow-x: auto;
      scroll-snap-type: x mandatory;
      -webkit-overflow-scrolling: touch;
      scrollbar-width: none;
    }
    .gallery-slider::-webkit-scrollbar, .gallery-row::-webkit-scrollbar { display: none; }
    .gallery-slider img, .gallery-row img {
      aspect-ratio: 1 / 1;
      object-fit: cover;
      border-radius: 12px;
      display: block;
      scroll-snap-align: center;
    }
    .gallery-slider img { flex: 0 0 100%; width: 100%; }
    .gallery-row img { flex: 0 0 62%; width: 62%; }
    .gallery-dots { display: flex; justify-content: center; gap: 3px; margin-top: 10px; }
    .gallery-dot {
      width: 6px; height: 6px; border-radius: 3px;
      background: ${_accentRgba(draft.accentDetailColorValue, 0.25)};
      transition: width .3s ease, background .3s ease;
    }
    .gallery-dot.active { width: 18px; background: var(--accent2); }
    .section-shell > .gallery-wrap + .countdown { margin-top: 28px; }

    .countdown { width: 100%; text-align: center; }
    .countdown-title {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 16px;
      font-weight: 600;
      color: var(--text);
      margin-bottom: 18px;
    }
    .countdown-units { display: flex; justify-content: space-evenly; gap: 8px; }
    .countdown-unit { display: flex; flex-direction: column; align-items: center; gap: 6px; }
    .countdown-unit .value-box {
      width: 56px;
      height: 70px;
      display: flex;
      align-items: center;
      justify-content: center;
      border-radius: 14px;
      background: ${_accentRgba(draft.accentDetailColorValue, 0.1)};
      color: var(--accent2);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 20px;
      font-weight: 700;
    }
    .countdown-unit .unit-label { font-size: 11px; color: var(--muted); }
    /* بديل ثابت للعداد الحي (بند 7) - نفس بطاقات الوحدات لكن بعرض مرن
       يتّسع للنص (تاريخ/وقت) بدل رقمين فقط. */
    .countdown-unit .value-box.wide { width: auto; min-width: 56px; padding: 0 10px; white-space: nowrap; }

    /* -------- قسم تأكيد الحضور (RSVP) -------- */
    /* ملاحظة: أُزيل مؤخراً إجبار القسم على ارتفاع الشاشة كاملة
       (min-height: 100vh) لأنه كان يخلي مساحة القسم فاضية ومبالغ فيها -
       بطاقة RSVP بفلاتر مقاسها حسب محتواها فقط (بدون أي فرض ارتفاع)،
       فصار القسم هنا نفس الشي - يتبع نفس بطاقة .section-shell العادية. */
    /* عنوان RSVP - نص عادي بلون accent بدون أي تأثير لمعان (تمت
       إزالة اللمعان المتدرّج rsvpShimmer بناءً على طلب صريح؛ حجم الخط
       يبقى مكبّر شوي عن باقي عناوين الأقسام). */
    #rsvp .section-header-label {
      display: inline-block;
      font-size: 16px;
      color: var(--accent);
    }

    /* الكشف التدريجي لحقول نموذج RSVP واحداً تلو الآخر بعد اختيار
       الحضور/الاعتذار - مطابق لتتابع الظهور بفلاتر (اسم -> هاتف -> عدد
       الحضور -> زر الإرسال). */
    .rsvp-reveal { opacity: 0; transform: translateY(14px); transition: opacity .38s ease-out, transform .38s ease-out; }
    .rsvp-reveal.reveal-in { opacity: 1; transform: translateY(0); }

    /* نبض تنفّس هادئ لزر الإرسال أثناء الانتظار - مطابق لحركة الزر
       بفلاتر (breathing scale). يتوقف تلقائياً أثناء الإرسال (disabled)
       أو بعد نجاح العملية. */
    .rsvp-submit { animation: rsvpBreathe 1.6s ease-in-out infinite; }
    .rsvp-submit:disabled { animation: none; }
    @keyframes rsvpBreathe { 0%, 100% { transform: scale(1); } 50% { transform: scale(1.03); } }

    /* ظهور أيقونة النجاح بارتداد خفيف (elastic) - مطابق لحركة أيقونة
       _RsvpSuccessView بفلاتر. */
    .rsvp-success.play svg, .rsvp-saved.play .rsvp-saved-icon svg {
      animation: rsvpIconPop .5s cubic-bezier(.34,1.56,.64,1) 1;
    }
    @keyframes rsvpIconPop { from { transform: scale(0); } 60% { transform: scale(1.12); } to { transform: scale(1); } }

    /* كونفيتي عند نجاح تأكيد الحضور - مطابق حرفياً لـ _RsvpSuccessView
       بفلاتر: نفس الألوان الأربعة (accent/ذهبي/أبيض/accent شفاف)، نفس
       عدد القطع (20)، ونفس مسار الانفجار الفيزيائي (زاوية انطلاق للأعلى
       + تسارع جاذبية للأسفل تدريجياً via المرحلة الوسطى apex). */
    .rsvp-confetti { position: relative; width: 100%; height: 0; overflow: visible; }
    .confetti-piece {
      position: absolute; top: 0; left: 50%; width: 7px; height: 4px;
      opacity: 0; animation: confettiBurst 1.1s ease-out forwards;
    }
    @keyframes confettiBurst {
      0% { opacity: 1; transform: translate(-50%, 0) rotate(0deg); }
      45% { opacity: 1; transform: translate(var(--mx, 0), var(--my, -40px)) rotate(calc(var(--cr, 200deg) * 0.45)); }
      100% { opacity: 0; transform: translate(var(--cx, 0), var(--cy, 90px)) rotate(var(--cr, 200deg)); }
    }

    .rsvp-note {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      line-height: 1.6;
      color: var(--text);
      white-space: pre-line;
    }
    .rsvp-choices { display: flex; gap: 10px; width: 100%; justify-content: center; }
    .rsvp-choice {
      flex: 1;
      max-width: 140px;
      padding: 14px 8px;
      border-radius: 18px;
      border: 1px solid rgba(255,255,255,.5);
      background: rgba(255,255,255,.35);
      color: var(--accent);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 13px;
      font-weight: 700;
      cursor: pointer;
      display: flex; flex-direction: column; align-items: center; gap: 6px;
    }
    .rsvp-choice svg { width: 28px; height: 28px; }
    /* سأحضر بارزة بلون الدعوة، وأعتذر هادية */
    .rsvp-choice[data-value="yes"] {
      background: ${_accentRgba(draft.primaryColorValue, 0.10)};
      border-color: ${_accentRgba(draft.primaryColorValue, 0.35)};
    }
    /* أعتذر بنفس لون الدعوة، أهدى من سأحضر بس واضحة (مو رمادي ثابت). */
    .rsvp-choice[data-value="no"] {
      color: var(--accent);
      background: ${_accentRgba(draft.primaryColorValue, 0.05)};
      border-color: ${_accentRgba(draft.primaryColorValue, 0.28)};
    }
    .rsvp-choice.active {
      background: var(--accent);
      border-color: var(--accent);
      color: ${_onColor(draft.primaryColorValue)};
    }
    .rsvp-choice[data-value="no"].active {
      background: ${_accentRgba(draft.primaryColorValue, 0.16)};
      color: var(--accent);
      border-color: var(--accent);
    }
    .rsvp-form { display: none; flex-direction: column; gap: 12px; width: 100%; text-align: right; }
    .rsvp-field {
      width: 100%;
      padding: 12px 14px;
      border-radius: 12px;
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.3)};
      background: rgba(255, 255, 255, 0.5);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      color: var(--text);
    }
    .rsvp-field:focus { outline: none; border-color: var(--accent); }
    textarea.rsvp-field { resize: none; min-height: 72px; line-height: 1.6; }
    .rsvp-guest-stepper {
      display: flex;
      flex-direction: column;
      align-items: center;
      gap: 10px;
      padding: 12px 14px;
      border-radius: 12px;
      background: ${_accentRgba(draft.primaryColorValue, 0.08)};
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.25)};
    }
    .rsvp-guest-stepper .stepper-label {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 12.5px;
      font-weight: 600;
      color: var(--muted);
    }
    .rsvp-guest-stepper .stepper-row { display: flex; align-items: center; gap: 16px; }
    .rsvp-guest-stepper button {
      width: 44px;
      height: 44px;
      border-radius: 999px;
      border: none;
      background: var(--accent);
      color: #fff;
      font-size: 22px;
      line-height: 1;
      cursor: pointer;
    }
    .rsvp-guest-count { font-weight: 800; font-size: 18px; color: var(--accent); min-width: 24px; text-align: center; }
    .rsvp-submit {
      width: 100%;
      padding: 13px;
      border-radius: 14px;
      border: none;
      background: var(--accent);
      color: #fff;
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 15px;
      font-weight: 700;
      cursor: pointer;
    }
    .rsvp-submit:disabled { opacity: 0.6; cursor: default; }
    .rsvp-error {
      display: none;
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 13px;
      color: #C0392B;
      text-align: center;
    }
    .rsvp-success, .rsvp-saved {
      display: none;
      flex-direction: column;
      align-items: center;
      gap: 10px;
      text-align: center;
      width: 100%;
    }
    .rsvp-success svg, .rsvp-saved .rsvp-saved-icon svg { width: 38px; height: 38px; color: var(--accent); }
    .rsvp-success div, .rsvp-saved div {
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14.5px;
      color: var(--text);
    }
    .rsvp-saved-header { display: flex; align-items: center; gap: 10px; width: 100%; text-align: right; }
    .rsvp-saved-header .rsvp-saved-icon {
      flex: none; width: 44px; height: 44px; border-radius: 999px;
      background: ${_accentRgba(draft.primaryColorValue, 0.12)};
      display: flex; align-items: center; justify-content: center;
    }
    .rsvp-saved-title { font-weight: 700; color: var(--accent); font-size: 14.5px; }
    .rsvp-saved-row { display: flex; align-items: center; gap: 8px; width: 100%; text-align: right; font-size: 13.5px; }
    .rsvp-saved-row .rsvp-saved-label { color: var(--muted); font-weight: 600; font-size: 13px; }
    .rsvp-saved-row span:last-child { font-weight: 700; color: var(--text); }
    .rsvp-saved-edit {
      margin-top: 4px;
      background: none;
      border: 1px solid var(--accent);
      border-radius: 10px;
      padding: 8px 14px;
      color: var(--accent);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 13px;
      cursor: pointer;
    }

    /* -------- الأزرار العائمة (الهدايا + واتساب) -------- */
    .fab-container {
      position: fixed;
      left: 14px;
      bottom: 18px;
      display: flex;
      flex-direction: column;
      gap: 12px;
      z-index: 40;
    }
    /* أزرار جانبية (الباقة البسيطة): دوائر بلون القالب بأيقونة بيضاء، نفس روح
       الشريط بالباقات الكبيرة. */
    .fab {
      width: 52px;
      height: 52px;
      border-radius: 999px;
      display: flex;
      align-items: center;
      justify-content: center;
      background-color: var(--accent);
      background-image: linear-gradient(135deg, rgba(255,255,255,.12), rgba(0,0,0,.25));
      border: 2px solid rgba(255, 255, 255, 0.85);
      box-shadow: 0 10px 24px -8px ${_accentRgba(draft.primaryColorValue, 0.6)}, 0 2px 5px rgba(0, 0, 0, 0.12);
      color: #fff;
      cursor: pointer;
      text-decoration: none;
      -webkit-tap-highlight-color: transparent;
      transition: transform .15s ease;
    }
    .fab:active { transform: scale(.94); }
    .fab:focus-visible { outline: 2px solid var(--accent); outline-offset: 3px; }
    .fab svg { width: 23px; height: 23px; color: currentColor; }
    .fab-container { bottom: calc(18px + env(safe-area-inset-bottom, 0px)); }
    /* الجوال: الأزرار أصغر شوي عشان ما تغطي المحتوى */
    @media (max-width: 480px) {
      .fab-container:not(.fab-bar):not(.fab-single) { left: 12px; gap: 10px; }
      .fab { width: 46px; height: 46px; }
      .fab svg { width: 21px; height: 21px; }
    }

    /* -------- نافذة الهدايا -------- */
    .gifts-overlay {
      position: fixed;
      inset: 0;
      background: rgba(0, 0, 0, 0.4);
      display: none;
      align-items: flex-end;
      justify-content: center;
      z-index: 50;
    }
    .gifts-overlay.open { display: flex; }
    .gifts-sheet {
      width: 100%;
      max-width: 480px;
      background: rgba(255, 255, 255, 0.55);
      backdrop-filter: blur(16px);
      -webkit-backdrop-filter: blur(16px);
      border-radius: 26px 26px 0 0;
      padding: 14px 22px 22px;
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.25)};
    }
    .gifts-handle {
      width: 40px;
      height: 4px;
      background: ${_accentRgba(draft.primaryColorValue, 0.3)};
      border-radius: 4px;
      margin: 0 auto 16px;
    }
    .gifts-title {
      display: flex;
      align-items: center;
      gap: 8px;
      color: var(--accent);
      font-family: ${_cssFontStack(draft.titlesFontFamily)};
      font-weight: 700;
      font-size: 15px;
    }
    .gifts-title svg { width: 20px; height: 20px; }
    .gifts-text {
      margin-top: 14px;
      padding: 14px;
      border-radius: 14px;
      background: ${_accentRgba(draft.primaryColorValue, 0.08)};
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.2)};
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-size: 14px;
      line-height: 1.6;
      white-space: pre-line;
      text-align: center;
      color: var(--text);
    }
    .gifts-copy {
      margin-top: 14px;
      width: 100%;
      padding: 11px;
      border-radius: 12px;
      border: 1px solid ${_accentRgba(draft.primaryColorValue, 0.5)};
      background: transparent;
      color: var(--accent);
      font-family: ${_cssFontStack(draft.bodyFontFamily)};
      font-weight: 600;
      font-size: 14px;
      display: flex;
      align-items: center;
      justify-content: center;
      gap: 8px;
      cursor: pointer;
    }
    .gifts-copy svg { width: 17px; height: 17px; }

    /* -------- تذييل "صنع بواسطة عزّامة" -------- */
    /* نهاية الصفحة: الشارة دايماً فوق الأزرار الثابتة بمسافة واضحة، وما تحتها
       إلا مسافة الأزرار (has-fab-*) فتخلص الصفحة نظيفة. */
    .page-end { position: relative; z-index: 1; padding: 18px 0 calc(22px + env(safe-area-inset-bottom, 0px)); }
    .azzamah-footer { position: relative; display: flex; justify-content: center; margin: 0; z-index: 1; }
    .azzamah-footer a {
      display: inline-flex;
      align-items: center;
      padding: 6px 14px;
      border-radius: 20px;
      background: rgba(255,255,255,.45);
      border: 1px solid rgba(255,255,255,.5);
      backdrop-filter: blur(8px);
      -webkit-backdrop-filter: blur(8px);
      font-size: 11px;
      color: rgba(0,0,0,.6);
      letter-spacing: .3px;
      text-decoration: none;
    }

    /* -------- العلامة الإجبارية للباقة المجانية (بند 9): تُلحَق بشارة
       "azzamah-footer" بالأسفل نفسها (تظهر/تختفي حسب الباقة عبر limits
       بمكان الحقن بالأسفل) - **مو** نمط متكرر يغطي الصفحة كاملة كما كان
       مطبّقاً سابقاً بالخطأ؛ العلامة المقصودة أصلاً كانت الشارة الواحدة
       هذي فقط. -------- */

    /* -------- تأثير التساقط -------- */
    .falling-layer { position: fixed; inset: 0; overflow: hidden; pointer-events: none; z-index: 30; }
    .falling-particle {
      position: absolute;
      top: -10%;
      will-change: transform, opacity;
      animation-name: fallDown, fallSway;
      animation-timing-function: linear, ease-in-out;
      animation-iteration-count: infinite, infinite;
    }
    .falling-particle img { display: block; }
    .falling-particle svg { display: block; filter: drop-shadow(0 1px 2px rgba(0,0,0,.18)); }
    @keyframes fallSpin { from { transform: rotate(0deg) rotateY(0deg); } to { transform: rotate(360deg) rotateY(180deg); } }
    @keyframes fallTilt { 0%, 100% { transform: rotate(-14deg); } 50% { transform: rotate(14deg); } }
    /* أشكال الوهج (صور): لمعة خفيفة بالحجم والشفافية + دوران بطيء */
    .falling-particle .fp-tw { display: block; animation: fallTwinkle 2.4s ease-in-out infinite; }
    .falling-particle .fp-warm img { filter: drop-shadow(0 0 3px rgba(190,145,60,.5)); }
    @keyframes fallTurn { from { transform: rotate(0deg); } to { transform: rotate(360deg); } }
    @keyframes fallTwinkle { 0%, 100% { transform: scale(.82); opacity: .62; } 50% { transform: scale(1.08); opacity: 1; } }
    @keyframes fallDown {
      0% { transform: translateY(-10vh); opacity: 0; }
      6% { opacity: 1; }
      85% { opacity: 1; }
      100% { transform: translateY(110vh); opacity: 0; }
    }
    @keyframes fallSway {
      0%, 100% { margin-left: 0; }
      25% { margin-left: 14px; }
      50% { margin-left: 0; }
      75% { margin-left: -14px; }
    }

${_sectionStylesCss(draft)}
${_programPathCss(draft)}
    /* -------- تنسيق الطباعة (زر PDF): يفرض ظهور كل شي كامل بدون انتظار
       حركات السكرول، ويخفي العناصر التفاعلية اللي ما لها معنى بورقة
       مطبوعة (أزرار عائمة، تلميحات، تساقط، نافذة الهدايا). -------- */
${_gateCss(draft)}
    @media print {
      .az-gate { display: none !important; }
      html.gate-on, html.gate-on body { overflow: visible !important; }
      /* لما زر PDF مفعّل، الطباعة تطلع بطاقة الطباعة (#print-card) بس،
         وشارة «صنع بواسطة عزّامة» موجودة داخل البطاقة نفسها (إلا مع
         hideWatermark)، فما فيه تحايل على العلامة بالطباعة. بدون البطاقة
         الشارة (azzamah-footer) غير مذكورة بأي قاعدة إخفاء هنا. */
      .fab-container, .gifts-overlay, .tap-hint, .scroll-hint, .falling-layer,
      .cover-tap-area, .rsvp-submit { animation: none !important; }
      .fab-container, .gifts-overlay, .tap-hint, .scroll-hint, .falling-layer, #pdf-help, .pc-hint { display: none !important; }
      .cover { height: auto !important; min-height: 0 !important; page-break-after: always; }
      .section-shell, .timeline-dot, .timeline-line-fill, .timeline-card,
      .rsvp-reveal, .slideshow-img, .overlay-el {
        opacity: 1 !important;
        transform: none !important;
        height: auto !important;
        animation: none !important;
        transition: none !important;
        display: revert !important;
      }
      .timeline-line-fill { height: 100% !important; }
      .rsvp-form { display: none !important; }
      body, html { background: #fff !important; }
    }
${hasPrintCard ? _printCardCss() : ''}
${hasPrintCard ? '''
    /* -------- بطاقة الطباعة: الطباعة تطلع بطاقة وحدة بصفحة A4 وحدة بدل
       الصفحة الطويلة. شارة «صنع بواسطة عزّامة» موجودة داخل البطاقة نفسها
       (إلا لو الأدمن شالها: hideWatermark)، فما فيه تحايل على العلامة
       بالطباعة. -------- */
    @media print {
      @page { size: A4; margin: 0; }
      html, body { margin: 0 !important; padding: 0 !important; height: auto !important; overflow: visible !important; }
      body > *:not(#print-card) { display: none !important; }
      #print-card { display: block; position: fixed; inset: 0; overflow: hidden;
        print-color-adjust: exact; -webkit-print-color-adjust: exact; }
    }''' : ''}
  </style>
  ${preview ? _previewHeadExtras(instant: previewInstant) : ''}
</head>
<body$bodyClass>
  ${showGate ? _buildGate(draft) : ''}
  <div class="page">
    ${hasGeneralBg ? '<div class="page-bg"><img src="${_esc(draft.backgroundImagePath!)}" alt="" decoding="async"></div>' : ''}
    ${_buildCover(draft, hasVideo: hasVideo, hasSectionsBelow: hasSectionsBelow, hasOverlay: hasOverlay)}
    ${_buildSections(draft, limits, st, tail: _pageEnd(limits))}${_sectionBgRepeatScript(draft)}
  </div>
  ${hasPrintCard ? _buildPrintCard(draft, limits, st) : ''}
  ${hasFalling ? '<div class="falling-layer" id="falling-layer"></div>' : ''}
  $floatingButtons
  ${_buildGiftsModal(draft, limits)}
  ${hasBgAudio ? '<audio id="bg-audio" preload="none" loop src="${_esc(draft.backgroundAudioPath!)}"></audio>' : ''}
  ${_buildCountdownScript(draft)}
  ${_buildSlideshowScript(draft)}
  ${_buildRevealScript(draft, hasVideo: hasVideo, hasSectionsBelow: hasSectionsBelow, hasOverlay: hasOverlay, hasBgAudio: hasBgAudio)}
  ${_buildFallingScript(draft, hasFalling: hasFalling)}
  ${_buildScrollAnimationsScript(draft)}
  ${_programPathScript()}
  ${_buildRsvpAndFabScript(draft, limits, preview: preview)}
  ${_hasFilterCamera(draft, limits) ? _buildFilterCamera(draft) : ''}
  ${preview ? _previewBridgeScript(previewScrollY) : ''}
</body>
</html>
''';
}

/// -------- الغلاف: صورة + (اختياري) فيديو كشف يشتغل بالضغط + تلميح ضغط
/// نابض + تلميح سكرول + طبقة العناصر المتحركة. مطابق لـ _CoverHeader
/// بـ live_preview.dart. --------
/// -------- الغلاف بالصورة: الأسماء بخط كبير فوق الصورة، وتحتها التاريخ
/// وحتى 3 أسطر زجاجية يكتبها العميل (بأيقونة صغيرة لو اختارها). --------
String _photoCover(InvitationDraft d) {
  if (!d.photoCover) return '';
  final names = d.titleText.trim();
  final date = d.eventDate == null ? '' : DateFormat('EEEE d MMMM yyyy', 'ar').format(d.eventDate!);
  const icons = {
    'place': '<path d="M12 21s-6.5-5.6-6.5-11a6.5 6.5 0 0 1 13 0c0 5.4-6.5 11-6.5 11Z"/><circle cx="12" cy="10" r="2.4"/>',
    'time': '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    'heart': '<path d="M12 20s-7-4.35-9.5-9A5.5 5.5 0 0 1 12 6a5.5 5.5 0 0 1 9.5 5c-2.5 4.65-9.5 9-9.5 9Z"/>',
    'ring': '<circle cx="12" cy="15" r="6"/><path d="m12 9-2.5-2.5L11 4h2l1.5 2.5Z"/>',
  };
  final lines = d.photoCoverLines.where((l) => (l['text'] ?? '').trim().isNotEmpty).take(3).toList();
  final buf = StringBuffer('<div class="pcv" aria-hidden="false"><div class="pcv-in">');
  // لو الأسماء نفسها طالعة كنص متحرك فوق الفيديو، ما نكررها تحت.
  final namesInOverlay = d.overlayElements
      .any((e) => e.type == OverlayElementType.text && e.text.trim() == names);
  if (names.isNotEmpty && !namesInOverlay) buf.write('<h1 class="pcv-names">${_esc(names)}</h1>');
  if (date.isNotEmpty) buf.write('<div class="pcv-date">${_esc(date)}</div>');
  if (lines.isNotEmpty) {
    buf.write('<div class="pcv-lines">');
    for (var i = 0; i < lines.length; i++) {
      final ic = icons[lines[i]['icon']];
      final icon = ic == null ? '' : _pIco(ic);
      buf.write('<div class="pcv-line" style="--k:$i">$icon<span>${_esc(lines[i]['text']!.trim())}</span></div>');
    }
    buf.write('</div>');
  }
  buf.write('</div></div>');
  return buf.toString();
}

String _photoCoverCss(InvitationDraft d) {
  if (!d.photoCover) return '';
  final names = _cssFontStack(d.namesFontFamily);
  final body = _cssFontStack(d.bodyFontFamily);
  return '''
    .pcv { position: absolute; inset: 0; z-index: 1; pointer-events: none; display: flex; align-items: flex-end;
      background: linear-gradient(180deg, rgba(0,0,0,0) 38%, rgba(0,0,0,.28) 62%, rgba(0,0,0,.62) 100%); }
    .pcv-in { width: 100%; padding: 0 24px calc(104px + env(safe-area-inset-bottom, 0px)); text-align: center; color: #fff; }
    .pcv-names { margin: 0; font-family: $names; font-weight: 700; line-height: 1.2;
      font-size: min(${(d.titleFontSize * 1.7).round()}px, 19vw); text-shadow: 0 6px 28px rgba(0,0,0,.35); overflow-wrap: break-word;
      animation: pcvUp 1.1s cubic-bezier(.22,.9,.32,1) .25s both; }
    .pcv-date { display: inline-block; margin-top: 14px; padding: 7px 18px; border-radius: 999px; border: 1px solid rgba(255,255,255,.55);
      font-family: $body; font-size: 14px; font-weight: 700; letter-spacing: .3px; backdrop-filter: blur(6px); -webkit-backdrop-filter: blur(6px);
      animation: pcvUp 1s cubic-bezier(.22,.9,.32,1) .5s both; }
    .pcv-lines { display: flex; flex-direction: column; gap: 10px; margin: 26px auto 0; max-width: 380px; }
    .pcv-line { display: flex; align-items: center; justify-content: center; gap: 10px; padding: 13px 18px; border-radius: 18px;
      background: rgba(255,255,255,.16); border: 1px solid rgba(255,255,255,.34);
      backdrop-filter: blur(14px) saturate(1.3); -webkit-backdrop-filter: blur(14px) saturate(1.3);
      font-family: $body; font-size: 15.5px; font-weight: 600; line-height: 1.4; box-shadow: 0 10px 28px -12px rgba(0,0,0,.4);
      animation: pcvUp .9s cubic-bezier(.22,.9,.32,1) both; animation-delay: calc(.75s + var(--k) * .14s); }
    .pcv-line svg { flex: none; width: 19px; height: 19px; opacity: .9; }
    @keyframes pcvUp { from { opacity: 0; transform: translateY(18px); } to { opacity: 1; transform: none; } }
    html.gate-on .pcv-names, html.gate-on .pcv-date, html.gate-on .pcv-line { animation-play-state: paused; }
    /* أزرار العمود على اليسار: الأسطر الزجاجية تبعد عنها على الجوال بدل ما تنغطى */
    @media (max-width: 480px) { body.has-fab-col .pcv-lines { padding-inline: 42px; } }
    @media (prefers-reduced-motion: reduce) { .pcv-names, .pcv-date, .pcv-line { animation: none; } }
''';
}

String _buildCover(InvitationDraft draft, {required bool hasVideo, required bool hasSectionsBelow, required bool hasOverlay}) {
  final coverPath = draft.coverImagePath;
  final coverImg = (coverPath == null || coverPath.isEmpty)
      ? '<div class="cover-img" style="background:#EADFC8;"></div>'
      : '<img class="cover-img" id="cover-img" src="${_esc(coverPath)}" alt="${_esc(draft.titleText)}">';

  final videoTag = hasVideo
      ? '<video class="cover-video" id="cover-video" playsinline preload="none" data-src="${_esc(draft.revealVideoPath!)}"></video>'
      : '';

  final overlayLayer = hasOverlay ? '<div class="overlay-layer" id="overlay-layer"></div>' : '';

  return '''
  <div class="cover${hasSectionsBelow ? ' has-more' : ''}" id="cover">
    $videoTag
    $coverImg
    $overlayLayer
    ${_photoCover(draft)}
    <button type="button" class="cover-tap-area" id="cover-tap" aria-label="تشغيل"></button>
    <div class="tap-hint" id="tap-hint">$_iconPlay</div>
    <div class="scroll-hint" id="scroll-hint">$_iconChevronDown</div>
  </div>''';
}

/// -------- غطاء الفتح: الغلاف مغبّش ورا زجاج بلون الدعوة، وبالنص زر كبير
/// (قلب أو دائرة أو مربع) فيه صورة العميل أو حروف الأسماء. الضغطة تفتح
/// الدعوة وتشغّل الفيديو والموسيقى بالصوت (المتصفح يسمح بالتشغيل بعد ضغطة).
/// الغطاء: لوحين زجاج (يسار ويمين) يغبّشون الدعوة اللي وراهم، بينهم خط
/// خفيف بالنص، وفوقهم الشكل (صورة العميل أو حروف الأسماء). عند الضغط
/// يختفي الشكل بسرعة، وبعدها ينسحب كل لوح لجهته مثل الستارة.
String _buildGate(InvitationDraft d) {
  final path = gateShapeById(d.gateShape).svgPath;
  final img = (d.gateImagePath ?? '').trim();
  // بدون صورة: الشكل بلون الدعوة وبنصه أيقونة ظرف خفيفة (ما نكتب أي اسم).
  final iconY = d.gateShape == 'heart' ? 40 : (d.gateShape == 'arch' ? 58 : 50);
  final fill = img.isNotEmpty
      ? '<image href="${_esc(img)}" x="0" y="0" width="100" height="100" preserveAspectRatio="xMidYMid slice" clip-path="url(#az-gate-clip)"/>'
      : '<path d="$path" fill="url(#az-gate-grad)"/>'
          '<path d="$path" fill="url(#az-gate-gloss)"/>'
          '<g transform="translate(50 $iconY)" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" opacity=".92">'
          '<rect x="-15" y="-10" width="30" height="21" rx="3"/><path d="M-14 -8 0 3 14 -8"/></g>';
  return '''
  <script>document.documentElement.classList.add('gate-on');</script>
  <div class="az-gate" id="az-gate">
    <div class="az-gate-half az-gate-l"></div>
    <div class="az-gate-half az-gate-r"></div>
    <div class="az-gate-face" aria-hidden="true">
      <div class="az-gate-shape">
        <svg viewBox="0 0 100 100">
          <defs>
            <clipPath id="az-gate-clip"><path d="$path"/></clipPath>
            <linearGradient id="az-gate-grad" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" class="az-gs1"/><stop offset="1" class="az-gs2"/>
            </linearGradient>
            <radialGradient id="az-gate-gloss" cx=".32" cy=".25" r=".8">
              <stop offset="0" stop-color="#fff" stop-opacity=".32"/><stop offset=".6" stop-color="#fff" stop-opacity="0"/>
            </radialGradient>
            <linearGradient id="az-gate-shine" x1="0" y1="0" x2="1" y2="0">
              <stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".45"/><stop offset="1" stop-color="#fff" stop-opacity="0"/>
            </linearGradient>
          </defs>
          $fill
          <g clip-path="url(#az-gate-clip)"><rect class="az-gate-sweep" x="-60" y="-20" width="40" height="140" fill="url(#az-gate-shine)"/></g>
          <path d="$path" fill="none" stroke="#fff" stroke-opacity=".9" stroke-width="1.6"/>
        </svg>
      </div>
      <div class="az-gate-hint"><span class="az-gate-line"></span><span>اضغط لفتح الدعوة</span><span class="az-gate-line"></span></div>
    </div>
    <button type="button" class="az-gate-hit" id="az-gate-btn" aria-label="اضغط لفتح الدعوة"></button>
  </div>
  <script>
    (function () {
      var gate = document.getElementById('az-gate');
      var btn = document.getElementById('az-gate-btn');
      if (!gate || !btn) return;
      var opened = false;
      function open() {
        if (opened) return;
        opened = true;
        // نفس الضغطة تشغّل الفيديو والموسيقى (زر الغلاف)، عشان المتصفح يسمح بالصوت
        var tap = document.getElementById('cover-tap');
        if (tap) { tap.click(); }
        else { var a = document.getElementById('bg-audio'); if (a) a.play().catch(function () {}); }
        gate.classList.add('opening');
        setTimeout(function () {
          document.documentElement.classList.remove('gate-on');
          if (gate.parentNode) gate.parentNode.removeChild(gate);
        }, 1450);
      }
      btn.addEventListener('click', open);
    })();
  </script>''';
}

String _gateCss(InvitationDraft d) => '''
    /* -------- غطاء الفتح: زجاج من لوحين ينسحبون مثل الستارة -------- */
    html.gate-on, html.gate-on body { overflow: hidden; }
    .az-gate { position: fixed; top: 0; right: 0; bottom: 0; left: 0; z-index: 9000; overflow: hidden; }
    .az-gate-half {
      position: absolute; top: 0; bottom: 0; width: 50.5%;
      background: linear-gradient(180deg, ${_accentRgba(d.primaryColorValue, 0.16)}, rgba(255,255,255,.10) 45%, ${_accentRgba(d.primaryColorValue, 0.22)});
      -webkit-backdrop-filter: blur(18px) saturate(1.2); backdrop-filter: blur(18px) saturate(1.2);
      will-change: transform;
      transition: transform 1s cubic-bezier(.65, 0, .3, 1) .3s;
    }
    /* يسار ويمين فعلياً على الشاشة، بغض النظر عن اتجاه الصفحة */
    .az-gate-l { left: 0; box-shadow: inset -1px 0 0 rgba(255,255,255,.45), 2px 0 10px rgba(0,0,0,.10); }
    .az-gate-r { right: 0; box-shadow: inset 1px 0 0 rgba(255,255,255,.30); }
    @supports not ((backdrop-filter: blur(1px)) or (-webkit-backdrop-filter: blur(1px))) {
      .az-gate-half { background: ${_accentRgba(d.primaryColorValue, 0.88)}; }
    }
    .az-gate.opening .az-gate-l { transform: translate3d(-102%, 0, 0); }
    .az-gate.opening .az-gate-r { transform: translate3d(102%, 0, 0); }
    .az-gate-face {
      position: absolute; top: 0; right: 0; bottom: 0; left: 0; display: flex; flex-direction: column;
      align-items: center; justify-content: center; gap: 18px;
      transition: transform .32s ease-in, opacity .28s ease-in;
    }
    .az-gate.opening .az-gate-face { transform: scale(.82); opacity: 0; }
    .az-gate-shape {
      width: min(42vw, 180px); height: min(42vw, 180px);
      filter: drop-shadow(0 14px 30px rgba(0,0,0,.30));
    }
    .az-gate-shape svg { width: 100%; height: 100%; display: block; overflow: visible; }
    .az-gs1 { stop-color: var(--accent); }
    .az-gs2 { stop-color: var(--accent2); }
    .az-gate-sweep { animation: azGateSweep 4.5s ease-in-out infinite; }
    .az-gate-hint {
      display: flex; align-items: center; gap: 12px; color: #fff;
      font-family: ${_cssFontStack(d.bodyFontFamily)}; font-size: 15px; font-weight: 600; letter-spacing: .3px;
      text-shadow: 0 1px 10px rgba(0,0,0,.45);
    }
    .az-gate-line { width: 30px; height: 1px; background: linear-gradient(90deg, rgba(255,255,255,0), rgba(255,255,255,.85), rgba(255,255,255,0)); }
    .az-gate-hit {
      position: absolute; top: 0; right: 0; bottom: 0; left: 0; z-index: 2; border: 0; padding: 0; margin: 0;
      background: transparent; cursor: pointer; -webkit-tap-highlight-color: transparent;
    }
    .az-gate.opening .az-gate-hit { pointer-events: none; }
    .az-gate.opening .az-gate-sweep { animation: none; }
    @keyframes azGateSweep { 0%, 55% { transform: translateX(0) skewX(-18deg); } 100% { transform: translateX(200px) skewX(-18deg); } }
    @media (prefers-reduced-motion: reduce) {
      .az-gate-sweep { animation: none; }
      .az-gate-half { transition-duration: .5s; }
    }
''';

/// -------- كاميرا الفلتر للضيف (الباقات الكبيرة): يفتح كاميرا الجوال
/// وفوق الصورة زاويتين من غلاف الدعوة وتحت تدرّج أسود عليه الكتابة
/// (invitation_camera_cover.dart).
/// الصورة تنحفظ بجوال الضيف أو يشاركها، وما تنرفع ولا تنحفظ عندنا أبداً.
bool _hasFilterCamera(InvitationDraft d, PlanLimits limits) => d.filterCamera && limits.allowPdf;

String _buildFilterCamera(InvitationDraft d) {
  final names = d.closingNamesText.trim().isNotEmpty ? d.closingNamesText.trim() : d.titleText.trim();
  final date = d.eventDate == null ? '' : DateFormat('EEEE d MMMM yyyy', 'ar').format(d.eventDate!);
  final cfg = jsonEncode({
    'names': names,
    'date': date,
    'namesFont': _cssFontStack(d.namesFontFamily),
    'bodyFont': _cssFontStack(d.bodyFontFamily),
  });
  final coverCfg = _cameraCoverConfig(d);
  return '''
  <div class="fc" id="fc" hidden>
    <canvas class="fc-canvas" id="fc-canvas" width="1080" height="1920"></canvas>
    <img class="fc-shot" id="fc-shot" alt="" hidden>
    <button type="button" class="fc-x" id="fc-x" aria-label="إغلاق"><svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6 6 18"/></svg></button>
    <div class="fc-bar" id="fc-live">
      <button type="button" class="fc-sm" id="fc-flip" aria-label="قلب الكاميرا"><svg viewBox="0 0 24 24"><path d="M4 8h12l-3-3M20 16H8l3 3"/></svg></button>
      <button type="button" class="fc-shutter" id="fc-snap" aria-label="التقط الصورة"></button>
      <span class="fc-sm fc-ghost"></span>
    </div>
    <div class="fc-bar fc-after" id="fc-after" hidden>
      <button type="button" class="fc-btn" id="fc-again">صورة ثانية</button>
      <button type="button" class="fc-btn fc-main" id="fc-save">حفظ الصورة</button>
    </div>
    <div class="fc-note" id="fc-note">الصورة تنحفظ بجوالك بس</div>
    <div class="fc-deny" id="fc-deny" hidden>
      <div class="fc-deny-ic"><svg viewBox="0 0 24 24"><path d="M4 7h3l2-2.5h6L17 7h3v12H4z"/><circle cx="12" cy="13" r="3.5"/><path d="M3 3l18 18"/></svg></div>
      <div class="fc-deny-t" id="fc-deny-t">الكاميرا ما اشتغلت</div>
      <div class="fc-deny-p" id="fc-deny-p">اسمح للمتصفح يستخدم الكاميرا، أو صوّر واختر صورة من جوالك ونحط عليها إطار الدعوة.</div>
      <button type="button" class="fc-btn fc-main" id="fc-pick">صوّر أو اختر صورة</button>
      <button type="button" class="fc-btn" id="fc-retry">جرّب الكاميرا مرة ثانية</button>
    </div>
    <input type="file" accept="image/*" capture="user" id="fc-file" hidden>
  </div>
  <style>
    .fc { position: fixed; inset: 0; z-index: 9500; background: #0d0a0c; display: flex; align-items: center; justify-content: center; }
    .fc[hidden] { display: none; }
    .fc-canvas, .fc-shot { width: 100%; height: 100%; object-fit: contain; display: block; }
    .fc-canvas[hidden], .fc-shot[hidden] { display: none; }
    .fc-x { position: absolute; top: calc(14px + env(safe-area-inset-top, 0px)); left: 14px; width: 42px; height: 42px; border-radius: 999px; border: 0; background: rgba(0,0,0,.45); color: #fff; display: flex; align-items: center; justify-content: center; }
    .fc svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
    .fc-bar { position: absolute; left: 0; right: 0; bottom: calc(26px + env(safe-area-inset-bottom, 0px)); display: flex; align-items: center; justify-content: center; gap: 34px; }
    .fc-bar[hidden] { display: none; }
    .fc-sm { width: 46px; height: 46px; border-radius: 999px; border: 0; background: rgba(255,255,255,.16); color: #fff; display: flex; align-items: center; justify-content: center; }
    .fc-ghost { background: transparent; }
    .fc-shutter { width: 74px; height: 74px; border-radius: 999px; background: #fff; border: 5px solid rgba(255,255,255,.4); background-clip: padding-box; box-shadow: 0 0 0 2px #fff; }
    .fc-shutter:active { transform: scale(.94); }
    .fc-after { gap: 12px; }
    .fc-btn { min-height: 46px; padding: 0 22px; border-radius: 999px; border: 1px solid rgba(255,255,255,.6); background: rgba(0,0,0,.35); color: #fff; font: 600 15px ${_cssFontStack(d.bodyFontFamily)}; }
    .fc-main { background: #fff; color: #222; border-color: #fff; }
    .fc-note { position: absolute; top: calc(24px + env(safe-area-inset-top, 0px)); right: 16px; color: rgba(255,255,255,.75); font: 500 12px ${_cssFontStack(d.bodyFontFamily)}; }
    .fc-deny { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 12px; padding: 32px 28px; text-align: center; color: #fff; background: rgba(13,10,12,.92); }
    .fc-deny[hidden] { display: none; }
    .fc-deny-ic { width: 64px; height: 64px; border-radius: 999px; background: rgba(255,255,255,.1); display: flex; align-items: center; justify-content: center; margin-bottom: 4px; }
    .fc-deny-ic svg { width: 30px; height: 30px; }
    .fc-deny-t { font: 700 18px ${_cssFontStack(d.bodyFontFamily)}; }
    .fc-deny-p { max-width: 300px; font: 400 14px/1.7 ${_cssFontStack(d.bodyFontFamily)}; color: rgba(255,255,255,.78); margin-bottom: 8px; }
    .fc-deny .fc-btn { width: 100%; max-width: 280px; }
    @media print { .fc { display: none !important; } }
  </style>
  <script>
    (function () {
      var C = $cfg;
      var COVER = $coverCfg;
$_cameraCoverJs
      var box = document.getElementById('fc'), cv = document.getElementById('fc-canvas'), ctx = cv.getContext('2d');
      var shot = document.getElementById('fc-shot'), file = document.getElementById('fc-file');
      var live = document.getElementById('fc-live'), after = document.getElementById('fc-after');
      var deny = document.getElementById('fc-deny');
      // متصفح داخل تطبيق (واتساب، إنستقرام، فيسبوك...) غالباً يمنع الكاميرا
      // المباشرة: نقول للضيف يفتح الدعوة بالمتصفح، أو يختار صورة.
      var ua = navigator.userAgent || '';
      var inApp = /WhatsApp|FBAN|FBAV|FB_IAB|Instagram|Snapchat|TikTok|musical_ly|Line\\/|; wv\\)/i.test(ua) && !window.AzPreview;
      var W = cv.width, H = cv.height, video = null, stream = null, facing = 'user', raf = 0, blob = null;
      // الإطار يتجهّز عند أول فتح للكاميرا.
      var layer = null, ready = null, prepared = false;
      function prepare() {
        if (ready) return ready;
        // ما ننتظر الشبكة للأبد: بعد 8 ثواني نكمل بدون زوايا الغلاف.
        var slow = new Promise(function (resolve) {
          setTimeout(function () {
            if (!prepared) azCameraCover({ src: '', lines: COVER.lines }, C).then(resolve);
          }, 8000);
        });
        ready = Promise.race([azCameraCover(COVER, C), slow]).then(function (l) {
          layer = l;
          prepared = true;
        });
        return ready;
      }
      function paint() {
        if (layer) ctx.drawImage(layer, 0, 0);
      }

      function cover(src, sw, sh, mirror) {
        var s = Math.max(W / sw, H / sh), dw = sw * s, dh = sh * s;
        ctx.save();
        if (mirror) { ctx.translate(W, 0); ctx.scale(-1, 1); }
        ctx.drawImage(src, (W - dw) / 2, (H - dh) / 2, dw, dh);
        ctx.restore();
      }
      function loop() {
        if (video && video.readyState >= 2) { cover(video, video.videoWidth, video.videoHeight, facing === 'user'); paint(); }
        raf = requestAnimationFrame(loop);
      }
      function stop() {
        cancelAnimationFrame(raf);
        if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
        stream = null;
      }
      function showLive() {
        shot.hidden = true; cv.hidden = false; live.hidden = false; after.hidden = true; deny.hidden = true;
      }
      // الكاميرا ما اشتغلت: رسالة واضحة بدل ما يفتح شيء لحاله. اختيار الصورة
      // يصير بلمسة الضيف نفسه (المتصفحات تمنع فتحه تلقائياً).
      function showDeny(err) {
        stop();
        live.hidden = true; after.hidden = true; deny.hidden = false;
        var t = document.getElementById('fc-deny-t'), p = document.getElementById('fc-deny-p');
        var name = err && err.name;
        if (window.AzPreview) {
          t.textContent = 'الكاميرا مو مسموحة للتطبيق';
          p.textContent = 'اسمح لعزّامة بالكاميرا من إعدادات الجوال، أو اختر صورة من الاستوديو ونحط عليها إطار الدعوة.';
        } else if (inApp) {
          t.textContent = 'افتح الدعوة بالمتصفح';
          p.textContent = 'المتصفح اللي داخل التطبيق ما يسمح بالكاميرا. من قائمة النقاط فوق اختر «فتح في المتصفح»، أو صوّر واختر صورة الحين.';
        } else if (name === 'NotAllowedError' || name === 'SecurityError') {
          t.textContent = 'ما سمحت للكاميرا';
          p.textContent = 'تقدر تسمح لها من علامة القفل جنب رابط الصفحة، أو تصوّر وتختار صورة ونحط عليها إطار الدعوة.';
        } else {
          t.textContent = 'الكاميرا ما اشتغلت';
          p.textContent = 'صوّر واختر صورة من جوالك ونحط عليها إطار الدعوة.';
        }
      }
      function start() {
        showLive();
        prepare();
        ctx.fillStyle = '#111'; ctx.fillRect(0, 0, W, H); paint();
        if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { showDeny(null); return; }
        navigator.mediaDevices.getUserMedia({ video: { facingMode: facing, width: { ideal: 1440 }, height: { ideal: 1920 } }, audio: false })
          .then(function (s) {
            stream = s;
            video = document.createElement('video');
            video.setAttribute('playsinline', ''); video.muted = true; video.srcObject = s;
            video.play().catch(function () {});
            cancelAnimationFrame(raf); loop();
          })
          .catch(showDeny);
      }
      function done() {
        cv.toBlob(function (b) {
          blob = b;
          if (!b) return;
          if (shot.src) URL.revokeObjectURL(shot.src);
          shot.src = URL.createObjectURL(b);
          shot.hidden = false; cv.hidden = true; live.hidden = true; after.hidden = false; deny.hidden = true;
        }, 'image/jpeg', 0.92);
      }
      window.__openCamera = function () {
        box.hidden = false;
        document.documentElement.style.overflow = 'hidden';
        (document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()).then(start);
      };
      document.getElementById('fc-x').onclick = function () {
        stop(); box.hidden = true; document.documentElement.style.overflow = '';
      };
      document.getElementById('fc-flip').onclick = function () { stop(); facing = facing === 'user' ? 'environment' : 'user'; start(); };
      document.getElementById('fc-snap').onclick = function () {
        // لو ضغط قبل ما يجهز الإطار، ننتظره عشان ما تطلع الصورة بدونه.
        if (!prepared) { ready.then(document.getElementById('fc-snap').onclick); return; }
        if (!stream || !video || video.readyState < 2) return;
        cancelAnimationFrame(raf);
        cover(video, video.videoWidth, video.videoHeight, facing === 'user'); paint();
        stop(); done();
      };
      document.getElementById('fc-again').onclick = start;
      document.getElementById('fc-retry').onclick = start;
      document.getElementById('fc-pick').onclick = function () { file.click(); };
      // لو الكاميرا المباشرة ما اشتغلت (متصفح داخل تطبيق مثلاً)، نصوّر بكاميرا الجوال ونحط الإطار.
      file.onchange = function () {
        var f = file.files && file.files[0];
        if (!f) return;
        var img = new Image();
        img.onload = function () {
          prepare().then(function () {
            cover(img, img.naturalWidth, img.naturalHeight, false); paint(); URL.revokeObjectURL(img.src); done();
          });
        };
        img.src = URL.createObjectURL(f);
        file.value = '';
      };
      document.getElementById('fc-save').onclick = function () {
        if (!blob) return;
        var name = 'azzamah-photo.jpg';
        // داخل تطبيق عزّامة: التنزيل ما يشتغل بالـ WebView، فنعطي الصورة
        // للتطبيق يفتح لها نافذة المشاركة (حفظ بالاستوديو أو إرسال).
        if (window.AzPreview && window.AzPreview.postMessage) {
          var rd = new FileReader();
          rd.onload = function () { window.AzPreview.postMessage('photo:' + rd.result); };
          rd.readAsDataURL(blob);
          return;
        }
        try {
          var f = new File([blob], name, { type: 'image/jpeg' });
          if (navigator.canShare && navigator.canShare({ files: [f] })) { navigator.share({ files: [f] }).catch(function () {}); return; }
        } catch (e) {}
        var a = document.createElement('a');
        a.href = shot.src; a.download = name; document.body.appendChild(a); a.click(); a.remove();
      };
    })();
  </script>''';
}

/// -------- يبني كل الأقسام المفعّلة بترتيب المستخدم الفعلي (نفس
/// draft.enabledSectionsInOrder المستخدم بفلاتر بالضبط) - بدل ترتيب
/// ثابت بالكود. كل قسم يُلف بصورة خلفيته الخاصة (sectionBackgroundImage)
/// لو موجودة. --------
///
/// [tail] نهاية الصفحة (شارة "صنع بواسطة عزّامة" + مسافة الأزرار الثابتة).
/// لو آخر قسم له صورة خلفية خاصة، النهاية تنحط داخله عشان صورته تكمل لآخر
/// الصفحة بدل ما يطلع تحتها شريط فاضي بلون الخلفية.
String _buildSections(InvitationDraft draft, PlanLimits limits, _Sty st, {String tail = ''}) {
  final rendered = [
    for (final config in draft.enabledSectionsInOrder) _renderSection(config.type, draft, limits, st),
  ].where((s) => s.isNotEmpty).toList();
  if (rendered.isNotEmpty && rendered.last.startsWith(_sectionBgOpen) && rendered.last.endsWith('</div>')) {
    final last = rendered.removeLast();
    rendered.add('${last.substring(0, last.length - 6)}$tail</div>');
  } else {
    rendered.add(tail);
  }
  return rendered.join();
}

const _sectionBgOpen = '<div class="section-bg-wrapper">';

/// نهاية الصفحة: الشارة ثم مسافة بقدر الأزرار الثابتة (تحدّدها has-fab-*).
String _pageEnd(PlanLimits limits) => '<div class="page-end">${_buildFooter(limits)}</div>';

String _renderSection(SectionType type, InvitationDraft draft, PlanLimits limits, _Sty st) {
  String inner;
  String? sectionId;
  var shellClass = 'section-shell';
  switch (type) {
    case SectionType.sectionA:
      inner = _sectionAInner(draft);
      break;
    case SectionType.sectionB:
      inner = _sectionBInner(draft);
      break;
    case SectionType.sectionC:
      inner = _sectionCInner(draft, st);
      break;
    case SectionType.sectionD:
      inner = _sectionDInner(draft, st, limits);
      break;
    case SectionType.sectionE:
      inner = _sectionEInner(draft, limits);
      break;
    case SectionType.sectionF:
      inner = _sectionFInner(draft, limits, st);
      break;
    case SectionType.rsvp:
      final rsvpEnabled = draft.sections.where((s) => s.type == SectionType.rsvp);
      if (rsvpEnabled.isNotEmpty && !rsvpEnabled.first.enabled) return '';
      inner = _rsvpInner(draft, st);
      sectionId = 'rsvp';
      shellClass += ' rsvp-s-${st.rsvp}';
      break;
    default:
      inner = '';
  }
  if (inner.isEmpty) return '';

  if (type == SectionType.sectionA && st.welcome == 'framed') {
    shellClass += ' sty-framed';
    inner = '<div class="orn">✦</div>$inner<div class="orn">✦</div>';
  }

  final idAttr = sectionId != null ? ' id="$sectionId"' : '';
  final shell = '<div class="$shellClass"$idAttr>$inner</div>';

  final bgPath = draft.sectionBackgroundImage[type.name];
  // صورة خلفية القسم ميزة مدفوعة (allowPdf) - نفس مبدأ hasGeneralBg أعلاه.
  if (bgPath == null || bgPath.isEmpty || !limits.allowPdf) return shell;
  if (draft.sectionBackgroundRepeats(type.name)) {
    return '$_sectionBgOpen'
        '<div class="section-bg-img sbg-rep" data-src="${_esc(bgPath)}" style="background-image: url(&quot;${_esc(bgPath)}&quot;)"></div>'
        '$shell'
        '</div>';
  }
  return '$_sectionBgOpen'
      '<div class="section-bg-img"><img src="${_esc(bgPath)}" loading="lazy" decoding="async" alt=""></div>'
      '$shell'
      '</div>';
}

/// سكربت خلفيات الأقسام المتكررة (sbg-rep):
/// 1. شريط بدون فواصل: كثير من صور الأعمدة فيها زخرفة بأعلاها أو أسفلها
///    (مثلاً لفّات صغيرة فوق الأعمدة) لو تكررت كما هي تطلع كل شوي. السكربت
///    يقرأ الصورة بلوحة رسم صغيرة ويدوّر على أطول شريط من وسطها يكون أول
///    سطر فيه يشبه السطر اللي بعد آخره، ويقصه ويستخدمه بدل الصورة كاملة،
///    فالتكرار يطلع متصل بدون أي فاصل أو زخرفة مكررة. يشتغل مع أي صورة
///    (أعمدة، إطارات، نقوش): لو ما لقى وصلة نظيفة أحسن بوضوح من الصورة
///    كاملة، أو ما قدر يقرأ الصورة (سيرفر بدون CORS مثلاً)، تتكرر الصورة
///    كاملة بدون أي قص.
/// 2. شبكة وحدة للصفحة كلها: بداية التكرار بكل قسم = سالب مكانه من أعلى
///    الصفحة، فالنقش يكمل من قسم للي بعده مهما كان طول كل قسم. يعيد الحساب
///    لما يتغير طول أي قسم (عناصر البرنامج، خطوط/صور تحمّل، تدوير الشاشة).
String _sectionBgRepeatScript(InvitationDraft draft) {
  final any = draft.sectionBackgroundImage.entries
      .any((e) => e.value.isNotEmpty && draft.sectionBackgroundRepeats(e.key));
  if (!any) return '';
  return '''
  <script>
    (function () {
      // يدوّر على شريط [y0, y1) من الصورة (مصغّرة w×h) أول سطرين فيه يطابقون
      // السطرين اللي بعد آخره، فيتكرر بدون فاصل. ما يقص إلا لو الوصلة نظيفة
      // فعلاً وأحسن بوضوح من تكرار الصورة كاملة، وإلا يرجّع null (تتكرر
      // الصورة كاملة): صورة بدون زخارف بالأطراف، أو تدرّج، أو صورة عادية.
      function band(px, w, h) {
        function d(a, b) {
          var s = 0, ia = a * w * 4, ib = b * w * 4;
          for (var x = 0; x < w * 4; x++) { if ((x & 3) !== 3) s += Math.abs(px[ia + x] - px[ib + x]); }
          return s / (w * 3);
        }
        if (h < 16) return null;
        var best = null, bestCost = Infinity, bestSeam = Infinity, lo = Math.floor(h * 0.3), hi = Math.ceil(h * 0.7);
        for (var y0 = 0; y0 <= lo; y0++) {
          for (var y1 = hi; y1 < h; y1++) {
            var seam = (d(y0, y1) + (y1 + 1 < h ? d(y0 + 1, y1 + 1) : d(y0 + 1, y1))) / 2;
            var c = seam + 3 * (y0 + (h - y1)) / h;
            if (c < bestCost) { bestCost = c; bestSeam = seam; best = [y0, y1]; }
          }
        }
        var whole = (d(h - 1, 0) + d(h - 2, 1)) / 2;
        if (!best || bestSeam > 4 || bestSeam >= whole * 0.6) return null;
        return best;
      }
      window.azSbgBand = band;
      var els = [].slice.call(document.querySelectorAll('.sbg-rep'));
      if (!els.length) return;
      function top(el) { var y = 0; while (el) { y += el.offsetTop; el = el.offsetParent; } return y; }
      function place() {
        els.forEach(function (el) { el.style.backgroundPosition = 'center ' + (-top(el)) + 'px'; });
      }
      function seamless(src, done) {
        if (!window.HTMLCanvasElement) return;
        var img = new Image();
        img.crossOrigin = 'anonymous';
        img.onload = function () {
          try {
            var nw = img.naturalWidth, nh = img.naturalHeight;
            if (!nw || !nh) return;
            var w = 128, h = Math.max(16, Math.min(512, Math.round(w * nh / nw)));
            var c = document.createElement('canvas'); c.width = w; c.height = h;
            var g = c.getContext('2d'); g.drawImage(img, 0, 0, w, h);
            var px = g.getImageData(0, 0, w, h).data, alpha = false;
            for (var i = 3; i < px.length; i += 4) { if (px[i] < 250) { alpha = true; break; } }
            var b = band(px, w, h);
            if (!b) return;
            var sy = Math.round(b[0] * nh / h), ey = Math.round(b[1] * nh / h);
            var ow = Math.min(nw, 1200), sc = ow / nw;
            var o = document.createElement('canvas');
            o.width = ow; o.height = Math.max(1, Math.round((ey - sy) * sc));
            o.getContext('2d').drawImage(img, 0, sy, nw, ey - sy, 0, 0, o.width, o.height);
            done(alpha ? o.toDataURL('image/png') : o.toDataURL('image/jpeg', 0.92));
          } catch (e) {}
        };
        img.src = src;
      }
      var bySrc = {};
      els.forEach(function (el) {
        var s = el.getAttribute('data-src');
        if (s) (bySrc[s] = bySrc[s] || []).push(el);
      });
      Object.keys(bySrc).forEach(function (s) {
        seamless(s, function (url) {
          bySrc[s].forEach(function (el) { el.style.backgroundImage = 'url("' + url + '")'; });
          place();
        });
      });
      place();
      window.addEventListener('load', place);
      window.addEventListener('resize', place);
      if (window.ResizeObserver) {
        var ro = new ResizeObserver(place);
        els.forEach(function (el) { ro.observe(el); });
      }
    })();
  </script>''';
}

/// -------- قسم A: نفس الأجزاء الخمسة بـ _SectionAContent بالضبط، كل
/// جزء فاضي يُحذف تماماً بدل ما يسيب فراغ مكانه. --------
String _sectionAInner(InvitationDraft draft) {
  final blocks = <String>[];

  final hasTitleDesign =
      (draft.titleDesignFontFamily ?? '').isNotEmpty && (draft.titleDesignChar ?? '').isNotEmpty;
  if (hasTitleDesign) {
    // إصلاح: كان حجم الخط ثابت 60px بالـ CSS متجاهلاً titleDesignFontSize
    // الفعلي من draft - الآن يُحقن Inline زي titleDesignFontFamily.
    blocks.add('<div class="title-decorative" style="font-family: \'${_esc(draft.titleDesignFontFamily!)}\'; '
        'font-size: ${draft.titleDesignFontSize}px;">${_esc(draft.titleDesignChar!)}</div>');
  } else if (draft.titleText.trim().isNotEmpty) {
    blocks.add('<div class="title-plain">${_esc(draft.titleText)}</div>');
  }

  if (draft.welcomeNoteText.trim().isNotEmpty) {
    blocks.add('<div class="welcome-note" style="text-align: ${_cssTextAlign(draft.welcomeNoteAlign)};">'
        '${_esc(draft.welcomeNoteText)}</div>');
  }

  if (draft.hostIntroText.trim().isNotEmpty) {
    blocks.add('<div class="host-intro">${_esc(draft.hostIntroText)}</div>');
  }

  final hasFamily1 = draft.hostFamilyLine1.trim().isNotEmpty;
  final hasFamily2 = draft.hostFamilyLine2.trim().isNotEmpty;
  if (hasFamily1 || hasFamily2) {
    final parts = <String>[];
    if (hasFamily1) parts.add('<div>${_esc(draft.hostFamilyLine1)}</div>');
    if (hasFamily1 && hasFamily2) parts.add('<div class="amp">&amp;</div>');
    if (hasFamily2) parts.add('<div class="line2">${_esc(draft.hostFamilyLine2)}</div>');
    blocks.add('<div class="family-names">${parts.join()}</div>');
  }

  if (draft.attendanceNoteText.trim().isNotEmpty) {
    blocks.add('<div class="attendance-note">${_esc(draft.attendanceNoteText)}</div>');
  }

  return blocks.join();
}

/// -------- قسم B: اسم/أسماء صاحب المناسبة (مطابق لـ _SectionBContent) --------
String _sectionBInner(InvitationDraft draft) {
  if (draft.closingNamesText.trim().isEmpty) return '';
  final blocks = <String>['<div class="closing-names">${_esc(draft.closingNamesText)}</div>'];
  if (draft.extraNoteText.trim().isNotEmpty) {
    blocks.add('<div class="extra-note">${_esc(draft.extraNoteText)}</div>');
  }
  return blocks.join();
}

/// -------- قسم C: الموعد والقاعة (مطابق لـ _SectionCContent) --------
String _sectionCInner(InvitationDraft draft, _Sty st) {
  final hasNote = (draft.venueSectionNoteText ?? '').trim().isNotEmpty;
  final hasVenue = (draft.locationText ?? '').trim().isNotEmpty;
  final hasDate = draft.eventDate != null;
  if (!hasNote && !hasVenue && !hasDate) return '';

  // التذكرة والمربعات مبنية على التاريخ؛ بدونه يرجع للشكل الأساسي.
  if (hasDate && st.venue == 'ticket') return _venueTicket(draft, st);
  if (hasDate && st.venue == 'tiles') return _venueTiles(draft, st);

  final blocks = <String>[];

  if (hasNote) {
    blocks.add('<div class="venue-note">${_esc(draft.venueSectionNoteText!)}</div>');
  }

  if (hasVenue) {
    blocks.add(_buildEventInfoCard(icon: _ico(st, _iconLocation, '📍'), label: 'القاعة', value: draft.locationText!));
    final mapUrl = _mapLink(draft.locationMapUrl);
    if (mapUrl.isNotEmpty) {
      blocks.add('<a class="map-button" href="${_esc(mapUrl)}" target="_blank" rel="noopener">'
          '${_ico(st, _iconMap, '🗺️')} فتح الموقع على الخريطة</a>');
    }
  }

  if (hasDate) {
    blocks.add(_calendarPage(draft.eventDate!));
    blocks.add(_addToCalendarButton(draft, label: 'احفظ الموعد'));
    blocks.add('<div class="cal-hint">يضيف الموعد لتقويم جوالك مع تذكير قبلها بيوم</div>');
  }

  return blocks.join();
}

/// التاريخ كورقة رزنامة: رأس بلون الدعوة فيه الشهر والسنة، ورقم اليوم كبير،
/// واسم اليوم والوقت، والورقة مقصوصة من تحت. تنزل الورقة بلطف لما يظهر القسم.
String _calendarPage(DateTime date) {
  final month = DateFormat('MMMM yyyy', 'ar').format(date);
  final day = DateFormat('d', 'ar').format(date);
  final weekday = DateFormat('EEEE', 'ar').format(date);
  final time = DateFormat('h:mm a', 'ar').format(date);
  return '<div class="cal-page" role="img" aria-label="${_esc('$weekday $day $month، $time')}">'
      '<span class="cal-ring cal-ring-a"></span><span class="cal-ring cal-ring-b"></span>'
      '<div class="cal-top">${_esc(month)}</div>'
      '<div class="cal-body"><div class="cal-day">${_esc(day)}</div><div class="cal-wd">${_esc(weekday)}</div>'
      '<div class="cal-tm">$_iconClock<span>${_esc(time)}</span></div></div>'
      '<div class="cal-under"></div></div>';
}

/// زر "أضف للتقويم": يضيف الموعد لتقويم الجوال نفسه، بدون صفحة تقويم Google
/// على الويب.
/// - أندرويد: يفتح شاشة "حدث جديد" بتطبيق التقويم اللي بالجوال (Samsung أو
///   Google Calendar) والعنوان والوقت والمكان معبّأين. لو المتصفح ما فتحه
///   (مثل متصفح داخل تطبيق)، ينزّل ملف تقويم (.ics) يفتح بتطبيق التقويم.
/// - آيفون وباقي الأجهزة: ملف تقويم (.ics) يفتح تطبيق التقويم مباشرة.
/// الملف فيه تذكير قبل يوم، ورابط الدعوة والخريطة بالوصف. الوقت "محلي"
/// (بدون منطقة زمنية) فيظهر بنفس الساعة المكتوبة بالدعوة. المدة 3 ساعات.
String _addToCalendarButton(InvitationDraft draft, {String label = 'أضف للتقويم'}) {
  final start = draft.eventDate!;
  final end = start.add(const Duration(hours: 3));
  // تنسيق يدوي بأرقام إنجليزية (DateFormat ممكن يطلع أرقام عربية حسب اللغة)
  String two(int n) => n.toString().padLeft(2, '0');
  String stamp(DateTime d) => '${d.year.toString().padLeft(4, '0')}${two(d.month)}${two(d.day)}T${two(d.hour)}${two(d.minute)}${two(d.second)}';
  final title = draft.titleText.trim().isEmpty ? 'دعوة' : draft.titleText.trim();
  final location = (draft.locationText ?? '').trim();
  final mapUrl = _mapLink(draft.locationMapUrl);
  final slug = (draft.slug ?? '').trim();
  final pageUrl = slug.isEmpty ? '' : PublicEndpoints.guestUrlForSlug(slug);
  final details = [if (pageUrl.isNotEmpty) pageUrl, if (mapUrl.isNotEmpty) mapUrl].join('\n');

  String ics(String v) =>
      v.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');
  String js(String v) => _jsEsc(v).replaceAll('\r', '\\r').replaceAll('<', '\\x3C');

  final icsText = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Azzamah//Invitation//AR',
    'METHOD:PUBLISH',
    'BEGIN:VEVENT',
    'UID:${slug.isEmpty ? stamp(start) : slug}@azzamah.com',
    'DTSTAMP:${stamp(DateTime.now().toUtc())}Z',
    'DTSTART:${stamp(start)}',
    'DTEND:${stamp(end)}',
    'SUMMARY:${ics(title)}',
    if (location.isNotEmpty) 'LOCATION:${ics(location)}',
    if (details.isNotEmpty) 'DESCRIPTION:${ics(details)}',
    if (pageUrl.isNotEmpty) 'URL:$pageUrl',
    'BEGIN:VALARM',
    'TRIGGER:-P1D',
    'ACTION:DISPLAY',
    'DESCRIPTION:${ics(title)}',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\r\n');

  // رابط الزر نفسه ملف التقويم، فيشتغل حتى لو السكربت ما اشتغل.
  final dataUrl = 'data:text/calendar;charset=utf-8,${Uri.encodeComponent(icsText)}';
  // تاريخ البداية للأندرويد بأرقام، ويتحوّل لوقت الجوال بالسكربت.
  final startParts = '${start.year},${start.month - 1},${start.day},${start.hour},${start.minute}';
  final endParts = '${end.year},${end.month - 1},${end.day},${end.hour},${end.minute}';

  return '<a class="map-button add-to-calendar" href="${_esc(dataUrl)}" download="azzamah-invitation.ics" '
      'onclick="return window.__azzAddToCalendar(event);">$_iconCalendar ${_esc(label)}</a>'
      '<script>'
      '(function () {'
      "  var ICS = '${js(icsText)}';"
      "  var TITLE = '${js(title)}', LOC = '${js(location)}', DESC = '${js(details)}';"
      '  function downloadIcs() {'
      "    var blob = new Blob([ICS], { type: 'text/calendar;charset=utf-8' });"
      '    var a = document.createElement("a");'
      '    a.href = URL.createObjectURL(blob);'
      '    a.download = "azzamah-invitation.ics";'
      '    document.body.appendChild(a); a.click(); a.remove();'
      '    setTimeout(function () { URL.revokeObjectURL(a.href); }, 60000);'
      '  }'
      '  function enc(v) { return encodeURIComponent(v).replace(/;/g, "%3B"); }'
      '  window.__azzAddToCalendar = function (e) {'
      '    if (e) e.preventDefault();'
      '    var ua = navigator.userAgent || "";'
      '    if (/Android/i.test(ua)) {'
      '      var s = new Date($startParts).getTime(), en = new Date($endParts).getTime();'
      '      var intent = "intent:#Intent;action=android.intent.action.INSERT;type=vnd.android.cursor.dir/event;"'
      '        + "S.title=" + enc(TITLE) + ";"'
      '        + (LOC ? "S.eventLocation=" + enc(LOC) + ";" : "")'
      '        + (DESC ? "S.description=" + enc(DESC) + ";" : "")'
      '        + "l.beginTime=" + s + ";l.endTime=" + en + ";end";'
      '      var left = false;'
      // انفتح التقويم أو قائمة اختيار التطبيق = الصفحة راحت للخلف أو فقدت التركيز
      '      var onHide = function () { left = true; };'
      '      document.addEventListener("visibilitychange", onHide);'
      '      window.addEventListener("blur", onHide);'
      '      try { window.location.href = intent; } catch (err) {}'
      '      setTimeout(function () {'
      '        document.removeEventListener("visibilitychange", onHide);'
      '        window.removeEventListener("blur", onHide);'
      '        if (!left && !document.hidden) downloadIcs();'
      '      }, 1600);'
      '      return false;'
      '    }'
      '    downloadIcs();'
      '    return false;'
      '  };'
      '})();'
      '</script>';
}

/// وسوم معاينة الرابط (واتساب وغيره): اسم الدعوة، والتاريخ والمكان،
/// وصورة الغلاف لو كانت صورة مرفوعة برابط كامل.
String _socialPreviewTags(InvitationDraft draft, String title) {
  final parts = <String>[];
  if (draft.eventDate != null) {
    parts.add(DateFormat('EEEE d MMMM yyyy', 'ar').format(draft.eventDate!));
  }
  final location = (draft.locationText ?? '').trim();
  if (location.isNotEmpty) parts.add(location);
  final description = parts.isEmpty ? 'دعوة من عزّامة' : parts.join(' · ');
  final cover = (draft.coverImagePath ?? '').trim();
  final hasImage = cover.startsWith('https://');
  final slug = (draft.slug ?? '').trim();

  return [
    '<meta property="og:type" content="website">',
    '<meta property="og:site_name" content="عزّامة">',
    '<meta property="og:title" content="${_esc(title)}">',
    '<meta property="og:description" content="${_esc(description)}">',
    '<meta name="description" content="${_esc(description)}">',
    if (slug.isNotEmpty) '<meta property="og:url" content="${_esc(PublicEndpoints.guestUrlForSlug(slug))}">',
    if (hasImage) '<meta property="og:image" content="${_esc(cover)}">',
    '<meta name="twitter:card" content="${hasImage ? 'summary_large_image' : 'summary'}">',
  ].join('\n  ');
}

/// -------- قسم D: برنامج الحفل (خط زمني) + قواعد وتعليمات الحفل
/// (مطابق لـ _SectionDContent، بدون حركة الدخول التدريجية / الخط
/// "الحي" المتحرك - مؤجّلة، راجع التعليق بالدالة الرئيسية). --------
String _sectionDInner(InvitationDraft draft, _Sty st, [PlanLimits? limits]) {
  var items = draft.programItems.where((e) => e.time.trim().isNotEmpty || e.label.trim().isNotEmpty).toList();
  var rules = draft.rulesList.where((r) => r.trim().isNotEmpty).toList();
  // حد الباقة (البسيطة: 4 فقرات و5 تعليمات). الباقي يبقى محفوظ بالتصميم
  // ويرجع يطلع لو انرفعت الباقة، بدل ما ينحذف.
  final maxItems = limits?.maxProgramItems;
  if (maxItems != null && items.length > maxItems) items = items.take(maxItems).toList();
  final maxRules = limits?.maxRulesLines;
  if (maxRules != null && rules.length > maxRules) rules = rules.take(maxRules).toList();
  if (items.isEmpty && rules.isEmpty) return '';

  final headerLabel = items.isNotEmpty ? 'برنامج الحفل' : 'قواعد وتعليمات الحفل';
  final blocks = <String>['<div class="section-header-label">${_esc(headerLabel)}</div>'];

  if (items.isNotEmpty) {
    switch (st.program) {
      case 'rail':
        blocks.add(_programRail(items, st));
        break;
      case 'cards':
        blocks.add(_programCards(items, st));
        break;
      case 'agenda':
        blocks.add(_programAgenda(items, st));
        break;
      case 'rose':
      case 'diamond':
      case 'arch':
      case 'star':
      case 'wave':
        blocks.add(_programPath(items, st, st.program));
        break;
      default:
        blocks.add(_buildProgramTimeline(items, st));
    }
  }
  if (rules.isNotEmpty) blocks.add(st.rules == 'grid' ? _rulesGrid(rules, st) : _buildRulesList(rules, st));

  return blocks.join();
}

String _buildProgramTimeline(List<ProgramItem> items, _Sty st) {
  final rows = <String>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final alignRight = i.isEven;
    final isLast = i == items.length - 1;
    final dir = alignRight ? '1' : '-1';

    final icon = _iconForProgramLabel(item.label);
    final dotContent = icon ?? '<span class="dot-plain"></span>';

    final cardParts = <String>[];
    if (item.time.trim().isNotEmpty) {
      cardParts.add('<span class="time-badge">${_esc(item.time)}</span>');
    }
    if (item.label.trim().isNotEmpty) {
      cardParts.add('<div class="timeline-label">${_esc(item.label)}</div>');
    }
    final cardClass = alignRight ? 'align-end' : 'align-start';
    final card = cardParts.isEmpty
        ? ''
        : '<div class="timeline-card $cardClass" style="--tl-dir: $dir;">${cardParts.join()}</div>';

    rows.add('''
    <div class="timeline-row">
      <div class="timeline-side side-a">${!alignRight ? card : ''}</div>
      <div class="timeline-center">
        <div class="timeline-dot">$dotContent</div>
        ${!isLast ? '<div class="timeline-line-wrap"><div class="timeline-line-bg"></div><div class="timeline-line-fill"></div></div>' : ''}
      </div>
      <div class="timeline-side side-b">${alignRight ? card : ''}</div>
    </div>''');
  }
  return '<div class="timeline" data-animate="timeline">${rows.join()}</div>';
}

String _buildRulesList(List<String> rules, _Sty st) {
  // نفس أيقونات شكل "شبكة": أيقونة من كلمات القاعدة، وقاعدة المنع بخط مائل.
  final items = rules.map((r) {
    final ic = _ruleIcon(r);
    return '''
    <div class="rule-item">
      <div class="rule-icon">${ic.no ? _noIcon(ic.svg) : ic.svg}</div>
      <div class="rule-text">${_esc(r)}</div>
    </div>''';
  }).join();
  return '<div class="rules-list">$items</div>';
}

/// -------- قسم E: نص تسمية اختياري + عرض شرائح صور متلاشية تلقائياً
/// (مطابق لـ _SectionEContent - كان مفقوداً تماماً). يرجع فاضياً كاملاً
/// لو الباقة الحالية ما تسمح بعرض الشرائح (allowSlideshow) - حتى لو
/// المستخدم أضاف صور وقت باقة أعلى ثم انخفضت باقته (بند 9). --------
String _sectionEInner(InvitationDraft draft, PlanLimits limits) {
  if (!limits.allowSlideshow) return '';
  final images = draft.slideshowImagePaths;
  if (images.isEmpty) return '';

  final blocks = <String>[];
  if (draft.slideshowCaptionText.trim().isNotEmpty) {
    blocks.add('<div class="slideshow-caption">${_esc(draft.slideshowCaptionText)}</div>');
  }

  final slides = <String>[];
  for (var i = 0; i < images.length; i++) {
    slides.add('<img class="slideshow-img${i == 0 ? ' active' : ''}" src="${_esc(images[i])}" '
        'alt="" loading="${i == 0 ? 'eager' : 'lazy'}" decoding="async">');
  }
  var slideshow = '<div class="slideshow" data-count="${images.length}">'
      '<div class="slideshow-frame">${slides.join()}</div>';
  if (images.length > 1) {
    final dots = List.generate(
        images.length, (i) => '<span class="slideshow-dot${i == 0 ? ' active' : ''}"></span>').join();
    slideshow += '<div class="slideshow-dots">$dots</div>';
  }
  slideshow += '</div>';
  blocks.add(slideshow);

  return blocks.join();
}

/// -------- قسم F: معرض صور (سقفه حسب `limits.maxGalleryImages` - null
/// يعني غير محدود، بدل ٤ ثابتة بغض النظر عن الباقة) + العداد التنازلي
/// (حي لو `allowLiveCountdown`، وإلا نص تاريخ/وقت ثابت - بند 7). مطابق
/// لـ _SectionFContent. --------
String _sectionFInner(InvitationDraft draft, PlanLimits limits, _Sty st) {
  final cap = limits.maxGalleryImages;
  final images = (cap == null ? draft.galleryImagePaths : draft.galleryImagePaths.take(cap)).toList();
  final hasCountdown = draft.eventDate != null;
  if (images.isEmpty && !hasCountdown) return '';

  final blocks = <String>[];
  if (images.isNotEmpty) {
    final imgs = images.map((p) => '<img src="${_esc(p)}" alt="${_esc(draft.titleText)}" loading="lazy" decoding="async">').join();
    switch (draft.effectiveGalleryLayout) {
      case GalleryLayout.grid:
        blocks.add('<div class="gallery-grid">$imgs</div>');
        break;
      case GalleryLayout.sideBySide:
        blocks.add('<div class="gallery-wrap"><div class="gallery-row">$imgs</div></div>');
        break;
      case GalleryLayout.stacked:
        var slider = '<div class="gallery-wrap"><div class="gallery-slider">$imgs</div>';
        if (images.length > 1) {
          final dots = List.generate(
              images.length, (i) => '<span class="gallery-dot${i == 0 ? ' active' : ''}"></span>').join();
          slider += '<div class="gallery-dots">$dots</div>'
              '<script>(function(){var w=document.currentScript.parentNode;'
              'var s=w.querySelector(".gallery-slider");var d=w.querySelectorAll(".gallery-dot");'
              'if(!s||!d.length)return;s.addEventListener("scroll",function(){'
              'var i=Math.round(Math.abs(s.scrollLeft)/((s.clientWidth+8)||1));'
              'for(var k=0;k<d.length;k++)d[k].classList.toggle("active",k===i);},{passive:true});})();</script>';
        }
        slider += '</div>';
        blocks.add(slider);
        break;
    }
  }
  if (hasCountdown) {
    if (!limits.allowLiveCountdown) {
      blocks.add(_buildStaticEventDate(draft));
    } else if (st.countdown == 'rings') {
      blocks.add(_countdownRings());
    } else if (st.countdown == 'digits') {
      blocks.add(_countdownDigits(draft));
    } else {
      blocks.add(_buildCountdown());
    }
  }
  return blocks.join();
}

/// -------- قسم تأكيد الحضور (RSVP): مطابق لـ _RsvpSection بفلاتر بنفس
/// الحقول (guest_name/guest_phone/attending/guest_count) ونفس النصوص
/// الحرفية (سأحضر/أعتذر، رسالة النجاح، بطاقة "تم الحفظ" بالاسم/الهاتف/
/// عدد الحضور + زر "تعديل البيانات") + الحركة السينمائية الكاملة: عنوان
/// متلألئ + كشف تدريجي للحقول واحداً تلو الآخر + كونفيتي عند النجاح +
/// نبض تنفّس لزر الإرسال + ارتداد أيقونة النجاح. --------
String _rsvpInner(InvitationDraft draft, _Sty st) {
  final blocks = <String>['<div class="section-header-label" id="rsvp-title">تأكيد الحضور</div>'];
  if (st.rsvp == 'question') blocks.add('<div class="rsvp-q">بتشرّفنا بحضورك؟</div>');
  final choice = _rsvpChoiceContent(st);

  if ((draft.rsvpNote ?? '').trim().isNotEmpty) {
    blocks.add('<div class="rsvp-note">${_esc(draft.rsvpNote!)}</div>');
  }

  final guestRow = draft.rsvpAllowGuestCount
      ? '''
    <div class="rsvp-reveal" id="rsvp-guest-row">
      <div class="rsvp-guest-stepper">
        <div class="stepper-label">عدد الحضور المتوقع</div>
        <div class="stepper-row">
          <button type="button" onclick="__rsvpGuest(-1)">−</button>
          <span class="rsvp-guest-count" id="rsvp-guest-count">1</span>
          <button type="button" onclick="__rsvpGuest(1)">+</button>
        </div>
      </div>
    </div>'''
      : '';

  // دفتر التهاني: خانة اختيارية تظهر مع رقم الجوال.
  final wishRow = draft.rsvpAllowWish
      ? '<div class="rsvp-reveal" id="rsvp-wish-wrap"><textarea id="rsvp-wish" class="rsvp-field" rows="3" maxlength="300" placeholder="اكتب تهنئة (اختياري)"></textarea></div>'
      : '';

  blocks.add('''
  <div class="rsvp-choices" id="rsvp-choices">
    <button type="button" class="rsvp-choice" data-value="yes" onclick="__rsvpChoose(true)">${choice.yes}</button>
    <button type="button" class="rsvp-choice" data-value="no" onclick="__rsvpChoose(false)">${choice.no}</button>
  </div>
  <form id="rsvp-form" class="rsvp-form" onsubmit="return __rsvpSubmit(event)">
    <div class="rsvp-reveal" id="rsvp-name-wrap"><input type="text" id="rsvp-name" class="rsvp-field" placeholder="الاسم" autocomplete="name"></div>
    <div class="rsvp-reveal" id="rsvp-phone-wrap"><input type="tel" id="rsvp-phone" class="rsvp-field" placeholder="رقم الجوال" autocomplete="tel"></div>
    $wishRow
    $guestRow
    <div class="rsvp-reveal" id="rsvp-submit-wrap"><button type="submit" class="rsvp-submit" id="rsvp-submit-btn">تأكيد الحضور</button></div>
    <div class="rsvp-error" id="rsvp-error"></div>
  </form>
  <div class="rsvp-success" id="rsvp-success">
    $_iconCheckCircle
    <div id="rsvp-success-text">تم تأكيد حضوركم، شكراً لكم</div>
    <div class="rsvp-confetti" id="rsvp-confetti"></div>
  </div>
  <div class="rsvp-saved" id="rsvp-saved">
    <div class="rsvp-saved-header">
      <div class="rsvp-saved-icon" id="rsvp-saved-icon">$_iconCheckCircle</div>
      <div class="rsvp-saved-title" id="rsvp-saved-title"></div>
    </div>
    <div class="rsvp-saved-row"><span class="rsvp-saved-label">الاسم:</span><span id="rsvp-saved-name">—</span></div>
    <div class="rsvp-saved-row"><span class="rsvp-saved-label">رقم الهاتف:</span><span id="rsvp-saved-phone">—</span></div>
    <div class="rsvp-saved-row" id="rsvp-saved-guest-row"><span class="rsvp-saved-label">عدد الحضور المتوقع:</span><span id="rsvp-saved-guest">—</span></div>
    <button type="button" class="rsvp-saved-edit" onclick="__rsvpEdit()">تعديل البيانات</button>
  </div>''');

  return blocks.join();
}

/// -------- الأزرار العائمة: واتساب (رابط `<a>` عادي بدون أي JS) والهدايا
/// (تفتح نافذة سفلية عبر __openGifts) وPDF (يفتح نافذة طباعة المتصفح
/// عبر __printPdf) - مطابقة لـ _FloatingActionButtons. فاضية تماماً لو
/// ما فيه رقم واتساب ولا حسابات هدايا ولا الزر مفعّل. --------
///
/// ملاحظة عن زر PDF: آلية فلاتر (screenshot -> pdf) تلتقط شجرة الويدجت
/// كصورة عالية الدقة - غير قابلة للنقل مباشرة لصفحة HTML ثابتة بدون
/// مكتبات ضخمة (html2canvas/jsPDF) تعاكس هدف الأداء اللي طلبته بالأساس.
/// البديل هنا: زر يفتح نافذة الطباعة الأصلية بالمتصفح (window.print)
/// مع تنسيق طباعة مخصص يفرض ظهور كل الأقسام كاملة (حتى اللي لسا ما
/// انبثقت بالسكرول) ويخفي الأزرار العائمة والعناصر التفاعلية - "احفظ
/// كـ PDF" من نافذة الطباعة نفسها. النتيجة مقروءة ومرتبة لكن التنسيق
/// (فواصل صفحات، دقة الصور) يعتمد على إعدادات طباعة كل متصفح، مو نسخة
/// بكسل-طبق-الأصل من التصميم زي ملف فلاتر. --------
String _buildFloatingButtons(InvitationDraft draft, PlanLimits limits, _Sty st) {
  final hasWhatsapp = _whatsappDigits(draft.whatsappNumber).isNotEmpty;
  // allowGifts هنا لنفس سبب allowParticles/allowMusic أعلاه: نص حسابات
  // هدايا محفوظ فوق حد الباقة الحالية ما لازم يظهر للضيف (بند 9).
  final hasGifts = (draft.giftAccountsText ?? '').trim().isNotEmpty && limits.allowGifts;
  // allowPdf هنا لنفس سبب allowGifts: زر محفوظ بدعوة انخفضت باقتها ما
  // يظهر للضيف (نفس شرط المعاينة بفلاتر).
  final hasPdf = draft.showPdfButton && limits.allowPdf;
  final hasCamera = _hasFilterCamera(draft, limits);
  if (!hasWhatsapp && !hasGifts && !hasPdf && !hasCamera) return '';

  if (st.buttons != 'classic') {
    final rsvpConfig = draft.sections.where((s) => s.type == SectionType.rsvp);
    final hasRsvp = rsvpConfig.isEmpty || rsvpConfig.first.enabled;
    return _floatingBar(draft, st, hasWhatsapp: hasWhatsapp, hasGifts: hasGifts, hasPdf: hasPdf, hasRsvp: hasRsvp, hasCamera: hasCamera);
  }

  final buttons = <String>[];
  if (hasWhatsapp) {
    final digits = _whatsappDigits(draft.whatsappNumber);
    buttons.add('<a class="fab fab-whatsapp" href="https://wa.me/$digits" target="_blank" '
        'rel="noopener" title="تواصل عبر واتساب" aria-label="تواصل عبر واتساب">$_iconWhatsappLine</a>');
  }
  if (hasGifts) {
    buttons.add('<button type="button" class="fab fab-gifts" onclick="__openGifts()" '
        'title="حسابات الهدايا" aria-label="حسابات الهدايا">${_ico(st, _iconGift, '🎁')}</button>');
  }
  if (hasPdf) {
    buttons.add('<button type="button" class="fab fab-pdf" onclick="__printPdf()" '
        'title="حفظ كـ PDF" aria-label="حفظ كـ PDF">${_ico(st, _iconPdf, '📄')}</button>');
  }
  if (hasCamera) {
    buttons.add('<button type="button" class="fab fab-camera" onclick="__openCamera()" '
        'title="صورة بإطار الدعوة" aria-label="صورة بإطار الدعوة">$_iconCamera</button>');
  }
  return '<div class="fab-container">${buttons.join()}</div>';
}

/// -------- نافذة الهدايا السفلية (Bottom Sheet): نص الحسابات + زر نسخ.
/// مطابقة لـ _GiftsSheet بفلاتر (زجاج مصنفر blur 16 + شفافية 0.55).
/// فاضية لو ما فيه نص حسابات هدايا. --------
String _buildGiftsModal(InvitationDraft draft, PlanLimits limits) {
  if (!limits.allowGifts || (draft.giftAccountsText ?? '').trim().isEmpty) return '';
  return '''
  <div class="gifts-overlay" id="gifts-overlay" onclick="if (event.target === this) __closeGifts()">
    <div class="gifts-sheet">
      <div class="gifts-handle"></div>
      <div class="gifts-title">$_iconGift<span>حسابات الهدايا</span></div>
      <div class="gifts-text" id="gifts-text-content">${_esc(draft.giftAccountsText!)}</div>
      <button type="button" class="gifts-copy" id="gifts-copy-btn" onclick="__copyGifts()">
        $_iconCopy<span>نسخ</span>
      </button>
    </div>
  </div>''';
}

/// -------- شارة "صنع بواسطة عزّامة" - إجبارية بكل الباقات بلا استثناء،
/// ولا توجد باقة تزيلها (حقل allowWatermarkRemoval لا يُقرأ هنا). الاستثناء
/// الوحيد: الأدمن يشيلها من دعوة معيّنة (limits.hideWatermark، phase22).
/// مطابقة تصميماً لـ buildPlanWatermark بملف lib/widgets/plan_watermark.dart. --------
String _buildFooter(PlanLimits limits) {
  if (limits.hideWatermark) return '';
  return '''
  <div class="azzamah-footer">
    <a href="https://azzamah.com/?utm_source=invite&amp;utm_medium=footer" target="_blank" rel="noopener">صنع بواسطة عزّامة</a>
  </div>''';
}

/// هيكل العداد الثابت (بدون قيم فعلية - تُحسب وتُملأ بـ JavaScript
/// عبر _buildCountdownScript أدناه فور تحميل الصفحة، ثم تتحدّث كل ثانية).
String _buildCountdown() {
  return '''
  <div class="countdown">
    <div class="countdown-title">الوقت المتبقي حتى نلتقي</div>
    <div class="countdown-units">
      <div class="countdown-unit"><div class="value-box" id="cd-days">—</div><div class="unit-label">يوم</div></div>
      <div class="countdown-unit"><div class="value-box" id="cd-hours">—</div><div class="unit-label">ساعة</div></div>
      <div class="countdown-unit"><div class="value-box" id="cd-minutes">—</div><div class="unit-label">دقيقة</div></div>
      <div class="countdown-unit"><div class="value-box" id="cd-seconds">—</div><div class="unit-label">ثانية</div></div>
    </div>
  </div>''';
}

/// بديل ثابت للعداد التنازلي (بند 7) - يُستخدم بدل _buildCountdown لو
/// `allowLiveCountdown == false` بباقة الدعوة الحالية (مجانية/أساسية).
/// نفس بنية بطاقات الوحدات بصرياً لكن تعرض نص التاريخ/الوقت بدل أرقام
/// حية - مطابق لـ _StaticEventDateContent بفلاتر بالضبط، وبدون أي JS
/// (لا حاجة لتحديث دوري لأن القيم ثابتة).
String _buildStaticEventDate(InvitationDraft draft) {
  final date = draft.eventDate!;
  final dayLabel = DateFormat('EEEE d MMMM', 'ar').format(date);
  final year = DateFormat('yyyy', 'ar').format(date);
  final time = DateFormat('hh:mm a', 'ar').format(date);
  return '''
  <div class="countdown">
    <div class="countdown-title">موعد المناسبة</div>
    <div class="countdown-units">
      <div class="countdown-unit"><div class="value-box wide">${_esc(dayLabel)}</div><div class="unit-label">التاريخ</div></div>
      <div class="countdown-unit"><div class="value-box">${_esc(year)}</div><div class="unit-label">السنة</div></div>
      <div class="countdown-unit"><div class="value-box wide">${_esc(time)}</div><div class="unit-label">الوقت</div></div>
    </div>
  </div>''';
}

/// بلوك JavaScript بنهاية الصفحة يحسب الفرق بين الوقت الحالي وeventDate
/// ويحدّثه كل ثانية - مطابق لمنطق _CountdownContentState._tick بفلاتر
/// بالضبط. فاضي تماماً لو ما فيه eventDate أصلاً.
String _buildCountdownScript(InvitationDraft draft) {
  if (draft.eventDate == null) return '';
  final iso = draft.eventDate!.toIso8601String();
  return '''
  <script>
    (function () {
      var target = new Date('$iso').getTime();
      function pad(n) { return String(n).padStart(2, '0'); }
      function tick() {
        var diff = Math.max(0, target - Date.now());
        var days = Math.floor(diff / 86400000);
        var hours = Math.floor(diff / 3600000) % 24;
        var minutes = Math.floor(diff / 60000) % 60;
        var seconds = Math.floor(diff / 1000) % 60;
        document.getElementById('cd-days').textContent = days;
        document.getElementById('cd-hours').textContent = pad(hours);
        document.getElementById('cd-minutes').textContent = pad(minutes);
        document.getElementById('cd-seconds').textContent = pad(seconds);
        // شكل "حلقات": كل حلقة تمتلي حسب قيمتها (الأيام من ٦٠).
        function ring(id, frac) {
          var el = document.getElementById('cd-r-' + id);
          if (el) el.style.strokeDashoffset = (201.06 * (1 - Math.max(0, Math.min(1, frac)))).toFixed(2);
        }
        ring('days', days / 60);
        ring('hours', hours / 24);
        ring('minutes', minutes / 60);
        ring('seconds', seconds / 60);
      }
      tick();
      setInterval(tick, 1000);
    })();
  </script>''';
}

/// سكربت عرض الشرائح (قسم E) - يتنقّل تلقائياً كل ٤ ثواني مع تلاشي ٧٠٠مل
/// ثانية (مطابق لـ Timer.periodic(4s) + AnimatedSwitcher(700ms) بفلاتر).
/// فاضي تماماً لو ما فيه قسم E بالصفحة أصلاً.
String _buildSlideshowScript(InvitationDraft draft) {
  final hasMultiSlide = draft.slideshowImagePaths.length > 1;
  if (!hasMultiSlide) return '';
  return '''
  <script>
    (function () {
      document.querySelectorAll('.slideshow').forEach(function (el) {
        var imgs = el.querySelectorAll('.slideshow-img');
        var dots = el.querySelectorAll('.slideshow-dot');
        if (imgs.length < 2) return;
        var idx = 0;
        setInterval(function () {
          imgs[idx].classList.remove('active');
          if (dots[idx]) dots[idx].classList.remove('active');
          idx = (idx + 1) % imgs.length;
          imgs[idx].classList.add('active');
          if (dots[idx]) dots[idx].classList.add('active');
        }, 4000);
      });
    })();
  </script>''';
}

/// -------- سكربت الكشف: الضغط على الغلاف يشغّل الفيديو (لو موجود) +
/// يشغّل الموسيقى الخلفية (لو مفعّلة - نفس لفتة الضغط، مطلوب من متصفحات
/// الجوال) + يبدأ العناصر المتحركة فوق الفيديو (لو موجودة) + يسحب
/// الصفحة تلقائياً بالكامل لآخرها بسكرول بطيء وسلس (مو قفزة) يسمح
/// للضيف بالقراءة أثناء الحركة. لو فيه فيديو: يبدأ السكرول بعد انتهاء
/// الفيديو فعلياً (حدث 'ended') + 3 ثواني بالضبط. لو ما فيه فيديو: يبدأ
/// بعد ٨ ثواني من الضغط (نفس التوقيت القديم، بس بحركة بطيئة بدل القفزة).
/// ينلغي تلقائياً لو الضيف بدأ يسحب يدوياً. فاضي لو ما فيه فيديو ولا صوت
/// ولا عناصر متحركة ولا أقسام تحت الغلاف (بس تلميح الضغط ما له داعي أصلاً
/// بهذي الحالة). --------
String _buildRevealScript(InvitationDraft draft,
    {required bool hasVideo, required bool hasSectionsBelow, required bool hasOverlay, required bool hasBgAudio}) {
  final overlayJson = hasOverlay ? _overlayElementsJs(draft.overlayElements) : '[]';

  return '''
  <script>
    (function () {
      var cover = document.getElementById('cover');
      var tapBtn = document.getElementById('cover-tap');
      if (!cover || !tapBtn) return;
      var revealed = false;

      ${hasSectionsBelow ? '''
      // سكرول بطيء لآخر الصفحة تماماً (مو قفزة) - السرعة ثابتة تقريباً
      // (بكسل/ثانية) بغض النظر عن طول الدعوة، مع حد أدنى وأقصى للمدة
      // حتى ما تصير الحركة سريعة جداً بدعوة قصيرة ولا طويلة جداً بدعوة
      // طويلة. تنلغي تلقائياً لو الضيف تفاعل يدوياً (سحب/لمس/سهم).
      function __slowScrollToBottom() {
        var startY = window.pageYOffset;
        var targetY = document.documentElement.scrollHeight - window.innerHeight;
        var distance = targetY - startY;
        if (distance <= 4) return;

        var PX_PER_SECOND = 22.5;
        var duration = Math.max(8000, Math.min((distance / PX_PER_SECOND) * 1000, 40000));

        var cancelled = false;
        function cancel() { cancelled = true; }
        ['wheel', 'touchstart', 'keydown'].forEach(function (evt) {
          window.addEventListener(evt, cancel, { once: true, passive: true });
        });

        var startTime = null;
        function step(ts) {
          if (cancelled) return;
          if (startTime === null) startTime = ts;
          var progress = Math.min((ts - startTime) / duration, 1);
          window.scrollTo(0, startY + distance * progress);
          if (progress < 1) requestAnimationFrame(step);
        }
        requestAnimationFrame(step);
      }
      ''' : ''}

      tapBtn.addEventListener('click', function () {
        if (revealed) return;
        revealed = true;
        cover.classList.add('revealed');

        ${hasVideo ? '''
        var video = document.getElementById('cover-video');
        if (video) {
          video.addEventListener('canplay', function () { video.classList.add('is-ready'); }, { once: true });
          video.src = video.dataset.src;
          video.load();
          video.play().catch(function () {});
          ${hasSectionsBelow ? '''
          video.addEventListener('ended', function () {
            setTimeout(__slowScrollToBottom, 3000);
          }, { once: true });
          ''' : ''}
        }
        ''' : ''}

        ${hasBgAudio ? '''
        var audio = document.getElementById('bg-audio');
        if (audio) { audio.play().catch(function () {}); }
        ''' : ''}

        ${hasOverlay ? '''
        __startOverlay();
        ''' : ''}

        ${hasSectionsBelow && !hasVideo ? '''
        setTimeout(__slowScrollToBottom, 8000);
        ''' : ''}
      });

      ${hasOverlay ? '''
      var OVERLAY_DATA = $overlayJson;
      // مرجع تحجيم الخط - يقابل overlayFontReferenceWidth بملف
      // lib/models/overlay_element.dart بالضبط (480 = نفس رقم
      // .page { max-width } تحت بالضبط - لازم يتغيّروا سوا لو تغيّر أي
      // منهم). fontSize يُخزَّن كرقم بكسل "على افتراض عرض إطار 480px"،
      // فلازم يُحجَّم هنا نسبةً لعرض .cover الفعلي عند الزائر (يختلف عن
      // عرض لوحة التصميم بتطبيق الإدارة) - وإلا الحرف يبين بحجم مختلف
      // تماماً عن المعاينة وقت التصميم رغم إنه نفس الرقم المحفوظ بالضبط.
      var OVERLAY_FONT_REF_WIDTH = 480;
      var overlayLayer = document.getElementById('overlay-layer');
      var overlayNodes = [];
      function __applyOverlayFontSizes() {
        var coverWidth = overlayLayer.clientWidth || window.innerWidth;
        var fontScale = coverWidth / OVERLAY_FONT_REF_WIDTH;
        overlayNodes.forEach(function (item) {
          if (item.el.art) {
            item.node.style.width = (item.el.artSide * fontScale) + 'px';
            if (item.el.shadow) {
              item.node.style.filter = 'drop-shadow(0 0 ' + (item.el.shadowBlur * fontScale) + 'px ' + item.el.shadowColor + ')';
            }
          } else if (item.el.type === 'text' || item.el.type === 'letters') {
            item.node.style.fontSize = (item.el.fontSize * fontScale) + 'px';
            if (item.el.shadow) {
              item.node.style.textShadow = '0 0 ' + (item.el.shadowBlur * fontScale) + 'px ' + item.el.shadowColor;
            }
          }
        });
      }
      // صورة حرف جاهزة. لو لها لون: نرسمها على canvas ونضرب اللون فيها مع
      // نفس شفافيتها (نفس BlendMode.modulate بالتطبيق).
      function __letterArtNode(el) {
        var img = new Image();
        if (!el.tint) {
          img.src = el.art;
          img.alt = el.text;
          img.style.width = '100%';
          img.style.display = 'block';
          return img;
        }
        var canvas = document.createElement('canvas');
        canvas.width = 480;
        canvas.height = 480;
        canvas.style.width = '100%';
        canvas.style.display = 'block';
        img.onload = function () {
          var ctx = canvas.getContext('2d');
          ctx.drawImage(img, 0, 0, 480, 480);
          ctx.globalCompositeOperation = 'multiply';
          ctx.fillStyle = el.tint;
          ctx.fillRect(0, 0, 480, 480);
          ctx.globalCompositeOperation = 'destination-in';
          ctx.drawImage(img, 0, 0, 480, 480);
        };
        img.src = el.art;
        return canvas;
      }
      function __buildOverlay() {
        // كل عنصر يتموضع بمركزه بالضبط عند (x, y) كنسبة خطّية من -1..1
        // لعرض/ارتفاع الإطار - بغض النظر عن حجم العنصر (عرضه %w) - ثم
        // `translate(-50%, -50%)` بأسفل يعيد توسيطه حول تلك النقطة. هذا
        // يطابق تماماً صيغة التموضع بمحرر فلاتر (شوف overlay_elements_layer.dart
        // وتعليق Positioned هناك) - لا تضف أي معامل تعويضي (fudge factor)
        // هنا؛ لو ظهر أي فرق موقع بين المعاينة والمنشور فالسبب بمكان ثاني،
        // مو بهذي الصيغة (كانت مضبوطة سابقاً بمعامل OVERLAY_X_SPREAD تقريبي
        // انحذف لأنه كان يعالج فرقاً سببه Align بفلاتر، والفرق ذاك انحل من
        // جذوره بفلاتر بدل تعويضه هنا).
        OVERLAY_DATA.forEach(function (el) {
          var node = document.createElement('div');
          node.className = 'overlay-el';
          node.style.left = ((el.x + 1) / 2 * 100) + '%';
          node.style.top = ((el.y + 1) / 2 * 100) + '%';
          node.style.width = (el.w * 100) + '%';
          if (el.art) {
            node.appendChild(__letterArtNode(el));
          } else if (el.type === 'text' || el.type === 'letters') {
            node.style.fontFamily = "'" + el.fontFamily + "', 'Tajawal', sans-serif";
            node.style.fontWeight = '700';
            node.style.color = el.color;
            node.textContent = el.text;
          } else if (el.image) {
            var img = document.createElement('img');
            img.src = el.image;
            img.style.width = '100%';
            img.style.display = 'block';
            node.appendChild(img);
          }
          overlayLayer.appendChild(node);
          overlayNodes.push({ el: el, node: node });
        });
        __applyOverlayFontSizes();
        // إعادة التحجيم لو تغيّر عرض الشاشة (تدوير الجهاز، تغيير حجم
        // نافذة المتصفح على الحاسوب...) - fontSize المطلق يحتاج يتحدّث
        // مع كل تغيير عرض حقيقي، مو مرة وحدة بس عند التحميل.
        window.addEventListener('resize', __applyOverlayFontSizes);
      }
      function __startOverlay() {
        __buildOverlay();
        var start = Date.now();
        var maxTime = OVERLAY_DATA.reduce(function (m, el) { return Math.max(m, el.delay + el.duration); }, 0) + 0.3;
        function frame() {
          var elapsed = (Date.now() - start) / 1000;
          overlayNodes.forEach(function (item) {
            var local = elapsed - item.el.delay;
            var node = item.node;
            if (local < 0) { node.style.opacity = 0; return; }
            var dur = item.el.duration <= 0 ? 1 : item.el.duration;
            var progress = Math.min(1, local / dur);
            var curved = 1 - Math.pow(1 - progress, 2);
            var opacity = Math.min(1, curved * item.el.opacity);
            var translate = 'translate(-50%, -50%)';
            var scale = 1;
            if (item.el.anim === 'slideUp') translate += ' translateY(' + ((1 - curved) * 40) + 'px)';
            else if (item.el.anim === 'slideDown') translate += ' translateY(' + ((1 - curved) * -40) + 'px)';
            else if (item.el.anim === 'scale') scale = 0.7 + curved * 0.3;
            else if (item.el.anim === 'zoom') scale = 0.3 + curved * 0.7;
            var scaleX = scale * (item.el.flipH ? -1 : 1);
            var scaleY = scale * (item.el.flipV ? -1 : 1);
            node.style.opacity = opacity;
            node.style.transform = translate + ' rotate(' + item.el.rot + 'deg) scale(' + scaleX + ', ' + scaleY + ')';
          });
          if (elapsed <= maxTime) requestAnimationFrame(frame);
        }
        requestAnimationFrame(frame);
      }
      ''' : ''}
    })();
  </script>''';
}

/// يحوّل عناصر overlayElements إلى JSON مبسّط يستهلكه سكربت الكشف أعلاه.
String _overlayElementsJs(List<OverlayElement> elements) {
  final items = elements.map((e) {
    final typeStr = switch (e.type) {
      OverlayElementType.text => 'text',
      OverlayElementType.letters => 'letters',
      OverlayElementType.image => 'image',
    };
    return '{'
        'type:"$typeStr",'
        'text:"${_jsEsc(e.text)}",'
        'fontFamily:"${_jsEsc(e.fontFamily)}",'
        'fontSize:${e.fontSize},'
        'color:"${_toHex(e.colorValue)}",'
        'shadow:${e.shadowEnabled},'
        'shadowColor:"${_toHex(e.shadowColorValue)}",'
        'shadowBlur:${e.shadowBlur},'
        'flipH:${e.flipHorizontal},'
        'flipV:${e.flipVertical},'
        'image:${e.imagePath != null && e.imagePath!.isNotEmpty ? '"${_jsEsc(e.imagePath!)}"' : 'null'},'
        '${_letterArtJs(e)}'
        'x:${e.positionX},y:${e.positionY},w:${e.widthFraction},rot:${e.rotationDegrees},opacity:${e.opacity},'
        'delay:${e.startDelaySeconds},duration:${e.durationSeconds},'
        'anim:"${e.animationType.name}"'
        '}';
  }).join(',');
  return '[$items]';
}

/// حقول صورة الحرف الجاهزة (فاضية لعنصر بخط أو لغير الأحرف).
String _letterArtJs(OverlayElement e) {
  if (!e.isLetterArt) return '';
  final tinted = e.letterTint != null && (letterArtStyleOf(e.letterArt)?.tintable ?? false);
  final url = letterArtUrl(e.letterArt!, e.text, tinted: tinted);
  if (url == null) return '';
  return 'art:"${_jsEsc(url)}",artSide:${e.fontSize * letterArtSideFactor},'
      'tint:${tinted ? '"${_toHex(e.letterTint!)}"' : 'null'},';
}

/// -------- سكربت تأثير التساقط: يبني عناصر عشوائية (إيموجي أو صورة
/// مخصصة) تتساقط باستمرار فوق كل المحتوى - مطابق لـ FallingParticles
/// بفلاتر (count=14 افتراضياً)، مع تبسيط بسيط بحركة التمايل (Sway) عبر
/// keyframes CSS جاهزة بدل حساب Sine كل فريم بـ JS (أخف بكثير بدون أي
/// فرق بصري ملموس). يبدأ بعد تحميل الصفحة (deferred) عشان ما يبطّئ أول
/// عرض. فاضي تماماً لو التأثير غير مفعّل بالتصميم. --------
String _buildFallingScript(InvitationDraft draft, {required bool hasFalling}) {
  if (!hasFalling) return '';
  final duration = draft.fallingAnimationDurationSeconds;
  final imagePath = (draft.fallingParticleImagePath ?? '').trim();
  final useImage = imagePath.isNotEmpty;
  // كل شكل: رسمة SVG بألوان الدعوة (اللون العشوائي "mix" يتحدد لكل قطعة).
  final accent = _toHex(draft.primaryColorValue);
  final accent2 = _toHex(draft.accentDetailColorValue);
  String fill(String role) => switch (role) {
        'accent' => accent,
        'accent2' => accent2,
        'gold' => '#D4AF62',
        'sage' => '#8FA383',
        'white' => '#FFFFFF',
        _ => '{mix}',
      };
  final shapes = normalizeParticleIds(draft.fallingParticles).map(particleShapeFor).whereType<ParticleShape>();
  final emojisJs = shapes.map((sh) {
    // أشكال الوهج: صورة WebP صغيرة مضمّنة (تلمع وتدور ببطء).
    final img = sh.imageUri;
    if (img != null) {
      return '{img:"${_jsEsc(img)}",spin:${sh.spins},sc:${sh.scale},warm:${sh.warmGlow}}';
    }
    final layers = sh.layers.map((l) => '<path d="${l.d}" fill="${fill(l.color)}" fill-opacity="${l.opacity}"/>').join();
    return '{svg:"${_jsEsc('<svg viewBox="0 0 100 100" aria-hidden="true">$layers</svg>')}",spin:${sh.spins}}';
  }).join(',');
  return '''
  <script>
    window.addEventListener('load', function () {
      var layer = document.getElementById('falling-layer');
      if (!layer) return;
      var emojis = [$emojisJs];
      var useImage = $useImage;
      var imagePath = "${_jsEsc(imagePath)}";
      var baseDuration = $duration;
      var count = 14;
      for (var i = 0; i < count; i++) {
        var span = document.createElement('span');
        span.className = 'falling-particle';
        var size = 16 + Math.random() * 14;
        var dur = (baseDuration * (0.6 + Math.random() * 0.8)).toFixed(2);
        var delay = (-Math.random() * baseDuration).toFixed(2);
        span.style.left = (Math.random() * 100) + 'vw';
        span.style.fontSize = size + 'px';
        span.style.animationDuration = dur + 's, ' + (2 + Math.random() * 2).toFixed(2) + 's';
        span.style.animationDelay = delay + 's, 0s';
        if (useImage) {
          var img = document.createElement('img');
          img.src = imagePath;
          img.style.width = size + 'px';
          img.style.height = size + 'px';
          span.appendChild(img);
        } else if (emojis.length) {
          var sh = emojis[Math.floor(Math.random() * emojis.length)];
          if (sh.img) {
            var big = size * sh.sc;
            var tw = document.createElement('i');
            tw.className = 'fp-tw' + (sh.warm ? ' fp-warm' : '');
            tw.style.animationDuration = (1.8 + Math.random() * 1.6).toFixed(2) + 's';
            tw.style.animationDelay = (-Math.random() * 3).toFixed(2) + 's';
            var gi = document.createElement('img');
            gi.src = sh.img; gi.alt = '';
            gi.style.width = big + 'px'; gi.style.height = big + 'px';
            gi.style.animation = (sh.spin ? 'fallTurn ' : 'fallTilt ') + (9 + Math.random() * 8).toFixed(2) + 's ' + (sh.spin ? 'linear' : 'ease-in-out') + ' infinite' + (Math.random() < .5 ? ' reverse' : '');
            tw.appendChild(gi);
            span.appendChild(tw);
            layer.appendChild(span);
            continue;
          }
          var mixes = ['$accent', '#D4AF62', '$accent2'];
          span.innerHTML = sh.svg.replace(/\{mix\}/g, mixes[Math.floor(Math.random() * 3)]);
          var g = span.firstChild;
          g.style.width = size + 'px'; g.style.height = size + 'px';
          g.style.animation = (sh.spin ? 'fallSpin ' : 'fallTilt ') + (4 + Math.random() * 5).toFixed(2) + 's ' + (sh.spin ? 'linear' : 'ease-in-out') + ' infinite' + (Math.random() < .5 ? ' reverse' : '');
        } else {
          continue;
        }
        layer.appendChild(span);
      }
    });
  </script>''';
}

/// -------- حركات الدخول عند السكرول: رسم الخط الزمني تدريجياً محطة تلو
/// أخرى (قسم D) + لمعان عنوان RSVP مرة واحدة عند ظهوره - كلاهما يشتغل
/// فقط أول مرة يدخل العنصر منطقة الرؤية (مطابق روحياً لـ
/// _ProgramTimelineState._play بفلاتر)، عبر IntersectionObserver خفيف
/// بدون أي مكتبة خارجية. --------
String _buildScrollAnimationsScript(InvitationDraft draft) {
  return '''
  <script>
    (function () {
      if (!('IntersectionObserver' in window)) {
        document.querySelectorAll('.timeline-dot, .timeline-line-fill, .timeline-card').forEach(function (el) {
          el.classList.add('revealed');
        });
        document.querySelectorAll('.section-shell').forEach(function (el) { el.classList.add('revealed'); });
        return;
      }

      // انبثاق كل بطاقة قسم (بما فيها RSVP) عند دخولها منطقة الرؤية أثناء
      // السكرول - يشتغل مرة وحدة بس لكل قسم، والخلفية (لو موجودة) برّا
      // هذا الـ observer فما تتأثر إطلاقاً - مطابق لـ buildSectionWidget.
      var shellObserver = new IntersectionObserver(function (entries, obs) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('revealed');
            obs.unobserve(entry.target);
          }
        });
      }, { threshold: 0.15 });
      document.querySelectorAll('.section-shell').forEach(function (el) { shellObserver.observe(el); });

      function playTimeline(root) {
        var dots = Array.prototype.slice.call(root.querySelectorAll('.timeline-dot'));
        var lines = Array.prototype.slice.call(root.querySelectorAll('.timeline-line-fill'));
        var cards = Array.prototype.slice.call(root.querySelectorAll('.timeline-card'));
        var cardsByRow = Array.prototype.slice.call(root.querySelectorAll('.timeline-row')).map(function (row) {
          return row.querySelector('.timeline-card');
        });
        var n = dots.length;
        function revealStation(i) {
          if (dots[i]) { dots[i].classList.add('revealed'); dots[i].classList.add('pulse'); }
          if (cardsByRow[i]) cardsByRow[i].classList.add('revealed');
        }
        function go(i) {
          if (i > 0 && lines[i - 1]) {
            lines[i - 1].classList.add('revealed');
            setTimeout(function () {
              revealStation(i);
              if (i < n - 1) setTimeout(function () { go(i + 1); }, 480);
            }, 1000);
          } else {
            revealStation(0);
            if (n > 1) setTimeout(function () { go(1); }, 480);
          }
        }
        if (n > 0) go(0);
      }

      var timelineObserver = new IntersectionObserver(function (entries, obs) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            playTimeline(entry.target);
            obs.unobserve(entry.target);
          }
        });
      }, { threshold: 0.15 });
      document.querySelectorAll('[data-animate="timeline"]').forEach(function (el) { timelineObserver.observe(el); });
    })();
  </script>''';
}

/// -------- سكربت RSVP + الأزرار العائمة/نافذة الهدايا (بنهاية الصفحة) --------
String _buildRsvpAndFabScript(InvitationDraft draft, PlanLimits limits, {bool preview = false}) {
  final rsvpConfig = draft.sections.where((s) => s.type == SectionType.rsvp);
  final rsvpEnabled = rsvpConfig.isEmpty || rsvpConfig.first.enabled;
  final hasGifts = (draft.giftAccountsText ?? '').trim().isNotEmpty;
  final hasPdf = draft.showPdfButton && limits.allowPdf;
  if (!rsvpEnabled && !hasGifts && !hasPdf) return '';

  final pdfScript = hasPdf
      ? '''
      // الطباعة (حفظ PDF) تشتغل بمتصفح الجوال (Chrome/Safari)، بس متصفحات
      // التطبيقات (إنستقرام، سناب، معاينة تطبيق عزّامة...) تتجاهلها بصمت،
      // فهناك نعرض للضيف كيف يفتحها بالمتصفح بدل ما الزر ما يسوي شي.
      window.__printPdf = function () {
        var ua = navigator.userAgent || '';
        var inApp = /; wv\\)|FBAN|FBAV|FB_IAB|Instagram|Snapchat|Line\\/|TikTok|musical_ly|Twitter|WhatsApp/i.test(ua)
          || (/iPhone|iPad|iPod/.test(ua) && !/Safari\\//.test(ua));
        if (!inApp && typeof window.print === 'function') {
          try { window.print(); return; } catch (e) {}
        }
        var old = document.getElementById('pdf-help');
        if (old) { old.style.display = 'flex'; return; }
        var o = document.createElement('div');
        o.id = 'pdf-help';
        o.setAttribute('style', 'position:fixed;inset:0;z-index:9999;background:rgba(0,0,0,.45);display:flex;align-items:flex-end;justify-content:center;');
        o.innerHTML = '<div style="background:#fff;color:#2a2230;width:100%;max-width:480px;border-radius:20px 20px 0 0;padding:22px 20px 26px;text-align:center;font-family:inherit;line-height:1.7">'
          + '<div style="display:inline-flex;width:34px;height:34px;color:#4A1538">$_iconPdf</div>'
          + '<b style="display:block;font-size:17px;margin:4px 0 6px">حفظ الدعوة PDF</b>'
          + (${preview ? 'true' : 'false'}
              ? '<div style="font-size:14px;color:#6b6474">المعاينة داخل التطبيق ما تطبع. بعد النشر، الضيف يفتح رابط الدعوة في Chrome أو Safari ويضغط زر PDF ويختار «حفظ كـ PDF».</div>'
              : '<div style="font-size:14px;color:#6b6474">هالميزة تشتغل من متصفح الجوال. افتح الرابط في Chrome أو Safari، واضغط زر PDF مرة ثانية، واختر «حفظ كـ PDF».</div>'
                + '<button type="button" id="pdf-copy" style="margin-top:14px;width:100%;padding:13px;border:0;border-radius:999px;background:#4A1538;color:#fff;font:inherit;font-size:15px">انسخ رابط الدعوة</button>')
          + '<button type="button" id="pdf-close" style="margin-top:8px;width:100%;padding:11px;border:0;background:none;color:#6b6474;font:inherit;font-size:14px">إغلاق</button>'
          + '</div>';
        document.body.appendChild(o);
        o.addEventListener('click', function (e) { if (e.target === o) o.style.display = 'none'; });
        document.getElementById('pdf-close').onclick = function () { o.style.display = 'none'; };
        var copyBtn = document.getElementById('pdf-copy');
        if (copyBtn) copyBtn.onclick = function () {
          var url = location.href.split('#')[0];
          var btn = this;
          var done = function () { btn.textContent = 'نسخنا الرابط'; };
          if (navigator.clipboard) { navigator.clipboard.writeText(url).then(done, function () { prompt('انسخ الرابط:', url); }); }
          else { prompt('انسخ الرابط:', url); }
        };
      };
'''
      : '';

  final rsvpScript = rsvpEnabled
      ? '''
      var SB_URL = '${_jsEsc(PublicEndpoints.supabaseUrl)}';
      var SB_KEY = '${_jsEsc(PublicEndpoints.supabaseAnonKey)}';
      var SLUG = '${_jsEsc(draft.slug ?? '')}';
      var ALLOW_GUESTS = ${draft.rsvpAllowGuestCount};
      var ALLOW_WISH = ${draft.rsvpAllowWish};
      var attending = null;
      var guestCount = 1;
      var savedRowId = null;
      var storageKey = 'rsvp_' + SLUG;
      // وضع المعاينة داخل التطبيق: لا إرسال فعلي ولا حفظ بذاكرة المتصفح.
      var AZ_PREVIEW = $preview;
      var __azMem = {};
      function __azGet(k) {
        if (AZ_PREVIEW) return Object.prototype.hasOwnProperty.call(__azMem, k) ? __azMem[k] : null;
        return localStorage.getItem(k);
      }
      function __azSet(k, v) {
        if (AZ_PREVIEW) { __azMem[k] = String(v); return; }
        localStorage.setItem(k, v);
      }

      // كشف تدريجي للحقول واحداً تلو الآخر بعد اختيار الحضور/الاعتذار -
      // مطابق لتتابع الظهور بفلاتر (اسم -> هاتف -> [عدد الحضور] -> إرسال).
      function __rsvpRevealSequence() {
        var nameWrap = document.getElementById('rsvp-name-wrap');
        var phoneWrap = document.getElementById('rsvp-phone-wrap');
        var guestWrap = document.getElementById('rsvp-guest-row');
        var submitWrap = document.getElementById('rsvp-submit-wrap');
        var wishWrap = document.getElementById('rsvp-wish-wrap');
        [nameWrap, phoneWrap, wishWrap, guestWrap, submitWrap].forEach(function (el) {
          if (el) el.classList.remove('reveal-in');
        });
        if (guestWrap) guestWrap.style.display = (attending && ALLOW_GUESTS) ? 'block' : 'none';
        setTimeout(function () { if (nameWrap) nameWrap.classList.add('reveal-in'); }, 120);
        setTimeout(function () {
          if (phoneWrap) phoneWrap.classList.add('reveal-in');
          if (wishWrap) wishWrap.classList.add('reveal-in');
        }, 280);
        var submitDelay = 280;
        if (attending && ALLOW_GUESTS) {
          submitDelay = 440;
          setTimeout(function () { if (guestWrap) guestWrap.classList.add('reveal-in'); }, submitDelay);
        }
        setTimeout(function () { if (submitWrap) submitWrap.classList.add('reveal-in'); }, submitDelay + 160);
      }

      window.__rsvpChoose = function (val) {
        attending = val;
        document.querySelectorAll('.rsvp-choice').forEach(function (b) {
          b.classList.toggle('active', (b.dataset.value === 'yes') === val);
        });
        document.getElementById('rsvp-form').style.display = 'flex';
        document.getElementById('rsvp-submit-btn').textContent = val ? 'تأكيد الحضور' : 'إرسال الاعتذار';
        __rsvpRevealSequence();
      };

      window.__rsvpGuest = function (delta) {
        var next = guestCount + delta;
        if (next < 1 || next > 20) return;
        guestCount = next;
        document.getElementById('rsvp-guest-count').textContent = guestCount;
      };

      window.__rsvpEdit = function () {
        document.getElementById('rsvp-saved').style.display = 'none';
        document.getElementById('rsvp-choices').style.display = 'flex';
        var saved = __azGet(storageKey);
        if (saved) {
          try {
            var data = JSON.parse(saved);
            document.getElementById('rsvp-name').value = data.name || '';
            document.getElementById('rsvp-phone').value = data.phone || '';
            var wishEl = document.getElementById('rsvp-wish');
            if (wishEl) wishEl.value = data.wish || '';
            if (data.guest_count) {
              guestCount = data.guest_count;
              var gc = document.getElementById('rsvp-guest-count');
              if (gc) gc.textContent = guestCount;
            }
          } catch (e) {}
        }
        if (attending !== null) __rsvpChoose(attending);
        else document.getElementById('rsvp-form').style.display = 'none';
      };

      // كونفيتي عند نجاح تأكيد الحضور - مطابق حرفياً لـ _RsvpSuccessView
      // بفلاتر: 20 قطعة بنفس 4 ألوان (accent/ذهبي/أبيض/accent 60%)،
      // بحجم عشوائي 5-10px، بمسار انفجار فيزيائي (زاوية للأعلى مركّزة
      // حول 90° + عجلة جاذبية تسحبها للأسفل تدريجياً - نفس معادلة
      // x=cos(angle)*speed*t, y=sin(angle)*speed*t + 0.5*g*t² بفلاتر
      // بالضبط، محسوبة هنا عند نقطتين: منتصف المسار (apex) والنهاية).
      function __rsvpConfetti() {
        var host = document.getElementById('rsvp-confetti');
        if (!host) return;
        host.innerHTML = '';
        var colors = ['var(--accent)', '#E9C46A', '#ffffff', '${_accentRgba(draft.primaryColorValue, 0.6)}'];
        var g = 260;
        for (var i = 0; i < 20; i++) {
          var piece = document.createElement('span');
          piece.className = 'confetti-piece';
          var angle = (-Math.PI / 2) + (Math.random() - 0.5) * Math.PI * 0.9;
          var speed = 90 + Math.random() * 80;
          var size = 5 + Math.random() * 5;
          var mt = 0.45, et = 1.0;
          var mx = Math.cos(angle) * speed * mt;
          var my = Math.sin(angle) * speed * mt + 0.5 * g * mt * mt;
          var ex = Math.cos(angle) * speed * et;
          var ey = Math.sin(angle) * speed * et + 0.5 * g * et * et;
          piece.style.width = size + 'px';
          piece.style.height = (size * 0.55) + 'px';
          piece.style.setProperty('--mx', mx + 'px');
          piece.style.setProperty('--my', my + 'px');
          piece.style.setProperty('--cx', ex + 'px');
          piece.style.setProperty('--cy', ey + 'px');
          piece.style.setProperty('--cr', (Math.random() * 360) + 'deg');
          piece.style.background = colors[i % colors.length];
          piece.style.animationDelay = (Math.random() * 0.1) + 's';
          host.appendChild(piece);
        }
      }

      window.__rsvpSubmit = async function (ev) {
        ev.preventDefault();
        var btn = document.getElementById('rsvp-submit-btn');
        var errBox = document.getElementById('rsvp-error');
        errBox.style.display = 'none';
        var name = document.getElementById('rsvp-name').value.trim();
        // لوحة المفاتيح العربية تكتب ٧٧٧… وهي أرقام صحيحة.
        var phone = document.getElementById('rsvp-phone').value.trim()
          .replace(/[٠-٩]/g, function (c) { return String(c.charCodeAt(0) - 0x0660); })
          .replace(/[۰-۹]/g, function (c) { return String(c.charCodeAt(0) - 0x06F0); });
        if (name.length < 2) {
          errBox.textContent = 'اكتب اسمك كامل';
          errBox.style.display = 'block';
          return false;
        }
        if (phone.length < 7 || phone.length > 15 || !/^[0-9+\\s-]+\$/.test(phone)) {
          errBox.textContent = 'تأكد من رقم الجوال';
          errBox.style.display = 'block';
          return false;
        }
        if (attending === null) {
          errBox.textContent = 'اختر الحضور أو الاعتذار أولاً';
          errBox.style.display = 'block';
          return false;
        }
        btn.disabled = true;
        btn.textContent = 'جاري الإرسال...';
        try {
          // دالة submit_rsvp (المرحلة 2 من إصلاحات الأمان): تضيف الرد أول
          // مرة وتعدّله بعدين بنفس المعرّف. قبلها كان تعديل الرد (PATCH)
          // يرجع نجاح بدون ما يتغير شي لأن الزائر ما يقدر يقرأ الصف.
          var guestCountVal = (attending && ALLOW_GUESTS) ? guestCount : null;
          var wishEl = document.getElementById('rsvp-wish');
          var wish = (ALLOW_WISH && wishEl) ? wishEl.value.trim().slice(0, 300) : null;
          var body = {
            p_slug: SLUG,
            p_response_id: (savedRowId && /^[0-9a-f-]{36}\$/i.test(savedRowId)) ? savedRowId : null,
            p_attending: attending,
            p_guest_count: guestCountVal,
            p_guest_name: name,
            p_guest_phone: phone
          };
          if (wish !== null) body.p_note = wish;
          var post = function (b) {
            if (AZ_PREVIEW) {
              return Promise.resolve(new Response(JSON.stringify('preview'), {
                status: 200, headers: { 'Content-Type': 'application/json' }
              }));
            }
            return fetch(SB_URL + '/rest/v1/rpc/submit_rsvp', {
              method: 'POST',
              headers: {
                apikey: SB_KEY,
                Authorization: 'Bearer ' + SB_KEY,
                'Content-Type': 'application/json'
              },
              body: JSON.stringify(b)
            });
          };
          var res = await post(body);
          // قاعدة بيانات لسه ما فيها دفتر التهاني: نحفظ الرد بدون التهنئة.
          if (!res.ok && wish !== null && res.status === 404) {
            delete body.p_note;
            res = await post(body);
          }
          if (!res.ok) {
            var errText = await res.text();
            console.error('RSVP: submit failed', res.status, errText);
            throw new Error('write_failed');
          }
          var newRowId = await res.json();
          var payload = { guest_count: guestCountVal };
          savedRowId = newRowId;
          __azSet(storageKey, JSON.stringify({
            id: savedRowId, name: name, phone: phone, attending: attending, guest_count: payload.guest_count,
            wish: wish || ''
          }));
          document.getElementById('rsvp-form').style.display = 'none';
          document.getElementById('rsvp-choices').style.display = 'none';
          var successBox = document.getElementById('rsvp-success');
          document.getElementById('rsvp-success-text').textContent =
            attending ? 'تم تأكيد حضوركم، شكراً لكم' : 'وصلنا اعتذاركم، شكراً لكم';
          successBox.style.display = 'flex';
          successBox.classList.add('play');
          if (attending) __rsvpConfetti();
          setTimeout(function () { __rsvpShowSaved(name, phone, attending, payload.guest_count); }, 2000);
        } catch (err) {
          // رسالة عربية بسيطة للزائر + تفاصيل تقنية بالـ Console فقط
          // (F12 -> Console) عشان يسهل تشخيص سبب الفشل الحقيقي (RLS
          // غالباً) بدل رسالة عامة ما تدل على شي.
          console.error('RSVP submit error:', err);
          errBox.textContent = 'تعذّر إرسال الرد، حاول مرة ثانية بعد شوي';
          errBox.style.display = 'block';
        } finally {
          btn.disabled = false;
          btn.textContent = attending === false ? 'إرسال الاعتذار' : 'تأكيد الحضور';
        }
        return false;
      };

      window.__rsvpShowSaved = function (name, phone, isAttending, guestCountVal) {
        var successBox = document.getElementById('rsvp-success');
        successBox.style.display = 'none';
        successBox.classList.remove('play');
        document.getElementById('rsvp-saved-title').textContent = isAttending ? 'تم تأكيد حضورك' : 'تم استلام اعتذارك';
        document.getElementById('rsvp-saved-name').textContent = name || '—';
        document.getElementById('rsvp-saved-phone').textContent = phone || '—';
        var guestRow = document.getElementById('rsvp-saved-guest-row');
        if (isAttending && ALLOW_GUESTS && guestCountVal) {
          guestRow.style.display = 'flex';
          document.getElementById('rsvp-saved-guest').textContent = guestCountVal;
        } else {
          guestRow.style.display = 'none';
        }
        var savedBox = document.getElementById('rsvp-saved');
        savedBox.style.display = 'flex';
        savedBox.classList.add('play');
      };

      document.addEventListener('DOMContentLoaded', function () {
        var saved = __azGet(storageKey);
        if (!saved) return;
        try {
          var data = JSON.parse(saved);
          savedRowId = data.id;
          attending = data.attending;
          guestCount = data.guest_count || 1;
          document.getElementById('rsvp-choices').style.display = 'none';
          document.getElementById('rsvp-form').style.display = 'none';
          __rsvpShowSaved(data.name, data.phone, data.attending, data.guest_count);
        } catch (e) {}
      });
'''
      : '';

  final giftsScript = hasGifts
      ? '''
      window.__openGifts = function () { document.getElementById('gifts-overlay').classList.add('open'); };
      window.__closeGifts = function () { document.getElementById('gifts-overlay').classList.remove('open'); };
      window.__copyGifts = async function () {
        var text = document.getElementById('gifts-text-content').innerText;
        try {
          await navigator.clipboard.writeText(text);
        } catch (e) {
          var ta = document.createElement('textarea');
          ta.value = text;
          document.body.appendChild(ta);
          ta.select();
          document.execCommand('copy');
          document.body.removeChild(ta);
        }
        var span = document.querySelector('#gifts-copy-btn span');
        var original = span.textContent;
        span.textContent = 'تم النسخ';
        setTimeout(function () { span.textContent = original; }, 1500);
      };
'''
      : '';

  return '''
  <script>
    (function () {
$rsvpScript$giftsScript$pdfScript
    })();
  </script>''';
}

// أيقونات محطات البرنامج: تُختار تلقائياً من نص الوصف بنفس الكلمات
// المفتاحية العربية المستخدمة بـ _iconForLabel بفلاتر بالضبط. ما فيه
// تطابق يرجع null فتُعرض نقطة بيضاء بسيطة بمكانها (dot-plain بالـ CSS).
String? _iconForProgramLabel(String label) =>
    programIconKind(label) == null ? null : _programIconSvg(label);

// أيقونات أضيفت مع اقتراحات البرنامج والقواعد (نفس سماكة الخط 2).
const String _iconCamera =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M4 7h3l2-3h6l2 3h3a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1Z"/><circle cx="12" cy="13" r="3.5"/></svg>';
const String _iconParking =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="3" y="3" width="18" height="18" rx="4"/><path d="M10 17V7h3a3 3 0 0 1 0 6h-3"/></svg>';

const String _iconGift =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="4" y="9" width="16" height="11" rx="1"/><path d="M4 13h16M12 9v11M8 9c-1.7 0-3-1.3-3-3s1.3-3 3-3c1.9 0 4 3 4 3s2.1-3 4-3c1.7 0 3 1.3 3 3s-1.3 3-3 3"/></svg>';
const String _iconCheckCircle =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="12" r="9"/><path d="m8.5 12.5 2.5 2.5 5-5"/></svg>';
const String _iconCopy =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></svg>';
// أيقونة زر PDF (Icons.picture_as_pdf) - مطابقة لأيقونة زر تصدير PDF بفلاتر.
const String _iconPdf =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><path d="M14 2v6h6"/>'
    '<path d="M9 15v-3h1.3a1 1 0 1 1 0 2H9m4-2v3m0-3h1.2a.8.8 0 0 1 .8.8v1.4a.8.8 0 0 1-.8.8H13m4-3h1.5M17 15v-3"/></svg>';
// تأكيد الحضور: سأحضر = صح داخل دائرة (نفس أيقونة زر «الحضور» بالشريط)،
// وأعتذر = X خفيفة داخل دائرة. نفس سماكة الخط لكل أيقونات الصفحة.
const String _iconRsvpYes = _iconCheckCircle;
// قاعدة المنع: علامة المنع المعروفة (دائرة وخط مائل) والرسمة داخلها، مع
// فراغ حول الخط عشان ما يتداخل مع الرسمة. كلها بخط وحد وبلون الدعوة. بدل الشارة الحمراء الصغيرة
// اللي كانت فوق الأيقونة.
String _noIcon(String svg) {
  final open = svg.indexOf('>');
  final close = svg.lastIndexOf('</svg>');
  final inner = (open < 0 || close < open) ? '' : svg.substring(open + 1, close);
  return '<svg class="no-ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" '
      'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
      '<mask id="az-no-cut"><rect width="24" height="24" fill="#fff" stroke="none"/>'
      '<path d="M5 5 19 19" stroke="#000" stroke-width="3.6"/></mask>'
      '<g mask="url(#az-no-cut)"><g transform="translate(4.08 4.08) scale(.66)" stroke-width="2.73">$inner</g></g>'
      '<circle cx="12" cy="12" r="10"/><path d="M5 5 19 19"/></svg>';
}
// واتساب بخط (فقاعة دائرية) بنفس سماكة باقي الأيقونات، بدون شعار واتساب الرسمي.
const String _iconWhatsappLine =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M20.5 11.6a8.4 8.4 0 0 1-12.4 7.4L3.5 20.5l1.6-4.4a8.4 8.4 0 1 1 15.4-4.5Z"/><path d="M9 10.5h6M9 13.5h4"/></svg>';
const String _iconRsvpNo =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="12" r="9"/><path d="m9.5 9.5 5 5M14.5 9.5l-5 5"/></svg>';
// تلميح الضغط لتشغيل الفيديو (Icons.play_arrow_rounded) وتلميح السكرول
// (Icons.keyboard_arrow_down) فوق الغلاف - مطابقة لـ _TapHint/_ScrollHint.
const String _iconPlay =
    '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7Z"/></svg>';
const String _iconChevronDown =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="m6 9 6 6 6-6"/></svg>';

String _buildEventInfoCard({required String icon, required String label, required String value}) {
  return '''
  <div class="event-info-card">
    <div class="info-icon">$icon</div>
    <div class="info-text">
      <div class="info-label">${_esc(label)}</div>
      <div class="info-value">${_esc(value)}</div>
    </div>
  </div>''';
}

const String _iconLocation =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M12 22s7-7.58 7-12a7 7 0 1 0-14 0c0 4.42 7 12 7 12Z"/><circle cx="12" cy="10" r="2.5"/></svg>';
const String _iconCalendar =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M8 3v4M16 3v4M3 10h18"/></svg>';
const String _iconClock =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.5 2"/></svg>';
const String _iconMap =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="m9 20-6 2V6l6-2 6 2 6-2v16l-6 2-6-2Zm0 0V4m6 18V6"/></svg>';

/// -------- خطوط "تصميم العنوان" (Dingbat Fonts) الخمسة - lib/models/
/// title_design_fonts.dart - مستضافة عام على Supabase Storage (باكت
/// text_design، وتنتقل لـ R2 مع باقي الملفات لما يتفعّل). @font-face يُضاف فقط لو الدعوة فعلاً تستخدم أحد هالخمسة
/// (draft.titleDesignFontFamily) - ما نحمّل خط ما نحتاجه. --------
const Map<String, String> _titleDesignFontPaths = {
  'TitleDesignBasmala': 'TitleDesignBasmala/Regular.ttf',
  'TitleDesignShukr': 'TitleDesignShukr/Regular.ttf',
  'TitleDesignHanadi': 'TitleDesignHanadi/Regular.ttf',
  'TitleDesignSahabatMatar': 'TitleDesignSahabatMatar/Regular.ttf',
  'TitleDesignKholood': 'TitleDesignKholood/Regular.ttf',
};

String _titleDesignFontFaceCss(InvitationDraft draft) {
  final family = draft.titleDesignFontFamily;
  if (family == null || family.isEmpty) return '';
  final path = _titleDesignFontPaths[family];
  if (path == null) return '';
  final url = PublicEndpoints.publicFileUrl('text_design', path);
  return '''@font-face {
      font-family: '$family';
      src: url('$url') format('truetype');
      font-display: swap;
    }''';
}

/// -------- خطوط Google Fonts --------
/// إصلاح: كانت السلة (requested) تجمع فقط خطوط الأسماء/العناوين/النص
/// العام، وما تتضمن خطوط عناصر "الأحرف/العناصر المتحركة فوق الفيديو"
/// (overlayElements) - فلو أحد هالعناصر يستخدم خط Google (مو خط محلي)،
/// ما ينحقن له <link> إطلاقاً، والمتصفح يرجع صامتاً لـTajawal بغض النظر
/// عن أي خط تم اختياره فعلياً - هذا بالضبط سبب "الخط ما يتغير" بهذا القسم.
String _googleFontsLinkTag(InvitationDraft draft) {
  final requested = {
    draft.namesFontFamily,
    draft.titlesFontFamily,
    draft.bodyFontFamily,
    ...draft.overlayElements.map((e) => e.fontFamily),
    'Tajawal',
  };
  final googleFonts = requested.where((f) => FontCatalog.availableGoogleFonts.contains(f)).toList();
  if (googleFonts.isEmpty) return '';

  final families = googleFonts.map((f) => 'family=${f.replaceAll(' ', '+')}:wght@400;600;700').join('&');
  return '<link rel="preconnect" href="https://fonts.googleapis.com">\n'
      '  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>\n'
      '  <link href="https://fonts.googleapis.com/css2?$families&display=swap" rel="stylesheet">';
}

/// يحوّل مفتاح المحاذاة المحفوظ ('right'|'center'|'left'|'justify') لقيمة
/// CSS مطابقة تماماً لـ_textAlignFromKey بملف detail_sections.dart بفلاتر -
/// أي قيمة غير معروفة ترجع بأمان لـcenter بدل ما تكسر التنسيق.
String _cssTextAlign(String key) {
  switch (key) {
    case 'right':
      return 'right';
    case 'left':
      return 'left';
    case 'justify':
      return 'justify';
    case 'center':
    default:
      return 'center';
  }
}

String _cssFontStack(String fontFamily) {
  if (FontCatalog.availableGoogleFonts.contains(fontFamily) || FontCatalog.localFontFamilies.contains(fontFamily)) {
    return "'$fontFamily', 'Tajawal', sans-serif";
  }
  return "'Tajawal', sans-serif";
}

/// -------- خطوط محلية (Al-Awwal، Saudi، Haya... إلخ - انظر
/// lib/theme/app_fonts.dart::localFontFamilies) --------
/// هذي الخطوط رفعها المستخدم بنفسه وغير موجودة على Google Fonts إطلاقاً،
/// وفلاتر يشحنها مرفقة بالتطبيق (pubspec.yaml). صفحة الـ HTML المُصدَّرة
/// مستقلة تماماً (مرفوعة على Supabase Storage بدون أي علاقة بملفات
/// التطبيق)، فلازم تُضمَّن بايتات الخط نفسها بداخل الصفحة (base64) وإلا
/// المتصفح يرجع تلقائياً لخط افتراضي (Tajawal) وتختلف الخطوط عن التصميم
/// الفعلي بفلاتر - هذا بالضبط سبب "عدم تشابه الخطوط" المُبلَّغ عنه.
///
/// نُضمِّن فقط الخط (أو الخطوط) المستخدمة فعلياً بهذي الدعوة بالذات
/// (namesFontFamily/titlesFontFamily/bodyFontFamily) - مو كل الخطوط
/// المحلية الـ25 دفعة وحدة، حتى يضل حجم صفحة الدعوة معقول.
class _LocalFontFile {
  final String asset;
  final int weight;
  final String style;
  const _LocalFontFile(this.asset, this.weight, {this.style = 'normal'});
}

const Map<String, List<_LocalFontFile>> _localFontAssets = {
  'Al-Awwal': [
    _LocalFontFile('assets/fonts/Al-Awwal/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Al-Awwal/Bold.ttf', 700),
  ],
  'Saudi': [
    _LocalFontFile('assets/fonts/Saudi/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Saudi/Bold.ttf', 700),
  ],
  'Ah Manal': [
    _LocalFontFile('assets/fonts/Ah Manal/Light.ttf', 300),
    _LocalFontFile('assets/fonts/Ah Manal/Medium.ttf', 500),
    _LocalFontFile('assets/fonts/Ah Manal/Bold.ttf', 700),
    _LocalFontFile('assets/fonts/Ah Manal/Black.ttf', 900),
  ],
  'Haya': [
    _LocalFontFile('assets/fonts/Haya/Thin.otf', 100),
    _LocalFontFile('assets/fonts/Haya/Regular.otf', 400),
    _LocalFontFile('assets/fonts/Haya/Bold.otf', 700),
    _LocalFontFile('assets/fonts/Haya/ExtraBold.otf', 800),
    _LocalFontFile('assets/fonts/Haya/Black.otf', 900),
  ],
  'Lafeef': [
    _LocalFontFile('assets/fonts/Lafeef/Air.otf', 200),
    _LocalFontFile('assets/fonts/Lafeef/Light.otf', 300),
    _LocalFontFile('assets/fonts/Lafeef/Regular.otf', 400),
    _LocalFontFile('assets/fonts/Lafeef/Bold.otf', 700),
    _LocalFontFile('assets/fonts/Lafeef/Fat.otf', 900),
  ],
  'Zaatar': [
    _LocalFontFile('assets/fonts/Zaatar/Regular.otf', 400),
    _LocalFontFile('assets/fonts/Zaatar/Bold.otf', 700),
    _LocalFontFile('assets/fonts/Zaatar/Black.otf', 900),
  ],
  'Al-Mohanad': [
    _LocalFontFile('assets/fonts/Al-Mohanad/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Al-Mohanad/Bold.ttf', 700),
  ],
  'Amoshref Naskh': [_LocalFontFile('assets/fonts/Amoshref Naskh/Regular.ttf', 400)],
  'Amoshref Thuluth': [_LocalFontFile('assets/fonts/Amoshref Thuluth/Regular.ttf', 400)],
  'Tharwat Emara Ruqaa': [_LocalFontFile('assets/fonts/Tharwat Emara Ruqaa/Regular.ttf', 400)],
  'Decotype Thuluth': [_LocalFontFile('assets/fonts/Decotype Thuluth/Regular.ttf', 400)],
  'MJ King': [_LocalFontFile('assets/fonts/MJ King/Regular.ttf', 400)],
  'MJ Ramollah': [_LocalFontFile('assets/fonts/MJ Ramollah/Regular.ttf', 400)],
  'Alarabiya': [_LocalFontFile('assets/fonts/Alarabiya/Regular.ttf', 400)],
  'Dima Naskh': [_LocalFontFile('assets/fonts/Dima Naskh/Regular.ttf', 400)],
  'NT Panorama Naskh': [_LocalFontFile('assets/fonts/NT Panorama Naskh/Regular.otf', 400)],
  'Dima Shekasteh': [_LocalFontFile('assets/fonts/Dima Shekasteh/Regular.ttf', 400)],
  'B-Kidnap': [_LocalFontFile('assets/fonts/B-Kidnap/Regular.ttf', 400)],
  'Typokar': [_LocalFontFile('assets/fonts/Typokar/Regular.ttf', 400)],
  'Alkhansaa': [_LocalFontFile('assets/fonts/Alkhansaa/Regular.ttf', 400)],
  'Alyamani': [_LocalFontFile('assets/fonts/Alyamani/Regular.otf', 400)],
  'Maraya': [_LocalFontFile('assets/fonts/Maraya/Regular.otf', 400)],
  'Nihaya': [_LocalFontFile('assets/fonts/Nihaya/Regular.otf', 400)],
  'Safwan': [_LocalFontFile('assets/fonts/Safwan/Regular.otf', 400)],
  'Thaher': [_LocalFontFile('assets/fonts/Thaher/Regular.otf', 400)],
  'SirajLetters': [_LocalFontFile('assets/fonts/SirajLetters/Regular.ttf', 400)],
  // خطوط "الأحرف" الإضافية (مونوغرام) - تدعم العربي والإنجليزي معاً
  'SirajLetters2': [_LocalFontFile('assets/fonts/SirajLetters2/Regular.ttf', 400)],
  'SirajLetters3': [_LocalFontFile('assets/fonts/SirajLetters3/Regular.ttf', 400)],

  // -------- إصلاح: الخطوط التالية مسجَّلة بـpubspec.yaml (فتظهر صح
  // بالفلاتر) لكنها كانت ناقصة من هذا الجدول، فتصدير HTML كان يتجاهلها
  // بصمت (usedFamilies.where(_localFontAssets.containsKey)) ويرجع
  // للخط الاحتياطي Tajawal - هذا بالضبط سبب اختلاف الخط بين التصميم
  // والصفحة المنشورة. --------
  'Shafigh Bakh Thin': [_LocalFontFile('assets/fonts/Shafigh Bakh Thin/Regular.ttf', 400)],
  'Al Qassam': [
    _LocalFontFile('assets/fonts/Al Qassam/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Al Qassam/Bold.ttf', 700),
    _LocalFontFile('assets/fonts/Al Qassam/Extended.ttf', 800),
  ],
  'Etab Plus': [_LocalFontFile('assets/fonts/Etab Plus/Regular.ttf', 400)],
  'Medad Sony': [_LocalFontFile('assets/fonts/Medad Sony/Regular.ttf', 400)],
  'Ping AR': [
    _LocalFontFile('assets/fonts/Ping AR/Bold.otf', 700),
    _LocalFontFile('assets/fonts/Ping AR/Black.otf', 900),
  ],
  'Qahwa Arabic': [
    _LocalFontFile('assets/fonts/Qahwa Arabic/Bold.otf', 700),
    _LocalFontFile('assets/fonts/Qahwa Arabic/Black.otf', 900),
  ],
  'Mocha Yemen': [_LocalFontFile('assets/fonts/Mocha Yemen/Regular.otf', 400)],
  'Zain PC': [_LocalFontFile('assets/fonts/Zain PC/Regular.ttf', 400)],
  'Zain PC V2': [_LocalFontFile('assets/fonts/Zain PC V2/Regular.ttf', 400)],
  'Diwan Thuluth': [_LocalFontFile('assets/fonts/Diwan Thuluth/Regular.ttf', 400)],
  'MCS Diwan Jaly': [_LocalFontFile('assets/fonts/MCS Diwan Jaly/Regular.ttf', 400)],
  'Ma3shooqi': [_LocalFontFile('assets/fonts/Ma3shooqi/Regular.otf', 400)],
  'Sahlab': [_LocalFontFile('assets/fonts/Sahlab/Regular.otf', 400)],
  'Ara Etab Al Monee': [
    _LocalFontFile('assets/fonts/Ara Etab Al Monee/Medium.otf', 500),
    _LocalFontFile('assets/fonts/Ara Etab Al Monee/Bold.otf', 700),
  ],
  'Aref Ruqaa Swashes': [_LocalFontFile('assets/fonts/Aref Ruqaa Swashes/Bold.ttf', 700)],
  'Lifta Swash': [_LocalFontFile('assets/fonts/Lifta Swash/Regular.otf', 400)],
  'Mohawla': [_LocalFontFile('assets/fonts/Mohawla/Regular.otf', 400)],
  'Bushra': [_LocalFontFile('assets/fonts/Bushra/Medium.otf', 500)],
  'Sahara': [_LocalFontFile('assets/fonts/Sahara/Bold.otf', 700)],
  'Thick Naskh Swash': [_LocalFontFile('assets/fonts/Thick Naskh Swash/Regular.otf', 400)],
  'AZ Topaz': [_LocalFontFile('assets/fonts/AZ Topaz/Regular.ttf', 400)],
  'Azahar': [
    _LocalFontFile('assets/fonts/Azahar/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Azahar/Black.ttf', 900),
  ],
  'Azahar Display': [
    _LocalFontFile('assets/fonts/Azahar Display/Regular.otf', 400),
    _LocalFontFile('assets/fonts/Azahar Display/Bold.otf', 700),
  ],
  'Amira Typo': [_LocalFontFile('assets/fonts/Amira Typo/Regular.ttf', 400)],
  'Tajarib Taweel': [
    _LocalFontFile('assets/fonts/Tajarib Taweel/Regular.otf', 400),
    _LocalFontFile('assets/fonts/Tajarib Taweel/Medium.otf', 500),
    _LocalFontFile('assets/fonts/Tajarib Taweel/Bold.otf', 700),
  ],
  'Ghadim': [_LocalFontFile('assets/fonts/Ghadim/Regular.ttf', 400)],
  'Lama': [_LocalFontFile('assets/fonts/Lama/Regular.ttf', 400)],
  'Medad Pronz': [_LocalFontFile('assets/fonts/Medad Pronz/Regular.ttf', 400)],
  'Metras': [_LocalFontFile('assets/fonts/Metras/Bold.ttf', 700)],
  'NaN SuperX Serif': [_LocalFontFile('assets/fonts/NaN SuperX Serif/Bold.ttf', 700)],
  'R Mohammed': [
    _LocalFontFile('assets/fonts/R Mohammed/Italic.otf', 400, style: 'italic'),
    _LocalFontFile('assets/fonts/R Mohammed/Bold.otf', 700),
    _LocalFontFile('assets/fonts/R Mohammed/BlackExtra.otf', 900),
  ],
  'Lustouus': [_LocalFontFile('assets/fonts/Lustouus/Bold.otf', 700)],
  'Sultan Display': [
    _LocalFontFile('assets/fonts/Sultan Display/Regular.ttf', 400),
    _LocalFontFile('assets/fonts/Sultan Display/Italic.ttf', 400, style: 'italic'),
  ],
  'Tafran Geometric': [_LocalFontFile('assets/fonts/Tafran Geometric/Regular.otf', 400)],
  'The Originals': [_LocalFontFile('assets/fonts/The Originals/Regular.ttf', 400)],
  'Zeyada Arabic': [_LocalFontFile('assets/fonts/Zeyada Arabic/Regular.ttf', 400)],
  'Zeyada Arabic Condensed': [_LocalFontFile('assets/fonts/Zeyada Arabic Condensed/Regular.otf', 400)],
  'Bree Arabic': [_LocalFontFile('assets/fonts/Bree Arabic/Regular.otf', 400)],
  'Cairo Stories and Tales': [_LocalFontFile('assets/fonts/Cairo Stories and Tales/Regular.ttf', 400)],
  'InstaArabi': [_LocalFontFile('assets/fonts/InstaArabi/Regular.ttf', 400)],
  'Zain Tufuli': [_LocalFontFile('assets/fonts/Zain Tufuli/Regular.ttf', 400)],
};

final Map<String, String> _localFontBase64Cache = {};

Future<String> _localFontFacesCss(InvitationDraft draft) async {
  final usedFamilies = {
    draft.namesFontFamily,
    draft.titlesFontFamily,
    draft.bodyFontFamily,
    ...draft.overlayElements.map((e) => e.fontFamily),
  }.where((f) => _localFontAssets.containsKey(f)).toSet();
  if (usedFamilies.isEmpty) return '';

  final blocks = <String>[];
  for (final family in usedFamilies) {
    for (final file in _localFontAssets[family]!) {
      try {
        // كاش بالذاكرة: المعاينة تعيد توليد الصفحة مع كل تعديل، فما نعيد
        // قراءة وترميز نفس ملف الخط كل مرة.
        final b64 = _localFontBase64Cache[file.asset] ??= await () async {
          return base64Encode(await loadLocalFontAsset(file.asset));
        }();
        final format = file.asset.toLowerCase().endsWith('.otf') ? 'opentype' : 'truetype';
        final mime = format == 'opentype' ? 'font/otf' : 'font/ttf';
        blocks.add('''@font-face {
      font-family: '$family';
      src: url('data:$mime;base64,$b64') format('$format');
      font-weight: ${file.weight};
      font-style: ${file.style};
      font-display: swap;
    }''');
      } catch (_) {
        // لو تعذّر تحميل ملف الخط (نادراً) نتجاهله بدل ما نكسر تصدير
        // الصفحة كاملة - باقي الخطوط تكمل عملها طبيعي.
      }
    }
  }
  return blocks.join('\n    ');
}

/// الإضاءة النسبية للون (WCAG)، من 0 (أسود) إلى 1 (أبيض).
double _luminance(int colorValue) {
  double ch(int v) {
    final c = v / 255.0;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final rgb = colorValue & 0xFFFFFF;
  return 0.2126 * ch((rgb >> 16) & 0xFF) + 0.7152 * ch((rgb >> 8) & 0xFF) + 0.0722 * ch(rgb & 0xFF);
}

/// نسبة التباين بين لونين (1 لين 21).
double _contrast(int a, int b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const _kInkDark = 0xFF2B1B24;

/// لون نص واضح فوق خلفية بلون [bg]: أبيض، أو غامق لو الخلفية فاتحة.
String _onColor(int bg) => _contrast(bg, 0xFFFFFFFF) >= _contrast(bg, _kInkDark) ? '#fff' : _toHex(_kInkDark);

/// لون أيقونة الزر الذهبي البارز بالشريط: لون الدعوة لو واضح على الذهبي،
/// وإلا بني غامق (قالب لونه ذهبي كانت الكاميرا تختفي فيه).
String _onGold(InvitationDraft d) {
  const gold = 0xFFCFA34E;
  for (final c in [d.primaryColorValue, d.textColorValue, d.accentDetailColorValue]) {
    if (_contrast(c, gold) >= 3.2) return _toHex(c);
  }
  return '#3B2410';
}

String _toHex(int colorValue) {
  final rgb = colorValue & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

String _accentRgba(int colorValue, double opacity) {
  final rgb = colorValue & 0xFFFFFF;
  final r = (rgb >> 16) & 0xFF;
  final g = (rgb >> 8) & 0xFF;
  final b = rgb & 0xFF;
  return 'rgba($r, $g, $b, $opacity)';
}

String _jsEsc(String input) {
  return input.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', '\\n').replaceAll('"', '\\"');
}

/// رقم واتساب صاحب الدعوة بصيغة wa.me: يقبل الأرقام العربية، ويضيف مفتاح
/// الدولة للرقم المحلي (اليمني 7xxxxxxxx، والسعودي 05xxxxxxxx أو 5xxxxxxxx).
String _whatsappDigits(String? raw) {
  var d = (raw ?? '')
      .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
      })
      .replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 10 && d.startsWith('05')) return '966${d.substring(1)}';
  if (d.length == 9 && d.startsWith('5')) return '966$d';
  if (d.length == 9 && d.startsWith('7')) return '967$d';
  return d;
}

/// رابط الخريطة كما يفتحه المتصفح. الملصوق من «مشاركة» ممكن يكون معه اسم
/// المكان، والمكتوب بدون https:// كان يفتح صفحة غير موجودة على نطاق الدعوة.
/// '' = ما فيه رابط صالح (الزر ما يظهر).
String _mapLink(String? raw) {
  final t = (raw ?? '').trim();
  if (t.isEmpty) return '';
  final full = RegExp(r'https?://\S+', caseSensitive: false).firstMatch(t);
  if (full != null) return full[0]!;
  if (t.startsWith('geo:')) return t;
  if (RegExp(r'^[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/\S*)?$').hasMatch(t)) return 'https://$t';
  return '';
}

String _esc(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

/// CSS إضافي لوضع المعاينة: عند [instant] تظهر الأقسام والخط الزمني
/// بحالتها النهائية فوراً (نفس الشكل تماماً، بدون حركة الدخول فقط).
String _previewHeadExtras({required bool instant}) {
  if (!instant) return '';
  return """<style>
    .section-shell, .timeline-dot, .timeline-line-fill, .timeline-card {
      opacity: 1 !important;
      transform: none !important;
      transition: none !important;
      animation: none !important;
    }
    .timeline-line-fill { height: 100% !important; }
  </style>""";
}

/// يرجّع السكرول لموضعه السابق بعد كل تحديث للمعاينة، ويبلّغ التطبيق
/// بموضع السكرول الحالي (عشان التحديث الجاي يرجع لنفس المكان).
String _previewBridgeScript(double scrollY) {
  final y = scrollY.isFinite && scrollY > 0 ? scrollY.round() : 0;
  return """<script>
    (function () {
      function send(msg) {
        try {
          if (window.AzPreview && window.AzPreview.postMessage) {
            window.AzPreview.postMessage(msg);
          } else if (window.parent && window.parent !== window) {
            window.parent.postMessage({ azPreview: msg }, '*');
          }
        } catch (e) {}
      }
      var pending = false;
      window.addEventListener('scroll', function () {
        if (pending) return;
        pending = true;
        requestAnimationFrame(function () {
          pending = false;
          send('scroll:' + Math.round(window.pageYOffset || 0));
        });
      }, { passive: true });
      var target = $y;
      function restore() {
        if (target > 0) window.scrollTo(0, target);
        send('ready');
      }
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', restore);
      } else {
        restore();
      }
      // الصور تكبّر الصفحة بعد التحميل: لو الموضع انقصّ قبلها نكمّله.
      window.addEventListener('load', function () {
        if (target > 0 && (window.pageYOffset || 0) < target - 4) window.scrollTo(0, target);
      });
    })();
  </script>""";
}

/// -------- بطاقة الطباعة (زر PDF): بطاقة وحدة بصفحة A4 وحدة بخلفية القالب،
/// بدل طباعة الصفحة الطويلة كلها. مخفية على الشاشة تماماً، وتظهر بس داخل
/// @media print. ما فيها عداد ولا حضور ولا خريطة ولا هدايا ولا QR. --------
String _buildPrintCard(InvitationDraft draft, PlanLimits limits, _Sty st) {
  final names = _cssFontStack(draft.namesFontFamily);
  final body = _cssFontStack(draft.bodyFontFamily);
  final titles = _cssFontStack(draft.titlesFontFamily);
  // البطاقة بيضاء: لو لون نص الدعوة فاتح (قالب داكن) نستخدم حبر غامق.
  final ink = _contrast(draft.textColorValue, 0xFFFFFFFF) >= 3 ? 'var(--text)' : _toHex(_kInkDark);
  final parts = <String>[];

  final hasTitleDesign =
      (draft.titleDesignFontFamily ?? '').isNotEmpty && (draft.titleDesignChar ?? '').isNotEmpty;
  if (hasTitleDesign) {
    parts.add('<div class="prc-title-d" style="font-family: \'${_esc(draft.titleDesignFontFamily!)}\';">'
        '${_esc(draft.titleDesignChar!)}</div>');
  } else if (draft.titleText.trim().isNotEmpty) {
    parts.add('<div class="prc-title" style="font-family: $titles;">${_esc(draft.titleText)}</div>');
  }
  if (draft.welcomeNoteText.trim().isNotEmpty) {
    parts.add('<div class="prc-welcome" style="font-family: $body;">${_esc(draft.welcomeNoteText.trim())}</div>');
  }
  if (draft.hostIntroText.trim().isNotEmpty) {
    parts.add('<div class="prc-intro">${_esc(draft.hostIntroText)}</div>');
  }
  final f1 = draft.hostFamilyLine1.trim(), f2 = draft.hostFamilyLine2.trim();
  if (f1.isNotEmpty || f2.isNotEmpty) {
    final lines = <String>[
      if (f1.isNotEmpty) '<div>${_esc(f1)}</div>',
      if (f1.isNotEmpty && f2.isNotEmpty) '<div>&amp;</div>',
      if (f2.isNotEmpty) '<div>${_esc(f2)}</div>',
    ];
    parts.add('<div class="prc-family" style="font-family: $names;">${lines.join()}</div>');
  }
  if (draft.attendanceNoteText.trim().isNotEmpty) {
    parts.add('<div class="prc-attend">${_esc(draft.attendanceNoteText)}</div>');
  }
  if (draft.closingNamesText.trim().isNotEmpty) {
    parts.add('<div class="prc-closing" style="font-family: $names;">${_esc(draft.closingNamesText)}</div>');
    if (draft.extraNoteText.trim().isNotEmpty) {
      parts.add('<div class="prc-extra">${_esc(draft.extraNoteText)}</div>');
    }
  }
  final venueNote = (draft.venueSectionNoteText ?? '').trim();
  if (venueNote.isNotEmpty) parts.add('<div class="prc-vnote">${_esc(venueNote)}</div>');

  // صف المعلومات: اليوم والتاريخ، الساعة، القاعة.
  final cells = <String>[];
  String cell(String icon, String label, String value) =>
      '<td><div class="prc-ic">$icon</div><div class="prc-lbl">${_esc(label)}</div><div class="prc-val">$value</div></td>';
  final date = draft.eventDate;
  if (date != null) {
    cells.add(cell(_iconCalendar, 'اليوم والتاريخ',
        '${_esc(DateFormat('EEEE', 'ar').format(date))}<br>${_esc(DateFormat('d MMMM yyyy', 'ar').format(date))}'));
    cells.add(cell(_iconClock, 'الساعة', _esc(DateFormat('h:mm a', 'ar').format(date))));
  }
  final venue = (draft.locationText ?? '').trim();
  if (venue.isNotEmpty) cells.add(cell(_iconLocation, 'القاعة', _esc(venue)));
  if (cells.isNotEmpty) {
    parts.add('<table class="prc-info"><tr>${cells.join('<td class="prc-gap"></td>')}</tr></table>');
  }

  // البرنامج والتعليمات بنفس حدود الباقة حق _sectionDInner، وبس لو قسمهم
  // (D) ظاهر بالدعوة: صاحب الدعوة اللي مخفيهم ما يبيهم ينطبعون.
  final showProgram = draft.enabledSectionsInOrder.any((s) => s.type == SectionType.sectionD);
  var items = !showProgram
      ? <ProgramItem>[]
      : draft.programItems.where((e) => e.time.trim().isNotEmpty || e.label.trim().isNotEmpty).toList();
  var rules = !showProgram ? <String>[] : draft.rulesList.where((r) => r.trim().isNotEmpty).toList();
  final maxItems = limits.maxProgramItems;
  if (maxItems != null && items.length > maxItems) items = items.take(maxItems).toList();
  final maxRules = limits.maxRulesLines;
  if (maxRules != null && rules.length > maxRules) rules = rules.take(maxRules).toList();
  final cols = <String>[];
  if (items.isNotEmpty) {
    final rows = items.map((e) => '<div class="prc-prog-row">'
        '<span class="prc-prog-l">${_esc(e.label)}</span>'
        '${e.time.trim().isEmpty ? '' : '<span class="prc-prog-t">${_esc(e.time)}</span>'}</div>').join();
    cols.add('<td class="prc-col"><div class="prc-h">برنامج الحفل</div><div class="prc-program">$rows</div></td>');
  }
  if (rules.isNotEmpty) {
    final rows = rules.map((r) {
      final ic = _ruleIcon(r);
      return '<div class="prc-rule"><span class="prc-rule-ic">${ic.no ? _noIcon(ic.svg) : ic.svg}</span>'
          '<span>${_esc(r)}</span></div>';
    }).join();
    cols.add('<td class="prc-col"><div class="prc-h">التعليمات</div><div class="prc-rules">$rows</div></td>');
  }
  if (cols.isNotEmpty) {
    parts.add('<table class="prc-cols${cols.length == 1 ? ' prc-one' : ''}"><tr>${cols.join()}</tr></table>');
  }

  if (!limits.hideWatermark) parts.add('<div class="prc-mark">صنع بواسطة عزّامة</div>');

  var bg = (draft.sectionBackgroundImage['sectionA'] ?? '').trim();
  if (bg.isEmpty) bg = (draft.backgroundImagePath ?? '').trim();
  final bgImg = bg.isEmpty ? '' : '<img class="prc-bg" src="${_esc(bg)}" alt="">';

  return '''
  <div id="print-card" aria-hidden="true" style="--prc-ink: $ink; font-family: $body;">
    $bgImg
    <div class="prc-card">${parts.join()}</div>
  </div>''';
}

/// CSS بطاقة الطباعة: مخفية على الشاشة، وتظهر لوحدها بالطباعة.
String _printCardCss() => '''
    #print-card { display: none; }
    #print-card { background: var(--bg); color: var(--prc-ink); direction: rtl; }
    #print-card .prc-bg { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; object-position: center top; }
    #print-card .prc-card { position: absolute; left: 22mm; right: 22mm; top: 38mm; background: rgba(255,255,255,.94);
      border-radius: 9mm; padding: 9mm 12mm 7mm; text-align: center; direction: rtl; box-sizing: border-box; }
    #print-card .prc-card > * { margin: 0; }
    #print-card .prc-title-d { font-size: 86pt; line-height: 1.05; color: var(--accent); }
    #print-card .prc-title { font-size: 30pt; font-weight: 700; line-height: 1.3; color: var(--accent); }
    #print-card .prc-welcome { font-size: 19.5pt; font-weight: 700; line-height: 1.6; white-space: pre-line; margin-top: 2mm; }
    #print-card .prc-intro { font-size: 13.5pt; line-height: 1.6; margin-top: 2mm; }
    #print-card .prc-family { font-size: 33pt; line-height: 1.7; color: var(--accent); }
    #print-card .prc-attend { font-size: 14pt; line-height: 1.6; }
    #print-card .prc-closing { font-size: 52pt; line-height: 1.6; color: var(--accent); }
    #print-card .prc-extra { font-size: 12pt; line-height: 1.5; }
    #print-card .prc-vnote { font-size: 13.5pt; line-height: 1.6; color: #77707a; margin-top: 2mm; }
    #print-card table { border-collapse: separate; border-spacing: 0; width: 100%; table-layout: fixed; }
    #print-card .prc-info { margin-top: 4mm; }
    #print-card .prc-info td { border: .3mm solid var(--accent); border-radius: 4mm; padding: 2.5mm 1.5mm; vertical-align: top; }
    #print-card .prc-info td.prc-gap { border: 0; width: 3mm; padding: 0; }
    #print-card .prc-ic { width: 6mm; height: 6mm; margin: 0 auto 1mm; color: var(--accent); }
    #print-card .prc-ic svg, #print-card .prc-rule-ic svg { width: 100%; height: 100%; display: block; }
    #print-card .prc-lbl { font-size: 8.5pt; color: #77707a; }
    #print-card .prc-val { font-size: 12.5pt; font-weight: 700; line-height: 1.45; }
    #print-card .prc-cols { margin-top: 5mm; }
    #print-card .prc-col { vertical-align: top; padding: 0 4mm; }
    #print-card .prc-cols td.prc-col:first-child { border-left: .3mm solid var(--accent); }
    #print-card .prc-cols.prc-one td.prc-col { border-left: 0; }
    #print-card .prc-h { font-size: 12.5pt; font-weight: 700; color: var(--accent); margin-bottom: 2mm; }
    #print-card .prc-prog-row { font-size: 11.5pt; line-height: 1.7; }
    #print-card .prc-prog-t { color: var(--accent); font-weight: 700; margin-right: 2mm; }
    #print-card .prc-rule { font-size: 11.5pt; line-height: 1.6; display: flex; align-items: center; justify-content: center; gap: 2mm; }
    #print-card .prc-rule-ic { flex: none; width: 5mm; height: 5mm; color: var(--accent); }
    #print-card .prc-mark { font-size: 7.5pt; color: #8a838d; margin-top: 5mm; }
''';
