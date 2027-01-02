import 'dart:io';
import 'dart:math' as math;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../models/content_suggestions.dart';
import '../models/event_category.dart';
import '../models/gallery_layout.dart';
import '../models/invitation_draft.dart';
import '../models/invitation_section.dart';
import '../models/overlay_element.dart';
import '../models/plan_limits.dart';
import '../models/program_item.dart';
import '../models/section_styles.dart';
import '../models/template_model.dart' show TemplateModel, kPaidPlanTiers, planTierLabel;
import '../models/template_name.dart';
import '../models/theme_preset.dart';
import '../providers/auth_provider.dart';
import '../services/pending_upload_cache.dart';
import '../services/server_error.dart';
import '../services/storage_service.dart';
import '../providers/design_provider.dart';
import '../widgets/shimmer_gold_button.dart';
import '../widgets/brand_ui.dart';
import '../widgets/audio_preset_picker.dart';
import '../widgets/auto_delete_explainer.dart';
import '../providers/template_provider.dart';
import '../theme/app_fonts.dart';
import '../theme/app_theme.dart';
import '../widgets/plan_lock_widget.dart';
import '../widgets/customer_plan_bar.dart';
import '../models/order_plan.dart';
import '../widgets/admin_template_plan_bar.dart';
import '../models/template_plan_check.dart';
import '../widgets/program_rule_suggestions.dart';
import '../models/program_rule_icons.dart';
import '../widgets/smart_image.dart';
import '../widgets/opening_gate_editor.dart';
import '../widgets/title_design_picker.dart';
import '../widgets/guest_page_preview.dart';
import '../widgets/letter_art_image.dart';
import '../widgets/letter_art_picker.dart';
import '../widgets/overlay_elements_layer.dart';
import '../widgets/video_surface.dart';
import '../models/particle_shapes.dart';
import '../widgets/falling_particles.dart' show ParticleGlyph;
import '../models/template_model.dart';
import 'template_gallery_screen.dart' show normalizeArabicSearch;
import 'auth/login_screen.dart';
import 'manual_payment_screen.dart';

/// يفتح حوار القفل الموحّد لميزة غير متاحة بالباقة الحالية. يُستخدم كنقطة
/// دخول واحدة لكل زر "مقفول" بشاشة التصميم (بدل ما يبقى الزر معطّل بصمت
/// بدون أي تفسير للمستخدم - وهذا بالضبط الثغرة المطلوب سدّها: أي عنصر
/// تحكم غير مخوّل يجب إما تعطيله بوضوح مع رسالة، أو - أفضل - يبقى قابل
/// للضغط لكن يشرح للمستخدم السبب ويقوده لصفحة الدفع مباشرة.
void _showPlanLockDialog(BuildContext context, DesignProvider design, {String? body}) {
  // الأدمن يصمم قالب لباقة: القفل من باقة القالب نفسها، مو دفع.
  final templateTier = design.isAdmin ? design.adminTemplatePlan : null;
  if (templateTier != null) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('مقفولة بباقة ${planTierLabel(templateTier)}'),
        content: const Text('هذي الميزة مو ضمن باقة القالب. لو تبيها، غيّر باقة القالب من الشريط فوق المحرر.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final picked = await pickTemplatePlan(context, current: templateTier);
              if (picked != null) design.setAdminTemplatePlan(picked);
            },
            child: const Text('تغيير الباقة'),
          ),
        ],
      ),
    );
    return;
  }
  if (design.isAdmin || design.partnerPlanTier != null) {
    PlanLockedAction.show(
      context,
      title: 'ميزة مقفولة بباقتك الحالية',
      body: body ?? kPlanLockDefaultMessage,
      referenceCode: design.referenceCode,
    );
    return;
  }
  // العميل: قبل الدفع يغيّر باقته على طول، وبعده يرقّي بالفرق.
  final order = design.order;
  final free = design.canChangeOrderFreely;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('هذي الميزة في باقة الزفاف'),
      content: Text(
        '${body ?? kPlanLockDefaultMessage}\n\n'
        '${free ? 'باقتك الحين ${order.label}. تقدر تغيّرها للزفاف الحين وتكمّل تصميمك، وتدفع وقت النشر.' : 'تقدر ترقّي دعوتك للزفاف وتدفع الفرق بس، وتصميمك يبقى مثل ما هو.'}',
        style: const TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لاحقاً')),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(ctx);
            changeOrderFromEditor(context, suggest: OrderChoice('plus', gate: order.gate));
          },
          child: Text(free ? 'غيّر للزفاف' : 'ترقية'),
        ),
      ],
    ),
  );
}

/// مربّع "إضافة" (نفس شكل مربعات إضافة الصور بمعرض الصور/الشرائح) لكن
/// بحالة مقفولة: أيقونة قفل بدل "+"، لون رمادي مطفي، والضغط عليه يفتح
/// حوار الترقية بدل ما يكون بلا أي استجابة (زر ميت = تجربة مستخدم مشوّهة).
class _LockedAddTile extends StatelessWidget {
  final DesignProvider design;
  final String? message;
  const _LockedAddTile({required this.design, this.message});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _showPlanLockDialog(context, design, body: message),
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: AppColors.line,
          border: Border.all(color: AppColors.textMuted),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.lock_outline, color: AppColors.textMuted),
      ),
    );
  }
}

class DesignScreen extends StatefulWidget {
  const DesignScreen({super.key});

  @override
  State<DesignScreen> createState() => _DesignScreenState();
}

class _DesignScreenState extends State<DesignScreen> {
  final _titleController = TextEditingController();
  final _welcomeNoteController = TextEditingController();
  final _hostIntroController = TextEditingController();
  final _attendanceNoteController = TextEditingController();
  final _slideshowCaptionController = TextEditingController();
  final _familyLine1Controller = TextEditingController();
  final _familyLine2Controller = TextEditingController();
  final _extraNoteController = TextEditingController();
  final _closingNamesController = TextEditingController();
  final _venueNoteController = TextEditingController();
  final _locationController = TextEditingController();
  final _mapUrlController = TextEditingController();
  final _rsvpNoteController = TextEditingController();
  final _giftsController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _picker = ImagePicker();
  bool _controllersSynced = false;

  @override
  void dispose() {
    _titleController.dispose();
    _welcomeNoteController.dispose();
    _hostIntroController.dispose();
    _attendanceNoteController.dispose();
    _slideshowCaptionController.dispose();
    _familyLine1Controller.dispose();
    _familyLine2Controller.dispose();
    _extraNoteController.dispose();
    _closingNamesController.dispose();
    _venueNoteController.dispose();
    _locationController.dispose();
    _mapUrlController.dispose();
    _rsvpNoteController.dispose();
    _giftsController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  void _syncControllers(DesignProvider design) {
    final d = design.draft;
    _titleController.text = d.titleText;
    _welcomeNoteController.text = d.welcomeNoteText;
    _hostIntroController.text = d.hostIntroText;
    _attendanceNoteController.text = d.attendanceNoteText;
    _slideshowCaptionController.text = d.slideshowCaptionText;
    _familyLine1Controller.text = d.hostFamilyLine1;
    _familyLine2Controller.text = d.hostFamilyLine2;
    _extraNoteController.text = d.extraNoteText;
    _closingNamesController.text = d.closingNamesText;
    _venueNoteController.text = d.venueSectionNoteText ?? '';
    _locationController.text = d.locationText ?? '';
    _mapUrlController.text = d.locationMapUrl ?? '';
    _rsvpNoteController.text = d.rsvpNote ?? '';
    _giftsController.text = d.giftAccountsText ?? '';
    _whatsappController.text = d.whatsappNumber ?? '';
  }

  /// يقرأ بايتات الملف ويسجّله محلياً (رابط blob: للمعاينة الفورية) بدون أي
  /// رفع فعلي لـ Supabase. الرفع الحقيقي يصير لاحقاً فقط لحظة الحفظ/النشر
  /// (انظر resolvePendingUploads بـ design_provider.dart) - هذا يمنع تراكم
  /// ملفات يتيمة بالتخزين لأي صورة يجربها المستخدم ولا يحفظها فعلياً.
  Future<String?> _registerLocalFile(XFile file, {required String bucket}) async {
    try {
      final bytes = await file.readAsBytes();
      // نتأكد من نوع الملف وحجمه الآن بدل ما نكتشف المشكلة لحظة النشر.
      final problem = StorageService.checkFile(bucket: bucket, fileName: file.name, sizeBytes: bytes.length, bytes: bytes);
      if (problem != null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
        return null;
      }
      return await PendingUploadCache.register(bytes: bytes, originalName: file.name, bucket: bucket);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر قراءة الملف، جرّب ملفاً آخر')));
      }
      return null;
    }
  }

