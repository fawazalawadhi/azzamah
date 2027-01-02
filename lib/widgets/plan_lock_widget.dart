import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/auth_provider.dart';
import '../screens/manual_payment_screen.dart';
import '../theme/app_theme.dart';

/// ودجت "🔒 قم بترقية باقتك" الموحّد - قرار المرحلة 0 من خطة تنفيذ نظام
/// الباقات (نص: "قم بترقية باقتك لاكتشاف هذه الميزة" + أيقونة تاج
/// Icons.workspace_premium، نفس الهوية البصرية المستخدمة أصلاً بشاشة الأدمن
/// للباقة الاحترافية).
///
/// كان مذكوراً بالمرحلة 2 كملف مُسلَّم ومدموج، لكنه تكشّف أثناء مراجعة
/// المرحلة 3 إنه غير موجود فعلياً بالمشروع - الشاشات كانت تستخدم بدلاً عنه
/// رسائل نصية عادية بـ AlertDialog، شغّالة وظيفياً لكن غير موحّدة الشكل ولا
/// تربط المستخدم بشاشة الترقية الفعلية (`ManualPaymentScreen`، أُنجزت
/// بالمرحلة 5). هذا الملف يسدّ الفجوتين معاً: شكل موحّد + ربط حقيقي بمسار
/// الدفع اليدوي.
///
/// [PlanLockNotice]: بانر ثابت داخل الشاشة (مثل "عندك ردود مخفية").
/// [PlanLockedAction]: حوار يظهر لحظة محاولة استخدام ميزة مقفلة.

/// النص الافتراضي الموحّد لكل شاشات القفل - قرار المرحلة 0.
const String kPlanLockDefaultMessage = 'قم بترقية باقتك لاكتشاف هذه الميزة';

/// رقم واتساب عزّامة (نفس الرقم المستخدم بشاشة الدفع اليدوي).
const String kAzzamahWhatsapp = '967783092182';

/// هل الحساب الحالي شريك؟ الشريك ما يشوف أي دفع أو ترقية، بدلها رسالة
/// "تواصل مع عزّامة" لأن باقته وعدد دعواته متفق عليها معه مباشرة.
bool isPartnerAccount(BuildContext context) {
  try {
    return Provider.of<AuthProvider>(context, listen: false).isPartner;
  } catch (_) {
    return false;
  }
}

/// حوار موحّد للشريك: يشرح السبب ويعطيه زر تواصل عبر واتساب.
Future<void> showPartnerContactDialog(
  BuildContext context, {
  String title = 'تواصل مع عزّامة',
  required String body,
}) {
  String partnerName = '';
  try {
    partnerName = Provider.of<AuthProvider>(context, listen: false).partner?.displayName ?? '';
  } catch (_) {}
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.handshake_outlined, color: AppColors.mulberry, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً')),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.mulberry),
          onPressed: () async {
            Navigator.pop(ctx);
            final who = partnerName.isEmpty ? '' : ' ($partnerName)';
            final uri = Uri.parse(
              'https://wa.me/$kAzzamahWhatsapp?text=${Uri.encodeComponent('السلام عليكم، أنا شريك عزّامة$who وأبي أتواصل بخصوص حساب الشراكة.')}',
            );
            try {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            } catch (_) {}
          },
          icon: const Icon(Icons.chat_outlined, size: 18),
          label: const Text('تواصل'),
        ),
      ],
    ),
  );
}

const String kPartnerFeatureLockedMessage =
    'هذه الميزة خارج باقة الشراكة المتفق عليها. تواصل مع عزّامة لو تحتاجها.';

void _openUpgradeScreen(BuildContext context, String? referenceCode) {
  if (isPartnerAccount(context)) {
    showPartnerContactDialog(context, body: kPartnerFeatureLockedMessage);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ManualPaymentScreen(referenceCode: referenceCode)),
  );
}

/// بانر ثابت (Inline) يُستخدم داخل جسم الشاشة لعرض قفل ميزة معيّنة، مثل
/// "عندك ردود مخفية" أو "معرض الصور وصل لحده". يحتوي زر "ترقية" مدمج يفتح
/// مباشرة شاشة الدفع اليدوي - إن مُرِّر [referenceCode] الخاص بالدعوة، تفتح
/// الشاشة معبّأة به مباشرة؛ وإلا (`null`) تفتح بالمسار العام.
class PlanLockNotice extends StatelessWidget {
  final String? message;
  final String? referenceCode;
  final VoidCallback? onUpgrade;
  final bool compact;

  const PlanLockNotice({
    super.key,
    this.message,
    this.referenceCode,
    this.onUpgrade,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: AppColors.pinkDeep.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.pinkDeep.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.workspace_premium, color: AppColors.pinkDeep, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message ?? kPlanLockDefaultMessage,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.pinkDeep,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: isPartnerAccount(context)
                ? () => showPartnerContactDialog(context, body: kPartnerFeatureLockedMessage)
                : (onUpgrade ?? () => _openUpgradeScreen(context, referenceCode)),
            child: Text(isPartnerAccount(context) ? 'تواصل' : 'ترقية', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

/// حوار قفل موحّد يظهر لحظة محاولة استخدام ميزة تتطلب ترقية الباقة (بدل
/// AlertDialog نصي عادي مختلف بكل شاشة). يوفّر [show] الثابتة لاستدعاء
/// سريع بسطر واحد من أي شاشة.
class PlanLockedAction {
  PlanLockedAction._();

  /// [title]/[body]: نفس نصوص الترقية المستخدمة أصلاً بكل شاشة (بدون
  /// تغيير بالمحتوى، فقط توحيد الشكل).
  /// [referenceCode]: رقم الدعوة المرجعي إن كان معروفاً بسياق الشاشة
  /// (يفتح شاشة الدفع معبّأة به مباشرة)، أو `null` لمسار عام.
  /// [onUpgrade]: بديل عن فتح شاشة الدفع العامة (ترقية دعوة بعينها).
  /// [showUpgradeButton] = false لو الباقة الحالية أعلى باقة أصلاً (وصلت
  /// لحد الباقة الاحترافية) - عندها ما فيه ترقية تالية تُعرض، فقط "حسناً".
  static Future<void> show(
    BuildContext context, {
    required String title,
    required String body,
    String? referenceCode,
    VoidCallback? onUpgrade,
    bool showUpgradeButton = true,
  }) {
    if (isPartnerAccount(context)) {
      return showPartnerContactDialog(context, title: title, body: kPartnerFeatureLockedMessage);
    }
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.workspace_premium, color: AppColors.pinkDeep, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(title)),
          ],
        ),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً')),
          if (showUpgradeButton)
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                if (onUpgrade != null) {
                  onUpgrade();
                } else {
                  _openUpgradeScreen(context, referenceCode);
                }
              },
              child: const Text('ترقية الآن'),
            ),
        ],
      ),
    );
  }
}
