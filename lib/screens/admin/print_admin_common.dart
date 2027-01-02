import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../theme/app_theme.dart';

/// قطع مشتركة لشاشات «مطبوعات المناسبات».

String printAdminError(Object e) {
  if (e is PostgrestException) {
    if (e.code == '42501') return 'هذا الحساب ما عنده صلاحية أدمن فعلياً بقاعدة البيانات';
    if (e.code == '42P01' || e.code == 'PGRST205') return 'شغّل ملف phase34_print_section.sql في Supabase أول.';
    return e.message;
  }
  return 'تأكد من الاتصال وحاول مرة ثانية';
}

void printSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> printConfirm(BuildContext context, {required String title, required String body, String action = 'حذف'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

/// يعرض خطأ تحميل مع زر إعادة المحاولة.
class PrintLoadError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const PrintLoadError({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('حاول مرة ثانية')),
            ],
          ),
        ),
      );
}

class PrintEmpty extends StatelessWidget {
  final IconData icon;
  final String message;
  const PrintEmpty({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.mulberryTint,
                child: Icon(icon, size: 32, color: AppColors.mulberry),
              ),
              const SizedBox(height: 14),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSoft, height: 1.7)),
            ],
          ),
        ),
      );
}

/// عنوان مجموعة + كرت أبيض تحته.
class PrintFormSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const PrintFormSection({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.textSoft)),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ],
      );
}

/// شارة حالة طلب.
class PrintStatusPill extends StatelessWidget {
  final String status;
  final String label;
  const PrintStatusPill({super.key, required this.status, required this.label});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'changes' => (AppColors.warningBg, AppColors.warning),
      'approved' || 'ready' || 'delivered' => (AppColors.successBg, AppColors.success),
      'cancelled' => (AppColors.dangerBg, AppColors.danger),
      _ => (AppColors.mulberryTint, AppColors.mulberry),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }
}