  Future<void> _pickCoverImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) {
      PendingUploadCache.discard(design.draft.coverImagePath);
      design.setCoverImage(url);
    }
  }

  Future<void> _pickGateImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) {
      PendingUploadCache.discard(design.draft.gateImagePath);
      design.setGateImage(url);
    }
  }

  Future<void> _pickBackgroundImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) {
      PendingUploadCache.discard(design.draft.backgroundImagePath);
      design.setBackgroundImage(url);
    }
  }

  Future<void> _pickFallingParticleImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) {
      PendingUploadCache.discard(design.draft.fallingParticleImagePath);
      design.setFallingParticleImage(url);
    }
  }

  Future<void> _pickRevealVideo(DesignProvider design) async {
    final file = await _picker.pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'videos');
    if (url != null) {
      PendingUploadCache.discard(design.draft.revealVideoPath);
      design.setRevealVideo(url);
    }
  }

  Future<void> _pickGalleryImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) design.addGalleryImage(url);
  }

  Future<void> _pickSlideshowImage(DesignProvider design) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url != null) design.addSlideshowImage(url);
  }

  void _addTextOverlay(DesignProvider design) {
    final element = design.addTextOverlay();
    if (element == null) return; // فيه عنصر متحرك مضاف مسبقاً
    _openOverlayEditDialog(context, design, element.id);
  }

  Future<void> _addImageOverlay(DesignProvider design) async {
    if (!design.canAddImageOverlay) return; // فيه صورة أو أحرف مضافة مسبقاً
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (file == null) return;
    final url = await _registerLocalFile(file, bucket: 'covers');
    if (url == null) return;
    final element = design.addImageOverlay(url);
    if (element != null && mounted) _openOverlayEditDialog(context, design, element.id);
  }

  void _addLettersOverlay(DesignProvider design) {
    final added = design.addLettersOverlay();
    if (added.isEmpty || !mounted) return; // السقف وصل أو فيه نوع ثاني مضاف مسبقاً
    // لو انضاف عنصر وحيد بس (تكميل الثاني بعد ما كان محذوف)، افتح محرره
    // مباشرة. لو انضاف الاثنين دفعة وحدة، خلّي المستخدم يختار من القائمة
    // أي وحد يعدّل فيه أول - فتح نافذتين تلقائياً بلخبط.
    if (added.length == 1) _openOverlayEditDialog(context, design, added.first.id);
  }

  /// الموسيقى الخلفية صارت من قائمة أصوات جاهزة يرفعها المالك (بدل رفع
  /// ملف من صاحب الدعوة). الدعوات القديمة تحتفظ بصوتها الحالي.
  Future<void> _pickAudio(DesignProvider design) async {
    final url = await showAudioPresetPicker(context, currentPath: design.draft.backgroundAudioPath);
    if (url == null || !mounted || url == design.draft.backgroundAudioPath) return;
    // لو كان فيه ملف محلي قديم لسه ما انرفع، ما عاد له داعي.
    PendingUploadCache.discard(design.draft.backgroundAudioPath);
    design.setBackgroundAudio(url);
  }

  static DateTime _earlier(DateTime? a, DateTime b) => (a != null && a.isBefore(b)) ? a : b;

  Future<void> _pickEventDateTime(DesignProvider design) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: design.draft.eventDate ?? now,
      // لو تاريخ المناسبة المحفوظ صار بالماضي (تعديل دعوة قديمة)، نبدأ
      // التقويم منه، وإلا يتعطل منتقي التاريخ.
      firstDate: _earlier(design.draft.eventDate, now.subtract(const Duration(days: 1))),
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(design.draft.eventDate ?? now));
    if (time == null) return;
    design.setEventDate(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  /// يتأكد من وجود مستخدم مسجّل دخول قبل أي عملية كتابة (حفظ قالب أو نشر دعوة)،
  /// لأن سياسات RLS بقاعدة البيانات تتطلب ذلك. يفتح شاشة تسجيل الدخول عند الحاجة.
  Future<String?> _requireLogin(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    if (auth.isLoggedIn) return auth.userId;
    if (!context.mounted) return null;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    return auth.userId;
  }

  Future<void> _saveAsTemplate(BuildContext context) async {
    final design = context.read<DesignProvider>();
    final templates = context.read<TemplateProvider>();
    final userId = await _requireLogin(context);
    if (userId == null || !context.mounted) return;
    final isAdmin = context.read<AuthProvider>().isAdmin;
    final nameController = TextEditingController();
    // مطفأ دايماً بالبداية: النشر للمعرض العام لازم يكون اختيار صريح، عشان
    // ما ينزل قالب للجميع بالغلط.
    bool isPublic = false;
    EventCategory category = design.draft.category;
    // القالب العام يحتاج باقة مدفوعة (ما فيه باقة مجانية)، نفس قائمة القوالب بالأدمن.
    // الأدمن اللي يصمم قالب لباقة: نفس باقته، ويقدر يحفظه عام مباشرة.
    final templateTier = isAdmin ? design.adminTemplatePlan : null;
    String requiredPlan = templateTier ?? 'standard';
    String? nameError;
    bool checkingName = false;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('حفظ التصميم كقالب'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(hintText: 'اسم القالب', errorText: nameError, errorMaxLines: 3),
                autofocus: true,
                onChanged: (_) {
                  if (nameError != null) setState(() => nameError = null);
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<EventCategory>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'إدراج القالب في تصنيف'),
                items: EventCategory.values.map((c) => DropdownMenuItem(value: c, child: Text(c.arabicLabel))).toList(),
                onChanged: (v) => setState(() => category = v!),
              ),
              if (isAdmin)
                CheckboxListTile(
                  value: isPublic,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('قالب عام (أدمن) - يظهر للجميع في المعرض'),
                  onChanged: (v) => setState(() => isPublic = v ?? false),
                ),
              if (isAdmin && isPublic) ...[
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: requiredPlan,
                  decoration: const InputDecoration(labelText: 'أقل باقة تفتح هذا القالب'),
                  // كانت هذي القائمة ناقصة باقة 'plus' بالكامل (نفس فجوة
                  // kPlanTierOrder المذكورة بtemplate_model.dart)، وتسميات
                  // 'standard'/'professional' غير مطابقة للأسماء الفعلية
                  // المعروضة للعميل بباقي الشاشات (admin_plans_screen،
                  // admin_discount_codes_screen، manual_payment_screen:
                  // "الأساسية"/"بلس"/"برو"، مو "قياسية"/"احترافية"). عميل
                  // بباقة "بلس" كان يشوف قوالب مقفلة عليه رغم دفعه فعلاً
                  // (راجع planTierRank بtemplate_model.dart).
                  items: kPaidPlanTiers.map((tier) => DropdownMenuItem(value: tier, child: Text('${planTierLabel(tier)} فأعلى'))).toList(),
                  onChanged: (v) => setState(() => requiredPlan = v ?? 'standard'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: checkingName
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) {
                        setState(() => nameError = 'اكتب اسم القالب.');
                        return;
                      }
                      // الاسم المحجوز يبان هنا، والنافذة تبقى مفتوحة لتغييره.
                      setState(() => checkingName = true);
                      final clash = await templates.findNameClash(name, userId: userId);
                      // لو انقفلت النافذة وقت الفحص ما نسوي شي.
                      if (!ctx.mounted || ModalRoute.of(ctx)?.isCurrent != true) return;
                      if (clash != null) {
                        setState(() {
                          checkingName = false;
                          nameError = kTemplateNameTakenMessage;
                        });
                        return;
                      }
                      Navigator.pop(ctx, {
                        'name': name,
                        'public': isPublic,
                        'category': category,
                        'requiredPlan': requiredPlan,
                      });
                    },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();

    if (result != null && (result['name'] as String).isNotEmpty && isAdmin && result['public'] == true && context.mounted) {
      // فحص قبل الحفظ: وش بالتصميم أكبر من باقة القالب
      final tier = result['requiredPlan'] as String? ?? 'standard';
      final limits = await design.fetchLimitsFor(tier);
      if (!context.mounted) return;
      final above = limits == null ? const <String>[] : featuresAbovePlan(design.draft, limits);
      if (above.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('القالب فيه أشياء مو من باقة ${planTierLabel(tier)}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('شيلها قبل الحفظ، أو اختر باقة أعلى للقالب:'),
                const SizedBox(height: 10),
                for (final a in above)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.remove_circle_outline, size: 18, color: AppColors.danger),
                        const SizedBox(width: 8),
                        Expanded(child: Text(a)),
                      ],
                    ),
                  ),
              ],
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
          ),
        );
        return;
      }
    }

    if (result != null && (result['name'] as String).isNotEmpty) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(const SnackBar(content: Text('جاري الحفظ...'), duration: Duration(seconds: 60)));
      try {
        await design.resolvePendingUploads();
        await templates.saveDraftAsTemplate(
          draft: design.exportSnapshot(),
          templateName: result['name'] as String,
          userId: userId,
          isPublicTemplate: result['public'] as bool,
          category: result['category'] as EventCategory,
          requiredPlan: result['requiredPlan'] as String? ?? 'standard',
        );
        messenger.hideCurrentSnackBar();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ القالب باسم "${result['name']}"')));
        }
      } catch (e) {
        messenger.hideCurrentSnackBar();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            // السبب الفعلي من السيرفر بدل رسالة عامة كانت تخبّي أخطاء مثل
            // قيد الباقة (templates_required_plan_check).
            SnackBar(
              content: Text(isTemplateNameTakenError(e)
                  ? kTemplateNameTakenMessage
                  : StorageService.userMessage(e) ?? 'تعذّر حفظ القالب. ${ServerError.reason(e)}'),
              duration: const Duration(seconds: 8),
            ),
          );
        }
      }
    }
  }

  /// تعديل قالب موجود: يحفظ التصميم فوق نفس القالب (نفس الاسم والمعرّف)
  /// ويقول "تم تحديث القالب"، بدل ما ينشئ دعوة أو قالب ثاني.
  Future<void> _updateTemplate(BuildContext context) async {
    final design = context.read<DesignProvider>();
    final templates = context.read<TemplateProvider>();
    final template = design.editingTemplate;
    if (template == null) return;
    final userId = await _requireLogin(context);
    if (userId == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('جاري تحديث القالب...'), duration: Duration(seconds: 60)));
    try {
      await design.resolvePendingUploads();
      final updated = await templates.updateTemplateDraft(
        template: template,
        draft: design.exportSnapshot(),
        // القالب العام: لو الأدمن غيّر باقة القالب من الشريط، تنحفظ معه.
        requiredPlan: design.isAdmin ? design.adminTemplatePlan : null,
      );
      design.markTemplateUpdated(updated);
      messenger.hideCurrentSnackBar();
      if (!context.mounted) return;
      final planNote = updated.requiredPlan != template.requiredPlan
          ? '\nوباقته صارت ${planTierLabel(updated.requiredPlan)}.'
          : '';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 44),
          title: const Text('تم تحديث القالب'),
          content: Text(
            'تعديلاتك انحفظت على قالب «${updated.name}» نفسه، وما انضاف قالب ولا دعوة جديدة.$planNote',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('كمّل التعديل')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).maybePop();
              },
              child: const Text('رجوع للقوالب'),
            ),
          ],
        ),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(StorageService.userMessage(e) ?? 'تعذّر تحديث القالب. ${ServerError.reason(e)}'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    }
  }

  Future<void> _publish(BuildContext context) async {
    final design = context.read<DesignProvider>();
    final error = design.validate();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final userId = await _requireLogin(context);
    if (userId == null || !context.mounted) return;

    final String slug;
    final bool awaitingPayment;
    final messenger = ScaffoldMessenger.of(context);
    final isAdmin = context.read<AuthProvider>().isAdmin;
    messenger.showSnackBar(const SnackBar(content: Text('جاري الحفظ...'), duration: Duration(seconds: 60)));
    try {
      final result = await ServerError.withFreshSession(
        () => design.publish(ownerUserId: userId, asAdmin: isAdmin),
      );
      slug = result.slug;
      awaitingPayment = result.awaitingPayment;
      messenger.hideCurrentSnackBar();
      // الشريك: نحدّث عدّاد "استخدمت X من Y" بعد كل نشر.
      if (context.mounted && context.read<AuthProvider>().isPartner) {
        context.read<AuthProvider>().refreshPartnerStatus();
      }
      // الأدمن والشريك: حفظ "لمن هذا التصميم" (اسم العميل) بعد النشر.
      if (context.mounted && (context.read<AuthProvider>().isAdmin || context.read<AuthProvider>().isPartner)) {
        final saved = await design.saveClientName();
        if (!saved && design.clientName != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('انتشرت الدعوة، بس اسم العميل ما انحفظ. افتحها من «دعواتي» وانشرها مرة ثانية.'),
          ));
        }
      }
    } catch (e) {
      messenger.hideCurrentSnackBar();
      // الدعوة ممكن انحفظت وفشل رفع صفحتها: نحفظ اسم العميل عشان ما يضيع
      // لو فتحها بعدين من «دعواتي».
      if (design.clientName != null) await design.saveClientName();
      // حساب الشريك: السيرفر يرفض الدعوة الجديدة لو وصل للحد أو انوقف.
      final raw = e.toString();
      final partnerMessage = raw.contains('partner_limit_reached')
          ? 'وصلت للحد المتفق عليه من الدعوات. تواصل مع عزّامة لزيادة العدد.'
          : raw.contains('partner_paused')
              ? 'حسابك كشريك موقوف مؤقتاً. تواصل مع عزّامة.'
              : null;
      if (partnerMessage != null) {
        if (context.mounted) {
          context.read<AuthProvider>().refreshPartnerStatus();
          showPartnerContactDialog(context, title: 'ما انتشرت الدعوة', body: partnerMessage);
        }
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(StorageService.userMessage(e) ?? 'تعذّر نشر الدعوة. ${ServerError.reason(e)}'),
          duration: const Duration(seconds: 8),
        ));
      }
      return;
    }
    if (!context.mounted) return;
    if (awaitingPayment && design.rejectedDeleteAt != null) {
      // طلبها مرفوض: ينحفظ التعديل، وما نعرض له الدفع.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('انحفظ التعديل'),
          content: Text('${rejectedNotice(design.rejectedDeleteAt)}.'),
          actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      );
      return;
    }
    if (awaitingPayment) {
      _showAwaitingPaymentDialog(context, design.referenceCode, design.order, design.editingInvitationId);
      return;
    }
    final link = StorageService.guestUrlForSlug(slug);
    // الشريك ما يدفع، فما نعرض له الرقم المرجعي الخاص بالدفع.
    final referenceCode = isPartnerAccount(context) ? null : design.referenceCode;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تم نشر الدعوة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(link),
            if ((referenceCode ?? '').isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('رقمك المرجعي:', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              SelectableText(referenceCode!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1.2)),
            ],
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: link));
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('تم نسخ الرابط')));
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ الرابط'),
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
        ],
      ),
    );
    // أول نشر بهذا الجهاز: شرح الحذف التلقائي مرة وحدة بس
    if (context.mounted) await maybeShowAutoDeleteExplainer(context);
  }

  /// الدعوة انحفظت بس ما انفتحت للضيوف: ما فيه نشر مجاني، فنوجّه العميل
  /// للدفع برقمه المرجعي. بعد ما الأدمن يأكد الدفع، يضغط نشر مرة ثانية.
  void _showAwaitingPaymentDialog(BuildContext context, String? referenceCode, OrderChoice order, String? invitationId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('انحفظت دعوتك'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الدعوة محفوظة بباقة ${order.label} (${order.dualPriceText})، ورابطها ينفتح للضيوف بعد تأكيد الدفع. '
              'ادفع وأرسل رقمك المرجعي بالواتساب، وبعد التأكيد ارجع لها واضغط نشر.',
              style: const TextStyle(fontSize: 13.5, height: 1.6),
            ),
            if ((referenceCode ?? '').isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('رقمك المرجعي:', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              SelectableText(referenceCode!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1.2)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لاحقاً')),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ManualPaymentScreen(
                    referenceCode: referenceCode,
                    initialTier: order.tier,
                    initialGate: order.gate,
                    invitationId: invitationId,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.workspace_premium_outlined, size: 18),
            label: const Text('طريقة الدفع'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final design = context.watch<DesignProvider>();
    final isLoggedIn = context.watch<AuthProvider>().isLoggedIn;
    final isWide = MediaQuery.of(context).size.width > 900;

    if (!_controllersSynced) {
      _syncControllers(design);
      _controllersSynced = true;
    }

    // المعاينة هي صفحة الضيف نفسها (نفس الـ HTML اللي يُنشر) - عشان
    // اللي يتصمم هنا يطلع للضيف بالضبط بدون أي فرق.
    final preview = const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: SizedBox(width: 320, child: GuestPagePreview())),
    );

    final controls = _ControlsPanel(
      titleController: _titleController,
      welcomeNoteController: _welcomeNoteController,
      hostIntroController: _hostIntroController,
      attendanceNoteController: _attendanceNoteController,
      slideshowCaptionController: _slideshowCaptionController,
      familyLine1Controller: _familyLine1Controller,
      familyLine2Controller: _familyLine2Controller,
      extraNoteController: _extraNoteController,
      closingNamesController: _closingNamesController,
      venueNoteController: _venueNoteController,
      locationController: _locationController,
      mapUrlController: _mapUrlController,
      rsvpNoteController: _rsvpNoteController,
      giftsController: _giftsController,
      whatsappController: _whatsappController,
      onPickCover: () => _pickCoverImage(design),
      onPickGateImage: () => _pickGateImage(design),
      onPickBackgroundImage: () => _pickBackgroundImage(design),
      onPickFallingImage: () => _pickFallingParticleImage(design),
      onPickVideo: () => _pickRevealVideo(design),
      onPickGalleryImage: () => _pickGalleryImage(design),
      onPickSlideshowImage: () => _pickSlideshowImage(design),
      onAddTextOverlay: () => _addTextOverlay(design),
      onAddImageOverlay: () => _addImageOverlay(design),
      onAddLettersOverlay: () => _addLettersOverlay(design),
      onPickAudio: () => _pickAudio(design),
      onPickDateTime: () => _pickEventDateTime(design),
      onSaveTemplate: () => _saveAsTemplate(context),
      onPublish: () => _publish(context),
      onUpdateTemplate: () => _updateTemplate(context),
    );

    final showLoginNotice = !isLoggedIn && !design.draft.isPublished;

    // الشاشات الضيقة (الجوال): شاشتين. الأولى الإعدادات بملء الشاشة
    // والتبويبات ثابتة فوق، وزر "معاينة الدعوة" يفتح الثانية: الدعوة
    // كاملة بملء الشاشة تتصفحها بحرية، وزر رجوع للتعديل. قبل كانت
    // المعاينة فوق والإعدادات تحتها بنفس السكرول، فالإعدادات تنضغط
    // والدعوة ما تتحرك بالإصبع.
    if (!isWide) {
      final hasLink = design.draft.isPublished && (design.draft.slug ?? '').isNotEmpty;
      return Scaffold(
        backgroundColor: AppColors.pageBg,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'design-preview',
          backgroundColor: AppColors.mulberryDeep,
          foregroundColor: Colors.white,
          onPressed: () => _openFullPreview(context),
          icon: const Icon(Icons.visibility_outlined),
          label: const Text('معاينة الدعوة', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    RoundIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'رجوع',
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        design.isEditingTemplate ? 'تعديل القالب' : 'تصميم الدعوة',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasLink)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _PublishedLinkBanner(slug: design.draft.slug!),
                        if ((design.referenceCode ?? '').isNotEmpty && !isPartnerAccount(context)) _ReferenceCodeBanner(referenceCode: design.referenceCode!),
                      ],
                    ),
                  ),
                ),
              if (showLoginNotice)
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 2, 12, 4),
                  child: _LoginNotice(),
                ),
              Expanded(child: controls),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            // نفس خلفية الرئيسية الفاتحة (الهوية الموحّدة) بدل صورة homescreen.jpg
            color: AppColors.pageBg,
            child: Row(
              children: [
                Expanded(flex: 4, child: preview),
                const VerticalDivider(width: 1),
                Expanded(flex: 5, child: controls),
              ],
            ),
          ),
          // زر رجوع صغير عائم بدل الـ AppBar الكامل (شيلناه لأجل مساحة أوسع للمعاينة)
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: RoundIconButton(
                icon: Icons.close_rounded,
                tooltip: 'رجوع',
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
          // شريط رابط الدعوة الدائم - يظهر بمجرد ما تُنشر الدعوة، ويبقى ظاهر
          // طول ما المستخدم بشاشة التصميم (مو بس أول لحظة نشر بنافذة تختفي)
          if (design.draft.isPublished && (design.draft.slug ?? '').isEmpty == false)
            Positioned(
              top: 12,
              left: 12,
              right: 64,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PublishedLinkBanner(slug: design.draft.slug!),
                    // الرقم المرجعي - يظهر بمجرد ما يتولّد فعلياً (أول نشر)،
                    // ويبقى ظاهر بجانب رابط الدعوة عشان الزبون يلقاه بسهولة
                    // وقت طلب الترقية (المرحلة 5 بخطة تنفيذ نظام الباقات).
                    if ((design.referenceCode ?? '').isNotEmpty && !isPartnerAccount(context)) ...[
                      const SizedBox(height: 6),
                      _ReferenceCodeBanner(referenceCode: design.referenceCode!),
                    ],
                  ],
                ),
              ),
            ),
          // تنبيه للزوار غير المسجّلين: التسجيل مطلوب بس وقت الحفظ/النشر،
          // مو للتجربة والتصميم (معيار إنجاز المرحلة 3 بالخطة). يختفي تلقائياً
          // بمجرد ما يسجّل دخول أو ينشر الدعوة فعلياً.
          if (showLoginNotice)
            const Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: SafeArea(top: false, child: _LoginNotice()),
            ),
        ],
      ),
    );
  }

  /// الشاشة الثانية على الجوال: الدعوة بملء الشاشة، نفس صفحة الضيف.
  void _openFullPreview(BuildContext context) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _FullScreenPreview()));
  }
}

/// تنبيه للزوار غير المسجّلين: التسجيل مطلوب بس وقت الحفظ/النشر، مو
/// للتجربة والتصميم. يختفي بمجرد ما يسجّل دخول أو ينشر الدعوة.
class _LoginNotice extends StatelessWidget {
  const _LoginNotice();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.mulberryDeep,
      borderRadius: BorderRadius.circular(12),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: AppColors.goldAccent, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'صمّم وعدّل بحرية بدون تسجيل دخول — التسجيل مطلوب بس لحظة الحفظ أو النشر',
                style: TextStyle(color: Colors.white, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// معاينة الدعوة بملء الشاشة (الشاشة الثانية بالجوال). نفس صفحة الضيف
/// بالضبط، يتصفحها صاحب الدعوة بإصبعه من فوق لتحت، وزر يرجعه للتعديل.
class _FullScreenPreview extends StatelessWidget {
  const _FullScreenPreview();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GuestPagePreview(fullScreen: true)),
          PositionedDirectional(
            top: 0,
            start: 12,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: Colors.white.withOpacity(0.92),
                  borderRadius: BorderRadius.circular(24),
                  elevation: 3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.mulberryDeep),
                          SizedBox(width: 6),
                          Text(
                            'رجوع للتعديل',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.mulberryDeep),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شريط صغير يعرض رابط الدعوة بعد النشر مع زر نسخ، ويبقى ظاهر طول ما
/// المستخدم بشاشة التصميم (بعكس نافذة النشر اللي تختفي بمجرد ما يقفلها).
class _PublishedLinkBanner extends StatelessWidget {
  final String slug;
  const _PublishedLinkBanner({required this.slug});

  @override
  Widget build(BuildContext context) {
    final link = StorageService.guestUrlForSlug(slug);
    return Material(
      color: Colors.white.withOpacity(0.92),
      borderRadius: BorderRadius.circular(24),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link_rounded, size: 16, color: AppColors.blueDeep),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                link,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textDark),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                Clipboard.setData(ClipboardData(text: link));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرابط')));
              },
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.copy, size: 16, color: AppColors.blueDeep),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شريط صغير يعرض الرقم المرجعي للدعوة (لإثبات الدفع) مع زر نسخ وزر
/// اختصار لفتح شاشة "ترقية الباقة" مباشرة مع تمرير الرقم لها - عشان
/// الزبون ما يحتاج يدوّر عليه لما يجي يرسل إيصال واتساب (المرحلة 5).
class _ReferenceCodeBanner extends StatelessWidget {
  final String referenceCode;
  const _ReferenceCodeBanner({required this.referenceCode});

