/// العناوين العامة الثابتة لمنصة عزّامة، بدون أي اعتماد على فلاتر.
///
/// هذا الملف دارت صافي عشان يقدر مولّد صفحة الدعوة يشتغل خارج التطبيق
/// (ملف الويب الصغير اللي تستخدمه صفحة الدعوة السريعة بالموقع). التطبيق
/// نفسه يقرأ نفس القيم من هنا عبر [SupabaseConfig] و[StorageService]،
/// فأي تعديل على عنوان يصير بمكان واحد.
///
/// مفتاح Supabase هنا هو المفتاح العام (publishable) المسموح ظهوره في
/// المتصفح، والحماية الفعلية بسياسات قاعدة البيانات.
class PublicEndpoints {
  PublicEndpoints._();

  static const String supabaseUrl = 'https://sayhaiiirpecqioxhcke.supabase.co';
  static const String supabaseAnonKey =
      'sb_publishable_buDG7DFhKGuB6n7qGyrn4A_JJO2kLTq';

  /// ── Cloudflare R2 (راجع media-worker/README.md) ──
  /// لما يكون true: الصور والفيديو والصوت الجديدة تنرفع إلى R2 وتنعرض من
  /// [r2PublicDomain] بدل Supabase. صفحات الدعوات HTML تبقى في Supabase.
  static const bool r2Enabled = true;
  static const String r2PublicDomain = 'media.azzamah.com';
  static const String r2ApiBase = 'https://media-api.azzamah.com';

  /// رابط عام لملف ثابت معروف المسار (مثل خطوط تصميم العنوان في
  /// text_design): من R2 لو مفعّل، وإلا رابط Supabase المباشر.
  static String publicFileUrl(String bucket, String path) {
    if (r2Enabled) return 'https://$r2PublicDomain/$bucket/$path';
    return '$supabaseUrl/storage/v1/object/public/$bucket/$path';
  }

  /// الرابط النهائي اللي يوصل للضيف - يفتح ملف الـ HTML الثابت مباشرة عبر
  /// Cloudflare Worker (invite.azzamah.com)، بدون أي تحميل لتطبيق فلاتر.
  static String guestUrlForSlug(String slug) => 'https://invite.azzamah.com/$slug';
}
