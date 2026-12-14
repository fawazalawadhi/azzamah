import 'package:flutter/material.dart';

/// مجموعة ألوان جاهزة (Quick Preset) - اختيارية بالكامل، تُطبَّق فوق أدوات
/// الألوان اليدوية الموجودة أصلاً ولا تلغيها؛ المستخدم يقدر يعدّل يدوياً
/// بعد التطبيق زي ما يحب.
class ThemePreset {
  final String name;
  final Color primary;
  final Color secondary;
  final Color background;
  const ThemePreset({
    required this.name,
    required this.primary,
    required this.secondary,
    required this.background,
  });
}

const List<ThemePreset> themePresets = [
  ThemePreset(
    name: 'ذهبي كلاسيكي',
    primary: Color(0xFFB68D40),
    secondary: Color(0xFF5C4433),
    background: Color(0xFFFBF6EE),
  ),
  ThemePreset(
    name: 'وردي ناعم',
    primary: Color(0xFFD98A97),
    secondary: Color(0xFF6B4653),
    background: Color(0xFFFFF3F5),
  ),
  ThemePreset(
    name: 'أخضر زمردي',
    primary: Color(0xFF2F6F5E),
    secondary: Color(0xFF1B3B32),
    background: Color(0xFFF1F8F5),
  ),
  ThemePreset(
    name: 'أزرق ليلي',
    primary: Color(0xFF35507A),
    secondary: Color(0xFF1D2B45),
    background: Color(0xFFF3F6FB),
  ),
];
