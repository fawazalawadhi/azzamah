import 'package:flutter/material.dart';

/// ألوان الهوية البصرية الموحّدة لمنصة "عزّامة"
/// الهوية المعتمدة (ديسمبر 2026): توتي وذهبي، كروت بيضاء بحواف دائرية
/// وظل خفيف، وأزرار حبة (pill). تنطبق على التطبيق والموقع فقط، أما
/// تصاميم الدعوات نفسها (اللي يشوفها الضيف) فما تتغير.
///
/// ملاحظة: الأسماء القديمة (gold/maroon/blue/pink/beige...) أُبقيت لأنها
/// مستخدمة بأكثر من 20 شاشة، ومربوطة هنا بألوان الهوية الجديدة، فتتغير
/// كل الشاشات دفعة وحدة. للكود الجديد استخدم الأسماء الجديدة.
class AppColors {
  AppColors._();

  // ── الهوية الجديدة: توتي وذهبي ─────────────────────────────────
  static const Color mulberry = Color(0xFF8E2A6B); // توتي أساسي: الأزرار والعناصر المفعّلة
  static const Color mulberryDeep = Color(0xFF4A1238); // توتي غامق: العناوين والهيدرات والشعار
  static const Color mulberrySoft = Color(0xFFB45A93); // توتي فاتح: لمسات ثانوية
  static const Color mulberryTint = Color(0xFFF4E8F0); // خلفية خفيفة جداً للأقسام والشرائح
  static const Color goldAccent = Color(0xFFFFD37A); // ذهبي فاتح: لمسات فوق الخلفيات الغامقة
  static const Color goldLogo = Color(0xFFF2C35B); // ذهبي الشعار
  static const Color pageBg = Color(0xFFF8F5F7); // خلفية الصفحات
  static const Color pageBgDeep = Color(0xFFF1EAEF); // خلفية أقسام بديلة

  // ── الأسماء القديمة، مربوطة بالهوية الجديدة ─────────────────────
  static const Color gold = mulberry; // كان ذهبي الأزرار
  static const Color goldDeep = mulberryDeep; // كان ذهبي غامق
  static const Color maroon = mulberryDeep; // كان خمري العناوين
  static const Color rose = mulberrySoft;
  static const Color olive = Color(0xFF3E6B4F); // الشريط المنقوش فقط
  static const Color cream = pageBg;
  static const Color creamDeep = pageBgDeep;
  static const Color ink = Color(0xFF2A1B24); // نص أساسي

  static const Color blue = gold;
  static const Color blueDeep = goldDeep;
  static const Color pink = rose;
  static const Color pinkDeep = maroon;
  static const Color beige = cream;
  static const Color beigeDeep = creamDeep;

  static const Color textDark = ink;
  static const Color textLight = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF); // كروت بيضاء فوق الخلفية

  /// التدرج الرئيسي بالهيدرات المميزة (شاشة البداية، هيدرات القوالب/الدفع)
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mulberryDeep, mulberry],
  );

  /// تدرج خفيف كخلفية عامة لمعظم الشاشات
  static const LinearGradient softGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [pageBgDeep, pageBg],
  );

  /// تدرج لأزرار الحدث الرئيسية (مثل "نشر الدعوة")
  static const LinearGradient actionGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [mulberryDeep, mulberry],
  );

  /// شريط النقشة الزخرفي (Ribbon)
  static const LinearGradient ribbonGradient = LinearGradient(
    colors: [mulberryDeep, goldLogo, mulberry, goldAccent, mulberryDeep],
  );
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.gold,
        primary: AppColors.goldDeep,
        secondary: AppColors.maroon,
        surface: AppColors.surface,
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Tajawal'),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.textDark,
        centerTitle: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.goldDeep,
          foregroundColor: AppColors.textLight,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: const StadiumBorder(),
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.beigeDeep),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.beigeDeep),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.gold, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 1.5,
        shadowColor: AppColors.mulberryDeep.withOpacity(0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
