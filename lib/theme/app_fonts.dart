import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';
import '../models/overlay_element.dart' show lettersFontFamilies;

/// تصنيف واحد من تصنيفات الخطوط المحلية (يطابق تصنيف حزمة الخطوط
/// المرفوعة بالضبط) - كل تصنيف له عنوان عربي واضح يظهر بقائمة اختيار
/// الخط (نافذة الاختيار السفلية بـ_FontDropdown)، وقائمة أسماء عائلات
/// الخطوط المسجَّلة ضمنه.
class FontCategory {
  final String label;
  final List<String> families;
  const FontCategory({required this.label, required this.families});
}

/// خطوط عربية مختارة يدوياً (مقروءة وتناسب دعوات المناسبات).
/// الأدمن/المستخدم يختار خط منفصل لكل دور: الأسماء البارزة، العناوين، النصوص.
class AppFonts {
  AppFonts._();

  static const List<String> availableGoogleFonts = [
    'Tajawal',
    'Almarai',
    'Cairo',
    'Amiri',
    'Lateef',
    'Reem Kufi',
    'Lalezar',
    'Changa',
    'Markazi Text',
    'Rakkas',
    'El Messiri',
    'Harmattan',
    'IBM Plex Sans Arabic',
    'Noto Kufi Arabic',
    'Aref Ruqaa',
    'Mada',
    'Jomhuria',
  ];

  /// خطوط محلية رفعها المستخدم بنفسه (غير متوفرة على Google Fonts إطلاقاً)
  /// - مُسجَّلة بـpubspec.yaml وتُشحن مع التطبيق.
  ///
  /// مقسّمة إلى 6 تصنيفات تطابق بالضبط تصنيف حزمة الخطوط المرفوعة (كل
  /// تصنيف = مجلد مستقل بالحزمة)، وتظهر بنفس هذا التقسيم بقائمة اختيار
  /// الخط (نافذة الاختيار السفلية). ملاحظة: تصنيف "تصاميم عبارات جاهزة"
  /// بالحزمة الأصلية غير مُدرج هنا عمداً لأنه خاص بميزة منفصلة تماماً
  /// (معرض "اختر تصميم للعنوان" - انظر lib/models/title_design_fonts.dart)،
  /// وكذلك خطوط "الأحرف" (المونوغرام - [lettersFontFamilies]) غير مُدرجة
  /// هنا لنفس السبب (ميزة مستقلة، مو نص حر).
  static const List<FontCategory> localCategories = [
    FontCategory(
      label: 'نسخ كلاسيكي للنصوص',
      families: [
        'Al-Awwal',
        'Saudi',
        'Haya',
        'Al-Mohanad',
        'Amoshref Naskh',
        'Dima Naskh',
        'Alyamani',
        'Safwan',
        'NT Panorama Naskh',
        'Shafigh Bakh Thin',
      ],
    ),
    FontCategory(
      label: 'عصري بسيط',
      families: [
        'Al Qassam',
        'Etab Plus',
        'Medad Sony',
        'Ping AR',
        'Qahwa Arabic',
        'Mocha Yemen',
        'Zain PC',
        'Zain PC V2',
      ],
    ),
    FontCategory(
      label: 'ثلث وديواني فخم',
      families: [
        'Amoshref Thuluth',
        'Decotype Thuluth',
        'Diwan Thuluth',
        'MCS Diwan Jaly',
      ],
    ),
    FontCategory(
      label: 'رقعة وخط يد أنيق',
      families: [
        'Tharwat Emara Ruqaa',
        'Dima Shekasteh',
        'Ma3shooqi',
        'Sahlab',
        'Ara Etab Al Monee',
        'Aref Ruqaa Swashes',
        'Lifta Swash',
        'Mohawla',
        'Bushra',
        'Sahara',
        'Thick Naskh Swash',
        'AZ Topaz',
      ],
    ),
    FontCategory(
      label: 'عناوين وأسماء مزخرفة',
      families: [
        'Lafeef',
        'Alkhansaa',
        'Zaatar',
        'Ah Manal',
        'MJ Ramollah',
        'Maraya',
        'Nihaya',
        'Alarabiya',
        'Thaher',
        'Typokar',
        'MJ King',
        'B-Kidnap',
        'Azahar',
        'Azahar Display',
        'Amira Typo',
        'Tajarib Taweel',
        'Ghadim',
        'Lama',
        'Medad Pronz',
        'Metras',
        'NaN SuperX Serif',
        'R Mohammed',
        'Lustouus',
        'Sultan Display',
        'Tafran Geometric',
        'The Originals',
        'Zeyada Arabic',
        'Zeyada Arabic Condensed',
        'Bree Arabic',
      ],
    ),
    FontCategory(
      label: 'كاجوالي غير رسمي',
      families: [
        'Cairo Stories and Tales',
        'InstaArabi',
        'Zain Tufuli',
      ],
    ),
  ];

  /// كل الخطوط المحلية بقائمة مسطّحة واحدة (بدون تصنيفات) - نفس ترتيب
  /// [localCategories] بس مدموجة. تُستخدم بأي مكان يحتاج القائمة الكاملة
  /// بدون تقسيم (مثال: التحقق هل خط معيّن محلي أو من Google - انظر style()
  /// بالأسفل، أو تصدير HTML).
  static List<String> get localFontFamilies =>
      localCategories.expand((c) => c.families).toList();

  /// القائمة الكاملة المعروضة بقائمة اختيار الخط (Google + المحلية) -
  /// خطوط الأحرف الحصرية [lettersFontFamilies] غير مدرجة هنا عمداً لأنها
  /// غير معروضة بقائمة اختيار الخطوط العامة (شوف تعليق overlay_element.dart).
  static List<String> get available => [...availableGoogleFonts, ...localFontFamilies];

  /// كل الخطوط المحلية (مسجَّلة بـpubspec.yaml ومو من Google Fonts) - تشمل
  /// خطوط المستخدم العامة/الزخرفية + كل خطوط "الأحرف" الحصرية
  /// [lettersFontFamilies] (المونوغرام - ثلاثة خطوط الآن، كلها تدعم
  /// العربي والإنجليزي). لازم أي خط محلي يكون هنا وإلا style() تحاول
  /// تجيبه من GoogleFonts فتفشل بصمت وترجع لخط Tajawal الافتراضي بدل
  /// الخط المطلوب فعلياً.
  static List<String> get _allLocalFontFamilies => [...localFontFamilies, ...lettersFontFamilies];

  static TextStyle style(String fontName, {double? fontSize, FontWeight? fontWeight, Color? color}) {
    if (_allLocalFontFamilies.contains(fontName)) {
      return TextStyle(fontFamily: fontName, fontSize: fontSize, fontWeight: fontWeight, color: color);
    }
    try {
      return GoogleFonts.getFont(fontName, fontSize: fontSize, fontWeight: fontWeight, color: color);
    } catch (_) {
      // خط غير معروف؟ ارجع لخط افتراضي آمن بدل ما يكسر الواجهة
      return GoogleFonts.tajawal(fontSize: fontSize, fontWeight: fontWeight, color: color);
    }
  }
}