  @override
  Widget build(BuildContext context) {
    final design = context.watch<DesignProvider>();
    final isAdmin = context.watch<AuthProvider>().isAdmin;
    // قبل الدفع: ندفع قيمة الباقة المطلوبة. بعده: ترقية بالفرق بس (مو السعر كامل).
    final unpaid = design.canChangeOrderFreely;
    final canUpgrade = !unpaid && design.order.rank < const OrderChoice('plus', gate: true).rank;
    return Material(
      color: Colors.white.withOpacity(0.92),
      borderRadius: BorderRadius.circular(24),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.tag_outlined, size: 16, color: AppColors.blueDeep),
            const SizedBox(width: 8),
            Text(
              'رقمك المرجعي: $referenceCode',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                Clipboard.setData(ClipboardData(text: referenceCode));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرقم المرجعي')));
              },
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.copy, size: 16, color: AppColors.blueDeep),
              ),
            ),
            if (!isAdmin && (unpaid || canUpgrade))
              Tooltip(
                message: unpaid ? 'طريقة الدفع' : 'ترقية الباقة',
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => unpaid
                      ? Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ManualPaymentScreen(
                              referenceCode: referenceCode,
                              initialTier: design.order.tier,
                              initialGate: design.order.gate,
                              invitationId: design.editingInvitationId,
                            ),
                          ),
                        )
                      : changeOrderFromEditor(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(unpaid ? Icons.payments_outlined : Icons.workspace_premium_outlined, size: 16, color: AppColors.blueDeep),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ControlsPanel extends StatelessWidget {
  final TextEditingController titleController;
  final TextEditingController welcomeNoteController;
  final TextEditingController hostIntroController;
  final TextEditingController attendanceNoteController;
  final TextEditingController slideshowCaptionController;
  final TextEditingController familyLine1Controller;
  final TextEditingController familyLine2Controller;
  final TextEditingController extraNoteController;
  final TextEditingController closingNamesController;
  final TextEditingController venueNoteController;
  final TextEditingController locationController;
  final TextEditingController mapUrlController;
  final TextEditingController rsvpNoteController;
  final TextEditingController giftsController;
  final TextEditingController whatsappController;
  final VoidCallback onPickCover;
  final VoidCallback onPickGateImage;
  final VoidCallback onPickBackgroundImage;
  final VoidCallback onPickFallingImage;
  final VoidCallback onPickVideo;
  final VoidCallback onPickGalleryImage;
  final VoidCallback onPickSlideshowImage;
  final VoidCallback onAddTextOverlay;
  final VoidCallback onAddImageOverlay;
  final VoidCallback onAddLettersOverlay;
  final VoidCallback onPickAudio;
  final VoidCallback onPickDateTime;
  final VoidCallback onSaveTemplate;
  final VoidCallback onPublish;
  final VoidCallback onUpdateTemplate;

  const _ControlsPanel({
    required this.titleController,
    required this.welcomeNoteController,
    required this.hostIntroController,
    required this.attendanceNoteController,
    required this.slideshowCaptionController,
    required this.familyLine1Controller,
    required this.familyLine2Controller,
    required this.extraNoteController,
    required this.closingNamesController,
    required this.venueNoteController,
    required this.locationController,
    required this.mapUrlController,
    required this.rsvpNoteController,
    required this.giftsController,
    required this.whatsappController,
    required this.onPickCover,
    required this.onPickGateImage,
    required this.onPickBackgroundImage,
    required this.onPickFallingImage,
    required this.onPickVideo,
    required this.onPickGalleryImage,
    required this.onPickSlideshowImage,
    required this.onAddTextOverlay,
    required this.onAddImageOverlay,
    required this.onAddLettersOverlay,
    required this.onPickAudio,
    required this.onPickDateTime,
    required this.onSaveTemplate,
    required this.onPublish,
    required this.onUpdateTemplate,
  });

  static const _tabLabels = ['المحتوى', 'المظهر', 'الوسائط', 'الضيوف', 'الأقسام', 'النشر'];
  static const _tabIcons = [
    Icons.article_outlined,
    Icons.palette_outlined,
    Icons.image_outlined,
    Icons.groups_outlined,
    Icons.view_agenda_outlined,
    Icons.send_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final draft = context.watch<DesignProvider>().draft;
    final isWide = MediaQuery.of(context).size.width > 900;

    final tabs = <List<Widget>>[
      _contentTab(context, design, draft),
      _appearanceTab(context, design, draft),
      _mediaTab(context, design, draft),
      _guestsTab(context, design, draft),
      _sectionsTab(design, draft),
      _publishTab(context, draft),
    ];

    // المسافة السفلية تحسب شريط أزرار الجوال (Android) عشان آخر بطاقة
    // ما تختفي تحته لما ينزل المستخدم لآخر التبويب.
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    // بالجوال زر "معاينة الدعوة" عائم تحت، فنزيد مسافة آخر القائمة عشان
    // ما يغطي آخر إعداد.
    final fabSpace = isWide ? 0.0 : 80.0;
    Widget tabList(List<Widget> children) => ListView(
          padding: EdgeInsets.fromLTRB(14, 8, 14, 40 + bottomInset + fabSpace),
          children: children,
        );

    // نفس التبويبات الست على الجوال والشاشة العريضة، عشان الشكل يكون واحد.
    return DefaultTabController(
      length: _tabLabels.length,
      child: Builder(
        builder: (context) {
          final controller = DefaultTabController.of(context);
          final bar = PillTabBar(controller: controller, labels: _tabLabels, icons: _tabIcons, scrollable: true);
          final views = TabBarView(controller: controller, children: [for (final t in tabs) tabList(t)]);
          if (isWide) {
            return Column(
              children: [
                const AdminTemplatePlanBar(),
                const CustomerPlanBar(),
                const SizedBox(height: 12),
                bar,
                Expanded(child: views),
              ],
            );
          }
          return Column(
            children: [
              const AdminTemplatePlanBar(),
              const CustomerPlanBar(),
              bar,
              Expanded(child: views),
            ],
          );
        },
      ),
    );
  }

  /// تبويب "المحتوى": النصوص والمعلومات، مقسّمة لبطاقات بأسماء واضحة.
  List<Widget> _contentTab(BuildContext context, DesignProvider design, InvitationDraft draft) {
    return [
      SettingsCard(
        icon: Icons.sell_outlined,
        title: 'نوع المناسبة',
        subtitle: draft.category.arabicLabel,
        initiallyExpanded: true,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: EventCategory.values.map((cat) {
              return ChoiceChip(label: Text(cat.arabicLabel), selected: draft.category == cat, onSelected: (_) => design.setCategory(cat));
            }).toList(),
          ),
          const SizedBox(height: 10),
          _SuggestionChips(
            suggestions: ContentSuggestions.tipsFor(draft.category),
            icon: Icons.lightbulb_outline,
            onTap: (_) {}, // نصائح فقط للعرض، بدون تعبئة تلقائية
            selectable: false,
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.title_rounded,
        title: 'الغلاف',
        subtitle: 'الاسم اللي يظهر على الغلاف',
        children: [
          if (draft.titleDesignFontFamily != null && draft.titleDesignChar != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.mulberryTint, width: 1.5),
                borderRadius: BorderRadius.circular(14),
                color: Colors.white,
              ),
              child: Column(
                children: [
                  Text(
                    draft.titleDesignChar!,
                    style: TextStyle(fontFamily: draft.titleDesignFontFamily, fontSize: draft.titleDesignFontSize),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.text_decrease_rounded, size: 18, color: AppColors.textMuted),
                      Expanded(
                        child: Slider(
                          value: draft.titleDesignFontSize.clamp(40.0, 180.0),
                          min: 40,
                          max: 180,
                          divisions: 70,
                          label: draft.titleDesignFontSize.round().toString(),
                          onChanged: design.setTitleDesignFontSize,
                        ),
                      ),
                      const Icon(Icons.text_increase_rounded, size: 18, color: AppColors.textMuted),
                    ],
                  ),
                  Text('حجم التصميم: ${draft.titleDesignFontSize.round()}', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: design.clearTitleDesign,
                    icon: const Icon(Icons.close, size: 18, color: AppColors.danger),
                    label: const Text('إزالة التصميم والرجوع للكتابة اليدوية', style: TextStyle(color: AppColors.danger)),
                  ),
                ],
              ),
            )
          else ...[
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'الاسم / العنوان الرئيسي (اختياري، يظهر على الغلاف)'),
              onChanged: design.setTitleText,
            ),
            const SizedBox(height: 6),
            _FontSizeSlider(size: draft.titleFontSize, min: 18, max: 96, onChanged: design.setTitleFontSize),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => showTitleDesignPicker(context, design),
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('اختر تصميم للعنوان'),
          ),
          const Divider(height: 28),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: draft.photoCover,
            onChanged: design.setPhotoCover,
            title: const Text('غلاف بالصورة'),
            subtitle: const Text('الأسماء بخط كبير فوق صورة الغلاف، وتحتها حتى 3 أسطر زجاجية تكتبها أنت'),
          ),
          if (draft.photoCover) ...[
            for (var i = 0; i < draft.photoCoverLines.length; i++)
              _PhotoCoverLineEditor(
                key: ValueKey('pcl-$i-${draft.photoCoverLines.length}'),
                line: draft.photoCoverLines[i],
                onText: (t) => design.updatePhotoCoverLine(i, text: t),
                onIcon: (ic) => design.updatePhotoCoverLine(i, icon: ic),
                onRemove: () => design.removePhotoCoverLine(i),
              ),
            if (draft.photoCoverLines.length < 3)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: design.addPhotoCoverLine,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text('إضافة سطر (${draft.photoCoverLines.length}/3)'),
                ),
              ),
          ],
        ],
      ),
      SettingsCard(
        icon: Icons.notes_rounded,
        title: 'الترحيب والأسماء',
        subtitle: 'الشعر، يتشرف، أسماء الأهل، نص الحضور',
        children: [
          TextField(
            controller: welcomeNoteController,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'شعر / آية / عبارة (اختياري)'),
            onChanged: design.setWelcomeNoteText,
          ),
          _FontSizeSlider(size: draft.welcomeNoteFontSize, min: 12, max: 44, onChanged: design.setWelcomeNoteFontSize),
          const SizedBox(height: 8),
          _TextAlignPicker(
            value: draft.welcomeNoteAlign,
            onChanged: design.setWelcomeNoteAlign,
          ),
          const SizedBox(height: 8),
          _SuggestionChips(
            suggestions: ContentSuggestions.welcomeNotesFor(draft.category),
            icon: Icons.auto_awesome_outlined,
            onTap: (text) {
              welcomeNoteController.text = text;
              design.setWelcomeNoteText(text);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: hostIntroController,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'نص "يتشرف" (اختياري - مثال: يتشرف عائلة فلان بدعوتكم)'),
            onChanged: design.setHostIntroText,
          ),
          _FontSizeSlider(size: draft.hostIntroFontSize, min: 12, max: 40, onChanged: design.setHostIntroFontSize),
          const SizedBox(height: 16),
          TextField(
              controller: familyLine1Controller,
              decoration: const InputDecoration(labelText: 'اسم الأهل - السطر الأول (مثال: عائلة فلان)'),
              onChanged: design.setHostFamilyLine1),
          _FontSizeSlider(size: draft.hostFamilyLine1FontSize, min: 14, max: 56, onChanged: design.setHostFamilyLine1FontSize),
          const SizedBox(height: 16),
          TextField(
              controller: familyLine2Controller,
              decoration: const InputDecoration(labelText: 'اسم الأهل - السطر الثاني (مثال: عائلة فلان)'),
              onChanged: design.setHostFamilyLine2),
          _FontSizeSlider(size: draft.hostFamilyLine2FontSize, min: 14, max: 56, onChanged: design.setHostFamilyLine2FontSize),
          const SizedBox(height: 16),
          TextField(
            controller: attendanceNoteController,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'نص حضور الحفل (اختياري - مثال: يسعدنا حضوركم)'),
            onChanged: design.setAttendanceNoteText,
          ),
          _FontSizeSlider(size: draft.attendanceNoteFontSize, min: 12, max: 36, onChanged: design.setAttendanceNoteFontSize),
        ],
      ),
      SettingsCard(
        icon: Icons.favorite_border_rounded,
        title: 'صاحب المناسبة',
        subtitle: 'الأسماء البارزة ونص تحتها',
        children: [
          Text('مثال: "محمد & فاطمة" - يظهر بارزاً بقسم مستقل', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
          const SizedBox(height: 16),
          TextField(
            controller: closingNamesController,
            decoration: const InputDecoration(labelText: 'اسم العروس والعريس / صاحب المناسبة'),
            onChanged: design.setClosingNamesText,
          ),
          _FontSizeSlider(size: draft.closingNamesFontSize, min: 16, max: 84, onChanged: design.setClosingNamesFontSize),
          const SizedBox(height: 16),
          TextField(
            controller: extraNoteController,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'نص إضافي (اختياري)'),
            onChanged: design.setExtraNoteText,
          ),
          _FontSizeSlider(size: draft.extraNoteFontSize, min: 12, max: 40, onChanged: design.setExtraNoteFontSize),
        ],
      ),
      SettingsCard(
        icon: Icons.place_outlined,
        title: 'الموعد والقاعة',
        subtitle: 'القاعة، الخريطة، التاريخ',
        children: [
          TextField(
            controller: venueNoteController,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'نص تعريفي قصير (اختياري)'),
            onChanged: design.setVenueSectionNoteText,
          ),
          const SizedBox(height: 16),
          TextField(controller: locationController, decoration: const InputDecoration(labelText: 'اسم الموقع / القاعة'), onChanged: design.setLocationText),
          const SizedBox(height: 16),
          TextField(
              controller: mapUrlController, decoration: const InputDecoration(labelText: 'رابط خرائط جوجل (اختياري)'), onChanged: design.setLocationMapUrl),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onPickDateTime,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(draft.eventDate == null ? 'اختر التاريخ والوقت' : DateFormat('EEEE d MMMM y - h:mm a', 'ar').format(draft.eventDate!)),
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.checklist_rounded,
        title: 'البرنامج والقواعد',
        subtitle: 'قواعد الحفل وبرنامجه بالوقت',
        children: [
          _RulesEditor(design: design, draft: draft),
          const SizedBox(height: 20),
          _ProgramTimelineEditor(design: design, draft: draft),
        ],
      ),
    ];
  }

  /// تبويب "المظهر": الثيمات، الألوان، صورة الخلفية، الخطوط، التأثير المتساقط.
  List<Widget> _appearanceTab(BuildContext context, DesignProvider design, InvitationDraft draft) {
    final templateMode = design.isAdmin && design.adminTemplatePlan != null;
    return [
      SettingsCard(
        icon: Icons.style_outlined,
        title: 'ثيمات جاهزة',
        subtitle: 'مجموعة ألوان بضغطة، أو خصّص بنفسك تحت',
        initiallyExpanded: true,
        children: [
          SizedBox(
            height: 68,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: themePresets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (context, i) {
                final preset = themePresets[i];
                return GestureDetector(
                  onTap: () => design.applyThemePreset(preset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PresetSwatchDot(color: preset.primary),
                          const SizedBox(width: 3),
                          _PresetSwatchDot(color: preset.secondary),
                          const SizedBox(width: 3),
                          _PresetSwatchDot(color: preset.background, bordered: true),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(preset.name, style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      SectionStylesCard(design: design, draft: draft),
      if (design.isAdmin)
        SettingsCard(
          icon: Icons.bolt_rounded,
          title: 'أدوات الأدمن',
          subtitle: 'تظهر لك بس',
          children: [
            OutlinedButton.icon(
              onPressed: () => _copyStyleFromTemplate(context, design),
              icon: const Icon(Icons.style_outlined),
              label: const Text('انسخ الألوان والخطوط والأشكال من قالب'),
            ),
            const SizedBox(height: 6),
            Text('ينسخ الشكل بس، والنصوص والصور والموعد تبقى مثل ما هي.', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
          ],
        ),
      SettingsCard(
        icon: Icons.color_lens_outlined,
        title: 'الألوان',
        subtitle: 'أربع ألوان، كل لون له شغلة وحدة',
        children: [
          ColorsCardBody(design: design, draft: draft),
        ],
      ),
      SettingsCard(
        icon: Icons.wallpaper_outlined,
        title: 'صورة الخلفية',
        subtitle: 'تظهر خلف كل أقسام الدعوة',
        children: [
          Text('لو ما اخترت صورة، يُستخدم "لون الخلفية" من بطاقة الألوان', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  // صورة الخلفية العامة متاحة لكل الباقات (البسيطة كمان).
                  onPressed: onPickBackgroundImage,
                  icon: const Icon(Icons.wallpaper_outlined),
                  label: Text(draft.backgroundImagePath == null ? 'صورة خلفية عامة للدعوة' : 'تغيير صورة الخلفية'),
                ),
              ),
              if (draft.backgroundImagePath != null)
                IconButton(
                  tooltip: 'إزالة صورة الخلفية',
                  icon: const Icon(Icons.close, color: AppColors.danger),
                  onPressed: design.clearBackgroundImage,
                ),
            ],
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.text_fields_rounded,
        title: 'الخطوط',
        subtitle: 'خط لكل نوع نص',
        children: [
          _FontDropdown(label: 'خط الأسماء البارزة', value: draft.namesFontFamily, onChanged: design.setNamesFont),
          const SizedBox(height: 16),
          _FontDropdown(label: 'خط العناوين', value: draft.titlesFontFamily, onChanged: design.setTitlesFont),
          const SizedBox(height: 16),
          _FontDropdown(label: 'خط النصوص', value: draft.bodyFontFamily, onChanged: design.setBodyFont),
        ],
      ),
      SettingsCard(
        icon: Icons.auto_awesome_outlined,
        title: 'التأثير المتساقط',
        subtitle: 'ورد أو نجوم تتساقط فوق الدعوة (لباقة الزفاف)',
        children: [
          if (!design.planLimits.allowParticles) ...[
            PlanLockNotice(
              compact: true,
              onUpgrade: () => _showPlanLockDialog(context, design, body: 'التأثير المتساقط لباقة الزفاف'),
              message: 'التأثير المتساقط لباقة الزفاف',
            ),
            const SizedBox(height: 8),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            // العميل على البسيطة يشوفه مطفي حتى لو القالب جاي فيه (المسودة
            // تحتفظ فيه للترقية). الأدمن وهو يصمم قالب يشوف القيمة ويطفيها.
            value: draft.fallingAnimationEnabled && (design.planLimits.allowParticles || templateMode),
            onChanged: (v) {
              if (design.planLimits.allowParticles || (templateMode && !v)) {
                design.setFallingAnimationEnabled(v);
              } else {
                _showPlanLockDialog(context, design, body: 'التأثير المتساقط لباقة الزفاف. قم بترقية باقتك لتفعيل هذه الميزة.');
              }
            },
            title: const Text('تفعيل التأثير المتساقط فوق الدعوة'),
          ),
          if (draft.fallingAnimationEnabled && design.planLimits.allowParticles) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kParticleShapes.map((shape) {
                final selected = normalizeParticleIds(draft.fallingParticles).contains(shape.id);
                return FilterChip(
                  avatar: shape.twinkles
                      // الوهج أبيض/فاتح: خلفية داكنة صغيرة عشان يبان بالشريحة.
                      ? Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: Color(0xFF3B2F2A), shape: BoxShape.circle),
                          child: ParticleGlyph(shape, size: 22),
                        )
                      : ParticleGlyph(shape, size: 20, accent: Color(draft.primaryColorValue), accent2: Color(draft.accentDetailColorValue), mix: 1),
                  label: Text(shape.label),
                  selected: selected,
                  onSelected: (_) => design.toggleFallingParticle(shape.id),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Text(
              draft.fallingParticleImagePath == null
                  ? 'أو ارفع صورة PNG مخصصة (تُستخدم بدل الأشكال تلقائياً)'
                  : 'يتم استخدام الصورة المرفوعة حالياً بدل الأشكال',
              style: TextStyle(fontSize: 12, color: AppColors.textSoft),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPickFallingImage,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(draft.fallingParticleImagePath == null ? 'رفع صورة PNG مخصصة' : 'تغيير الصورة'),
                  ),
                ),
                if (draft.fallingParticleImagePath != null)
                  IconButton(
                    tooltip: 'إزالة الصورة المخصصة (رجوع للأشكال)',
                    icon: const Icon(Icons.close, color: AppColors.danger),
                    onPressed: design.clearFallingParticleImage,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('سرعة التساقط: ${draft.fallingAnimationDurationSeconds} ثانية', style: const TextStyle(fontSize: 13)),
            Slider(
              value: draft.fallingAnimationDurationSeconds.toDouble(),
              min: 3,
              max: 20,
              divisions: 17,
              label: '${draft.fallingAnimationDurationSeconds}s',
              onChanged: (v) => design.setFallingAnimationDuration(v.round()),
            ),
          ],
        ],
      ),
    ];
  }

  /// زر صغير تحت زر الاختيار يشيل الملف المختار من التصميم.
  Widget _removeMediaButton(String label, VoidCallback onPressed) => TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.delete_outline, size: 18),
        label: Text(label),
        style: TextButton.styleFrom(foregroundColor: AppColors.danger),
      );

  /// تبويب "الوسائط": الغلاف والفيديو، العناصر المتحركة، الموسيقى، الصور.
  List<Widget> _mediaTab(BuildContext context, DesignProvider design, InvitationDraft draft) {
    return [
      SettingsCard(
        icon: Icons.movie_outlined,
        title: 'صورة الغلاف والفيديو',
        subtitle: 'أول شي يشوفه الضيف لما يفتح الدعوة',
        initiallyExpanded: true,
        children: [
          Row(
            children: [
              Expanded(child: OutlinedButton.icon(onPressed: onPickCover, icon: const Icon(Icons.image_outlined), label: const Text('صورة الغلاف'))),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: design.planLimits.allowVideo
                      ? onPickVideo
                      : () => _showPlanLockDialog(context, design, body: 'فيديو الدعوة متاح من باقة الزفاف وفوق. باقة البسيطة تعرض صورة الغلاف بحركة الكشف.'),
                  icon: Icon(design.planLimits.allowVideo ? Icons.videocam_outlined : Icons.lock_outline),
                  label: const Text('فيديو الدعوة'),
                ),
              ),
            ],
          ),
          if ((draft.coverImagePath ?? '').isNotEmpty || (draft.revealVideoPath ?? '').isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: (draft.coverImagePath ?? '').isEmpty
                      ? const SizedBox.shrink()
                      : _removeMediaButton('إلغاء الصورة', design.clearCoverImage),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: (draft.revealVideoPath ?? '').isEmpty
                      ? const SizedBox.shrink()
                      : _removeMediaButton('إلغاء الفيديو', design.clearRevealVideo),
                ),
              ],
            ),
          const SizedBox(height: 6),
          if (!design.planLimits.allowVideo && (draft.revealVideoPath ?? '').isNotEmpty) ...[
            Text(
              'الفيديو المحفوظ ما يظهر للضيوف بباقة البسيطة.',
              style: TextStyle(fontSize: 11.5, color: AppColors.pinkDeep),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            'يفضّل رفع فيديو مضغوط الحجم (أقل من ١٥ ميقا) ليفتح بسرعة عند ضيوفك، خصوصاً لمن يفتح رابط الدعوة من الجوال',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSoft),
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.touch_app_outlined,
        title: 'غطاء الفتح',
        subtitle: 'شكل بالنص يضغط عليه الضيف فتنفتح الدعوة',
        initiallyExpanded: draft.openingGate,
        children: [OpeningGateEditor(onPickImage: onPickGateImage)],
      ),
      SettingsCard(
        icon: Icons.layers_outlined,
        title: 'عناصر متحركة فوق الفيديو',
        subtitle: 'نص، صورة PNG شفافة، أو أحرف بتوقيت وحركة',
        children: [
          _OverlayElementsEditor(onAddText: onAddTextOverlay, onAddImage: onAddImageOverlay, onAddLetters: onAddLettersOverlay),
        ],
      ),
      SettingsCard(
        icon: Icons.music_note_outlined,
        title: 'الموسيقى الخلفية',
        subtitle: 'اختيار من الأصوات الجاهزة',
        children: [
          if (!design.planLimits.allowMusic) ...[
            PlanLockNotice(
              compact: true,
              onUpgrade: () => _showPlanLockDialog(context, design, body: 'الموسيقى الخلفية غير متاحة بباقتك الحالية'),
              message: 'الموسيقى الخلفية غير متاحة بباقتك الحالية',
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: design.planLimits.allowMusic
                      ? onPickAudio
                      : () => _showPlanLockDialog(context, design, body: 'الموسيقى الخلفية غير متاحة بباقتك الحالية. قم بترقية باقتك لتفعيل هذه الميزة.'),
                  icon: const Icon(Icons.music_note_outlined),
                  label: Text((draft.backgroundAudioPath ?? '').isEmpty ? 'اختيار موسيقى' : 'تغيير الموسيقى ✓'),
                ),
              ),
              const SizedBox(width: 10),
              Switch(
                value: draft.backgroundAudioEnabled,
                onChanged: design.planLimits.allowMusic
                    ? design.setBackgroundAudioEnabled
                    : (_) => _showPlanLockDialog(context, design, body: 'الموسيقى الخلفية غير متاحة بباقتك الحالية. قم بترقية باقتك لتفعيل هذه الميزة.'),
              ),
            ],
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.photo_library_outlined,
        title: 'الصور',
        subtitle: 'معرض حتى ٤ صور، وصور تتقلب حتى ٤',
        children: [
          _GalleryEditor(onPickImage: onPickGalleryImage),
          const Divider(height: 32),
          _SlideshowEditor(onPickImage: onPickSlideshowImage, captionController: slideshowCaptionController),
        ],
      ),
    ];
  }

  /// تبويب "الضيوف": تأكيد الحضور، التواصل والهدايا، زر PDF.
  List<Widget> _guestsTab(BuildContext context, DesignProvider design, InvitationDraft draft) {
    return [
      SettingsCard(
        icon: Icons.fact_check_outlined,
        title: 'الردود',
        subtitle: 'المرافقين ودفتر التهاني ورسالة الشكر',
        initiallyExpanded: true,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: draft.rsvpAllowGuestCount,
            onChanged: design.setRsvpAllowGuestCount,
            title: const Text('السماح بتحديد عدد المرافقين في RSVP'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: draft.rsvpAllowWish,
            onChanged: design.setRsvpAllowWish,
            title: const Text('دفتر التهاني'),
            subtitle: const Text('خانة اختيارية يكتب فيها الضيف تهنئة قصيرة مع رده، وتظهر لك في ردود الحضور'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: rsvpNoteController,
            decoration: const InputDecoration(
              labelText: 'رسالة ترحيب أو شكر للضيف (اختياري)',
              hintText: 'مثال: يسعدنا حضوركم لمشاركتنا أجمل لحظاتنا',
              helperText: 'تظهر فوق زر تأكيد الحضور مباشرة',
            ),
            onChanged: design.setRsvpNote,
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.chat_outlined,
        title: 'التواصل والهدايا',
        subtitle: 'واتساب وحسابات الهدايا',
        children: [
          TextField(
            controller: whatsappController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم واتساب للتواصل (بصيغة دولية، مثال: 9665xxxxxxx)'),
            onChanged: design.setWhatsappNumber,
          ),
          const SizedBox(height: 16),
          if (!design.planLimits.allowGifts) ...[
            PlanLockNotice(
              compact: true,
              onUpgrade: () => _showPlanLockDialog(context, design, body: 'حسابات الهدايا غير متاحة بباقتك الحالية'),
              message: 'حسابات الهدايا غير متاحة بباقتك الحالية',
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: giftsController,
            enabled: design.planLimits.allowGifts,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'حسابات الهدايا (آيبان / STC Pay / رقم حساب)'),
            onChanged: design.planLimits.allowGifts ? design.setGiftAccountsText : null,
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.picture_as_pdf_outlined,
        title: 'زر PDF',
        subtitle: 'تحميل أو طباعة الدعوة',
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            // مطفي بالشكل لو الباقة ما تسمح، حتى لو القالب جاي مفعّله: صفحة
            // الضيف ما تعرضه أصلاً بهالحالة.
            value: draft.showPdfButton && design.planLimits.allowPdf,
            onChanged: design.planLimits.allowPdf
                ? design.setShowPdfButton
                : (_) => _showPlanLockDialog(context, design, body: 'تحميل/طباعة PDF غير متاحة بباقتك الحالية. قم بترقية باقتك لتفعيل هذه الميزة.'),
            title: const Text('إظهار زر "PDF" بشريط الأزرار تحت الدعوة'),
            subtitle: Text(
              design.planLimits.allowPdf ? 'الضيف يحفظ الدعوة PDF من متصفح جواله (Chrome أو Safari)' : 'غير متاح بباقتك الحالية - اضغط لمعرفة التفاصيل',
              style: TextStyle(fontSize: 12, color: design.planLimits.allowPdf ? null : AppColors.pinkDeep),
            ),
          ),
        ],
      ),
      SettingsCard(
        icon: Icons.photo_camera_outlined,
        title: 'كاميرا الفلتر',
        subtitle: 'الضيف يتصوّر بإطار الدعوة',
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            // نفس شرط صفحة الضيف: الباقات الكبيرة بس (allowPdf).
            value: draft.filterCamera && design.planLimits.allowPdf,
            onChanged: design.planLimits.allowPdf
                ? design.setFilterCamera
                : (_) => _showPlanLockDialog(context, design, body: 'كاميرا الفلتر متاحة من باقة الزفاف وفوق.'),
            title: const Text('إظهار زر «صورة» بأزرار الدعوة'),
            subtitle: Text(
              design.planLimits.allowPdf
                  ? 'الضيف يصوّر نفسه وفوق الصورة إطار بأسماء المناسبة والتاريخ والمكان. الصورة تنحفظ بجواله بس، وما تنرفع لأي مكان.'
                  : 'متاحة من باقة الزفاف وفوق',
              style: TextStyle(fontSize: 12, color: design.planLimits.allowPdf ? null : AppColors.pinkDeep),
            ),
          ),
        ],
      ),
    ];
  }

  /// تبويب "الأقسام": ترتيب/تفعيل أقسام صفحة التفاصيل.
  List<Widget> _sectionsTab(DesignProvider design, InvitationDraft draft) {
    return [
      const _InfoLine('صفحة التفاصيل بعد ما يفتح الضيف الدعوة. فعّل أو أخفِ أي قسم، واسحبه لترتيبه.'),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .06), blurRadius: 16, offset: const Offset(0, 4))],
        ),
        child: _SectionsReorderList(),
      ),
    ];
  }

  /// تبويب "النشر": نشر الدعوة، حفظ كقالب، ولمن التصميم (للأدمن فقط).
  /// زر "عرض ردود الحضور" انشال من هنا: الردود ورابط العميل في "دعواتي".
  List<Widget> _publishTab(BuildContext context, InvitationDraft draft) {
    final editingTemplate = context.watch<DesignProvider>().editingTemplate;
    if (editingTemplate != null) return _updateTemplateTab(context, editingTemplate);
    return [
      const SizedBox(height: 4),
      ShimmerGoldButton(label: 'نشر الدعوة', icon: Icons.send_rounded, onPressed: onPublish, expand: true),
      Builder(builder: (context) {
        final design = context.watch<DesignProvider>();
        final auth = context.watch<AuthProvider>();
        final needsPayment = !auth.isAdmin && !auth.isPartner && (design.awaitingPayment || !design.isEditing);
        if (!needsPayment) return const SizedBox.shrink();
        if (design.rejectedDeleteAt != null) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${rejectedNotice(design.rejectedDeleteAt)}.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.danger, height: 1.5),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'صمّم وعاين براحتك، والرابط ينفتح للضيوف بعد تأكيد الدفع (باقة ${design.order.label}، ${design.order.dualPriceText}).',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.5),
          ),
        );
      }),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: onSaveTemplate,
        icon: const Icon(Icons.bookmark_add_outlined),
        label: const Text('حفظ كقالب'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
          side: const BorderSide(color: AppColors.mulberry, width: 1.5),
          foregroundColor: AppColors.mulberry,
        ),
      ),
      // الأدمن والشريك يصممون لغيرهم، فيحددون «لي» أو «لعميل».
      if (context.watch<AuthProvider>().isAdmin || context.watch<AuthProvider>().isPartner) ...[
        const SizedBox(height: 16),
        _ClientChoiceCard(adminOnly: context.watch<AuthProvider>().isAdmin),
      ],
      const SizedBox(height: 16),
      const _InfoLine('الردود ورابط العميل تلقاها في «دعواتي» على بطاقة الدعوة.'),
    ];
  }

  /// تبويب "النشر" وقت تعديل قالب موجود: زر "تحديث القالب" يحفظ فوق نفس
  /// القالب، و"حفظ كقالب جديد" لو يبي نسخة ثانية. ما فيه نشر دعوة هنا.
  List<Widget> _updateTemplateTab(BuildContext context, TemplateModel template) {
    return [
      const SizedBox(height: 4),
      _InfoLine('تعدّل قالب «${template.name}». زر التحديث يحفظ تعديلاتك عليه هو نفسه.'),
      const SizedBox(height: 12),
      ShimmerGoldButton(label: 'تحديث القالب', icon: Icons.sync_rounded, onPressed: onUpdateTemplate, expand: true),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: onSaveTemplate,
        icon: const Icon(Icons.bookmark_add_outlined),
        label: const Text('حفظ كقالب جديد'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
          side: const BorderSide(color: AppColors.mulberry, width: 1.5),
          foregroundColor: AppColors.mulberry,
        ),
      ),
    ];
  }

}

