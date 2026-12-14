/// [PendingUploadCache] يحل مشكلة "الملفات اليتيمة" بـ Supabase Storage:
/// أي صورة/فيديو/صوت يختاره المستخدم لا يُرفع فوراً لقاعدة البيانات، بل
/// يُعرض محلياً مباشرة (بدون أي اتصال بالإنترنت) لحد ما يحفظ/ينشر فعلياً.
///
/// هذا الملف مجرد "مُوجِّه" حسب المنصة (نفس نمط video_surface.dart بالضبط):
/// - على الويب يُستخدم تلقائياً pending_upload_cache_web.dart (رابط blob:)
/// - على أندرويد/iOS يُستخدم تلقائياً pending_upload_cache_stub.dart (ملف
///   حقيقي بمجلد مؤقت بالجهاز)
/// الاثنان يوفّران نفس الـ API بالضبط (register/isPending/resolve/discard)
/// فباقي الكود (design_provider.dart, design_screen.dart) يستدعيها بدون
/// أي وعي بالمنصة الحالية.
export 'pending_upload_cache_stub.dart'
    if (dart.library.html) 'pending_upload_cache_web.dart';
