import 'package:flutter/material.dart';

/// ألوان الهوية البصرية الموحّدة لمنصة "عزّامة"
/// التدرج الأساسي: كريمي دافئ -> ذهبي -> خمري (التراث اليمني/الخليجي)
///
/// ملاحظة: الأسماء القديمة (blue/blueDeep/pink/pinkDeep/beige/beigeDeep)
/// أُبقيت كما هي عمداً لأنها مستخدمة بأكثر من ٢٠ شاشة بالتطبيق —
/// تغيير قيمها هنا فقط كافٍ لتوحيد الهوية بكل مكان دفعة وحدة بدون
/// الحاجة لتعديل كل شاشة يدوياً. الأسماء الجديدة (gold/maroon/...)
/// متاحة لأي كود جديد يُكتب لاحقاً.
class AppColors {
  AppColors._();

  // ── الأسماء الجديدة (هوية عزّامة الرسمية) ──────────────────────
  static const Color gold = Color(0xFFC9931F); // ذهبي أساسي — أزرار CTA وأيقونات
  static const Color goldDeep = Color(0xFFA6740F); // ذهبي غامق — نص/هوفر مؤكد
  static const Color maroon = Color(0xFF7A2230); // خمري — العناوين والحدود (اللون الهوياتي الأقوى)
  static const Color rose = Color(0xFFC24B68); // وردي/فوشي — لمسات ثانوية
  static const Color olive = Color(0xFF3E6B4F); // أخضر زيتي — الشريط المنقوش فقط
  static const Color cream = Color(0xFFFDF6E9); // كريمي — خلفية أساسية
  static const Color creamDeep = Color(0xFFFBEFDA); // كريمي غامق — خلفيات أقسام بديلة
  static const Color ink = Color(0xFF3A2A18); // بني غامق — نص أساسي

  // ── الأسماء القديمة (Backward-compatible) — معاد ربطها بالهوية الجديدة ──
  static const Color blue = gold; // كان أزرق هادئ -> الآن ذهبي (لمسات فاتحة)
  static const Color blueDeep = goldDeep; // كان أزرق غامق (اللون الأساسي بالأزرار/العناوين) -> ذهبي غامق
  static const Color pink = rose; // كان وردي ناعم -> الآن وردي هوياتي
  static const Color pinkDeep = maroon; // كان وردي غامق (اللون الثانوي) -> خمري
  static const Color beige = cream; // كان بيج دافئ -> كريمي
  static const Color beigeDeep = creamDeep;

  static const Color textDark = ink;
  static const Color textLight = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF); // كروت بيضاء فوق الخلفية الكريمية

  /// التدرج الرئيسي المستخدم بالهيدرات المميزة (Splash، هيدرات القوالب/الدفع)
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [maroon, goldDeep, gold],
  );

  /// تدرج خفيف يستخدم كخلفية عامة لمعظم الشاشات
  static const LinearGradient softGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [creamDeep, cream],
  );

  /// تدرج لأزرار الحدث الرئيسية (مثل "نشر الدعوة")
  static const LinearGradient actionGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [goldDeep, gold],
  );

  /// شريط النقشة الزخرفي (Ribbon) — ألوان حقيبة المخلاة التراثية
  static const LinearGradient ribbonGradient = LinearGradient(
    colors: [maroon, gold, olive, cream, rose],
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.beigeDeep),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.beigeDeep),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.gold, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 2,
        shadowColor: AppColors.maroon.withOpacity(0.15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }
}