void _pickColor(BuildContext context, String label, Color currentColor, void Function(Color) onSelected) {
  showDialog(context: context, builder: (ctx) => _FullColorPickerDialog(label: label, initialColor: currentColor, onSelected: onSelected));
}

/// سطر توضيحي صغير بأيقونة معلومات، بخلفية توتي فاتحة.
/// بطاقة "شكل الأقسام" بتبويب المظهر: لكل جزء من صفحة الدعوة الأشكال
/// اللي يرسمها مولّد الصفحة فعلاً (نفس القائمة بـ section_styles.dart).
/// بالباقة البسيطة تبان الأشكال بقفل، والمختار يبان هو الافتراضي لأنه
/// اللي يطلع للضيف فعلاً.
class SectionStylesCard extends StatelessWidget {
  final DesignProvider design;
  final InvitationDraft draft;
  const SectionStylesCard({required this.design, required this.draft});

  bool _enabled(SectionType type) => draft.sections.any((s) => s.type == type && s.enabled);

  /// سطر يوضح ليش الشكل ما يبان بالصفحة الحين (القسم مخفي أو ناقصه بيانات)،
  /// عشان ما يكون فيه اختيار يغيّره صاحب الدعوة وما يشوف له أثر.
  String? _whyHidden(String key, String selected) {
    final limits = design.planLimits;
    switch (key) {
      case SectionStyles.welcome:
        return _enabled(SectionType.sectionA) ? null : 'قسم الترحيب مخفي، تقدر تظهره من تبويب الأقسام';
      case SectionStyles.venue:
        if (!_enabled(SectionType.sectionC)) return 'قسم الموعد مخفي، تقدر تظهره من تبويب الأقسام';
        if (selected != 'classic' && draft.eventDate == null) return 'هذا الشكل يحتاج تاريخ المناسبة من تبويب المحتوى';
        return null;
      case SectionStyles.countdown:
        if (!_enabled(SectionType.sectionF)) return 'قسم العد التنازلي مخفي، تقدر تظهره من تبويب الأقسام';
        if (draft.eventDate == null) return 'العد التنازلي يظهر بعد ما تحدد تاريخ المناسبة';
        if (!limits.allowLiveCountdown) return 'باقتك تعرض التاريخ بدل العد التنازلي';
        return null;
      case SectionStyles.program:
        if (!_enabled(SectionType.sectionD)) return 'قسم البرنامج مخفي، تقدر تظهره من تبويب الأقسام';
        if (draft.programItems.isEmpty) return 'أضف فقرات البرنامج من تبويب المحتوى';
        return null;
      case SectionStyles.rules:
        if (!_enabled(SectionType.sectionD)) return 'قسم القواعد مخفي، تقدر تظهره من تبويب الأقسام';
        if (draft.rulesList.where((r) => r.trim().isNotEmpty).isEmpty) return 'أضف القواعد من تبويب المحتوى';
        return null;
      case SectionStyles.rsvp:
        return _enabled(SectionType.rsvp) ? null : 'تأكيد الحضور مخفي، تقدر تظهره من تبويب الأقسام';
      case SectionStyles.buttons:
        final has = (draft.whatsappNumber ?? '').trim().isNotEmpty ||
            ((draft.giftAccountsText ?? '').trim().isNotEmpty && limits.allowGifts) ||
            (draft.showPdfButton && limits.allowPdf);
        return has ? null : 'تظهر لما تضيف رقم واتساب أو حسابات الهدايا من تبويب الضيوف';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final allow = design.planLimits.allowSectionStyles;
    return SettingsCard(
      icon: Icons.dashboard_customize_outlined,
      title: 'شكل الأقسام',
      subtitle: allow ? 'اختر شكل كل جزء من صفحة الدعوة' : 'باقتك تطلع بشكل واحد ثابت',
      initiallyExpanded: true,
      children: [
        if (!allow) ...[
          PlanLockNotice(
            compact: true,
            onUpgrade: () => _showPlanLockDialog(context, design, body: 'اختيار شكل الأقسام متاح بباقة الزفاف والبوابة'),
            message: 'اختيار شكل الأقسام متاح بباقة الزفاف والبوابة',
          ),
          const SizedBox(height: 12),
        ],
        for (final group in SectionStyles.groups) ...[
          _styleRow(context, group, allow),
          if (group != SectionStyles.groups.last) const Divider(height: 22),
        ],
      ],
    );
  }

  Widget _styleRow(BuildContext context, SectionStyleGroup group, bool allow) {
    // الأزرار الثابتة: البسيطة تختار بين العمود الجانبي والزر الواحد، والشريط مقفول.
    final isButtons = group.key == SectionStyles.buttons;
    final open = isButtons ? SectionStyles.buttonIdsFor(barAllowed: allow) : (allow ? group.options.map((o) => o.id).toList() : [group.defaultId]);
    final selected = isButtons
        ? SectionStyles.buttonsFor(draft.sectionStyles[group.key], barAllowed: allow)
        : draft.styleOf(group.key, allowChoice: allow);
    final option = group.options.firstWhere((o) => o.id == selected);
    final why = _whyHidden(group.key, selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(group.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.mulberryDeep)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final o in group.options)
              ChoiceChip(
                avatar: !open.contains(o.id) ? const Icon(Icons.lock_outline, size: 15, color: AppColors.textMuted) : null,
                label: Text(o.label),
                selected: o.id == selected,
                onSelected: (_) {
                  if (!open.contains(o.id)) {
                    _showPlanLockDialog(
                      context,
                      design,
                      body: isButtons
                          ? 'الشريط تحت متاح بباقة الزفاف وأعلى. باقتك فيها العمود الجانبي أو الزر الواحد.'
                          : 'اختيار شكل الأقسام غير متاح بباقتك الحالية. قم بترقية باقتك لتختار شكل كل قسم.',
                    );
                    return;
                  }
                  design.setSectionStyle(group.key, o.id);
                },
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(option.hint, style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
        if (why != null) ...[
          const SizedBox(height: 2),
          Text(why, style: const TextStyle(fontSize: 11.5, color: AppColors.pinkDeep)),
        ],
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String text;
  const _InfoLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.mulberry),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.mulberryDeep, height: 1.45))),
        ],
      ),
    );
  }
}

/// للأدمن والشركاء: "لمن هذا التصميم؟ لي / لعميل" مع اسم العميل.
/// الاسم ينحفظ مع النشر بعمود منفصل (مو داخل محتوى الدعوة).
class _ClientChoiceCard extends StatefulWidget {
  /// يعرض شارة «للأدمن فقط» (ما تظهر للشريك).
  final bool adminOnly;
  const _ClientChoiceCard({required this.adminOnly});

  @override
  State<_ClientChoiceCard> createState() => _ClientChoiceCardState();
}

class _ClientChoiceCardState extends State<_ClientChoiceCard> {
  late final TextEditingController _nameController;
  late bool _forClient;

  @override
  void initState() {
    super.initState();
    final name = context.read<DesignProvider>().clientName;
    _forClient = name != null;
    _nameController = TextEditingController(text: name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _setForClient(bool value) {
    final design = context.read<DesignProvider>();
    setState(() => _forClient = value);
    design.setClientName(value ? _nameController.text : null);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.goldLogo, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('لمن هذا التصميم؟', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.mulberryDeep)),
              ),
              if (widget.adminOnly)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(999)),
                  child: const Text('للأدمن فقط', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.warning)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('لي'), icon: Icon(Icons.person_outline)),
              ButtonSegment(value: true, label: Text('لعميل'), icon: Icon(Icons.storefront_outlined)),
            ],
            selected: {_forClient},
            showSelectedIcon: false,
            onSelectionChanged: (s) => _setForClient(s.first),
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.mulberry : Colors.white),
              foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : AppColors.mulberryDeep),
            ),
          ),
          if (_forClient) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'اسم العميل', helperText: 'يظهر لك على بطاقة الدعوة في «دعواتي»، وما يشوفه الضيوف'),
              onChanged: (v) => context.read<DesignProvider>().setClientName(v),
            ),
          ],
        ],
      ),
    );
  }
}

