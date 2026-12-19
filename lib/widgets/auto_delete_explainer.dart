import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

const _kSeenKey = 'auto_delete_explainer_seen_v1';

/// شرح الحذف التلقائي، يطلع مرة وحدة بس لكل جهاز بعد أول نشر.
/// القاعدة نفسها بالسيرفر (security-fix/phase21_auto_delete_all.sql)، وهذا
/// الشرح ما يغيّر موعد الحذف.
Future<void> maybeShowAutoDeleteExplainer(BuildContext context) async {
  SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kSeenKey) == true) return;
  } catch (_) {
    return; // ما قدرنا نقرأ التخزين: ما نزعج المستخدم كل مرة
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_delete_outlined, color: AppColors.mulberry),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'بيانات الدعوة تنحذف تلقائياً',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'عشان نحافظ على خصوصية ضيوفك، تنحذف بيانات الدعوة (الضيوف والردود والصور) '
              'بعد يوم المناسبة بـ 30 يوم. ولو ما فيه تاريخ للمناسبة، تنحذف بعد النشر بـ 90 يوم.',
              style: TextStyle(fontSize: 14, height: 1.7, color: AppColors.ink),
            ),
            const SizedBox(height: 10),
            const Text(
              'نذكّرك في «دعواتي» قبل الحذف بأسبوع، وتقدر تحمّل الردود Excel من شاشة الردود قبلها.',
              style: TextStyle(fontSize: 13.5, height: 1.7, color: AppColors.textSoft),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('فهمت'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  try {
    await prefs.setBool(_kSeenKey, true);
  } catch (_) {}
}
