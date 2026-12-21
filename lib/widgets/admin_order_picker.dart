import 'package:flutter/material.dart';

import '../models/order_plan.dart';
import '../theme/app_theme.dart';

const kAllOrders = [
  OrderChoice('standard'),
  OrderChoice('standard', gate: true),
  OrderChoice('plus'),
  OrderChoice('plus', gate: true),
];

/// للأدمن: يختار الباقة والبوابة اللي دفع عليها العميل (أو يعدّلها).
/// [requested] = اللي طلبه العميل، ويتعلّم عليه "طلبها".
Future<OrderChoice?> pickAdminOrder(
  BuildContext context, {
  required String title,
  required String subtitle,
  OrderChoice? requested,
  OrderChoice? current,
  String confirmLabel = 'فعّلها',
}) {
  var choice = requested ?? current ?? OrderChoice.wedding;
  return showDialog<OrderChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: const TextStyle(fontSize: 13, height: 1.5)),
            if (current != null) ...[
              const SizedBox(height: 4),
              Text('الحالية: ${current.label}', style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            ],
            const SizedBox(height: 6),
            const Text('تأكد إن المبلغ وصل قبل التفعيل.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: 12),
            for (final o in kAllOrders)
              RadioListTile<OrderChoice>(
                value: o,
                groupValue: choice,
                dense: true,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => choice = v ?? choice),
                title: Text(o.label + (o == requested ? '  (طلبها)' : ''),
                    style: TextStyle(fontWeight: o == requested ? FontWeight.w800 : FontWeight.w600)),
                subtitle: Text(
                  o.gate ? '${o.dualPriceText} · ${o.gateTickets} تذكرة والحارس' : o.dualPriceText,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, choice), child: Text(confirmLabel)),
        ],
      ),
    ),
  );
}