/// محرر "قواعد وتعليمات الحفل": كل شرط عنصر مستقل بقائمة (يضاف/يُحذف
/// لحاله)، بدل مربع نص واحد متصل. يدير متحكم إدخال الشرط الجديد داخلياً
/// عشان لا نحتاج نضيف متحكم جديد بكل شاشة التصميم الأب.
class _RulesEditor extends StatefulWidget {
  final DesignProvider design;
  final InvitationDraft draft;
  const _RulesEditor({required this.design, required this.draft});

  @override
  State<_RulesEditor> createState() => _RulesEditorState();
}

class _RulesEditorState extends State<_RulesEditor> {
  final _newRuleController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // الاقتراحات تتصفّى مع الكتابة
    _newRuleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _newRuleController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _newRuleController.text.trim();
    if (text.isEmpty) return;
    widget.design.addRule(text);
    _newRuleController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final rules = widget.draft.rulesList;
    final max = widget.design.planLimits.maxRulesLines;
    final atCap = max != null && rules.length >= max;
    final titleSuffix = max == null ? '(غير محدود)' : '($max ${max == 1 ? 'سطر' : 'أسطر'} كحد أقصى)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('قواعد وتعليمات الحفل $titleSuffix', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('كل شرط يضاف يظهر ببار مستقل بالدعوة', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
        const SizedBox(height: 10),
        for (int i = 0; i < rules.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                RuleItemIcon(rule: rules[i], size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.pageBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(rules[i]),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف الشرط',
                  icon: const Icon(Icons.close, size: 18, color: AppColors.danger),
                  onPressed: () => widget.design.removeRule(i),
                ),
              ],
            ),
          ),
        if (atCap) ...[
          PlanLockNotice(
            compact: true,
            onUpgrade: () => _showPlanLockDialog(context, widget.design, body: 'وصلت لحد قواعد الحفل ($max) بباقتك الحالية'),
            message: 'وصلت لحد قواعد الحفل ($max) بباقتك الحالية',
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newRuleController,
                enabled: !atCap,
                decoration: InputDecoration(hintText: atCap ? 'وصلت لحد باقتك - قم بالترقية لإضافة المزيد' : 'اكتب شرط أو اختر من الاقتراحات...'),
                onSubmitted: atCap ? null : (_) => _submit(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: atCap ? 'قم بترقية باقتك لإضافة المزيد' : 'إضافة الشرط',
              onPressed: atCap
                  ? () => _showPlanLockDialog(context, widget.design, body: 'وصلت لحد قواعد الحفل ($max) بباقتك الحالية. قم بترقية باقتك لإضافة المزيد.')
                  : _submit,
              icon: Icon(atCap ? Icons.lock_outline : Icons.add),
            ),
          ],
        ),
        if (!atCap)
          ItemSuggestions(
            rules: true,
            suggestions: matchingSuggestions(kRuleSuggestions, _newRuleController.text, exclude: rules),
            onPick: (s) {
              widget.design.addRule(s);
              _newRuleController.clear();
            },
          ),
      ],
    );
  }
}

/// محرر "برنامج الحفل": كل عنصر وقت+وصف مستقل بسطر لحاله (يُضاف/يُعدَّل/
/// يُحذف بحرية كاملة). يدير متحكم لكل عنصر موجود (بدل استبداله لحاله عند
/// كل تعديل) عشان التعديل المباشر بالحقل ما يفقد موضع المؤشر أثناء الكتابة.
class _ProgramTimelineEditor extends StatefulWidget {
  final DesignProvider design;
  final InvitationDraft draft;
  const _ProgramTimelineEditor({required this.design, required this.draft});

  @override
  State<_ProgramTimelineEditor> createState() => _ProgramTimelineEditorState();
}

/// يحوّل TimeOfDay لنص عربي منسّق زي "08:00 ص" - نفس الصيغة المستخدمة
/// بعرض الدعوة (DateFormat('hh:mm a', 'ar')) عشان يكون شكل الوقت متطابق
/// بين شاشة التعديل وشاشة العرض النهائي.
String _formatProgramTime(TimeOfDay t) {
  final now = DateTime.now();
  final dt = DateTime(now.year, now.month, now.day, t.hour, t.minute);
  return DateFormat('hh:mm a', 'ar').format(dt);
}

/// يحاول يفهم أي نص وقت قديم مخزّن (سواء بصيغة "08:00 ص" الجديدة أو نص
/// حر قديم) ويرجعه TimeOfDay عشان نفتح منتقي الوقت على نفس القيمة الحالية
/// بدل ما يرجع كل مرة للوقت الحالي.
TimeOfDay? _parseProgramTime(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  try {
    final dt = DateFormat('hh:mm a', 'ar').parse(trimmed);
    return TimeOfDay(hour: dt.hour, minute: dt.minute);
  } catch (_) {
    // محاولة أخيرة لصيغة "8:00" أو "08:00" بدون ص/م (بيانات قديمة).
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(trimmed);
    if (match != null) {
      final h = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      if (h != null && m != null && h < 24 && m < 60) return TimeOfDay(hour: h, minute: m);
    }
    return null;
  }
}

class _ProgramTimelineEditorState extends State<_ProgramTimelineEditor> {
  final Map<String, TextEditingController> _timeControllers = {};
  final Map<String, TextEditingController> _labelControllers = {};
  final _newTimeController = TextEditingController();
  final _newLabelController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _newLabelController.addListener(() => setState(() {}));
  }

  /// اختيار اقتراح: يعبّي الوصف، ولو ما فيه وقت يفتح منتقي الوقت ثم يضيف.
  Future<void> _pickSuggestion(String label) async {
    _newLabelController.text = label;
    if (_newTimeController.text.trim().isEmpty) {
      final picked = await showTimePicker(context: context, initialTime: TimeOfDay.now());
      if (!mounted) return;
      if (picked != null) _newTimeController.text = _formatProgramTime(picked);
    }
    _submit();
  }

  @override
  void dispose() {
    for (final c in _timeControllers.values) {
      c.dispose();
    }
    for (final c in _labelControllers.values) {
      c.dispose();
    }
    _newTimeController.dispose();
    _newLabelController.dispose();
    super.dispose();
  }

  TextEditingController _timeCtrl(ProgramItem item) => _timeControllers.putIfAbsent(item.id, () => TextEditingController(text: item.time));

  TextEditingController _labelCtrl(ProgramItem item) => _labelControllers.putIfAbsent(item.id, () => TextEditingController(text: item.label));

  void _submit() {
    final time = _newTimeController.text.trim();
    final label = _newLabelController.text.trim();
    if (time.isEmpty && label.isEmpty) return;
    widget.design.addProgramItem(time, label);
    _newTimeController.clear();
    _newLabelController.clear();
  }

  void _removeItem(String id) {
    widget.design.removeProgramItem(id);
    _timeControllers.remove(id)?.dispose();
    _labelControllers.remove(id)?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.draft.programItems;

    // تنظيف احتياطي: أي متحكم لعنصر انحذف (مثلاً من مكان ثاني) نتخلص منه
    // بدل ما يبقى معلّق بالذاكرة بدون فايدة.
    _timeControllers.removeWhere((id, c) {
      final stale = !items.any((e) => e.id == id);
      if (stale) c.dispose();
      return stale;
    });
    _labelControllers.removeWhere((id, c) {
      final stale = !items.any((e) => e.id == id);
      if (stale) c.dispose();
      return stale;
    });

    final max = widget.design.planLimits.maxProgramItems;
    final atCap = max != null && items.length >= max;
    final titleSuffix = max == null ? '(غير محدود)' : '($max ${max == 1 ? 'عنصر' : 'عناصر'} كحد أقصى)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('برنامج الحفل $titleSuffix', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('كل عنصر = وقت + وصف، يظهر بخط زمني متسلسل بالدعوة', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
        const SizedBox(height: 10),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                ProgramItemIcon(label: item.label, size: 32),
                const SizedBox(width: 8),
                SizedBox(
                  width: 100,
                  child: TextField(
                    controller: _timeCtrl(item),
                    readOnly: true,
                    showCursor: false,
                    decoration: const InputDecoration(
                      hintText: 'الوقت',
                      isDense: true,
                      suffixIcon: Icon(Icons.access_time, size: 18),
                    ),
                    onTap: () async {
                      final initial = _parseProgramTime(_timeCtrl(item).text) ?? TimeOfDay.now();
                      final picked = await showTimePicker(context: context, initialTime: initial);
                      if (picked == null) return;
                      final formatted = _formatProgramTime(picked);
                      _timeCtrl(item).text = formatted;
                      widget.design.updateProgramItem(item.id, time: formatted);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _labelCtrl(item),
                    decoration: const InputDecoration(hintText: 'الوصف (مثال: استقبال الضيوف)', isDense: true),
                    onChanged: (v) => widget.design.updateProgramItem(item.id, label: v),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.close, size: 18, color: AppColors.danger),
                  onPressed: () => _removeItem(item.id),
                ),
              ],
            ),
          ),
        if (atCap) ...[
          PlanLockNotice(
            compact: true,
            onUpgrade: () => _showPlanLockDialog(context, widget.design, body: 'وصلت لحد برنامج الحفل ($max) بباقتك الحالية'),
            message: 'وصلت لحد برنامج الحفل ($max) بباقتك الحالية',
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            SizedBox(
              width: 100,
              child: TextField(
                controller: _newTimeController,
                readOnly: true,
                showCursor: false,
                enabled: !atCap,
                decoration: const InputDecoration(
                  hintText: 'الوقت',
                  isDense: true,
                  suffixIcon: Icon(Icons.access_time, size: 18),
                ),
                onTap: atCap
                    ? null
                    : () async {
                        final initial = _parseProgramTime(_newTimeController.text) ?? TimeOfDay.now();
                        final picked = await showTimePicker(context: context, initialTime: initial);
                        if (picked == null) return;
                        _newTimeController.text = _formatProgramTime(picked);
                      },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _newLabelController,
                enabled: !atCap,
                decoration:
                    InputDecoration(hintText: atCap ? 'وصلت لحد باقتك - قم بالترقية لإضافة المزيد' : 'اكتب وصف أو اختر من الاقتراحات...', isDense: true),
                onSubmitted: atCap ? null : (_) => _submit(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: atCap ? 'قم بترقية باقتك لإضافة المزيد' : 'إضافة',
              onPressed: atCap
                  ? () => _showPlanLockDialog(context, widget.design, body: 'وصلت لحد برنامج الحفل ($max) بباقتك الحالية. قم بترقية باقتك لإضافة المزيد.')
                  : _submit,
              icon: Icon(atCap ? Icons.lock_outline : Icons.add),
            ),
          ],
        ),
        if (!atCap)
          ItemSuggestions(
            rules: false,
            suggestions: matchingSuggestions(
              kProgramSuggestions,
              _newLabelController.text,
              exclude: items.map((e) => e.label),
            ),
            onPick: _pickSuggestion,
          ),
      ],
    );
  }
}

/// خيار "تكبير الخط" اللي يظهر بعد كل نص رئيسي بالقسم الأول والثاني -
/// نفس نمط سلايدر حجم تصميم العنوان الزخرفي (titleDesignFontSize) بالأعلى،
/// بس لكل حقل نص حر على حدة. يعرض الرقم الحالي، وأيقونتي تصغير/تكبير
/// بجانب السلايدر للوضوح.
/// حجم الخط لخانة نص: زر صغير "Aa" يفتح المسطرة وقت الحاجة بدل ما
/// تكون كل المساطر ظاهرة دايماً.
class _FontSizeSlider extends StatefulWidget {
  final double size;
  final double min;
  final double max;
  final void Function(double) onChanged;
  const _FontSizeSlider({required this.size, required this.min, required this.max, required this.onChanged});

  @override
  State<_FontSizeSlider> createState() => _FontSizeSliderState();
}

class _FontSizeSliderState extends State<_FontSizeSlider> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => setState(() => _open = !_open),
              icon: Text('Aa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _open ? Colors.white : AppColors.mulberry)),
              label: Text('حجم الخط ${w.size.round()}', style: TextStyle(fontSize: 12, color: _open ? Colors.white : AppColors.mulberry)),
              style: TextButton.styleFrom(
                backgroundColor: _open ? AppColors.mulberry : AppColors.mulberryTint,
                minimumSize: const Size(44, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: const StadiumBorder(),
              ),
            ),
          ),
          if (_open)
            Row(
              children: [
                const Icon(Icons.text_decrease_rounded, size: 16, color: AppColors.textMuted),
                Expanded(
                  child: Slider(
                    value: w.size.clamp(w.min, w.max),
                    min: w.min,
                    max: w.max,
                    divisions: (w.max - w.min).round(),
                    label: w.size.round().toString(),
                    onChanged: w.onChanged,
                  ),
                ),
                const Icon(Icons.text_increase_rounded, size: 16, color: AppColors.textMuted),
              ],
            ),
        ],
      ),
    );
  }
}

class _FontDropdown extends StatelessWidget {
  final String label;
  final String value;
  final void Function(String) onChanged;
  const _FontDropdown({required this.label, required this.value, required this.onChanged});

  // تصحيح أداء (بدون أي تغيير بالخطوط نفسها ولا بسلوك الاختيار):
  // DropdownButtonFormField القديم كان يبني عناصر AppFonts.available
  // كلها دفعة وحدة (Text بخط كل واحد فعلياً) في كل مرة هذا الودجت
  // يُعاد بناؤه - وهذا يصير كثير بشاشة تصميم حية (أي تعديل بسيط يعيد
  // البناء). كل عنصر يستدعي AppFonts.style(f) اللي يشغّل تحميل الخط
  // (Google Fonts + المحلية) - يعني عشرات ملفات الخطوط تُطلب من الشبكة
  // فور فتح شاشة التصميم، قبل حتى ما يفتح المستخدم القائمة. الحل: نافذة
  // اختيار سفلية بقائمة كسولة (ListView.builder) - نفس الخطوط بالضبط،
  // نفس معاينة كل خط بشكله الحقيقي، لكن كل عنصر يُبنى (ويُحمَّل خطه) فقط
  // لحظة ما يوصله السكرول فعلياً. الحقل المغلق نفسه يعرض القيمة المختارة
  // بخطها الحقيقي زي ما كان بالضبط (خط واحد بس، غير مكلف).
  //
  // القائمة مبنية من تصنيفات [AppFonts.localCategories] + قسم "خطوط
  // Google" بالأخير (يحتاج اتصال إنترنت) - كل عنصر يعرض اسم الخط بخطه
  // الحقيقي، مع معاينة إضافية بكلمة "عزامة" بنفس الخط عشان توضح شكل
  // الحروف العربية أكثر من الاسم اللاتيني لوحده.
  Future<void> _openPicker(BuildContext context) async {
    final sections = <(String, List<String>)>[
      for (final cat in AppFonts.localCategories) (cat.label, cat.families),
      ('خطوط Google (تحتاج اتصال إنترنت)', AppFonts.availableGoogleFonts),
    ];
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            minChildSize: 0.4,
            maxChildSize: 0.95,
            builder: (ctx, scrollController) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: sections.length,
                      itemBuilder: (ctx, sectionIndex) {
                        final (sectionLabel, families) = sections[sectionIndex];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                              child: Text(
                                sectionLabel,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.textSoft),
                              ),
                            ),
                            for (final f in families)
                              _FontOptionTile(
                                fontFamily: f,
                                isSelected: f == value,
                                onTap: () => Navigator.pop(ctx, f),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    if (selected != null && selected != value) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openPicker(context),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.style(value, fontSize: 15),
              ),
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}

/// عنصر واحد بقائمة اختيار الخط: اسم الخط على اليمين، ومعاينة سريعة
/// بكلمة "عزامة" (بنفس الخط) على اليسار - عشان توضح شكل الحروف العربية
/// الفعلي بدل الاعتماد على اسم الخط اللاتيني وحده لتخيّل شكله.
class _FontOptionTile extends StatelessWidget {
  final String fontFamily;
  final bool isSelected;
  final VoidCallback onTap;
  const _FontOptionTile({required this.fontFamily, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(fontFamily, style: AppFonts.style(fontFamily, fontSize: 15)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('عزامة', style: AppFonts.style(fontFamily, fontSize: 17, color: AppColors.textSoft)),
          if (isSelected) ...[
            const SizedBox(width: 10),
            const Icon(Icons.check, color: AppColors.blueDeep),
          ],
        ],
      ),
      selected: isSelected,
      onTap: onTap,
    );
  }
}

/// أداة اختيار محاذاة نص الشعر/الآية/العبارة - أربعة خيارات (يمين/وسط/يسار/
/// ضبط) بأيقونات واضحة، مع تظليل الخيار الحالي. القيمة نص عادي ('right'
/// | 'center' | 'left' | 'justify') بدل TextAlign مباشرة عشان يبقى JSON
/// المحفوظ (toJson بـ InvitationDraft) بسيط وقابل للقراءة مباشرة.
class _TextAlignPicker extends StatelessWidget {
  final String value;
  final void Function(String) onChanged;
  const _TextAlignPicker({required this.value, required this.onChanged});

  static const List<(String, IconData, String)> _options = [
    ('right', Icons.format_align_right_rounded, 'يمين'),
    ('center', Icons.format_align_center_rounded, 'وسط'),
    ('left', Icons.format_align_left_rounded, 'يسار'),
    ('justify', Icons.format_align_justify_rounded, 'ضبط'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text('محاذاة النص:', style: TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
        const SizedBox(width: 10),
        ..._options.map((opt) {
          final (key, icon, label) = opt;
          final selected = value == key;
          return Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Tooltip(
              message: label,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(key),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.goldDeep : Colors.transparent,
                    border: Border.all(color: selected ? AppColors.goldDeep : AppColors.textMuted),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 18, color: selected ? Colors.white : AppColors.textSoft),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _SuggestionChips extends StatelessWidget {
  final List<String> suggestions;
  final IconData icon;
  final void Function(String) onTap;
  final bool selectable;
  const _SuggestionChips({required this.suggestions, required this.icon, required this.onTap, this.selectable = true});

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: suggestions.map((s) {
        return ActionChip(
          avatar: Icon(icon, size: 16),
          label: Text(s.length > 34 ? '${s.substring(0, 34)}...' : s, style: const TextStyle(fontSize: 12)),
          onPressed: selectable ? () => onTap(s) : () {},
        );
      }).toList(),
    );
  }
}

class _SlideshowEditor extends StatelessWidget {
  final VoidCallback onPickImage;
  final TextEditingController captionController;
  const _SlideshowEditor({required this.onPickImage, required this.captionController});

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final draft = context.watch<DesignProvider>().draft;
    final locked = !design.planLimits.allowSlideshow;
    final atCap = draft.slideshowImagePaths.length >= kMaxSlideshowImages;
    const lockMessage = 'عرض الشرائح غير متاح بباقتك الحالية. قم بترقية باقتك لتفعيل هذه الميزة.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('عرض شرائح صور متحركة (اختياري - قسم مستقل)', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('صور مستقلة عن معرض الصور، تتقلب تلقائياً بالدعوة (حتى $kMaxSlideshowImages صور)', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
        const SizedBox(height: 10),
        if (locked) ...[
          PlanLockNotice(compact: true, onUpgrade: () => _showPlanLockDialog(context, design, body: lockMessage), message: lockMessage),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: captionController,
          enabled: !locked,
          decoration: const InputDecoration(labelText: 'نص فوق الصور (اختياري - مثال: لحظات جميلة)'),
          onChanged: locked ? null : design.setSlideshowCaptionText,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in draft.slideshowImagePaths)
              Stack(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: AppColors.line,
                    ),
                    child: const Icon(Icons.image, color: Colors.white70),
                  ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: GestureDetector(
                      onTap: () => design.removeSlideshowImage(path),
                      child: const CircleAvatar(radius: 11, backgroundColor: AppColors.danger, child: Icon(Icons.close, size: 14, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            if (!locked && !atCap)
              InkWell(
                onTap: onPickImage,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(border: Border.all(color: AppColors.textMuted), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.add),
                ),
              )
            else if (locked || atCap)
              _LockedAddTile(
                design: design,
                message: locked ? lockMessage : 'وصلت للحد: $kMaxSlideshowImages صور لعرض الشرائح. احذف صورة عشان تضيف غيرها.',
              ),
          ],
        ),
      ],
    );
  }
}

class _GalleryEditor extends StatelessWidget {
  final VoidCallback onPickImage;
  const _GalleryEditor({required this.onPickImage});

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final draft = context.watch<DesignProvider>().draft;
    final planMax = design.planLimits.maxGalleryImages;
    final locked = planMax != null && planMax == 0;
    // حد الباقة، وبكل الأحوال ما يزيد عن kMaxGalleryImages.
    final max = planMax == null ? kMaxGalleryImages : (planMax < kMaxGalleryImages ? planMax : kMaxGalleryImages);
    final atCap = draft.galleryImagePaths.length >= max;

