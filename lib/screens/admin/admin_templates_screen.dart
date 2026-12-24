import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/event_category.dart';
import '../../models/template_model.dart' show kPaidPlanTiers, paidTierAtLeast, planTierLabel;
import '../../models/template_name.dart';
import '../../providers/auth_provider.dart';
import '../../providers/design_provider.dart';
import '../../providers/template_provider.dart';
import '../../services/server_error.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_template_plan_bar.dart';
import '../../widgets/template_transfer_actions.dart';
import '../design_screen.dart';
import '../template_gallery_screen.dart' show normalizeArabicSearch;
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
  String _query = '';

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
    final all = context.watch<TemplateProvider>().systemTemplates();
    final q = normalizeArabicSearch(_query);
    final templates = q.isEmpty ? all : all.where((t) => normalizeArabicSearch(t.name).contains(q)).toList();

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
        onPressed: () async {
          // أول شي: القالب لأي باقة، والمحرر يفتح بحدودها
          final design = context.read<DesignProvider>();
          final navigator = Navigator.of(context);
          final tier = await pickTemplatePlan(context);
          if (tier == null) return;
          design.resetBlank();
          design.setAdminTemplatePlan(tier);
          navigator.push(MaterialPageRoute(builder: (_) => const DesignScreen()));
        },
        icon: const Icon(Icons.add),
        label: const Text('تصميم قالب جديد'),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم القالب (${all.length} قالب)',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ),
            Expanded(
              child: templates.isEmpty
                  ? Center(child: Text(all.isEmpty ? 'لا توجد قوالب عامة بعد. اضغط "تصميم قالب جديد" للبدء.' : 'ما فيه قالب بهذا الاسم'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: templates.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final t = templates[index];
                        // كان ListTile والقائمة والأيقونات الثلاث بسطر واحد، فينعصر
                        // اسم القالب وينكسر حرف حرف. الحين: الاسم بسطر كامل، وتحته
                        // الباقة والأزرار.
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      // draftSnapshot قد ما يكون معبّى بعد (القائمة
                                      // المشتركة بين المعرض والأدمن مُقلَّصة عمداً) -
                                      // لون افتراضي بدل خطأ null.
                                      backgroundColor: t.draftSnapshot != null ? Color(t.draftSnapshot!.primaryColorValue) : AppColors.gold,
                                      child: const Icon(Icons.card_giftcard, color: Colors.white),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            t.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Text('المناسبة:', style: TextStyle(fontSize: 13, color: AppColors.textSoft)),
                                    const SizedBox(width: 8),
                                    DropdownButton<EventCategory>(
                                      value: t.category,
                                      underline: const SizedBox.shrink(),
                                      items: EventCategory.values
                                          .map((c) => DropdownMenuItem(value: c, child: Text(c.arabicLabel, style: const TextStyle(fontSize: 13))))
                                          .toList(),
                                      onChanged: (c) async {
                                        if (c == null || c == t.category) return;
                                        final provider = context.read<TemplateProvider>();
                                        try {
                                          await ServerError.withFreshSession(() => provider.setCategory(t.id, c));
                                        } catch (e) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('تعذّر تغيير المناسبة. ${ServerError.reason(e)}'),
                                                duration: const Duration(seconds: 8),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Text('الباقة:', style: TextStyle(fontSize: 13, color: AppColors.textSoft)),
                                    const SizedBox(width: 8),
                                    DropdownButton<String>(
                                      // القالب المسجّل 'free' (قبل إلغاء المجانية) يبان أساسي.
                                      value: paidTierAtLeast(t.requiredPlan),
                                      underline: const SizedBox.shrink(),
                                      // التسميات موحّدة عبر kPlanTierLabels.
                                      items: kPaidPlanTiers
                                          .map((tier) => DropdownMenuItem(value: tier, child: Text(planTierLabel(tier), style: const TextStyle(fontSize: 13))))
                                          .toList(),
                                      onChanged: (v) async {
                                        if (v == null || v == paidTierAtLeast(t.requiredPlan)) return;
                                        final provider = context.read<TemplateProvider>();
                                        try {
                                          await ServerError.withFreshSession(() => provider.setRequiredPlan(t.id, v));
                                        } catch (e) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('تعذّر تحديث الباقة. ${ServerError.reason(e)}'),
                                                duration: const Duration(seconds: 8),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      tooltip: 'فتح للتعديل في شاشة التصميم',
                                      onPressed: () async {
                                        final templatesProvider = context.read<TemplateProvider>();
                                        final design = context.read<DesignProvider>();
                                        final navigator = Navigator.of(context);
                                        try {
                                          final draft = await templatesProvider.fetchDraftFor(t.id);
                                          design.loadTemplateForEditing(t.copyWith(draftSnapshot: draft));
                                          // يفتح بحدود باقة القالب نفسه، ويقدر يغيّرها من الشريط
                                          design.setAdminTemplatePlan(paidTierAtLeast(t.requiredPlan));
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
                                    Builder(
                                      builder: (btnContext) => IconButton(
                                        icon: const Icon(Icons.file_download_outlined),
                                        tooltip: 'تصدير القالب (ZIP)',
                                        onPressed: () => exportTemplateWithUi(btnContext, t),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.drive_file_rename_outline),
                                      tooltip: 'إعادة تسمية',
                                      onPressed: () => _renameDialog(context, t.id, t.name),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                      tooltip: 'حذف',
                                      onPressed: () => _confirmDelete(context, t.id, t.name),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _renameDialog(BuildContext context, String id, String currentName) {
    final controller = TextEditingController(text: currentName);
    final provider = context.read<TemplateProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final userId = context.read<AuthProvider>().userId;
    String? nameError;
    bool saving = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('إعادة تسمية القالب'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(errorText: nameError, errorMaxLines: 3),
            onChanged: (_) {
              if (nameError != null) setState(() => nameError = null);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final newName = controller.text.trim();
                      if (newName.isEmpty) {
                        setState(() => nameError = 'اكتب اسم القالب.');
                        return;
                      }
                      setState(() => saving = true);
                      try {
                        await provider.renameTemplate(id, newName, userId: userId);
                        if (ctx.mounted && ModalRoute.of(ctx)?.isCurrent == true) Navigator.pop(ctx);
                      } catch (e) {
                        final message = isTemplateNameTakenError(e)
                            ? kTemplateNameTakenMessage
                            : 'تعذّر حفظ الاسم الجديد، حاول مرة أخرى.';
                        if (ctx.mounted && ModalRoute.of(ctx)?.isCurrent == true) {
                          setState(() {
                            saving = false;
                            nameError = message;
                          });
                        } else {
                          messenger.showSnackBar(SnackBar(content: Text(message)));
                        }
                      }
                    },
              child: const Text('حفظ'),
            ),
          ],
        ),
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
