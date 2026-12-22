// وصف الباقات المدفوعة كما يشوفه العميل (الاسم، السعر، الجملة القصيرة،
// المزايا). مصدر واحد لشاشة الدفع ومنتقي الباقة. الحدود الفعلية اللي
// تتطبّق على الدعوة تجي من جدول plan_limits (ملف المرحلة 13)، وهذا الملف
// لازم يطابقها: أي تغيير سعر أو حد يتعدّل هنا وبالملف وبصفحة الموقع.

import 'package:flutter/foundation.dart';

import 'template_model.dart' show planTierLabel;

class PlanFeature {
  final String label;
  final bool included;
  const PlanFeature(this.label, {this.included = true});
}

class PlanInfo {
  final String tier;
  final int price; // السعر الرسمي بالريال اليمني القديم
  final int priceSaudi; // السعر الرسمي بالريال السعودي
  /// عرض سعر (مثل عرض الإطلاق): لو [offerActive] يطلع الرسمي مشطوب وجنبه
  /// سعر العرض. الأدمن يتحكم فيه من لوحة الأسعار (phase23).
  final bool offerActive;
  final int? offerPrice;
  final int? offerPriceSaudi;
  /// سعر إضافة البوابة على هذي الباقة (البسيطة والزفاف بس، phase26).
  /// ثابت ما يتأثر بعرض السعر.
  final int? gateAddon;
  final int? gateAddonSaudi;
  final String tagline;
  final bool featured;
  final List<PlanFeature> features;

  const PlanInfo({
    required this.tier,
    required this.price,
    required this.priceSaudi,
    required this.tagline,
    required this.features,
    this.featured = false,
    this.offerActive = false,
    this.offerPrice,
    this.offerPriceSaudi,
    this.gateAddon,
    this.gateAddonSaudi,
  });

  PlanInfo withPrices({
    required int price,
    required int priceSaudi,
    required bool offerActive,
    int? offerPrice,
    int? offerPriceSaudi,
    int? gateAddon,
    int? gateAddonSaudi,
  }) =>
      PlanInfo(
        tier: tier,
        price: price,
        priceSaudi: priceSaudi,
        tagline: tagline,
        features: features,
        featured: featured,
        offerActive: offerActive,
        offerPrice: offerPrice,
        offerPriceSaudi: offerPriceSaudi,
        gateAddon: gateAddon,
        gateAddonSaudi: gateAddonSaudi,
      );

  String get name => planTierLabel(tier);

  /// العرض شغّال وأسعاره سليمة.
  bool get hasOffer =>
      offerActive && offerPrice != null && offerPriceSaudi != null && offerPrice! > 0 && offerPrice! < price;

  /// السعر اللي يدفعه العميل الحين (سعر العرض لو شغّال، وإلا الرسمي).
  int get effectivePrice => hasOffer ? offerPrice! : price;
  int get effectivePriceSaudi => hasOffer ? offerPriceSaudi! : priceSaudi;

  /// السعر بفواصل الآلاف: 15000 -> "15,000" (السعر الحالي)
  String get priceText => formatPrice(effectivePrice);

  /// السعر الحالي بالعملتين: "3,500 ريال يمني قديم · 25 ريال سعودي"
  String get dualPriceText => formatDualPrice(effectivePrice, effectivePriceSaudi);

  /// السعر الرسمي بالعملتين (يطلع مشطوب وقت العرض).
  String get officialDualPriceText => formatDualPrice(price, priceSaudi);
}

/// اسم العرض اللي يطلع جنب السعر.
const kOfferLabel = 'عرض الإطلاق';

/// اسم العملتين. أي سعر يطلع للعميل لازم يقول أي ريال (ما فيه "ريال" لحاله).
const kYerLabel = 'ريال يمني قديم';
const kSarLabel = 'ريال سعودي';

/// "3,000 ريال يمني قديم"
String formatYer(int value) => '${formatPrice(value)} $kYerLabel';

/// "3,000 ريال يمني قديم · 25 ريال سعودي"، أو اليمني بس لو ما عندنا السعودي.
String formatDualPrice(int yer, int? sar) =>
    sar == null ? formatYer(yer) : '${formatYer(yer)} · ${formatPrice(sar)} $kSarLabel';

String formatPrice(int value) {
  final s = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// الأسعار الحالية من جدول plan_limits (أعمدة price_sar/price_saudi/offer_*).
/// لحد ما توصل، تُستخدم القيم المكتوبة تحت. أي شاشة تعرض أسعار تسمع لـ
/// [planPricesRevision] عشان تتحدّث لما توصل الأسعار.
final planPricesRevision = ValueNotifier<int>(0);
final Map<String, Map<String, dynamic>> _priceRows = {};

/// يحدّث الأسعار من صفوف plan_limits (اللي فيها tier وأعمدة السعر).
void applyPlanPriceRows(Iterable<Map<String, dynamic>> rows) {
  for (final r in rows) {
    final tier = r['tier'];
    if (tier is String && r['price_sar'] is num) _priceRows[tier] = r;
  }
  planPricesRevision.value++;
}

PlanInfo _withLivePrices(PlanInfo base) {
  final r = _priceRows[base.tier];
  if (r == null) return base;
  int? n(String k) => (r[k] as num?)?.toInt();
  return base.withPrices(
    price: n('price_sar') ?? base.price,
    priceSaudi: n('price_saudi') ?? base.priceSaudi,
    offerActive: r.containsKey('offer_active') ? r['offer_active'] == true : base.offerActive,
    offerPrice: r.containsKey('offer_price_yer') ? n('offer_price_yer') : base.offerPrice,
    offerPriceSaudi: r.containsKey('offer_price_saudi') ? n('offer_price_saudi') : base.offerPriceSaudi,
    gateAddon: n('gate_addon_yer') ?? base.gateAddon,
    gateAddonSaudi: n('gate_addon_saudi') ?? base.gateAddonSaudi,
  );
}

List<PlanInfo> get kPlanCatalog => [for (final p in _kPlanBase) _withLivePrices(p)];

const _kPlanBase = <PlanInfo>[
  PlanInfo(
    tier: 'standard',
    price: 5000,
    priceSaudi: 40,
    offerActive: true,
    offerPrice: 3500,
    offerPriceSaudi: 25,
    gateAddon: 2500,
    gateAddonSaudi: 20,
    tagline: 'دعوة أنيقة لمناسبة صغيرة',
    features: [
      PlanFeature('حتى 50 رد تأكيد حضور'),
      PlanFeature('كل القوالب، بشكل البسيطة'),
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
    priceSaudi: 60,
    gateAddon: 5000,
    gateAddonSaudi: 40,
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
    price: 13000,
    priceSaudi: 100,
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
