import '../models/plan_catalog.dart';
import 'supabase_config.dart';

DateTime? _lastLoad;

/// يجيب أسعار الباقات وعرض الإطلاق من جدول plan_limits (بيانات عامة).
/// يكفي مرة كل دقيقة؛ [force] يجيبها حتى لو انجابت قبل شوي (بعد ما الأدمن
/// يعدّل السعر مثلاً). لو فشل (نت أو الملف ما انشغّل)، تبقى الأسعار الحالية.
Future<void> loadPlanPrices({bool force = false}) async {
  final now = DateTime.now();
  if (!force && _lastLoad != null && now.difference(_lastLoad!) < const Duration(minutes: 1)) return;
  _lastLoad = now;
  try {
    final rows = await supabase.from('plan_limits').select();
    applyPlanPriceRows(List<Map<String, dynamic>>.from(rows));
  } catch (_) {
    _lastLoad = null;
  }
}
