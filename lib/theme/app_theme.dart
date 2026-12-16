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
  static const Color goldOnLight = Color(0xFF9A6A12); // ذهبي غامق للنص فوق الخلفيات الفاتحة (تباين كافي)
  static const Color navBg = Color(0xFF3D0F2E); // أغمق درجة توتي: الشريط السفلي

  // ── ألوان النصوص والخطوط (رمادي مائل للتوتي بدل الرمادي البارد) ──
  static const Color textSoft = Color(0xFF6B6474); // نص ثانوي (وصف، شرح)
  static const Color textMuted = Color(0xFF8A7D86); // نص خافت، أيقونات غير مفعّلة
  static const Color line = Color(0xFFECE3E9); // حدود وفواصل

  // ── ألوان الحالات (ناجح / تنبيه / خطأ) بدرجات هادية تناسب الهوية ──
  static const Color success = Color(0xFF166534);
  static const Color successBg = Color(0xFFE3F5EE);
  static const Color warning = Color(0xFF8A5A00);
  static const Color warningBg = Color(0xFFFFF4DC);
  static const Color danger = Color(0xFFB3261E);
  static const Color dangerBg = Color(0xFFFDE7E7);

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

  /// تدرج ذهبي للمسات الفخمة (الشارات المميزة، حلقات العناصر المختارة)
  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [goldAccent, goldLogo],
  );

  /// تدرج الشريط السفلي: توتي غامق جداً
  static const LinearGradient navGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [mulberryDeep, navBg],
  );

  /// شريط النقشة الزخرفي (Ribbon)
  static const LinearGradient ribbonGradient = LinearGradient(
    colors: [mulberryDeep, goldLogo, mulberry, goldAccent, mulberryDeep],
  );
}

class AppTheme {
  AppTheme._();

