import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/template_name.dart';
import 'supabase_config.dart';

/// أدوات صغيرة لأخطاء السيرفر وقت الحفظ والنشر:
/// - تعرف لو الخطأ سببه انتهاء جلسة الدخول، وتجدّد الجلسة وتعيد المحاولة مرة.
/// - تطلع سبب قصير ومفهوم نعرضه مع رسالة الخطأ، بدل "تحقق من الاتصال" لكل شي.
class ServerError {
  ServerError._();

  static String _text(Object e) {
    if (e is PostgrestException) return '${e.code ?? ''} ${e.message} ${e.details ?? ''}';
    if (e is StorageException) return '${e.statusCode ?? ''} ${e.message} ${e.error ?? ''}';
    if (e is AuthException) return '${e.statusCode ?? ''} ${e.message}';
    return e.toString();
  }

  /// الجلسة منتهية أو غير صالحة (التوكن قديم أو انلغى).
  static bool isSessionExpired(Object e) {
    if (e is AuthException) return true;
    final t = _text(e).toLowerCase();
    if (e is PostgrestException && (e.code == 'PGRST301' || e.code == 'PGRST302' || e.code == 'PGRST303')) return true;
    return t.contains('jwt') || t.contains('invalid token') || t.contains('not authenticated');
  }

  static bool _isNetwork(Object e) {
    final t = e.toString().toLowerCase();
    return t.contains('socketexception') ||
        t.contains('clientexception') ||
        t.contains('failed host lookup') ||
        t.contains('connection') ||
        t.contains('timeout') ||
        t.contains('timed out');
  }

  /// يشغّل [action]، ولو فشل لأن الجلسة منتهية يجدّدها ويعيد مرة وحدة.
  static Future<T> withFreshSession<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      if (!isSessionExpired(e)) rethrow;
      await supabase.auth.refreshSession();
      return await action();
    }
  }

  /// سبب قصير بالعربي نضيفه لرسالة الخطأ. فيه كود الخطأ الأصلي عشان لو
  /// انرسلت لنا صورة الشاشة نعرف وش صار بالضبط.
  static String reason(Object e) {
    if (isTemplateNameTakenError(e)) return kTemplateNameTakenMessage;
    if (isSessionExpired(e)) return 'انتهت جلسة الدخول. سجّل خروج وادخل مرة ثانية.';
    if (_isNetwork(e)) return 'ما فيه اتصال بالسيرفر. تحقق من النت وحاول مرة ثانية.';
    final raw = _text(e).replaceAll(RegExp(r'\s+'), ' ').trim();
    // قيد قديم بقاعدة البيانات ما يعرف كل الباقات (يصلّحه ملف phase16).
    if (raw.contains('templates_required_plan_check')) {
      return 'قاعدة البيانات ما تقبل هالباقة للقوالب. شغّل ملف phase16_templates_plan_check.sql في Supabase.';
    }
    final short = raw.length > 140 ? '${raw.substring(0, 140)}…' : raw;
    return 'السبب من السيرفر: $short';
  }
}
