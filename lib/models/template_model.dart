import 'event_category.dart';
import 'invitation_draft.dart';

/// يمثّل قالب دعوة: إما قالب عام أضافه الأدمن (isSystemTemplate = true)
/// أو قالب خاص حفظه مستخدم بعد تصميمه (isSystemTemplate = false).
///
/// القالب هنا هو ببساطة "لقطة كاملة" (snapshot) من InvitationDraft وقت الحفظ:
/// كل الأقسام، محتواها، ترتيبها، وحالتها، بالإضافة لاسم القالب وتصنيفه.
/// هذا يعني: نفس شاشة التصميم يستخدمها المستخدم العادي والأدمن، والفرق فقط
/// في checkbox "قالب عام" وقت الحفظ.
class TemplateModel {
  final String id;
  final String name; // اسم القالب في معرض القوالب
  final EventCategory category;
  final String thumbnailImagePath; // نفس صورة الغلاف - تُستخدم كصورة مصغرة بالمعرض

  // اللقطة الكاملة القابلة لإعادة التحميل بالكامل. **nullable عمداً:**
  // القائمة الأولية بمعرض القوالب (loadTemplates) ما تجيب هذا الحقل من
  // قاعدة البيانات - وزنه غير ضروري لمجرد عرض بطاقات المعرض (اسم + صورة
  // مصغّرة + تصنيف)، وكان يُحمَّل لكل القوالب دفعة وحدة حتى لو المستخدم
  // بيفتح قالب واحد بس. يُملأ لاحقاً فقط عند فتح قالب فعلياً عبر
  // TemplateProvider.fetchDraftFor().
  final InvitationDraft? draftSnapshot;

  final bool isSystemTemplate;
  final String? ownerUserId; // فارغ للقوالب العامة
  final DateTime createdAt;

  /// الباقة الدنيا المطلوبة لاستخدام هذا القالب (قوالب عامة فقط - القوالب
  /// الخاصة بالمستخدمين ليست مقيّدة بباقة). القيم: free / standard /
  /// professional، بنفس تسميات plan_tier بجدول profiles. المرحلة 5:
  /// "فرض تمييز القوالب حسب الباقة".
  final String requiredPlan;

  const TemplateModel({
    required this.id,
    required this.name,
    required this.category,
    required this.thumbnailImagePath,
    this.draftSnapshot,
    required this.isSystemTemplate,
    this.ownerUserId,
    required this.createdAt,
    this.requiredPlan = 'free',
  });

