import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'storage_service.dart';

/// نسخة الموبايل (أندرويد/iOS) من [PendingUploadCache] — نفس فكرة نسخة
/// الويب بالضبط (معاينة فورية محلياً بدون رفع، والرفع الفعلي لـ Supabase
/// يصير فقط لحظة الحفظ/النشر عبر [resolve])، لكن بدل رابط blob: الخاص
/// بالمتصفح، نكتب الملف مؤقتاً بمجلد الكاش الخاص بالتطبيق على الجهاز
/// ونرجّع مساره الحقيقي - وهذا المسار يتعامل معه [SmartImage] تلقائياً
/// كملف محلي (نفس آلية العمل الموجودة أصلاً بالكود، بدون أي تعديل هناك).
///
/// يُستخدم هذا الملف تلقائياً فقط عند البناء لأندرويد/iOS (انظر
/// pending_upload_cache.dart) - على الويب تُستخدم
/// pending_upload_cache_web.dart بدلاً منه تلقائياً.
class PendingUploadCache {
  PendingUploadCache._();

  static final Map<String, _PendingFile> _pending = {};

  /// يسجّل ملف محلي جديد: يكتب البايتات بمجلد مؤقت بالجهاز ويرجع مسار
  /// الملف الحقيقي للمعاينة الفورية بدون رفع.
  static Future<String> register({
    required Uint8List bytes,
    required String originalName,
    required String bucket,
  }) async {
    final dir = await getTemporaryDirectory();
    // اسم فريد يمنع تصادم ملفين بنفس الاسم لو المستخدم اختار نفس الملف مرتين
    final uniqueName = '${DateTime.now().microsecondsSinceEpoch}_$originalName';
    final file = File('${dir.path}/pending_uploads/$uniqueName');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);

    final path = file.path;
    _pending[path] = _PendingFile(bytes: bytes, originalName: originalName, bucket: bucket, file: file);
    return path;
  }

  static bool isPending(String? path) => path != null && _pending.containsKey(path);

  /// يرفع الملف فعلياً لـ Supabase الآن، ويرجع الرابط العام الدائم.
  /// يُستدعى فقط لحظة الحفظ/النشر الفعلي.
  static Future<String> resolve(String localPath) async {
    final file = _pending[localPath];
    if (file == null) return localPath; // مو pending أصلاً (رابط حقيقي سابق) - رجّعه كما هو
    final url = await StorageService.uploadBytes(file.bytes, file.originalName, bucket: file.bucket);
    _pending.remove(localPath);
    _deleteQuietly(file.file);
    return url;
  }

  /// يتجاهل ملف محلي (لو المستخدم استبدله بملف ثاني قبل ما يحفظ أصلاً)
  static void discard(String? localPath) {
    if (localPath == null) return;
    final file = _pending.remove(localPath);
    if (file != null) _deleteQuietly(file.file);
  }

  static void _deleteQuietly(File file) {
    // لا داعي لانتظار الحذف - مجرد تنظيف لمجلد الكاش المؤقت، لو فشل
    // (مثلاً حُذف يدوياً أصلاً) ما يوقف أي شيء بالتطبيق.
    file.delete().catchError((_) => file);
  }
}

class _PendingFile {
  final Uint8List bytes;
  final String originalName;
  final String bucket;
  final File file;
  const _PendingFile({
    required this.bytes,
    required this.originalName,
    required this.bucket,
    required this.file,
  });
}