    final titleSuffix = locked ? '(غير متاحة بباقتك الحالية)' : '(حتى $max صور)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('معرض الصور $titleSuffix', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in draft.galleryImagePaths)
              Stack(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: AppColors.line,
                    ),
                    child: const Icon(Icons.image, color: Colors.white70),
                  ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: GestureDetector(
                      onTap: () => design.removeGalleryImage(path),
                      child: const CircleAvatar(radius: 11, backgroundColor: AppColors.danger, child: Icon(Icons.close, size: 14, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            if (!atCap)
              InkWell(
                onTap: onPickImage,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(border: Border.all(color: AppColors.textMuted), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.add),
                ),
              )
            else
              _LockedAddTile(
                design: design,
                message: locked
                    ? 'معرض الصور غير متاح بباقتك الحالية. قم بترقية باقتك لإضافة صور لدعوتك.'
                    : 'وصلت للحد: $max صور للمعرض. احذف صورة عشان تضيف غيرها.',
              ),
          ],
        ),
        if (atCap && locked) ...[
          const SizedBox(height: 10),
          PlanLockNotice(
            compact: true,
            onUpgrade: () => _showPlanLockDialog(context, design, body: 'معرض الصور غير متاح بباقتك الحالية'),
            message: 'معرض الصور غير متاح بباقتك الحالية',
          ),
        ] else if (atCap) ...[
          const SizedBox(height: 8),
          Text('وصلت للحد: $max صور للمعرض. احذف صورة عشان تضيف غيرها.', style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: GalleryLayout.values.map((l) {
            return ChoiceChip(label: Text(l.arabicLabel), selected: draft.effectiveGalleryLayout == l, onSelected: (_) => design.setGalleryLayout(l));
          }).toList(),
        ),
      ],
    );
  }
}

/// يعرض قائمة العناصر المتحركة الحالية (نص/صورة/أحرف) مع أزرار تعديل
/// وحذف، وأزرار لإضافة عنصر جديد. نفس أسلوب _GalleryEditor بالضبط.
class _OverlayElementsEditor extends StatelessWidget {
  final VoidCallback onAddText;
  final VoidCallback onAddImage;
  final VoidCallback onAddLetters;
  const _OverlayElementsEditor({required this.onAddText, required this.onAddImage, required this.onAddLetters});

  static IconData _iconFor(OverlayElementType type) {
    switch (type) {
      case OverlayElementType.text:
        return Icons.text_fields;
      case OverlayElementType.image:
        return Icons.image_outlined;
      case OverlayElementType.letters:
        return Icons.font_download_outlined;
    }
  }

  static String _labelFor(OverlayElement el) {
    switch (el.type) {
      case OverlayElementType.text:
        return el.text.isEmpty ? 'نص فارغ' : el.text;
      case OverlayElementType.image:
        return 'صورة PNG';
      case OverlayElementType.letters:
        return el.text.isEmpty ? 'أحرف فارغة' : 'أحرف: ${el.text}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final elements = context.watch<DesignProvider>().draft.overlayElements;
    // مسموح بعنصر متحرك واحد بس فوق الفيديو (نص أو صورة)، عدا نوع "أحرف"
    // اللي يسمح باثنين مستقلّين (مونوغرام حرفين) - شوف
    // DesignProvider.canAddMoreLettersOverlay.
    final canAddText = design.canAddTextOverlay;
    final canAddImage = design.canAddImageOverlay;
    final textCount = elements.where((e) => e.type == OverlayElementType.text).length;
    final canAddLetters = design.canAddMoreLettersOverlay;
    final lettersCount = elements.where((e) => e.type == OverlayElementType.letters).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (elements.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('ما فيه عناصر متحركة بعد', style: TextStyle(fontSize: 13, color: AppColors.textSoft)),
          )
        else
          ...elements.map((el) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(_iconFor(el.type)),
                title: Text(_labelFor(el), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    'يبدأ عند ${el.startDelaySeconds.toStringAsFixed(1)}ث - مدة ${el.durationSeconds.toStringAsFixed(1)}ث - ${el.animationType.arabicLabel}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openOverlayEditDialog(context, design, el.id),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                      onPressed: () => design.removeOverlay(el.id),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: canAddImage ? onAddImage : null,
                icon: const Icon(Icons.image_outlined),
                label: const Text('إضافة صورة PNG'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: canAddText ? onAddText : null,
                icon: const Icon(Icons.text_fields),
                label: Text('إضافة نص متحرك ($textCount/${DesignProvider.kMaxTextOverlays})'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: canAddLetters ? onAddLetters : null,
            icon: const Icon(Icons.font_download_outlined),
            label: Text(lettersCount == 1 ? 'إضافة الحرف الثاني' : 'إضافة حرفين (مونوغرام)'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            lettersCount > 0
                ? 'عنصرا الأحرف مستقلّان تماماً - كل حرف له موقعه وحركته وتوقيته وقلبه وظله الخاص، وتقدر تحذف أو تعدّل كل وحد لحاله'
                : 'تقدر تضيف حتى ${DesignProvider.kMaxTextOverlays} نصوص متحركة وصورة PNG وحدة، كل وحد بموقعه وحركته وتوقيته - أو عنصري أحرف (مونوغرام) لحالهم',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSoft),
          ),
        ),
      ],
    );
  }
}

/// نافذة تعديل خصائص عنصر متحرك واحد: المحتوى، الموقع، الحجم، الشفافية،
/// توقيت الظهور، ونوع الأنيميشن. كل تغيير ينعكس فوراً على المعاينة الحية
/// لأنه يُطبَّق مباشرة عبر design.updateOverlay.
void _openOverlayEditDialog(BuildContext context, DesignProvider design, String elementId) {
  showDialog(
    context: context,
    builder: (ctx) => _OverlayEditDialog(design: design, elementId: elementId),
  );
}

class _OverlayEditDialog extends StatefulWidget {
  final DesignProvider design;
  final String elementId;
  const _OverlayEditDialog({required this.design, required this.elementId});

  @override
  State<_OverlayEditDialog> createState() => _OverlayEditDialogState();
}

class _OverlayEditDialogState extends State<_OverlayEditDialog> {
  late final TextEditingController _textController;

  OverlayElement get _element => widget.design.draft.overlayElements.firstWhere((e) => e.id == widget.elementId);

  // العناصر الثانية (غير اللي يتعدَّل حالياً) - تُعرض كـ"شبح" شفاف بلوحة
  // المعاينة عشان المستخدم يقدر يوازن موقع الحرف الحالي بالنسبة لبقية
  // العناصر (خصوصاً الحرف الثاني بحالة المونوغرام) بدل ما يعدّل بالعمى.
  List<OverlayElement> get _siblingElements => widget.design.draft.overlayElements.where((e) => e.id != widget.elementId).toList();

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: _element.text);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _update(void Function(OverlayElement el) fn) {
    widget.design.updateOverlay(widget.elementId, fn);
    setState(() {});
  }

  void _pickColor(BuildContext context, {required String label, required int currentValue, required void Function(int value) onSelected}) {
    showDialog(
      context: context,
      builder: (ctx) => _FullColorPickerDialog(
        label: label,
        initialColor: Color(currentValue),
        onSelected: (c) => onSelected(c.value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final el = _element;

    final title = switch (el.type) {
      OverlayElementType.text => 'تعديل نص متحرك',
      OverlayElementType.image => 'تعديل صورة متحركة',
      OverlayElementType.letters => 'تعديل حرف متحرك',
    };

    // الجهة اللي تحوي شاشة التعديل التفاعلية (اللوحة/الكانفس) - عمود مستقل.
    final canvasSide = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('الموقع والحجم والميلان', style: TextStyle(fontSize: 12.5, color: AppColors.textSoft, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
          _siblingElements.isNotEmpty
              ? 'اسحب العنصر لتحريكه، وبإصبعين كبّر/صغّر ودوّر فوق الخلفية الحقيقية - الشكل الشفاف هو العنصر الثاني، يساعدك توازن موقعهم مع بعض'
              : 'اسحب العنصر لتحريكه، وبإصبعين كبّر/صغّر ودوّر فوق الخلفية الحقيقية - زر ▶ يشغّل الحركة كاملة للمعاينة',
          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        _InteractiveOverlayCanvas(
          element: el,
          siblings: _siblingElements,
          onUpdate: _update,
          coverImagePath: widget.design.draft.coverImagePath,
          videoPath: widget.design.draft.revealVideoPath,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _update((e) {
              e.positionX = 0;
              e.positionY = 0;
              e.rotationDegrees = 0;
            }),
            icon: const Icon(Icons.center_focus_strong_outlined, size: 16),
            label: const Text('توسيط وإلغاء الميلان'),
          ),
        ),
      ],
    );

    // الجهة اللي تحوي بقية الإعدادات (خصائص العنصر + السلايدرز والحركة).
    final controlsSide = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (el.type == OverlayElementType.text) ...[
          TextField(
            controller: _textController,
            decoration: const InputDecoration(labelText: 'النص'),
            onChanged: (v) => _update((e) => e.text = v),
          ),
          const SizedBox(height: 12),
          // نفس نافذة اختيار الخط اللي بباقي المحرر: كل خط جنبه «عزامة» بشكله.
          _FontDropdown(label: 'الخط', value: el.fontFamily, onChanged: (v) => _update((e) => e.fontFamily = v)),
          const SizedBox(height: 8),
          Text('حجم الخط: ${el.fontSize.toStringAsFixed(0)}'),
          Slider(value: el.fontSize.clamp(10.0, 140.0), min: 10, max: 140, onChanged: (v) => _update((e) => e.fontSize = v)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _LabeledColorDot(
              label: 'لون النص',
              color: Color(el.colorValue),
              onTap: () => _pickColor(context, label: 'لون النص', currentValue: el.colorValue, onSelected: (v) => _update((e) => e.colorValue = v)),
            ),
          ),
        ] else if (el.type == OverlayElementType.letters) ...[
          const SizedBox(height: 10),
          LetterArtPicker(
            element: el,
            onUpdate: _update,
            pickCustomColor: (current, onSelected) => _pickColor(context, label: 'لون الحرف', currentValue: current, onSelected: onSelected),
          ),
          const SizedBox(height: 8),
          Text('الحجم: ${el.fontSize.toStringAsFixed(0)}'),
          Slider(value: el.fontSize.clamp(20.0, 200.0), min: 20, max: 200, onChanged: (v) => _update((e) => e.fontSize = v)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // حرف بالخط القديم: لونه من هنا. الصور لونها من منتقي الأسلوب.
              if (!el.isLetterArt)
                _LabeledColorDot(
                  label: 'لون الأحرف',
                  color: Color(el.colorValue),
                  onTap: () => _pickColor(context, label: 'لون الأحرف', currentValue: el.colorValue, onSelected: (v) => _update((e) => e.colorValue = v)),
                ),
              if (el.shadowEnabled)
                _LabeledColorDot(
                  label: 'لون الظل',
                  color: Color(el.shadowColorValue),
                  onTap: () =>
                      _pickColor(context, label: 'لون الظل', currentValue: el.shadowColorValue, onSelected: (v) => _update((e) => e.shadowColorValue = v)),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('إضافة ظل'),
            value: el.shadowEnabled,
            onChanged: (v) => _update((e) => e.shadowEnabled = v),
          ),
          if (el.shadowEnabled) ...[
            Text('شدة الظل: ${el.shadowBlur.toStringAsFixed(0)}'),
            Slider(value: el.shadowBlur.clamp(1.0, 30.0), min: 1, max: 30, onChanged: (v) => _update((e) => e.shadowBlur = v)),
          ],
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('قلب رأسي (رأس على عقب)'),
            value: el.flipVertical,
            onChanged: (v) => _update((e) => e.flipVertical = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('قلب أفقي (اتجاه معاكس)'),
            value: el.flipHorizontal,
            onChanged: (v) => _update((e) => e.flipHorizontal = v),
          ),
          const Divider(),
        ] else ...[
          const Text('صورة PNG (يفضّل بخلفية شفافة)', style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
        ],
        const SizedBox(height: 8),
        // صورة الحرف حجمها من «الحجم» فوق، فما لها عرض منفصل.
        if (!el.isLetterArt) ...[
          Text('العرض: ${(el.widthFraction * 100).toStringAsFixed(0)}%'),
          Slider(value: el.widthFraction.clamp(0.1, 1.0), min: 0.1, max: 1.0, onChanged: (v) => _update((e) => e.widthFraction = v)),
        ],
        Text('الميلان: ${el.rotationDegrees.toStringAsFixed(0)}°'),
        Slider(value: el.rotationDegrees.clamp(-180.0, 180.0), min: -180, max: 180, onChanged: (v) => _update((e) => e.rotationDegrees = v)),
        Text('الشفافية: ${(el.opacity * 100).toStringAsFixed(0)}%'),
        Slider(value: el.opacity.clamp(0.1, 1.0), min: 0.1, max: 1.0, onChanged: (v) => _update((e) => e.opacity = v)),
        Text('الموقع الأفقي'),
        Slider(value: el.positionX, min: -1, max: 1, onChanged: (v) => _update((e) => e.positionX = v)),
        Text('الموقع الرأسي'),
        Slider(value: el.positionY, min: -1, max: 1, onChanged: (v) => _update((e) => e.positionY = v)),
        const Divider(),
        Text('وقت البداية: ${el.startDelaySeconds.toStringAsFixed(1)} ثانية بعد بداية الفيديو'),
        Slider(value: el.startDelaySeconds.clamp(0.0, 15.0), min: 0, max: 15, onChanged: (v) => _update((e) => e.startDelaySeconds = v)),
        Text('مدة الحركة: ${el.durationSeconds.toStringAsFixed(1)} ثانية'),
        Slider(value: el.durationSeconds.clamp(0.2, 5.0), min: 0.2, max: 5, onChanged: (v) => _update((e) => e.durationSeconds = v)),
        DropdownButtonFormField<OverlayAnimationType>(
          initialValue: el.animationType,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'نوع الأنيميشن'),
          items: OverlayAnimationType.values.map((a) => DropdownMenuItem(value: a, child: Text(a.arabicLabel))).toList(),
          onChanged: (v) => _update((e) => e.animationType = v!),
        ),
      ],
    );

    // على شاشة الجوال (عرض ضيق) التقسيم لعمودين جنب بعض ما يعطي مساحة كافية
    // لكل جهة، فنرجع تلقائياً للترتيب العمودي (الكانفس فوق، الإعدادات تحت
    // بسكرول واحد)، ونستخدم العمودين جنب بعض فقط على الشاشات الواسعة.
    //
    // بسيطة عمداً: نحسب العرض المتاح من MediaQuery مرة وحدة هنا، ونحط
    // النتيجة النهائية (رقم ثابت) داخل SizedBox واحد. أي محاولة سابقة
    // لاستخدام LayoutBuilder داخل محتوى AlertDialog كانت تتعارض مع طريقة
    // حساب AlertDialog للعرض الجوهري (intrinsic width) وتسبب أخطاء عرض.
    final screenWidth = MediaQuery.sizeOf(context).width;
    const double sideBySideMinWidth = 560;
    final isWide = screenWidth >= sideBySideMinWidth + 48;
    final dialogWidth = isWide ? 700.0 : (screenWidth - 48).clamp(280.0, 480.0);
    final dialogHeight = MediaQuery.sizeOf(context).height * 0.75;

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: dialogWidth,
        height: isWide ? dialogHeight : null,
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: SingleChildScrollView(child: canvasSide)),
                  const SizedBox(width: 20),
                  Expanded(child: SingleChildScrollView(child: controlsSide)),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    canvasSide,
                    const SizedBox(height: 16),
                    controlsSide,
                  ],
                ),
              ),
      ),
      actions: [
        ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('تم')),
      ],
    );
  }
}

/// محرر تفاعلي مباشر لعنصر متحرك واحد - النسخة اللي تعرض **الخلفية
/// الحقيقية** (لقطة من الفيديو عند نفس ثانية ظهور العنصر، أو صورة الغلاف
/// لو ما فيه فيديو) بدل خلفية سوداء وهمية. هذا هو حل المشكلة الأساسية:
/// سابقاً كان المستخدم يحدد الموقع "بالعمى" فوق خلفية سوداء لا تمثل شي
/// حقيقي، فيحفظ ويروح يشيك بالمعاينة الفعلية، يكتشف إن الموقع غلط بالنسبة
/// لما يصير خلف العنصر فعلياً (وجه العروسين، حافة الفيديو...)، يرجع يعدّل،
/// وتتكرر الدورة. هنا نفس المشهد الحقيقي يبين حيّاً أثناء السحب.
///
/// يتيح:
/// - سحب بإصبع واحد: تحريك الموقع (positionX/Y)، مع لصق تلقائي (Snap)
///   ووميض خط إرشادي أخضر ذهبي لما يقترب من منتصف أي محور - يحل صعوبة
///   "توسيط العنصر بالضبط" يدوياً.
/// - سحب بإصبعين (Pinch): تكبير/تصغير الحجم وتدوير بنفس الحركة معاً.
/// - زر ▶ بأسفل اللوحة: يشغّل الفيديو + حركة ظهور العنصر معاً بنفس ويدجت
///   العرض الحقيقي [OverlayElementsLayer] (المستخدم أيضاً بالمعاينة الحية
///   وبالضبط نفس حسابات تصدير HTML) - يتيح التأكد من التوقيت والحركة
///   داخل نفس النافذة، بدل إغلاقها والذهاب للمعاينة الكاملة في كل مرة.
/// القيم كلها تُحدَّث حيّة عبر [onUpdate] فتنعكس فوراً على الـ Sliders
/// المرافقة (وعلى المعاينة الحقيقية والتصدير بعد إغلاق النافذة).
class _InteractiveOverlayCanvas extends StatefulWidget {
  final OverlayElement element;
  final List<OverlayElement> siblings;
  final void Function(void Function(OverlayElement el) update) onUpdate;
  final String? coverImagePath;
  final String? videoPath;
  const _InteractiveOverlayCanvas({
    required this.element,
    this.siblings = const [],
    required this.onUpdate,
    this.coverImagePath,
    this.videoPath,
  });