  TemplateModel copyWith({
    String? name,
    EventCategory? category,
    String? thumbnailImagePath,
    InvitationDraft? draftSnapshot,
    bool? isSystemTemplate,
    String? requiredPlan,
  }) {
    return TemplateModel(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      thumbnailImagePath: thumbnailImagePath ?? this.thumbnailImagePath,
      draftSnapshot: draftSnapshot ?? this.draftSnapshot,
      isSystemTemplate: isSystemTemplate ?? this.isSystemTemplate,
      ownerUserId: ownerUserId,
      createdAt: createdAt,
      requiredPlan: requiredPlan ?? this.requiredPlan,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category.name,
        'thumbnailImagePath': thumbnailImagePath,
        'draftSnapshot': draftSnapshot?.toJson(),
        'isSystemTemplate': isSystemTemplate,
        'ownerUserId': ownerUserId,
        'createdAt': createdAt.toIso8601String(),
        'requiredPlan': requiredPlan,
      };

  factory TemplateModel.fromJson(Map<String, dynamic> json) => TemplateModel(
        id: json['id'] as String,
        name: json['name'] as String,
        category: EventCategoryLabel.fromKey(json['category'] as String),
        thumbnailImagePath: json['thumbnailImagePath'] as String,
        draftSnapshot: json['draftSnapshot'] == null
            ? null
            : InvitationDraft.fromJson(json['draftSnapshot'] as Map<String, dynamic>),
        isSystemTemplate: json['isSystemTemplate'] as bool,
        ownerUserId: json['ownerUserId'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        requiredPlan: json['requiredPlan'] as String? ?? 'free',
      );
}

/// ترتيب الباقات من الأدنى للأعلى - يُستخدم لمقارنة "هل باقة المستخدم
/// تكفي لهذا القالب" (index الباقة >= index القالب المطلوب).
/// **تصحيح فجوة حقيقية:** كانت هذي القائمة ناقصة 'plus' بالكامل. أي
/// دعوة بباقة "بلس" كانت ترجع rank = 0 (نفس المجانية بالضبط، لأن
/// indexOf يرجع -1 وplanTierRank يحوّلها لـ0) - يعني عميل دافع 7,500 ﷼
/// كان يشوف كل القوالب القياسية/الاحترافية مقفولة عليه، عكس الجدول
/// المرجعي تماماً ("بلس" = كل القوالب بما فيها الاحترافية).
const kPlanTierOrder = ['free', 'standard', 'plus', 'professional'];

int planTierRank(String tier) {
  final i = kPlanTierOrder.indexOf(tier);
  return i == -1 ? 0 : i;
}

/// الباقات اللي تقدر تنطلب أو تنعطى لدعوة. ما فيه نشر مجاني: 'free' باقية
/// بقاعدة البيانات بس كحالة "لسه ما انفتحت" (ودعوات قديمة انتشرت قبل
/// الإلغاء)، وما تنعرض كخيار لا للعميل ولا للأدمن.
const kPaidPlanTiers = ['standard', 'plus', 'professional'];

/// أقل باقة مدفوعة تكفي لـ [tier]: القالب أو الطلب المسجّل 'free' (قديم)
/// يصير الأساسية، والباقي كما هو.
String paidTierAtLeast(String? tier) =>
    planTierRank(tier ?? 'free') < planTierRank('standard') ? 'standard' : tier!;

/// المصدر الوحيد الموثوق لاسم الباقة بالعربي - يطابق تماماً الأسماء
/// المعروضة فعلياً للعميل بشاشة الدفع اليدوي (manual_payment_screen.dart)
/// وشاشة إدارة الباقات بالأدمن (admin_plans_screen.dart). قبل هذا الثابت،
/// كل شاشة كانت تعرّف نسختها الخاصة من هذي التسميات (وبعضها كان ناقص
/// 'plus' بالكامل، فيرجع النص الإنجليزي الخام "plus" للعميل بدل اسم
/// عربي) - أي إضافة/تعديل مستقبلي لاسم باقة يكفي تعديله هنا فقط.
const Map<String, String> kPlanTierLabels = {
  'free': 'مجانية',
  'standard': 'البسيطة',
  'plus': 'الزفاف',
  'professional': 'الزفاف + البوابة',
};

/// اسم الباقة بالعربي حسب [kPlanTierLabels]، مع رجوع آمن لمعرّف الباقة
/// نفسه (tier) لو وصلت قيمة غير متوقعة - أفضل من إخفاء الخطأ بصمت لأنه
/// يبيّن فوراً وجود باقة جديدة لم تُضَف بعد لهذي القائمة.
String planTierLabel(String tier) => kPlanTierLabels[tier] ?? tier;

/// هل الدعوة لسه بانتظار تأكيد الدفع؟ الدعوة المحجوزة لقالب مدفوع تنضاف
/// بحالة 'pending'. لما الأدمن يأكد الدفع ويعطيها باقة مدفوعة تصير
/// مدفوعة حتى لو حالة الدفع ما تغيّرت بقاعدة البيانات (قبل تشغيل المرحلة 6
/// ما كان فيه شي يغيّرها، فكانت تبقى "بانتظار الدفع" للأبد).
bool invitationAwaitingPayment(Map invitation) =>
    invitation['payment_status'] == 'pending' && ((invitation['plan_tier'] as String?) ?? 'free') == 'free';

/// أيام بقاء تصميم الدعوة بعد رفض طلبها، وبعدها ينحذف تلقائياً (نفس المدة
/// بـ security-fix/phase32_reject_invitation.sql).
const int kRejectedKeepDays = 3;

/// الأدمن رفض طلب الدعوة وهي لسه ما اندفعت. لو فتحها بعدين (باقة مدفوعة)
/// يسقط الرفض.
bool invitationRejected(Map invitation) =>
    invitationAwaitingPayment(invitation) && invitation['rejected_at'] != null;

/// متى ينحذف تصميم الدعوة المرفوضة (بتوقيت الجهاز)، أو null لو مو مرفوضة.
DateTime? rejectedDeletionTime(Map invitation) {
  if (!invitationRejected(invitation)) return null;
  final at = DateTime.tryParse('${invitation['rejected_at']}');
  return at?.toLocal().add(const Duration(days: kRejectedKeepDays));
}

/// سطر الرفض اللي يشوفه صاحب الدعوة.
String rejectedNotice(DateTime? deleteAt) => deleteAt == null
    ? 'طلبك انرفض، والتصميم ينحذف بعد $kRejectedKeepDays أيام'
    : 'طلبك انرفض. التصميم باقي لين ${deleteAt.day}/${deleteAt.month}/${deleteAt.year} وبعدها ينحذف';

/// الدعوة مفتوحة (مدفوعة أو من حساب شريك) بس صفحة ضيوفها ما انرفعت، فما
/// لها رابط شغّال لين يضغط صاحبها «نشر» من التطبيق. [published] = قيمة
/// isPublished المحفوظة بمسودة الدعوة.
bool invitationReadyToPublish(Map invitation, {required bool published}) =>
    !invitationAwaitingPayment(invitation) &&
    !published &&
    (invitation['requested_plan_tier'] != null || invitation['issued_by_partner'] == true);

/// الباقة اللي تنعرض للدعوة: المطلوبة لو لسه بانتظار الدفع، وإلا الفعلية.
String invitationShownTier(Map invitation) =>
    ((invitationAwaitingPayment(invitation) ? invitation['requested_plan_tier'] : invitation['plan_tier']) as String?) ??
    'free';
