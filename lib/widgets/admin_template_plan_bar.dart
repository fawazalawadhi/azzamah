import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/plan_catalog.dart';
import '../models/template_model.dart' show kPaidPlanTiers, planTierLabel;
import '../models/template_plan_check.dart';
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../theme/app_theme.dart';

/// للأدمن بس: يختار باقة القالب قبل ما يبدأ يصمم. يرجع null لو ألغى.
Future<String?> pickTemplatePlan(BuildContext context, {String? current}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('القالب لأي باقة؟'),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            'المحرر يفتح لك مميزات الباقة بس، والباقي يطلع مقفول باسم الباقة اللي تفتحه.',
            style: TextStyle(fontSize: 13, color: AppColors.textSoft, height: 1.5),
          ),
        ),
        for (final tier in kPaidPlanTiers)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, tier),
            child: Row(
              children: [
                Icon(
                  tier == current ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: AppColors.mulberry,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(planTierLabel(tier), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(planInfo(tier).tagline, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// شريط فوق المحرر يبين باقة القالب وحدودها والمقفول فيها، وزر لتغييرها.
/// يطلع للأدمن بس، ووقت تصميم قالب لباقة (adminTemplatePlan).
class AdminTemplatePlanBar extends StatefulWidget {
  /// يفتح قائمة المقفول من البداية (للصور والاختبارات).
  final bool initiallyOpen;
  const AdminTemplatePlanBar({super.key, this.initiallyOpen = false});

  @override
  State<AdminTemplatePlanBar> createState() => _AdminTemplatePlanBarState();
}

class _AdminTemplatePlanBarState extends State<AdminTemplatePlanBar> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().isAdmin;
    final design = context.watch<DesignProvider>();
    final tier = design.adminTemplatePlan;
    if (!isAdmin || tier == null) return const SizedBox.shrink();
    final limits = design.planLimits;
    final locked = limits.tier == tier ? lockedFeatures(limits) : const <LockedFeature>[];

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.mulberryTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.mulberry.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_outlined, size: 20, color: AppColors.mulberry),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'قالب لباقة '),
                    TextSpan(text: planTierLabel(tier), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ]),
                  style: const TextStyle(fontSize: 14, color: AppColors.ink),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppColors.mulberry,
                ),
                onPressed: () async {
                  final picked = await pickTemplatePlan(context, current: tier);
                  if (picked != null) design.setAdminTemplatePlan(picked);
                },
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: const Text('تغيير'),
              ),
            ],
          ),
          if (design.editingTemplate != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                'تعدّل قالب «${design.editingTemplate!.name}» نفسه',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.mulberry),
              ),
            ),
          Text(planLimitsSummary(limits), style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
          if (locked.isNotEmpty)
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 14, color: AppColors.mulberry),
                    const SizedBox(width: 4),
                    Text(
                      '${locked.length} مقفولة بهذي الباقة',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.mulberry),
                    ),
                    Icon(_open ? Icons.expand_less : Icons.expand_more, size: 18, color: AppColors.mulberry),
                  ],
                ),
              ),
            ),
          if (locked.isNotEmpty && _open) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in locked)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline, size: 13, color: AppColors.textMuted),
                        const SizedBox(width: 4),
                        Text(
                          '${f.label} · ${planTierLabel(f.unlockTier)}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