  @override
  State<_InteractiveOverlayCanvas> createState() => _InteractiveOverlayCanvasState();
}

class _InteractiveOverlayCanvasState extends State<_InteractiveOverlayCanvas> with SingleTickerProviderStateMixin {
  Offset? _gestureStartFocal;
  Size _canvasSize = Size.zero;
  double _startPositionX = 0;
  double _startPositionY = 0;
  double _startWidthFraction = 0.5;
  double _startFontSize = 40;
  double _startRotation = 0;

  // خطوط توسيط إرشادية + لصق تلقائي (Snap) لمنتصف كل محور - تُفعَّل فقط
  // أثناء السحب وتختفي بعده، عشان ما تشوش على المعاينة وقت السكون.
  bool _snapGuideX = false;
  bool _snapGuideY = false;
  // لصق خفيف عند المنتصف بس (أصغر من قبل عشان ما يمسك العنصر ويمنع التحريك الدقيق).
  static const double _snapThreshold = 0.015;

  // خلفية حقيقية (فيديو مؤقّت عند ثانية بداية العنصر، أو صورة الغلاف).
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  double? _lastSeekedDelay;

  // معاينة الحركة كاملة (فيديو + ظهور العنصر) بضغطة زر واحدة.
  bool _isPreviewPlaying = false;
  Ticker? _previewTicker;
  final Stopwatch _previewStopwatch = Stopwatch();
  final ValueNotifier<double> _previewElapsed = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _initVideoIfNeeded();
  }

  void _initVideoIfNeeded() {
    // على الويب الخلفية تُعرض بـ WebVideoSurface مباشرة (شوف
    // _buildRealBackground)، فما نحتاج مشغّل video_player هناك.
    if (kIsWeb) return;
    final path = widget.videoPath;
    if (path == null || path.isEmpty) return;
    // نفس منطق تحديد نوع المصدر المستخدم بالمعاينة الحية (live_preview.dart)
    // بالضبط - المشروع Flutter Web حالياً فقس دايماً يدخل فرع الشبكة.
    final controller = (kIsWeb || path.startsWith('http')) ? VideoPlayerController.networkUrl(Uri.parse(path)) : VideoPlayerController.file(File(path));
    _videoController = controller..setVolume(0); // خلفية صامتة أثناء التحرير
    controller.initialize().then((_) {
      if (!mounted) return;
      setState(() => _videoReady = true);
      _seekToElementStart();
    });
  }

  /// يقرّب الفيديو للحظة اللي بيظهر فيها العنصر فعلياً (startDelaySeconds) -
  /// عشان لو تغيّر مشهد الفيديو مع الوقت، يصمم المستخدم موقع العنصر فوق
  /// المشهد الصحيح مباشرة بدل التخمين. يُعاد استدعاؤه تلقائياً كل ما تغيّر
  /// وقت البداية من السلايدر أسفل النافذة (شوف didUpdateWidget).
  void _seekToElementStart() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized || _isPreviewPlaying) return;
    final target = widget.element.startDelaySeconds;
    if (_lastSeekedDelay == target) return;
    _lastSeekedDelay = target;
    final durationMs = controller.value.duration.inMilliseconds;
    final targetMs = (target * 1000).round().clamp(0, durationMs <= 0 ? 0 : durationMs);
    controller.seekTo(Duration(milliseconds: targetMs));
    controller.pause();
  }

  @override
  void didUpdateWidget(covariant _InteractiveOverlayCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath) {
      _videoController?.dispose();
      _videoController = null;
      _videoReady = false;
      _lastSeekedDelay = null;
      _initVideoIfNeeded();
    } else {
      // وقت البداية ممكن يتغيّر من سلايدر خارج هذا الويدجت (بنفس النافذة)
      // بدون إعادة إنشاء الفيديو نفسه - نتحقق كل بناء إذا احتاج نلحق لقطة
      // جديدة (بلا تكلفة لو ما تغيّر شي، شوف الفحص المبكر بـ_seekToElementStart).
      WidgetsBinding.instance.addPostFrameCallback((_) => _seekToElementStart());
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _previewTicker?.dispose();
    _previewElapsed.dispose();
    super.dispose();
  }

  void _togglePreview() => _isPreviewPlaying ? _stopPreview() : _startPreview();

  void _startPreview() {
    setState(() => _isPreviewPlaying = true);
    _previewElapsed.value = 0;
    _previewStopwatch
      ..reset()
      ..start();
    _videoController?.seekTo(Duration.zero);
    _videoController?.play();
    _previewTicker?.dispose();
    final maxTime = [widget.element, ...widget.siblings].map((e) => e.startDelaySeconds + e.durationSeconds).fold<double>(0, (m, v) => v > m ? v : m);
    _previewTicker = createTicker((_) {
      _previewElapsed.value = _previewStopwatch.elapsedMilliseconds / 1000;
      // يوقف نفسه تلقائياً بعد اكتمال كل الحركات بدل ما يضل شغّال بلا داعي.
      if (_previewElapsed.value > maxTime + 0.4) _stopPreview();
    })
      ..start();
  }

  void _stopPreview() {
    _previewTicker?.stop();
    _previewStopwatch.stop();
    _videoController?.pause();
    _lastSeekedDelay = null; // يجبر رجوع اللقطة لوقت بداية العنصر بالأسفل
    if (mounted) setState(() => _isPreviewPlaying = false);
    _seekToElementStart();
  }

  void _onScaleStart(ScaleStartDetails details) {
    _gestureStartFocal = details.localFocalPoint;
    _startPositionX = widget.element.positionX;
    _startPositionY = widget.element.positionY;
    _startWidthFraction = widget.element.widthFraction;
    _startFontSize = widget.element.fontSize;
    _startRotation = widget.element.rotationDegrees;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_gestureStartFocal == null || _canvasSize == Size.zero) return;
    final dx = details.localFocalPoint.dx - _gestureStartFocal!.dx;
    final dy = details.localFocalPoint.dy - _gestureStartFocal!.dy;
    // تحويل الفرق بالبكسل لفرق بمقياس -1..1 بالنسبة لأبعاد اللوحة (كل محور
    // طوله 2 وحدة) - نفس مقياس positionX/Y المخزّن.
    // نسمح يطلع العنصر شوي برا الحواف (لحد 1.2) عشان يقدر يلصق بالحافة تماماً.
    var newX = (_startPositionX + (dx / _canvasSize.width) * 2).clamp(-1.2, 1.2);
    var newY = (_startPositionY + (dy / _canvasSize.height) * 2).clamp(-1.2, 1.2);
    // لصق تلقائي لمنتصف كل محور لو اقترب العنصر منه لمسافة صغيرة - يسهّل
    // توسيط العنصر بدقة بدل محاولة إيقافه يدوياً بالضبط عند 0.
    final snapX = newX.abs() < _snapThreshold;
    final snapY = newY.abs() < _snapThreshold;
    if (snapX) newX = 0;
    if (snapY) newY = 0;
    var newRotation = _startRotation + (details.rotation * 180 / math.pi);
    // نبقي الدوران بين -180 و180 عشان يطابق شريط الدوران بنافذة التعديل.
    while (newRotation > 180) {
      newRotation -= 360;
    }
    while (newRotation < -180) {
      newRotation += 360;
    }
    final isTextLike = widget.element.type == OverlayElementType.text || widget.element.type == OverlayElementType.letters;
    // مهم: لعناصر النص/الأحرف، الحجم البصري يتحكم فيه fontSize (رقم بكسل
    // مباشر) مو widthFraction - عرض الصندوق المحيط بالنص لا يكبّر ولا يصغّر
    // الخط، بس يحدد أقصى عرض للف السطر (وحرف واحد ما يلف أصلاً). فلو قصرنا
    // التكبير/التصغير هنا على widthFraction بس، إصبعين المستخدم يقرصان بس
    // الحرف ما يتغيّر حجمه بصرياً إطلاقاً.
    final newFontSize = isTextLike ? (_startFontSize * details.scale).clamp(8.0, 200.0) : _startFontSize;
    final newWidth = isTextLike ? _startWidthFraction : (_startWidthFraction * details.scale).clamp(0.05, 1.5);
    setState(() {
      _snapGuideX = snapX;
      _snapGuideY = snapY;
    });
    widget.onUpdate((e) {
      e.positionX = newX;
      e.positionY = newY;
      e.widthFraction = newWidth;
      e.fontSize = newFontSize;
      e.rotationDegrees = newRotation;
    });
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _gestureStartFocal = null;
    setState(() {
      _snapGuideX = false;
      _snapGuideY = false;
    });
  }

  Widget _buildContent(OverlayElement el, double fontScale) {
    Widget content;
    if (el.isLetterArt) {
      content = LetterArtImage(element: el, side: el.fontSize * letterArtSideFactor * fontScale, fontScale: fontScale);
    } else if (el.type == OverlayElementType.text) {
      content = Text(
        el.text.isEmpty ? ' ' : el.text,
        textAlign: TextAlign.center,
        style: AppFonts.style(el.fontFamily, fontSize: el.fontSize * fontScale, fontWeight: FontWeight.w700, color: Color(el.colorValue)),
      );
    } else if (el.type == OverlayElementType.letters) {
      content = Text(
        el.text.isEmpty ? ' ' : el.text,
        textAlign: TextAlign.center,
        style: AppFonts.style(
          // إصلاح: كان مثبّت دائماً على lettersFontFamily (الخط الأصلي)
          // بدل خط العنصر الفعلي المختار من القائمة - هذا بالضبط سبب
          // عدم تغيّر شكل الحرف بمحرر السحب عند تبديل الخط من نافذة
          // التعديل رغم إن الخط يتغيّر صح بحقل fontFamily نفسه.
          el.fontFamily,
          fontSize: el.fontSize * fontScale,
          fontWeight: FontWeight.w700,
          color: Color(el.colorValue),
        ).copyWith(shadows: el.shadowEnabled ? [Shadow(color: Color(el.shadowColorValue), blurRadius: el.shadowBlur * fontScale)] : null),
      );
    } else {
      content =
          (el.imagePath == null || el.imagePath!.isEmpty) ? const Icon(Icons.image_outlined, color: Colors.white54, size: 32) : SmartImage(path: el.imagePath!);
    }
    if (el.flipVertical || el.flipHorizontal) {
      content = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(el.flipHorizontal ? -1.0 : 1.0, el.flipVertical ? -1.0 : 1.0, 1.0),
        child: content,
      );
    }
    return content;
  }

  /// يبني عنصر واحد متموضعاً بنفس صيغة [OverlayElementsLayer] بالضبط
  /// (مركز عند positionX/Y كنسبة من أبعاد اللوحة، بغض النظر عن حجم
  /// العنصر) - عشان الموقع اللي يشوفه المستخدم هنا أثناء التحرير يطابق
  /// حرفياً المعاينة الحية والتصدير النهائي، بدل صيغة مختلفة تقرّب فقط.
  Widget _buildPositionedElement(OverlayElement e, double fontScale, {required bool ghost}) {
    final leftPx = (e.positionX + 1) / 2 * _canvasSize.width;
    final topPx = (e.positionY + 1) / 2 * _canvasSize.height;
    Widget content = _buildContent(e, fontScale);
    if (!ghost) {
      // إطار واضح حول حدود العنصر الحقيقية أثناء التحرير - يحل مشكلة "ما
      // أقدر أحدد حدود العنصر بالضبط" لأن المحتوى نفسه (خصوصاً نص قصير أو
      // حرف واحد) صغير جداً ويصعب تمييز حافته من الخلفية.
      content = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(border: Border.all(color: AppColors.gold, width: 1.4)),
        child: content,
      );
    }
    // مهم: Positioned لازم يكون الابن المباشر لـStack (شوف الاستخدام
    // بالأسفل) - لذلك IgnorePointer يُلَف حول *محتوى* Positioned لا حوله
    // هو نفسه، وإلا ترمي فلاتر خطأ "Positioned widgets must be placed
    // directly inside a Stack widget" وقت التشغيل.
    return Positioned(
      left: leftPx,
      top: topPx,
      // صورة الحرف مربعة وحجمها من fontSize (+ مساحة إطار التحديد).
      width: e.isLetterArt ? e.fontSize * letterArtSideFactor * fontScale + (ghost ? 0 : 9) : e.widthFraction * _canvasSize.width,
      child: IgnorePointer(
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: Transform.rotate(
            angle: e.rotationDegrees * math.pi / 180,
            child: Opacity(opacity: ghost ? (e.opacity * 0.35).clamp(0.0, 1.0) : e.opacity, child: content),
          ),
        ),
      ),
    );
  }

  Widget _buildRealBackground() {
    final videoPath = widget.videoPath;
    if (kIsWeb && videoPath != null && videoPath.isNotEmpty) {
      // نفس طريقة المعاينة الحية على الويب: فيديو المتصفح يملأ اللوحة ويقصّ
      // الزوائد مثل صورة الغلاف، متوقف عند ثانية ظهور العنصر، ويشتغل من
      // البداية مع زر ▶. صورة الغلاف تحته لين يجهز الفيديو.
      final coverPath = widget.coverImagePath;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (coverPath != null && coverPath.isNotEmpty)
            SmartImage(path: coverPath, fit: BoxFit.cover, errorBuilder: (_) => _fallbackBackground())
          else
            _fallbackBackground(),
          WebVideoSurface(
            path: videoPath,
            autoplay: _isPreviewPlaying,
            startAt: _isPreviewPlaying ? Duration.zero : Duration(milliseconds: (widget.element.startDelaySeconds * 1000).round()),
          ),
        ],
      );
    }
    if (_videoController != null && _videoReady) {
      final size = _videoController!.value.size;
      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(_videoController!)),
        ),
      );
    }
    final coverPath = widget.coverImagePath;
    if (coverPath != null && coverPath.isNotEmpty) {
      return SmartImage(path: coverPath, fit: BoxFit.cover, errorBuilder: (_) => _fallbackBackground());
    }
    return _fallbackBackground();
  }

  Widget _fallbackBackground() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF2A2A2A), Color(0xFF111111)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: const Center(child: Icon(Icons.videocam_outlined, color: Colors.white24, size: 36)),
      );

  @override
  Widget build(BuildContext context) {
    final el = widget.element;
    return AspectRatio(
      aspectRatio: 9 / 16,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
          final fontScale = constraints.maxWidth / overlayFontReferenceWidth;
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(color: Colors.black, border: Border.all(color: Colors.white24)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildRealBackground(),
                  if (_isPreviewPlaying)
                    // معاينة حقيقية كاملة: نفس ويدجت العرض المستخدم بالمعاينة
                    // الحية والمنشورة فعلياً - تطابق مضمون 100% بدل محاكاة.
                    ValueListenableBuilder<double>(
                      valueListenable: _previewElapsed,
                      builder: (context, elapsed, _) => OverlayElementsLayer(
                        elements: [el, ...widget.siblings],
                        elapsedSeconds: elapsed,
                      ),
                    )
                  else ...[
                    // العناصر الثانية (شبح شفاف للمرجع بس - غير قابلة للمس)
                    // عشان يتضح إنها منفصلة تماماً عن العنصر الحالي ويقدر
                    // المستخدم يوازن الموقع بينهم بصرياً.
                    ...widget.siblings.map((sib) => _buildPositionedElement(sib, fontScale, ghost: true)),
                    if (_snapGuideY)
                      Positioned(
                        top: _canvasSize.height / 2 - 0.5,
                        left: 0,
                        right: 0,
                        child: Container(height: 1, color: AppColors.gold.withOpacity(0.85)),
                      ),
                    if (_snapGuideX)
                      Positioned(
                        left: _canvasSize.width / 2 - 0.5,
                        top: 0,
                        bottom: 0,
                        child: Container(width: 1, color: AppColors.gold.withOpacity(0.85)),
                      ),
                    // طبقة اللمس: تغطي اللوحة كاملة عمداً (بدل الالتصاق بحدود
                    // العنصر نفسه) عشان السحب يشتغل بسهولة حتى لو العنصر
                    // صغير أو بزاوية اللوحة - النافذة أصلاً تعرض عنصر واحد
                    // فقط فما فيه لبس بمين يتحرك.
                    _buildPositionedElement(el, fontScale, ghost: false),
                    // طبقة اللمس فوق العنصر نفسه (مو تحته) عشان اللمس على
                    // العنصر يحرّكه بعد. ومعرّف اللمس هنا "يستعجل" ويفوز على
                    // سكرول النافذة، فالسحب لفوق وتحت بإصبع وحدة يحرّك العنصر
                    // بدل ما يسكرول النافذة.
                    RawGestureDetector(
                      behavior: HitTestBehavior.opaque,
                      gestures: {
                        _EagerScaleGestureRecognizer: GestureRecognizerFactoryWithHandlers<_EagerScaleGestureRecognizer>(
                          () => _EagerScaleGestureRecognizer(),
                          (r) => r
                            ..onStart = _onScaleStart
                            ..onUpdate = _onScaleUpdate
                            ..onEnd = _onScaleEnd,
                        ),
                      },
                      child: const SizedBox.expand(),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: _TimeBadge(seconds: el.startDelaySeconds),
                    ),
                  ],
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: _PreviewToggleButton(isPlaying: _isPreviewPlaying, onTap: _togglePreview),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// شارة صغيرة أعلى اللوحة توضّح أي ثانية من الفيديو معروضة حالياً كخلفية -
/// تفسّر للمستخدم سبب مشهد الخلفية اللي يشوفه (نفس لحظة ظهور العنصر).
class _TimeBadge extends StatelessWidget {
  final double seconds;
  const _TimeBadge({required this.seconds});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
      child: Text('عند ${seconds.toStringAsFixed(1)}ث', style: const TextStyle(color: Colors.white, fontSize: 10.5)),
    );
  }
}

/// زر دائري صغير يشغّل/يوقف معاينة الحركة الكاملة (فيديو + ظهور العنصر)
/// داخل نفس نافذة التحرير.
class _PreviewToggleButton extends StatelessWidget {
  final bool isPlaying;
  final VoidCallback onTap;
  const _PreviewToggleButton({required this.isPlaying, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(isPlaying ? Icons.pause : Icons.play_arrow, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _SectionsReorderList extends StatefulWidget {
  @override
  State<_SectionsReorderList> createState() => _SectionsReorderListState();
}

class _SectionsReorderListState extends State<_SectionsReorderList> {
  final _picker = ImagePicker();
  SectionType? _uploadingType;

  Future<void> _pickBackground(BuildContext context, SectionType type) async {
    final design = context.read<DesignProvider>();
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (file == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _uploadingType = type);
    try {
      final bytes = await file.readAsBytes();
      final url = await PendingUploadCache.register(bytes: bytes, originalName: file.name, bucket: 'covers');
      PendingUploadCache.discard(design.draft.sectionBackgroundImage[type.name]);
      design.setSectionBackgroundImage(type, url);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر قراءة الصورة: $e')));
    } finally {
      if (mounted) setState(() => _uploadingType = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final design = context.read<DesignProvider>();
    final draft = context.watch<DesignProvider>().draft;
    final sorted = List.of(draft.sections)..sort((a, b) => a.order.compareTo(b.order));

    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      onReorder: design.reorderSections,
      children: [
        for (final section in sorted)
          Card(
            key: ValueKey(section.type),
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                Builder(builder: (context) {
                  // قسم "عرض الصور" (عرض الشرائح) ممنوع بالكامل على المجانية
                  // والأساسية حسب الجدول المرجعي - ما فيه أي محتوى ممكن يظهر
                  // فيه أصلاً لهاتين الباقتين (إضافة الصور مقفولة بمحرر
                  // الشرائح). تفعيل السويتش هنا بدون تنبيه كان يعطي قسم فاضي
                  // بلا تفسير - نفس مبدأ بقية الأزرار المقفولة بالشاشة.
                  final locked = section.type == SectionType.sectionE && !design.planLimits.allowSlideshow;
                  return SwitchListTile(
                    value: section.enabled,
                    onChanged: locked
                        ? (_) => _showPlanLockDialog(context, design, body: 'عرض الشرائح غير متاح بباقتك الحالية. قم بترقية باقتك لتفعيل هذا القسم.')
                        : (v) => design.toggleSection(section.type, v),
                    title: Text(section.type.arabicLabel),
                    subtitle: locked ? const Text('غير متاح بباقتك الحالية', style: TextStyle(fontSize: 11, color: AppColors.pinkDeep)) : null,
                    secondary: const Icon(Icons.drag_handle),
                  );
                }),
                Builder(builder: (context) {
                  // نفس مجموعة "الإضافات" (PDF/هدايا/موسيقى/تساقط/عداد حي)
                  // بالجدول المرجعي - صورة الخلفية المخصصة (عامة أو لكل
                  // قسم) ميزة مدفوعة، ممنوعة على المجانية. كانت هذي الفجوة
                  // مفتوحة بدون أي تحقق باقة قبل هذا التصحيح.
                  final sectionBgLocked = !design.planLimits.allowPdf;
                  return Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                      childrenPadding: EdgeInsets.zero,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'خيار متقدم: صورة خلفية لهذا القسم بس',
                              style: TextStyle(fontSize: 11, color: sectionBgLocked ? AppColors.pinkDeep : AppColors.textMuted),
                            ),
                          ),
                          if (sectionBgLocked) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.lock_outline, size: 13, color: AppColors.pinkDeep),
                          ],
                        ],
                      ),
                      // مطوي افتراضياً - بعد توحيد خلفية الدعوة كلها بصورة وحدة
                      // (شاهد "صورة خلفية عامة للدعوة" بالأعلى)، هذا صار خيار
                      // نادر الاستخدام يحتاجه المستخدم بمناسبات محددة بس.
                      initiallyExpanded: false,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: sectionBgLocked
                              ? Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: TextButton.icon(
                                    onPressed: () => _showPlanLockDialog(context, design,
                                        body: 'صورة الخلفية المخصصة غير متاحة بباقتك الحالية. قم بترقية باقتك لتفعيل هذه الميزة.'),
                                    icon: const Icon(Icons.workspace_premium, size: 16, color: AppColors.pinkDeep),
                                    label: const Text('غير متاحة بباقتك الحالية', style: TextStyle(fontSize: 12, color: AppColors.pinkDeep)),
                                  ),
                                )
                              : Row(
                                  children: [
                                    const Icon(Icons.image_outlined, size: 16, color: AppColors.textMuted),
                                    const SizedBox(width: 6),
                                    const Text('صورة خلفية للقسم', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                    const Spacer(),
                                    if (_uploadingType == section.type)
                                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                    else ...[
                                      if ((draft.sectionBackgroundImage[section.type.name] ?? '').isNotEmpty)
                                        IconButton(
                                          tooltip: 'إزالة الصورة',
                                          icon: const Icon(Icons.close, size: 18, color: AppColors.danger),
                                          onPressed: () => design.clearSectionBackgroundImage(section.type),
                                        ),
                                      TextButton.icon(
                                        onPressed: () => _pickBackground(context, section.type),
                                        icon: const Icon(Icons.upload_outlined, size: 16),
                                        label: Text((draft.sectionBackgroundImage[section.type.name] ?? '').isEmpty ? 'إضافة' : 'تغيير'),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                        if (!sectionBgLocked && (draft.sectionBackgroundImage[section.type.name] ?? '').isNotEmpty)
                          SwitchListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
                            value: draft.sectionBackgroundRepeats(section.type.name),
                            onChanged: (v) => design.setSectionBackgroundRepeat(section.type, v),
                            title: const Text('أعمدة متصلة بين الأقسام', style: TextStyle(fontSize: 12)),
                            subtitle: const Text(
                              'الصورة بعرض ثابت وتتكرر لتحت. اطفيه لو الصورة صورة عادية وتبيها تغطي القسم.',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }
}

/// دائرة لون قابلة للضغط مع تسمية تحتها. الخلفية شبكة "checkerboard" خفيفة
/// عشان لو اللون فيه شفافية (Alpha) تبين بوضوح بدل ما تنبلع بخلفية بيضاء.
class _LabeledColorDot extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _LabeledColorDot({required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 6)],
            ),
            child: CustomPaint(
              painter: _CheckerboardPainter(),
              child: Container(color: color),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 10.5, color: AppColors.textSoft)),
        ],
      ),
    );
  }
}

/// يرسم شبكة مربعات رمادي/أبيض متبادلة خلف أي لون شفاف - نفس الأسلوب
/// المعروف بمعظم أدوات اختيار الألوان لإظهار الشفافية.
class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter();
  static const double _cell = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = const Color(0xFFF0F0F0);
    final dark = Paint()..color = const Color(0xFFD8D8D8);
    canvas.drawRect(Offset.zero & size, light);
    for (double y = 0; y < size.height; y += _cell) {
      for (double x = 0; x < size.width; x += _cell) {
        final isDark = ((x ~/ _cell) + (y ~/ _cell)) % 2 == 0;
        if (isDark) canvas.drawRect(Rect.fromLTWH(x, y, _cell, _cell), dark);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// شريحة معاينة صغيرة (لون + تسمية) فوق خلفية checkerboard - تُستخدم
/// بأعلى نافذة اختيار اللون لمقارنة "قبل/الحالي" أثناء التعديل.
class _PreviewSwatch extends StatelessWidget {
  final Color color;
  final String label;
  const _PreviewSwatch({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 36,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
          child: CustomPaint(
            painter: const _CheckerboardPainter(),
            child: Container(color: color),
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 10.5, color: AppColors.textSoft)),
      ],
    );
  }
}

class _PresetSwatchDot extends StatelessWidget {
  final Color color;
  final bool bordered;
  const _PresetSwatchDot({required this.color, this.bordered = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: bordered ? AppColors.line : Colors.transparent, width: 1),
      ),
    );
  }
}

/// نافذة اختيار لون كاملة: عجلة HSV + إدخال كود Hex مباشر (نسخ/لصق) +
/// سلايدرات RGB + سلايدر شفافية (Alpha) + سجل آخر الألوان المستخدمة خلال
/// نفس الجلسة - تحكم كامل باللون بدل عجلة الألوان فقط.
class _FullColorPickerDialog extends StatefulWidget {
  final String label;
  final Color initialColor;
  final void Function(Color) onSelected;
  const _FullColorPickerDialog({required this.label, required this.initialColor, required this.onSelected});

  @override
  State<_FullColorPickerDialog> createState() => _FullColorPickerDialogState();
}

class _FullColorPickerDialogState extends State<_FullColorPickerDialog> {
  late Color _current = widget.initialColor;
  late Color _original = widget.initialColor;
  static final List<Color> _sessionHistory = [];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // معاينة اللون الحالي مقابل اللون الأصلي (قبل التعديل)، فوق
            // خلفية checkerboard عشان الشفافية تبين صح.
            Row(
              children: [
                Expanded(child: _PreviewSwatch(color: _original, label: 'قبل')),
                const SizedBox(width: 10),
                Expanded(child: _PreviewSwatch(color: _current, label: 'الحالي')),
              ],
            ),
            const SizedBox(height: 14),
            ColorPicker(
              pickerColor: _current,
              onColorChanged: (c) => setState(() => _current = c),
              enableAlpha: true,
              displayThumbColor: true,
              portraitOnly: true,
              pickerAreaHeightPercent: 0.65,
              paletteType: PaletteType.hsvWithHue,
              hexInputBar: true,
              labelTypes: const [ColorLabelType.rgb, ColorLabelType.hsv],
              colorHistory: _sessionHistory,
              onHistoryChanged: (history) {
                _sessionHistory
                  ..clear()
                  ..addAll(history);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        TextButton(
          onPressed: () => setState(() => _current = _original),
          child: const Text('استرجاع الأصلي'),
        ),
        ElevatedButton(
          onPressed: () {
            widget.onSelected(_current);
            if (!_sessionHistory.any((c) => c.value == _current.value)) {
              _sessionHistory.insert(0, _current);
            }
            Navigator.pop(context);
          },
          child: const Text('استخدام هذا اللون'),
        ),
      ],
    );
  }
}

