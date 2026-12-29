import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order_plan.dart';
import '../models/template_model.dart' show invitationAwaitingPayment;
import '../models/template_plan_check.dart';
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../screens/manual_payment_screen.dart';
import '../services/order_service.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import 'order_plan_sheet.dart';

/// ترقية دعوة مدفوعة: يختار الباقة الأعلى، نسجّل طلبه، ونفتح الدفع بالفرق.
Future<void> startUpgradeFlow(
  BuildContext context, {
  required String invitationId,
  required String? referenceCode,
  required OrderChoice current,
}) async {
  if (current.rank >= const OrderChoice('plus', gate: true).rank) return;
  final picked = await showOrderPlanSheet(
    context,
    initial: current.base == 'standard' ? const OrderChoice('plus') : current.copyWith(gate: true),
    minimum: current,
    title: 'ترقية باقة دعوتك',
    subtitle: 'تدفع الفرق بس، وتصميمك يبقى مثل ما هو.',
    confirmLabel: 'كمّل للدفع',
  );
  if (picked == null || !context.mounted) return;
  await requestUpgrade(invitationId, picked);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ManualPaymentScreen(
        referenceCode: referenceCode,
        initialTier: picked.tier,
        initialGate: picked.gate,
        invitationId: invitationId,
        upgradeFrom: current,
      ),
    ),
  );
}

/// من خارج المحرر (قائمة الضيوف، الردود): دعوة ما اندفعت تفتح الدفع بباقتها
/// المطلوبة، والمدفوعة ترقية بالفرق بس.
Future<void> openPayOrUpgrade(BuildContext context, String invitationId) async {
  Map<String, dynamic>? row;
  try {
    row = await supabase.from('invitations').select().eq('id', invitationId).maybeSingle();
  } catch (e) {
    debugPrint('openPayOrUpgrade: $e');
  }
  if (!context.mounted) return;
  if (row == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح صفحة الدفع، حاول مرة ثانية')));
    return;
  }
  final referenceCode = row['reference_code'] as String?;
  if (invitationAwaitingPayment(row)) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManualPaymentScreen(
          referenceCode: referenceCode,
          initialTier: row!['requested_plan_tier'] as String?,
          initialGate: row['requested_gate'] == true,
          invitationId: invitationId,
        ),
      ),
    );
    return;
  }
  await startUpgradeFlow(context, invitationId: invitationId, referenceCode: referenceCode, current: OrderChoice.activeFromRow(row));
}

/// يغيّر باقة التصميم المفتوح: قبل الدفع بحرية، وبعده ترقية بالفرق.
Future<void> changeOrderFromEditor(BuildContext context, {OrderChoice? suggest}) async {
  final design = context.read<DesignProvider>();
  final current = design.order;
  if (design.canChangeOrderFreely) {
    final picked = await showOrderPlanSheet(
      context,
      initial: suggest ?? current,
      title: 'غيّر باقة دعوتك',
      subtitle: 'تصميمك ما يتغيّر. اللي فوق الباقة ينحفظ ويختفي من الدعوة، ويرجع لو رجعت للباقة الأعلى.',
      confirmLabel: 'اعتمد الباقة',
    );
    if (picked == null || picked == current || !context.mounted) return;
    await design.setOrder(picked);
    if (!context.mounted) return;
    final hidden = featuresAbovePlan(design.draft, design.planLimits);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(hidden.isEmpty
          ? 'باقتك الحين ${picked.label}'
          : 'باقتك الحين ${picked.label}. ${hidden.length} من مزايا التصميم مخفية ومحفوظة، وترجع لو رجعت للزفاف.'),
    ));
    return;
  }
  final id = design.editingInvitationId;
  if (id == null) return;
  await startUpgradeFlow(context, invitationId: id, referenceCode: design.referenceCode, current: current);
}

/// شريط صغير فوق المحرر للعميل: باقته الحين وسعرها، وزر تغيير أو ترقية.
/// لو بالتصميم مزايا فوق الباقة، يقول إنها مخفية ومحفوظة (ما تنحذف).
class CustomerPlanBar extends StatelessWidget {
  const CustomerPlanBar({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final design = context.watch<DesignProvider>();
    if (auth.isAdmin || auth.isPartner || design.viewingInvitationId != null) return const SizedBox.shrink();
    final order = design.order;
    final free = design.canChangeOrderFreely;
    final top = order.rank >= const OrderChoice('plus', gate: true).rank;
    final hidden = featuresAbovePlan(design.draft, design.planLimits);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.mulberryTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.mulberry.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_outlined, size: 19, color: AppColors.mulberry),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'باقتك: '),
                    TextSpan(text: order.label, style: const TextStyle(fontWeight: FontWeight.w900)),
                    if (free) TextSpan(text: '  ·  ${order.dualPriceText}', style: const TextStyle(fontSize: 11.5, color: AppColors.textSoft)),
                  ]),
                  style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                ),
              ),
              if (free || !top)
                TextButton(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: AppColors.mulberry),
                  onPressed: () => changeOrderFromEditor(context),
                  child: Text(free ? 'تغيير' : 'ترقية', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
          if (hidden.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 27),
              child: Text(
                '${hidden.length == 1 ? 'ميزة وحدة' : '${hidden.length} مزايا'} في التصميم فوق ${order.label}: محفوظة ومخفية من الدعوة.',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSoft, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}
