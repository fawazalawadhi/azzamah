import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/event_category.dart';
import '../../models/template_model.dart' show kPaidPlanTiers, paidTierAtLeast, planTierLabel;
import '../../providers/design_provider.dart';
import '../../providers/template_provider.dart';
import '../../theme/app_theme.dart';
import '../design_screen.dart';
import 'admin_plans_screen.dart';

/// شاشة الأدمن: عرض كل القوالب العامة الحالية، مع إمكانية التعديل عليها
/// (يفتح نفس شاشة التصميم التي يستخدمها أي مستخدم) أو حذفها أو إعادة تسميتها
/// أو تغيير الباقة المطلوبة لها. لإضافة قالب جديد: الأدمن يضغط "تصميم
/// قالب جديد"، يصمم عبر شاشة التصميم العادية، وعند الحفظ يفعّل خيار "قالب
/// عام" ويختار الباقة المطلوبة ليظهر للجميع في المعرض (مقيّداً أو مجانياً).
class AdminTemplatesScreen extends StatefulWidget {
  const AdminTemplatesScreen({super.key});

  @override
  State<AdminTemplatesScreen> createState() => _AdminTemplatesScreenState();
}

class _AdminTemplatesScreenState extends State<AdminTemplatesScreen> {
  bool _regenerating = false;
  bool _backfillingThumbnails = false;

  Future<void> _regenerateAll() async {
    final provider = context.read<TemplateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _regenerating = true);
    try {
      final result = await provider.regenerateAllPreviews();
      messenger.showSnackBar(
        SnackBar(content: Text('تم توليد ${result.success} صفحة معاينة${result.failed > 0 ? '، وفشل ${result.failed}' : ''}.')),
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّرت إعادة التوليد، تأكد من الاتصال.')));
    } finally {
      if (mounted) setState(() => _regenerating = false);
    }
  }

  Future<void> _backfillThumbnails() async {
    final provider = context.read<TemplateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _backfillingThumbnails = true);
    try {
      final result = await provider.backfillThumbnails();
      messenger.showSnackBar(
        SnackBar(content: Text('تم توليد ${result.success} مصغّرة${result.failed > 0 ? '، وفشل ${result.failed}' : ''}.')),
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر توليد المصغّرات، تأكد من الاتصال.')));
    } finally {
      if (mounted) setState(() => _backfillingThumbnails = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templates = context.watch<TemplateProvider>().systemTemplates();

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة الأدمن - القوالب العامة'),
        actions: [
          IconButton(
            icon: _regenerating
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.refresh),
            tooltip: 'إعادة توليد كل صفحات المعاينة (للقوالب القديمة قبل نظام المعاينة الدائمة)',
            onPressed: _regenerating ? null : _regenerateAll,
          ),
          IconButton(
            icon: _backfillingThumbnails
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.image_outlined),
            tooltip: 'توليد مصغّرات مضغوطة للقوالب القديمة (قبل نظام المصغّرات)',
            onPressed: _backfillingThumbnails ? null : _backfillThumbnails,
          ),
          IconButton(
            icon: const Icon(Icons.workspace_premium_outlined),
            tooltip: 'إدارة باقات المستخدمين',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPlansScreen()));
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          context.read<DesignProvider>().resetBlank();
          Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignScreen()));
        },
        icon: const Icon(Icons.add),
        label: const Text('تصميم قالب جديد'),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: templates.isEmpty
            ? const Center(child: Text('لا توجد قوالب عامة بعد. اضغط "تصميم قالب جديد" للبدء.'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: templates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final t = templates[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      leading: CircleAvatar(
                        // draftSnapshot قد ما يكون معبّى بعد (القائمة
                        // المشتركة بين المعرض والأدمن مُقلَّصة عمداً لتسريع
                        // فتح المعرض للعميل) - لون افتراضي بدل خطأ null.
                        backgroundColor: t.draftSnapshot != null
                            ? Color(t.draftSnapshot!.primaryColorValue)
                            : AppColors.gold,
                        child: const Icon(Icons.card_giftcard, color: Colors.white),
                      ),
                      title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(t.category.arabicLabel),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButton<String>(
                            // القالب المسجّل 'free' (قبل إلغاء المجانية) يبان أساسي.
                            value: paidTierAtLeast(t.requiredPlan),
                            underline: const SizedBox.shrink(),
                            // كانت التسميات هنا محلية ("قياسية+"/"بلس+"/"احترافية")
                            // ومختلفة عن الأسماء الفعلية المعروضة للعميل بباقي
                            // الشاشات - الآن موحّدة عبر kPlanTierLabels.
                            items: kPaidPlanTiers
                                .map((tier) => DropdownMenuItem(value: tier, child: Text(planTierLabel(tier), style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (v) async {
                              if (v == null || v == paidTierAtLeast(t.requiredPlan)) return;
                              try {
                                await context.read<TemplateProvider>().setRequiredPlan(t.id, v);
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('تعذّر تحديث الباقة، حاول مرة أخرى.')),
                                  );
                                }
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: 'فتح للتعديل في شاشة التصميم',
                            onPressed: () async {
                              final templatesProvider = context.read<TemplateProvider>();
                              final design = context.read<DesignProvider>();
                              final navigator = Navigator.of(context);
                              try {
                                final draft = await templatesProvider.fetchDraftFor(t.id);
                                design.loadFromTemplate(t.copyWith(draftSnapshot: draft));
                                navigator.push(MaterialPageRoute(builder: (_) => const DesignScreen()));
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('تعذّر تحميل القالب، حاول مرة أخرى.')),
                                  );
                                }
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.drive_file_rename_outline),
                            tooltip: 'إعادة تسمية',
                            onPressed: () => _renameDialog(context, t.id, t.name),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                            onPressed: () => _confirmDelete(context, t.id, t.name),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _renameDialog(BuildContext context, String id, String currentName) {
    final controller = TextEditingController(text: currentName);
    final provider = context.read<TemplateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية القالب'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final newName = controller.text.trim();
              Navigator.pop(ctx);
              try {
                await provider.renameTemplate(id, newName);
              } catch (_) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('تعذّر حفظ الاسم الجديد، حاول مرة أخرى.')),
                );
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  void _confirmDelete(BuildContext context, String id, String name) {
    final provider = context.read<TemplateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف القالب'),
        content: Text('متأكد تبي تحذف "$name"؟ هذا الإجراء لا يمكن التراجع عنه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await provider.deleteTemplate(id);
              } catch (_) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('تعذّر حذف القالب، حاول مرة أخرى.')),
                );
              }
            },
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }
}
