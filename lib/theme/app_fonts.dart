import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';
import '../models/overlay_element.dart' show lettersFontFamilies;
import 'font_catalog.dart';

export 'font_catalog.dart' show FontCategory, FontCatalog;

/// خطوط عربية مختارة يدوياً (مقروءة وتناسب دعوات المناسبات).
/// الأدمن/المستخدم يختار خط منفصل لكل دور: الأسماء البارزة، العناوين، النصوص.
class AppFonts {
  AppFonts._();

  static const List<String> availableGoogleFonts = FontCatalog.availableGoogleFonts;

  /// خطوط محلية مقسّمة لتصنيفات (القائمة الفعلية بـ[FontCatalog]).
  static const List<FontCategory> localCategories = FontCatalog.localCategories;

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
