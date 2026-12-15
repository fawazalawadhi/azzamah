// إطار يعرض صفحة HTML كاملة داخل التطبيق (معاينة صفحة الضيف).
//
// نفس نمط video_surface.dart: على الويب يُستخدم iframe عادي، وعلى
// الجوال WebView. الاثنان يوفّران نفس الـ API بالضبط.
export 'html_preview_frame_io.dart'
    if (dart.library.html) 'html_preview_frame_web.dart';