  /// كل ألوان العناصر الافتراضية (أزرار، مفاتيح، رسائل، نوافذ، شريط سفلي...)
  /// معرّفة هنا مرة وحدة، عشان أي شاشة تستخدم عنصر فلاتر عادي تطلع بنفس
  /// الهوية بدون ما تكتب ألوان بنفسها.
  static const ColorScheme _scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.mulberry,
    onPrimary: Colors.white,
    primaryContainer: AppColors.mulberryTint,
    onPrimaryContainer: AppColors.mulberryDeep,
    secondary: AppColors.mulberryDeep,
    onSecondary: Colors.white,
    secondaryContainer: AppColors.mulberryTint,
    onSecondaryContainer: AppColors.mulberryDeep,
    tertiary: AppColors.goldOnLight,
    onTertiary: Colors.white,
    tertiaryContainer: AppColors.warningBg,
    onTertiaryContainer: AppColors.mulberryDeep,
    error: AppColors.danger,
    onError: Colors.white,
    errorContainer: AppColors.dangerBg,
    onErrorContainer: AppColors.danger,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.textSoft,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: AppColors.pageBg,
    surfaceContainer: AppColors.pageBg,
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: AppColors.pageBgDeep,
    outline: AppColors.textMuted,
    outlineVariant: AppColors.line,
    shadow: AppColors.mulberryDeep,
    scrim: Colors.black,
    inverseSurface: AppColors.mulberryDeep,
    onInverseSurface: Colors.white,
    inversePrimary: AppColors.goldAccent,
    surfaceTint: Colors.transparent,
  );

  static const _font = 'Tajawal';
  static final _pill = WidgetStateProperty.all<OutlinedBorder>(const StadiumBorder());

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: _scheme,
      fontFamily: _font,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: _font, bodyColor: AppColors.ink, displayColor: AppColors.mulberryDeep),
      iconTheme: const IconThemeData(color: AppColors.mulberryDeep),
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.mulberry,
        selectionColor: AppColors.mulberry.withValues(alpha: .22),
        selectionHandleColor: AppColors.mulberry,
      ),

      // ── الشريط العلوي: نفس خلفية الصفحة، عنوان توتي غامق عريض ──
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.mulberryDeep,
        iconTheme: IconThemeData(color: AppColors.mulberryDeep),
        actionsIconTheme: IconThemeData(color: AppColors.mulberryDeep),
        centerTitle: true,
        titleTextStyle: TextStyle(fontFamily: _font, fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep),
      ),

      // ── الشريط السفلي: توتي غامق مع ذهبي للخانة المختارة ──
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: AppColors.goldAccent.withValues(alpha: .16),
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: _font,
            fontSize: 12.5,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color: states.contains(WidgetState.selected) ? AppColors.goldAccent : Colors.white.withValues(alpha: .68),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected) ? AppColors.goldAccent : Colors.white.withValues(alpha: .68),
          ),
        ),
      ),

      // ── الأزرار: كلها حبوب، التوتي للأساسي ──
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.mulberry,
          foregroundColor: AppColors.textLight,
          disabledBackgroundColor: AppColors.line,
          disabledForegroundColor: AppColors.textMuted,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: const StadiumBorder(),
          elevation: 0,
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.mulberry,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.line,
          disabledForegroundColor: AppColors.textMuted,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.mulberry,
          side: const BorderSide(color: AppColors.line, width: 1.2),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.mulberry,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: ButtonStyle(foregroundColor: WidgetStateProperty.all(AppColors.mulberryDeep))),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: _pill,
          side: WidgetStateProperty.all(const BorderSide(color: AppColors.line)),
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.mulberry : Colors.white),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.mulberryDeep),
          iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.goldAccent : AppColors.mulberry),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.mulberry,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: StadiumBorder(),
      ),

      // ── عناصر الإدخال ──
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: AppColors.textMuted),
        labelStyle: const TextStyle(color: AppColors.textSoft),
        floatingLabelStyle: const TextStyle(color: AppColors.mulberry, fontWeight: FontWeight.w700),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.mulberry, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.textMuted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.mulberry : AppColors.pageBgDeep),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.mulberry : AppColors.line),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.mulberry : Colors.transparent),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: const BorderSide(color: AppColors.textMuted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.mulberry : AppColors.textMuted),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.mulberry,
        inactiveTrackColor: AppColors.mulberryTint,
        thumbColor: AppColors.mulberry,
        overlayColor: AppColors.mulberry.withValues(alpha: .12),
        valueIndicatorColor: AppColors.mulberryDeep,
        valueIndicatorTextStyle: const TextStyle(fontFamily: _font, color: AppColors.goldAccent, fontWeight: FontWeight.w700),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.mulberry,
        linearTrackColor: AppColors.mulberryTint,
        circularTrackColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.mulberry,
        disabledColor: AppColors.pageBgDeep,
        checkmarkColor: AppColors.goldAccent,
        side: const BorderSide(color: AppColors.line),
        shape: const StadiumBorder(),
        labelStyle: const TextStyle(fontFamily: _font, color: AppColors.mulberryDeep, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(fontFamily: _font, color: Colors.white, fontWeight: FontWeight.w700),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.mulberry,
        unselectedLabelColor: AppColors.textMuted,
        indicatorColor: AppColors.mulberry,
        dividerColor: Colors.transparent,
      ),

      // ── البطاقات والنوافذ والرسائل ──
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 1.5,
        shadowColor: AppColors.mulberryDeep.withValues(alpha: .10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.mulberry,
        textColor: AppColors.ink,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(fontFamily: _font, fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep),
        contentTextStyle: const TextStyle(fontFamily: _font, fontSize: 14, height: 1.6, color: AppColors.ink),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.white,
        dragHandleColor: AppColors.line,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: AppColors.pageBg, surfaceTintColor: Colors.transparent),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: _font, fontSize: 14, color: AppColors.ink),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.mulberryDeep,
        contentTextStyle: const TextStyle(fontFamily: _font, fontSize: 14, color: Colors.white, fontWeight: FontWeight.w600),
        actionTextColor: AppColors.goldAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.mulberryDeep, borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: _font, fontSize: 12.5, color: Colors.white),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.mulberryDeep,
        headerForegroundColor: AppColors.goldAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white,
        dialBackgroundColor: AppColors.mulberryTint,
        dialHandColor: AppColors.mulberry,
        hourMinuteColor: AppColors.mulberryTint,
        hourMinuteTextColor: AppColors.mulberryDeep,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}
