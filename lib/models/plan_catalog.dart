// وصف الباقات المدفوعة كما يشوفه العميل (الاسم، السعر، الجملة القصيرة،
// المزايا). مصدر واحد لشاشة الدفع ومنتقي الباقة. الحدود الفعلية اللي
// تتطبّق على الدعوة تجي من جدول plan_limits (ملف المرحلة 13)، وهذا الملف
// لازم يطابقها: أي تغيير سعر أو حد يتعدّل هنا وبالملف وبصفحة الموقع.

import 'template_model.dart' show planTierLabel;

class PlanFeature {
  final String label;
  final bool included;
  const PlanFeature(this.label, {this.included = true});
}

class PlanInfo {
  final String tier;
  final int price; // بالريال اليمني
  final String tagline;
  final bool featured;
  final List<PlanFeature> features;

  const PlanInfo({
    required this.tier,
    required this.price,
    required this.tagline,
    required this.features,
    this.featured = false,
  });

  String get name => planTierLabel(tier);

  /// السعر بفواصل الآلاف: 15000 -> "15,000"
  String get priceText => formatPrice(price);
}

String formatPrice(int value) {
  final s = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

const kPlanCatalog = <PlanInfo>[
  PlanInfo(
    tier: 'standard',
    price: 3000,
    tagline: 'دعوة أنيقة لمناسبة صغيرة',
    features: [
      PlanFeature('حتى 50 رد تأكيد حضور'),
      PlanFeature('القوالب العادية'),
      PlanFeature('موسيقى وعدّ تنازلي ورابط الخريطة'),
      PlanFeature('دفتر التهاني والهدايا ورابط الردود لك'),
      PlanFeature('قائمة ضيوف حتى 50 وتصديرها'),
      PlanFeature('فيديو الدعوة وعرض الصور', included: false),
      PlanFeature('اختيار شكل أقسام الدعوة', included: false),
      PlanFeature('تذاكر الباركود والحارس', included: false),
    ],
  ),
  PlanInfo(
    tier: 'plus',
    price: 8000,
    featured: true,
    tagline: 'كل شي لزفاف كامل',
    features: [
      PlanFeature('حتى 300 رد تأكيد حضور'),
      PlanFeature('كل القوالب'),
      PlanFeature('فيديو الدعوة وعرض الصور'),
      PlanFeature('اختيار شكل أقسام الدعوة'),
      PlanFeature('PDF وخلفيات الأقسام'),
      PlanFeature('برنامج ومعرض وقواعد بدون حدود'),
      PlanFeature('قائمة ضيوف حتى 300 وتصديرها'),
      PlanFeature('تذاكر الباركود والحارس', included: false),
    ],
  ),
  PlanInfo(
    tier: 'professional',
    price: 15000,
    tagline: 'الزفاف ومعه ضبط الباب',
    features: [
      PlanFeature('كل مزايا الزفاف'),
      PlanFeature('تذكرة باركود لكل ضيف (حتى 300)'),
      PlanFeature('الحارس من أي عدد جوالات على الباب'),
      PlanFeature('يشتغل حتى بدون نت'),
      PlanFeature('تشوف مين دخل وكم باقي'),
    ],
  ),
];

PlanInfo planInfo(String tier) =>
    kPlanCatalog.firstWhere((p) => p.tier == tier, orElse: () => kPlanCatalog.first);
