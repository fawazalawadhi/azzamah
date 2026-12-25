import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/invitation_draft.dart';
import '../models/template_model.dart' show TemplateModel, paidTierAtLeast;
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../providers/template_provider.dart';
import '../screens/design_screen.dart';
import '../services/template_transfer.dart';
import '../theme/app_theme.dart';

/// أزرار تصدير القالب واستيراده (للأدمن). الصلاحية الحقيقية بالسيرفر،
/// وهنا بس نخفي الأزرار عن غير الأدمن ونعرض التقدم والأخطاء.

/// يصدّر [template] كملف ZIP ويحفظه بالجوال (وبالويب ينزّله).
Future<void> exportTemplateWithUi(BuildContext context, TemplateModel template) {
  final provider = context.read<TemplateProvider>();
  return saveZipWithUi(
    context,
    name: template.name,
    busyText: 'نجهّز ملف القالب...',
    errorTitle: 'تعذّر تصدير القالب',
    build: () => provider.exportTemplateZip(template),
  );
}

/// ينزّل تصميم دعوة منشورة (دعوة شريك مثلاً) كملف ZIP بنفس صيغة القالب،
/// فيقدر الأدمن يستورده ويشوفه كامل.
Future<void> exportDraftWithUi(
  BuildContext context, {
  required String name,
  required String requiredPlan,
  required Future<InvitationDraft> Function() loadDraft,
}) {
  final provider = context.read<TemplateProvider>();
  return saveZipWithUi(
    context,
    name: name,
    busyText: 'نجهّز ملف الدعوة...',
    errorTitle: 'تعذّر تنزيل الدعوة',
    build: () async => provider.exportDraftZip(name: name, requiredPlan: requiredPlan, draft: await loadDraft()),
  );
}

/// يعرض مؤشر انتظار لين يجهز الملف، وبعدين يفتح شاشة «حفظ» بالجوال (مو
/// المشاركة) والاسم جاهز.
Future<void> saveZipWithUi(
  BuildContext context, {
  required String name,
  required String busyText,
  required String errorTitle,
  required Future<Uint8List> Function() build,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BusyDialog(text: busyText),
  );
  Uint8List bytes;
  try {
    bytes = await build();
  } catch (e) {
    navigator.pop();
    _showError(messenger, errorTitle, e);
    return;
  }
  navigator.pop();
  final fileName = templateZipFileName(name);
  try {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/zip',
      dialogTitle: 'حفظ ملف القالب',
    );
    // بالجوال: null يعني المستخدم لغى. بالويب المتصفح ينزّل الملف ويرجّع null.
    if (saved == null && !kIsWeb) return;
    messenger.showSnackBar(SnackBar(
      content: Text(kIsWeb ? 'نزل الملف «$fileName».' : 'انحفظ الملف «$fileName» في جوالك.'),
    ));
  } catch (e) {
    _showError(messenger, 'تعذّر حفظ الملف', e);
  }
}

/// يختار ملف ZIP، يتحقق منه، يسأل عن الاسم المكرر، يحفظ القالب خاص،
/// ويفتحه بالمحرر للمراجعة.
Future<void> importTemplateWithUi(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final provider = context.read<TemplateProvider>();
  final design = context.read<DesignProvider>();
  final auth = context.read<AuthProvider>();
  final navigator = Navigator.of(context);
  final userId = auth.userId;
  if (!auth.isAdmin || userId == null) {
    messenger.showSnackBar(const SnackBar(content: Text('استيراد القوالب للأدمن فقط.')));
    return;
  }

  List<PlatformFile> picked;
  try {
    picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['zip']);
  } catch (e) {
    _showError(messenger, 'تعذّر فتح الملف', e);
    return;
  }
  if (picked.isEmpty || !context.mounted) return;

  // نقرأ ونفحص الملف كامل قبل أي رفع أو حفظ.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const _BusyDialog(text: 'نفحص الملف...'),
  );
  TemplatePackage package;
  try {
    final bytes = await picked.first.readAsBytes();
    // نعطي الواجهة فرصة ترسم مؤشر التحميل قبل فك الضغط.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    package = parseTemplateZip(bytes);
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    _showError(messenger, 'ما قدرنا نستورد الملف', e);
    return;
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();

  // الاسم محجوز؟ قالب خاص: استبدال أو نسخة باسم جديد. قالب عام: باسم جديد بس.
  TemplateModel? replace;
  var name = package.name;
  final clash = await provider.findNameClash(package.name, userId: userId);
  if (!context.mounted) return;
  if (clash != null) {
    final canReplace = !clash.isSystemTemplate;
    final copyName = await provider.freeTemplateName(userId, package.name);
    if (!context.mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم القالب محجوز'),
        content: Text(canReplace
            ? 'عندك قالب خاص اسمه «${clash.name}». تبي تستبدله بالملف الجديد، أو تحفظه باسم «$copyName»؟'
            : 'فيه قالب عام اسمه «${clash.name}». تقدر تحفظ الملف باسم «$copyName».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          if (canReplace) ...[
            TextButton(onPressed: () => Navigator.pop(ctx, 'copy'), child: const Text('اسم جديد')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, 'replace'), child: const Text('استبدال')),
          ] else
            ElevatedButton(onPressed: () => Navigator.pop(ctx, 'copy'), child: const Text('احفظ بالاسم الجديد')),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'replace') {
      replace = clash;
    } else {
      name = copyName;
    }
  }

  final progress = ValueNotifier<String>('نرفع الملفات...');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => ValueListenableBuilder<String>(
      valueListenable: progress,
      builder: (_, text, __) => _BusyDialog(text: text),
    ),
  );
  TemplateModel imported;
  try {
    imported = await provider.importTemplatePackage(
      package,
      userId: userId,
      name: name,
      replace: replace,
      onProgress: (done, total) {
        progress.value = done < total ? 'نرفع الملفات ($done من $total)...' : 'نحفظ القالب...';
      },
    );
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
    _showError(messenger, 'ما انحفظ القالب', e);
    return;
  }
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  progress.dispose();

  // نفتحه بالمحرر للمراجعة (وضع تعديل القالب: الحفظ يحدّثه هو نفسه).
  design.loadTemplateForEditing(imported);
  design.setAdminTemplatePlan(paidTierAtLeast(imported.requiredPlan));
  messenger.showSnackBar(SnackBar(
    content: Text(replace != null ? 'تم استبدال «${imported.name}». راجعه واحفظ.' : 'تم استيراد «${imported.name}» كقالب خاص. راجعه واحفظ.'),
  ));
  navigator.push(MaterialPageRoute(builder: (_) => const DesignScreen()));
}

void _showError(ScaffoldMessengerState messenger, String title, Object e) {
  final detail = e is TemplateTransferError ? e.toString() : e.toString().replaceFirst('Exception: ', '');
  messenger.showSnackBar(SnackBar(
    content: Text('$title.\n$detail'),
    duration: const Duration(seconds: 10),
    backgroundColor: AppColors.danger,
  ));
}

class _BusyDialog extends StatelessWidget {
  final String text;
  const _BusyDialog({required this.text});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.gold)),
            const SizedBox(width: 16),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}
