import 'dart:typed_data';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'storage_service.dart';

/// نسخة الويب من [PendingUploadCache] — تحل مشكلة "الملفات اليتيمة" بـ
/// Supabase Storage: أي صورة/فيديو/صوت يختاره المستخدم لا يُرفع فوراً
/// لقاعدة البيانات، بل يُعرض محلياً من المتصفح مباشرة (عبر blob: URL)
/// بدون أي اتصال بالإنترنت. الرفع الفعلي لـ Supabase يصير فقط لحظة
/// "حفظ كقالب" أو "نشر" - عبر [resolve].
///
/// يُستخدم هذا الملف تلقائياً فقط عند البناء للويب (انظر
/// pending_upload_cache.dart) - على أندرويد/iOS تُستخدم
/// pending_upload_cache_stub.dart بدلاً منه تلقائياً.
class PendingUploadCache {
  PendingUploadCache._();

  static final Map<String, _PendingFile> _pending = {};

  /// يسجّل ملف محلي جديد، وينشئ رابط blob: محلي للمعاينة الفورية بدون رفع.
  static Future<String> register({
    required Uint8List bytes,
    required String originalName,
    required String bucket,
  }) async {
    final blobUrl = html.Url.createObjectUrlFromBlob(html.Blob([bytes]));
    _pending[blobUrl] = _PendingFile(bytes: bytes, originalName: originalName, bucket: bucket);
    return blobUrl;
  }

  static bool isPending(String? path) => path != null && _pending.containsKey(path);

  /// يرفع الملف فعلياً لـ Supabase الآن، ويرجع الرابط العام الدائم.
  /// يُستدعى فقط لحظة الحفظ/النشر الفعلي.
  static Future<String> resolve(String blobUrl) async {
    final file = _pending[blobUrl];
    if (file == null) return blobUrl; // مو pending أصلاً (رابط حقيقي سابق) - رجّعه كما هو
    final url = await StorageService.uploadBytes(file.bytes, file.originalName, bucket: file.bucket);
    _pending.remove(blobUrl);
    html.Url.revokeObjectUrl(blobUrl); // نحرر ذاكرة المتصفح المؤقتة
    return url;
  }

  /// يتجاهل ملف محلي (لو المستخدم استبدله بملف ثاني قبل ما يحفظ أصلاً)
  static void discard(String? blobUrl) {
    if (blobUrl == null) return;
    if (_pending.remove(blobUrl) != null) {
      html.Url.revokeObjectUrl(blobUrl);
    }
  }
}

class _PendingFile {
  final Uint8List bytes;
  final String originalName;
  final String bucket;
  const _PendingFile({required this.bytes, required this.originalName, required this.bucket});
}