/// معرّف قرص/سحب يفوز فوراً أول ما يلمس الإصبع لوحة العنصر المتحرك، عشان
/// سكرول النافذة ما يسرق السحب العمودي.
class _EagerScaleGestureRecognizer extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// سطر من أسطر الغلاف بالصورة: نص حر وأيقونة صغيرة اختيارية.
class _PhotoCoverLineEditor extends StatefulWidget {
  final Map<String, String> line;
  final ValueChanged<String> onText;
  final ValueChanged<String> onIcon;
  final VoidCallback onRemove;
  const _PhotoCoverLineEditor({super.key, required this.line, required this.onText, required this.onIcon, required this.onRemove});

  @override
  State<_PhotoCoverLineEditor> createState() => _PhotoCoverLineEditorState();
}

class _PhotoCoverLineEditorState extends State<_PhotoCoverLineEditor> {
  late final TextEditingController _c = TextEditingController(text: widget.line['text'] ?? '');

  static const _icons = <String, IconData>{
    '': Icons.block,
    'place': Icons.place_outlined,
    'time': Icons.schedule,
    'heart': Icons.favorite_border,
    'ring': Icons.diamond_outlined,
  };

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.line['icon'] ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'نص السطر', counterText: ''),
                  onChanged: widget.onText,
                ),
              ),
              IconButton(tooltip: 'حذف السطر', icon: const Icon(Icons.close, color: AppColors.danger), onPressed: widget.onRemove),
            ],
          ),
          Wrap(
            spacing: 6,
            children: _icons.entries
                .map((e) => ChoiceChip(
                      label: Icon(e.value, size: 18),
                      tooltip: e.key.isEmpty ? 'بدون أيقونة' : null,
                      selected: current == e.key,
                      onSelected: (_) => widget.onIcon(e.key),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }
}

/// مجموعة ألوان جاهزة: الأساسي، اللمسات، الخلفية، النص.
class ColorPalette {
  final String name;
  final int primary, secondary, background, text;
  const ColorPalette(this.name, this.primary, this.secondary, this.background, this.text);
}

const kColorPalettes = <ColorPalette>[
  ColorPalette('عنابي وذهبي', 0xFF6B1F4F, 0xFFC9A04E, 0xFFF8F2F6, 0xFF2D2228),
  ColorPalette('كحلي وذهبي', 0xFF1F3B5B, 0xFFC9A45C, 0xFFF4F1EA, 0xFF1E2833),
  ColorPalette('زيتي وبيج', 0xFF4F6B57, 0xFFB89A62, 0xFFF3F2EC, 0xFF26302A),
  ColorPalette('وردي ناعم', 0xFFB4567A, 0xFFD9A3B6, 0xFFFCF4F6, 0xFF3A2A31),
  ColorPalette('أسود وذهبي', 0xFF1C1C1E, 0xFFC8A45D, 0xFFF6F3EE, 0xFF1C1C1E),
  ColorPalette('بني وكريمي', 0xFF7A5230, 0xFFC79A5B, 0xFFFAF5EE, 0xFF3A2A1E),
  ColorPalette('فيروزي', 0xFF1F6F6B, 0xFFD4B26A, 0xFFF1F6F5, 0xFF1F2E2D),
];

class _PaletteSwatch extends StatelessWidget {
  final ColorPalette palette;
  final bool selected;
  final VoidCallback onTap;
  const _PaletteSwatch({required this.palette, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: palette.name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 64,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Color(palette.background),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.mulberry : Colors.black12, width: selected ? 2 : 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _dot(palette.primary, 18),
                const SizedBox(width: 3),
                _dot(palette.secondary, 12),
              ]),
              const SizedBox(height: 6),
              Container(
                  height: 3, width: 30, decoration: BoxDecoration(color: Color(palette.text).withValues(alpha: .6), borderRadius: BorderRadius.circular(2))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(int c, double s) => Container(width: s, height: s, decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle));
}

class _ColorRoleRow extends StatelessWidget {
  final Color color;
  final String label;
  final String role;
  final VoidCallback onTap;
  const _ColorRoleRow({required this.color, required this.label, required this.role, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .15), blurRadius: 6)],
              ),
              child: CustomPaint(painter: _CheckerboardPainter(), child: Container(color: color)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(role, style: TextStyle(fontSize: 12, color: AppColors.textSoft)),
                ],
              ),
            ),
            Icon(Icons.edit_outlined, size: 18, color: AppColors.textSoft),
          ],
        ),
      ),
    );
  }
}

/// معاينة صغيرة توضّح وين يطلع كل لون.
class _ColorPreview extends StatelessWidget {
  final InvitationDraft draft;
  const _ColorPreview({required this.draft});

  @override
  Widget build(BuildContext context) {
    final primary = Color(draft.primaryColorValue);
    final detail = Color(draft.accentDetailColorValue);
    final text = Color(draft.textColorValue);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: Color(draft.backgroundColorValue), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.black12)),
      child: Column(
        children: [
          Text('سالم & ريم', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: primary)),
          const SizedBox(height: 6),
          Text('يسعدنا حضوركم حفل زفافنا', style: TextStyle(fontSize: 13, color: text)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.schedule, size: 16, color: detail),
              const SizedBox(width: 4),
              Text('8:00 م', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: detail)),
              const SizedBox(width: 10),
              Text('الاستقبال', style: TextStyle(fontSize: 12, color: text.withValues(alpha: .62))),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(999)),
            child: const Text('تأكيد الحضور', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// للأدمن: يختار قالب عام وينسخ منه الألوان والخطوط وأشكال الأقسام.
Future<void> _copyStyleFromTemplate(BuildContext context, DesignProvider design) async {
  final templates = context.read<TemplateProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final list = templates.systemTemplates();
  final picked = await showModalBottomSheet<TemplateModel>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      var q = '';
      return StatefulBuilder(
        builder: (ctx, set) {
          final nq = normalizeArabicSearch(q);
          final shown = list.where((t) => nq.isEmpty || normalizeArabicSearch(t.name).contains(nq)).toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * .7,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TextField(
                      autofocus: true,
                      decoration: const InputDecoration(hintText: 'ابحث باسم القالب', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                      onChanged: (v) => set(() => q = v),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(shown[i].name),
                        subtitle: Text(shown[i].category.arabicLabel),
                        onTap: () => Navigator.pop(ctx, shown[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  if (picked == null) return;
  try {
    final src = picked.draftSnapshot ?? await templates.fetchDraftFor(picked.id);
    design.applyStyleFrom(src);
    messenger.showSnackBar(SnackBar(content: Text('نسخت شكل «${picked.name}»')));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('تعذّر جلب القالب، حاول مرة ثانية')));
  }
}

/// محتوى بطاقة الألوان: ألوان جاهزة، وأربع ألوان كل واحد بشغلته، ومعاينة.
class ColorsCardBody extends StatelessWidget {
  final DesignProvider design;
  final InvitationDraft draft;
  const ColorsCardBody({super.key, required this.design, required this.draft});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('ألوان جاهزة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: kColorPalettes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final p = kColorPalettes[i];
              final selected = draft.primaryColorValue == p.primary && draft.backgroundColorValue == p.background;
              return _PaletteSwatch(
                palette: p,
                selected: selected,
                onTap: () => design.applyPalette(primary: p.primary, secondary: p.secondary, background: p.background, text: p.text),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _ColorRoleRow(
          color: Color(draft.primaryColorValue),
          label: 'الأساسي',
          role: 'الأسماء والعناوين والأزرار',
          onTap: () => _pickColor(context, 'اللون الأساسي', Color(draft.primaryColorValue), design.setPrimaryColor),
        ),
        _ColorRoleRow(
          color: Color(draft.accentDetailColorValue),
          label: 'اللمسات',
          role: 'الأيقونات والأوقات ونقاط البرنامج والعداد',
          onTap: () => _pickColor(context, 'لون اللمسات', Color(draft.accentDetailColorValue), design.setSecondaryColor),
        ),
        _ColorRoleRow(
          color: Color(draft.backgroundColorValue),
          label: 'الخلفية',
          role: 'خلفية الدعوة لو ما فيه صورة خلفية',
          onTap: () => _pickColor(context, 'لون الخلفية', Color(draft.backgroundColorValue), design.setBackgroundColor),
        ),
        _ColorRoleRow(
          color: Color(draft.textColorValue),
          label: 'النص',
          role: 'الكلام العادي، والتسميات الصغيرة بنفس اللون أخف',
          onTap: () => _pickColor(context, 'لون النص', Color(draft.textColorValue), design.setTextColor),
        ),
        const SizedBox(height: 12),
        _ColorPreview(draft: draft),
      ],
    );
  }
}
