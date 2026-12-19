/// رابط سوشيل ميديا يضيفه الأدمن من لوحة التحكم (جدول public.site_social_links،
/// security-fix/phase22_admin_plan_social_prices.sql). يطلع بفوتر الموقع وفي
/// قائمة التطبيق الجانبية، ويختفي القسم كامل لو ما فيه ولا رابط ظاهر.
class SocialLink {
  final String? id;
  final String platform;
  final String? label;
  final String url;
  final int sortOrder;
  final bool visible;

  const SocialLink({
    this.id,
    required this.platform,
    this.label,
    required this.url,
    this.sortOrder = 0,
    this.visible = true,
  });

  factory SocialLink.fromJson(Map<String, dynamic> j) => SocialLink(
        id: j['id'] as String?,
        platform: (j['platform'] as String?) ?? 'other',
        label: j['label'] as String?,
        url: (j['url'] as String?) ?? '',
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        visible: j['visible'] as bool? ?? true,
      );

  /// الاسم اللي يطلع للناس: النص اللي كتبه الأدمن، وإلا اسم المنصة.
  String get displayName {
    final l = label?.trim();
    return (l == null || l.isEmpty) ? socialPlatformName(platform) : l;
  }
}

/// المنصات المسموحة (نفس القيد في قاعدة البيانات).
const kSocialPlatforms = <String, String>{
  'instagram': 'إنستغرام',
  'tiktok': 'تيك توك',
  'snapchat': 'سناب شات',
  'x': 'إكس',
  'facebook': 'فيسبوك',
  'youtube': 'يوتيوب',
  'whatsapp': 'واتساب',
  'telegram': 'تيليجرام',
  'linkedin': 'لينكد إن',
  'other': 'رابط آخر',
};

String socialPlatformName(String platform) => kSocialPlatforms[platform] ?? 'رابط';

/// الرابط لازم يبدأ بـ https:// وبدون مسافات (نفس قيد قاعدة البيانات).
bool isValidSocialUrl(String url) {
  final u = url.trim();
  if (!RegExp(r'^https://[^\s]+$').hasMatch(u)) return false;
  final parsed = Uri.tryParse(u);
  return parsed != null && parsed.host.contains('.');
}
