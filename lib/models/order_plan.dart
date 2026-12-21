// طلب الدعوة كما يختاره العميل: باقة (البسيطة أو الزفاف) + إضافة بوابة
// الحارس والتذاكر. القالب ما له علاقة بالباقة: أي قالب يشتغل مع أي باقة،
// والباقة هي اللي تحدد شكل الدعوة ووش يطلع فيها.
//
// قاعدة البيانات ما تغيّرت (plan_limits فيها ثلاث صفوف):
//   البسيطة            = standard
//   البسيطة + البوابة   = standard + تخصيص تذاكر (max_qr_tickets_override = 50)
//   الزفاف             = plus
//   الزفاف + البوابة    = professional
// سعر الإضافة = سعر professional ناقص سعر plus (الأدمن يتحكم فيهم من لوحة
// الأسعار)، فما فيه سعر ثالث يتخزّن بمكان ثاني.

import 'plan_catalog.dart';

/// الباقتين اللي يختار منها العميل.
const kOrderBases = ['standard', 'plus'];

/// عدد تذاكر البوابة على كل باقة (= حد ضيوف الباقة).
const kGateTicketsByBase = {'standard': 50, 'plus': 300};

class OrderChoice {
  /// 'standard' أو 'plus'
  final String base;
  final bool gate;
  const OrderChoice(this.base, {this.gate = false});

  static const wedding = OrderChoice('plus');

  /// الباقة اللي تنحفظ بقاعدة البيانات (requested_plan_tier / plan_tier).
  String get tier => base == 'plus' && gate ? 'professional' : base;

  /// البسيطة مع البوابة تحتاج تخصيص تذاكر للدعوة (ما لها صف بـ plan_limits).
  bool get needsTicketOverride => gate && base == 'standard';

  int get gateTickets => kGateTicketsByBase[base] ?? 50;

  String get label => orderLabel(base, gate: gate);

  PlanInfo get basePlan => planInfo(base);

  /// السعر الحالي (مع عرض الإطلاق لو شغّال).
  int get priceYer => basePlan.effectivePrice + (gate ? gateAddonYer : 0);
  int get priceSar => basePlan.effectivePriceSaudi + (gate ? gateAddonSar : 0);

  String get dualPriceText => formatDualPrice(priceYer, priceSar);

  /// رتبة للمقارنة (الترقية): البسيطة < البسيطة+البوابة < الزفاف < الزفاف+البوابة.
  int get rank => (base == 'plus' ? 2 : 0) + (gate ? 1 : 0);

  /// هل [other] فيه كل اللي في هذا الطلب وأكثر؟
  bool covers(OrderChoice other) => (base == 'plus' || other.base == 'standard') && (gate || !other.gate);

  OrderChoice copyWith({String? base, bool? gate}) => OrderChoice(base ?? this.base, gate: gate ?? this.gate);

  /// من صف دعوة أو باقة مخزّنة. [qrOverride] من تخصيص الأدمن: لو فيه تذاكر
  /// على البسيطة فهي مع البوابة.
  factory OrderChoice.fromTier(String? tier, {bool requestedGate = false, int? qrOverride}) {
    switch (tier) {
      case 'professional':
        return const OrderChoice('plus', gate: true);
      case 'plus':
        return OrderChoice('plus', gate: requestedGate || (qrOverride ?? 0) > 0);
      default:
        return OrderChoice('standard', gate: requestedGate || (qrOverride ?? 0) > 0);
    }
  }

  /// الطلب الحالي لدعوة من صفها (requested_* لو بانتظار الدفع، وإلا الباقة).
  factory OrderChoice.requestedFromRow(Map row) => OrderChoice.fromTier(
        row['requested_plan_tier'] as String?,
        requestedGate: row['requested_gate'] == true,
      );

  factory OrderChoice.activeFromRow(Map row) {
    final q = row['max_qr_tickets_override'];
    return OrderChoice.fromTier(row['plan_tier'] as String?, qrOverride: q is num ? q.toInt() : null);
  }

  @override
  bool operator ==(Object other) => other is OrderChoice && other.base == base && other.gate == gate;

  @override
  int get hashCode => Object.hash(base, gate);

  @override
  String toString() => 'OrderChoice($base, gate: $gate)';
}

/// "البسيطة"، "البسيطة + البوابة"، "الزفاف"، "الزفاف + البوابة"
String orderLabel(String base, {bool gate = false}) {
  final name = base == 'plus' ? 'الزفاف' : 'البسيطة';
  return gate ? '$name + البوابة' : name;
}

/// اسم طلب من باقة مخزّنة (professional = الزفاف + البوابة).
String orderLabelForTier(String? tier, {bool gate = false}) =>
    OrderChoice.fromTier(tier, requestedGate: gate).label;

/// سعر إضافة البوابة = الفرق بين باقة البوابة القديمة (professional) والزفاف.
int get gateAddonYer {
  final v = planInfo('professional').effectivePrice - planInfo('plus').effectivePrice;
  return v < 0 ? 0 : v;
}

int get gateAddonSar {
  final v = planInfo('professional').effectivePriceSaudi - planInfo('plus').effectivePriceSaudi;
  return v < 0 ? 0 : v;
}

/// "+5,000 ريال يمني قديم · 50 ريال سعودي"
String get gateAddonText => '+${formatDualPrice(gateAddonYer, gateAddonSar)}';

/// الفرق اللي يدفعه العميل لما يرقّي من [from] إلى [to] (حسب أسعار اليوم).
({int yer, int sar}) upgradeDifference(OrderChoice from, OrderChoice to) {
  final yer = to.priceYer - from.priceYer;
  final sar = to.priceSar - from.priceSar;
  return (yer: yer < 0 ? 0 : yer, sar: sar < 0 ? 0 : sar);
}

/// أهم ثلاث مزايا لكل باقة (تطلع بالبطاقة)، والكاملة خلف "كل المزايا".
const kOrderKeyFeatures = {
  'standard': ['حتى 50 ضيف ورد حضور', 'موسيقى وعدّ تنازلي ورابط الخريطة', 'دفتر التهاني والهدايا'],
  'plus': ['حتى 300 ضيف ورد حضور', 'فيديو الدعوة وعرض الصور', 'أشكال الأقسام وملف PDF'],
};

/// مزايا إضافة البوابة.
List<String> gateFeatures(String base) => [
      'تذكرة باركود لكل ضيف (حتى ${kGateTicketsByBase[base] ?? 50})',
      'الحارس يمسحها على الباب من أي جوال',
      'يشتغل حتى بدون نت، وتشوف مين دخل',
    ];
