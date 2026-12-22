import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/event_category.dart';
import '../models/invitation_draft.dart';
import '../models/plan_limits.dart';
import '../models/template_model.dart';
import '../services/html_export/invitation_html_generator.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// اسم الـ bucket المستخدم لتخزين صفحات HTML الثابتة (نفس الباكت المستخدم
/// فعلياً لصفحات الدعوات المنشورة - invitations-html).
const _htmlBucket = 'invitations-html';

/// الـ slug الثابت لصفحة معاينة قالب معيّن - بنفس تنسيق slug الدعوات
/// العادية، عشان يعمل تلقائياً عبر نفس Cloudflare Worker (invite.azzamah.com)
/// بدون أي إعداد إضافي.
String _previewSlugFor(String templateId) => 'preview-$templateId';

/// الرابط العام الثابت لمعاينة قالب - نفس الرابط يُستخدم بشاشة معرض
/// القوالب بفلاتر وبالموقع التسويقي (index.html) على حدٍ سواء.
String previewUrlForTemplate(String templateId) =>
    StorageService.guestUrlForSlug(_previewSlugFor(templateId));

const _uuid = Uuid();

/// يدير قائمة القوالب: القوالب العامة (يضيفها الأدمن من نفس شاشة التصميم
/// عبر تفعيل خيار "قالب عام") وقوالب المستخدمين الخاصة.
///
/// مرتبط بجدول public.templates في Supabase: يقرأ منه عبر loadTemplates()،
/// ويكتب إليه عند الحفظ/إعادة التسمية/الحذف. تبقى نسخة بالذاكرة (_templates)
/// كحالة محلية تُبث فوراً للواجهة.
class TemplateProvider extends ChangeNotifier {
  final List<TemplateModel> _templates = [];

  bool isLoading = true;
  String? lastErrorMessage; // لو فشل الاتصال بـ Supabase، نحتفظ برسالة الخطأ للعرض/التشخيص

  List<TemplateModel> get all => List.unmodifiable(_templates);

  /// للاختبارات فقط: يعبّي القوالب بدون اتصال.
  @visibleForTesting
  void setTemplatesForTest(List<TemplateModel> list) {
    _templates
      ..clear()
      ..addAll(list);
    isLoading = false;
    notifyListeners();
  }

  List<TemplateModel> systemTemplates() =>
      _templates.where((t) => t.isSystemTemplate).toList();

  List<TemplateModel> userTemplates(String userId) =>
      _templates.where((t) => !t.isSystemTemplate && t.ownerUserId == userId).toList();

  List<TemplateModel> byCategory(EventCategory category, {bool systemOnly = true}) {
    return _templates
        .where((t) => t.category == category && (!systemOnly || t.isSystemTemplate))
        .toList();
  }

  /// يجلب القوالب من جدول public.templates: القوالب العامة دائماً، بالإضافة
  /// لقوالب المستخدم الخاصة إذا كان مسجّل دخول ([userId] غير فارغ).
  /// عند فشل الاتصال (مثلاً بيانات Supabase غير مهيأة بعد) يرجع للبذور المحلية.
  Future<void> loadTemplates({String? userId}) async {
    isLoading = true;
    lastErrorMessage = null;
    notifyListeners();
    try {
      // ترتيب بالأحدث أولاً - نفس الترتيب المستخدم بالضبط بالصفحة الرئيسية
      // (fetchSystemTemplates بـ marketing-site/index.html) عشان القوالب
      // العامة تظهر بنفس التسلسل بمكانين، بدل ترتيب DB الافتراضي العشوائي
      // اللي كان يخليها تبدو مختلفة عن الموقع التسويقي.
      // **تصحيح فجوة أداء:** كانت select() بلا تحديد تجيب draft_json كامل
      // (كل عناصر التصميم) لكل قالب بمجرد فتح المعرض - وزن غير ضروري
      // إطلاقاً لعرض بطاقة صغيرة (اسم + صورة + تصنيف)، وهو أحد أسباب بطء
      // فتح صفحة الفلاتر على شبكات ضعيفة. draft_json الآن يُجلب فقط عند
      // فتح قالب فعلياً عبر fetchDraftFor().
      final rows = await supabase
          .from('templates')
          .select('id, name, category, thumbnail_image_path, is_system_template, owner_user_id, created_at, required_plan')
          .order('created_at', ascending: false);
      _templates
        ..clear()
        ..addAll((rows as List).map((r) => _templateFromRow(r as Map<String, dynamic>)));
      if (_templates.isEmpty) seedIfEmpty();
    } catch (e) {
      // لا يوجد اتصال بقاعدة البيانات بعد (أو الإعدادات غير مكتملة) - نستخدم بذور محلية مؤقتة
      lastErrorMessage = e.toString();
      seedIfEmpty();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// يجلب `draft_json` الكامل لقالب واحد فقط - يُستدعى فقط لحظة الحاجة
  /// الفعلية (فتح القالب بالمحرر، حجز قالب مقفول، تعديل الأدمن، إعادة
  /// توليد المعاينة)، بدل ما يُجلب لكل القوالب دفعة وحدة وقت فتح المعرض.
  /// لو القالب أصلاً معبّى محلياً (مثلاً بعد أول فتح بنفس الجلسة) يرجعه
  /// من الذاكرة مباشرة بدون أي طلب شبكة إضافي.
  Future<InvitationDraft> fetchDraftFor(String templateId) async {
    final index = _templates.indexWhere((t) => t.id == templateId);
    final cached = index == -1 ? null : _templates[index].draftSnapshot;
    if (cached != null) return cached;

    final row = await supabase
        .from('templates')
        .select('draft_json')
        .eq('id', templateId)
        .single();
    final draft = InvitationDraft.fromJson(row['draft_json'] as Map<String, dynamic>);

    if (index != -1) {
      _templates[index] = _templates[index].copyWith(draftSnapshot: draft);
      notifyListeners();
    }
    return draft;
  }

  /// حفظ التصميم الحالي كقالب. [category] هو التصنيف اللي يُدرج فيه القالب
  /// بمعرض القوالب - يُختار صراحة وقت الحفظ (قد يختلف عن تصنيف المسودة
  /// الحالي، مثلاً تصميم عام يبيه المستخدم يصنّفه "خطوبة" تحديداً).
  Future<TemplateModel> saveDraftAsTemplate({
    required InvitationDraft draft,
    required String templateName,
    required String userId,
    required bool isPublicTemplate,
    required EventCategory category,
    String requiredPlan = 'free',
  }) async {
    final snapshot = draft.copy()..category = category;
    final coverUrl = draft.coverImagePath ?? '';

    // نولّد نسخة مصغّرة فعلية (~480px JPEG) من الغلاف لبطاقة المعرض، بدل
    // ما نحمّل نفس الصورة الأصلية كاملة الحجم لكل بطاقة بالمعرض (وهي
    // بالأصل مرفوعة بجودة عرض/تحرير كاملة). فشل توليد المصغّرة لا يوقف
    // حفظ القالب - نرجع للصورة الأصلية كخيار احتياطي فقط في هذي الحالة.
    var thumbnailPath = coverUrl;
    if (coverUrl.isNotEmpty) {
      try {
        thumbnailPath = await StorageService.generateAndUploadThumbnail(coverUrl);
      } catch (_) {
        thumbnailPath = coverUrl;
      }
    }

    final template = TemplateModel(
      id: _uuid.v4(),
      name: templateName,
      category: category,
      thumbnailImagePath: thumbnailPath,
      draftSnapshot: snapshot,
      isSystemTemplate: isPublicTemplate,
      ownerUserId: isPublicTemplate ? null : userId,
      createdAt: DateTime.now(),
      requiredPlan: isPublicTemplate ? requiredPlan : 'free',
    );
    // لا نضيف القالب محلياً إلا بعد نجاح الحفظ فعلياً بقاعدة البيانات، وإلا
    // يرى المستخدم "تم الحفظ" رغم أن القالب لم يُحفظ (مثلاً بسبب تجاوز حد
    // 3 قوالب أو مشكلة اتصال). الخطأ يُرمى للمتصل ليعرضه بشكل صريح.
    await supabase.from('templates').insert(_templateToRow(template));
    _templates.add(template);
    notifyListeners();

    // القوالب العامة فقط تحتاج صفحة معاينة HTML حقيقية (تُعرض بالموقع
    // التسويقي وبزر "معاينة" بالمعرض) - القوالب الخاصة تُفتح فقط داخل
    // محرر التصميم ولا تحتاج رابطاً عاماً. فشل توليد/رفع الصفحة لا يوقف
    // حفظ القالب نفسه - القالب محفوظ فعلياً بقاعدة البيانات بغض النظر.
    if (isPublicTemplate) {
      try {
        // PlanLimits.professional() هنا (لا باقة مستخدم فعلية) لأن هذي صفحة
        // معاينة تسويقية عامة للقالب نفسه، مو دعوة منشورة لمستخدم بباقة
        // معيّنة - الهدف عرض إمكانيات القالب كاملة بدون أي قيود (العلامة
        // المائية تظهر بكل الأحوال، لأنها إجبارية على كل الباقات).
        final html = await generateInvitationHtml(snapshot, limits: PlanLimits.professional());
        final bytes = Uint8List.fromList(utf8.encode(html));
        await StorageService.uploadHtmlBySlug(bytes, _previewSlugFor(template.id));
      } catch (_) {
        // يبقى القالب مفعّلاً بالمعرض حتى لو تعذّر توليد صفحة المعاينة -
        // زر "معاينة" فقط هو اللي بيفشل وقتها، مو القالب نفسه.
      }
    }

    return template;
  }

  /// يحدّث قالب موجود بنفس معرّفه (بدل ما ينشئ قالب جديد): يكتب التصميم
  /// الحالي فوق draft_json، ويجدد الصورة المصغّرة لو تغيّر الغلاف، وللقالب
  /// العام يجدد صفحة المعاينة وباقته لو تغيّرت. الاسم والتصنيف يبقون مثل
  /// ما هم. يرمي خطأ لو ما انحفظ (مثلاً القالب مو لك أو انحذف).
  Future<TemplateModel> updateTemplateDraft({
    required TemplateModel template,
    required InvitationDraft draft,
    String? requiredPlan,
  }) async {
    final snapshot = draft.copy()
      ..category = template.category
      ..baseTemplateId = template.draftSnapshot?.baseTemplateId
      ..isPublished = false
      ..slug = null;

    final coverUrl = snapshot.coverImagePath ?? '';
    final oldCover = template.draftSnapshot?.coverImagePath ?? '';
    var thumbnailPath = template.thumbnailImagePath;
    if (coverUrl.isNotEmpty && (coverUrl != oldCover || thumbnailPath.isEmpty)) {
      try {
        thumbnailPath = await StorageService.generateAndUploadThumbnail(coverUrl);
      } catch (_) {
        thumbnailPath = coverUrl;
      }
    }

    final planChanged = template.isSystemTemplate &&
        requiredPlan != null &&
        requiredPlan != template.requiredPlan;

    final rows = await supabase
        .from('templates')
        .update({
          'draft_json': snapshot.toJson(),
          if (thumbnailPath != template.thumbnailImagePath) 'thumbnail_image_path': thumbnailPath,
          if (planChanged) 'required_plan': requiredPlan,
        })
        .eq('id', template.id)
        .select('id');
    // سياسة الأمان ترجع صفر صفوف بصمت لو القالب مو لك أو انحذف: نبلّغ
    // بدل ما نقول "تم التحديث" والقالب ما تغيّر.
    if ((rows as List).isEmpty) {
      throw Exception('ما قدرنا نحدّث القالب: يمكن انحذف أو ما عندك صلاحية عليه.');
    }

    final updated = template.copyWith(
      draftSnapshot: snapshot,
      thumbnailImagePath: thumbnailPath,
      requiredPlan: planChanged ? requiredPlan : null,
    );
    final index = _templates.indexWhere((t) => t.id == template.id);
    if (index != -1) {
      _templates[index] = updated;
    } else {
      _templates.add(updated);
    }
    notifyListeners();

    // القالب العام: صفحة المعاينة لازم تبين التعديل الجديد. فشلها ما يلغي
    // التحديث نفسه (القالب انحفظ).
    if (template.isSystemTemplate) {
      try {
        final html = await generateInvitationHtml(snapshot, limits: PlanLimits.professional());
        final bytes = Uint8List.fromList(utf8.encode(html));
        await StorageService.uploadHtmlBySlug(bytes, _previewSlugFor(template.id));
      } catch (_) {}
    }
    return updated;
  }

  Future<void> renameTemplate(String id, String newName) async {
    final index = _templates.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final previous = _templates[index];
    _templates[index] = previous.copyWith(name: newName);
    notifyListeners();
    try {
      await supabase.from('templates').update({'name': newName}).eq('id', id);
    } catch (e) {
      _templates[index] = previous; // تراجع عن التحديث المحلي إن فشل الحفظ فعلياً
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteTemplate(String id) async {
    final index = _templates.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final removed = _templates[index];
    _templates.removeAt(index);
    notifyListeners();
    try {
      await supabase.from('templates').delete().eq('id', id);
    } catch (e) {
      _templates.insert(index, removed); // تراجع عن الحذف المحلي إن فشل الحذف فعلياً
      notifyListeners();
      rethrow;
    }

    // تنظيف صفحة المعاينة HTML المرتبطة (لو كانت قالباً عاماً وله صفحة
    // مولّدة). فشل هذا التنظيف لا يهم - القالب نفسه محذوف فعلاً بنجاح،
    // وأسوأ حالة هي ملف يتيم بالمخزن بلا أي قالب يشير له.
    if (removed.isSystemTemplate) {
      try {
        await supabase.storage.from(_htmlBucket).remove(['${_previewSlugFor(id)}.html']);
      } catch (_) {}
    }
  }

  TemplateModel _templateFromRow(Map<String, dynamic> row) => TemplateModel(
        id: row['id'] as String,
        name: row['name'] as String,
        category: EventCategoryLabel.fromKey(row['category'] as String),
        thumbnailImagePath: row['thumbnail_image_path'] as String? ?? '',
        // غير موجود بنتيجة loadTemplates() المُقلَّصة عمداً (راجع أعلاه) -
        // يبقى null لين يُطلَب صراحة عبر fetchDraftFor().
        draftSnapshot: row['draft_json'] == null
            ? null
            : InvitationDraft.fromJson(row['draft_json'] as Map<String, dynamic>),
        isSystemTemplate: row['is_system_template'] as bool? ?? false,
        ownerUserId: row['owner_user_id'] as String?,
        createdAt: DateTime.parse(row['created_at'] as String),
        requiredPlan: row['required_plan'] as String? ?? 'free',
      );

  Map<String, dynamic> _templateToRow(TemplateModel t) => {
        'id': t.id,
        'name': t.name,
        'category': t.category.name,
        'is_system_template': t.isSystemTemplate,
        'owner_user_id': t.ownerUserId,
        'thumbnail_image_path': t.thumbnailImagePath,
        // draftSnapshot دايماً معبّى هنا فعلياً - _templateToRow يُستدعى فقط
        // من saveDraftAsTemplate() مباشرة بعد إنشاء TemplateModel جديد.
        'draft_json': t.draftSnapshot!.toJson(),
        'required_plan': t.requiredPlan,
      };

  /// يغيّر الباقة المطلوبة لقالب عام موجود (مثلاً ترقيته من مجاني لقياسي).
  Future<void> setRequiredPlan(String id, String requiredPlan) async {
    final index = _templates.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final previous = _templates[index];
    _templates[index] = previous.copyWith(requiredPlan: requiredPlan);
    notifyListeners();
    try {
      await supabase.from('templates').update({'required_plan': requiredPlan}).eq('id', id);
    } catch (e) {
      _templates[index] = previous;
      notifyListeners();
      rethrow;
    }
  }

  /// يغيّر نوع المناسبة للقالب (زفاف، خطوبة...) من لوحة الأدمن.
  Future<void> setCategory(String id, EventCategory category) async {
    final index = _templates.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final previous = _templates[index];
    _templates[index] = previous.copyWith(category: category);
    notifyListeners();
    try {
      await supabase.from('templates').update({'category': category.name}).eq('id', id);
    } catch (e) {
      _templates[index] = previous;
      notifyListeners();
      rethrow;
    }
  }

  /// يُعيد توليد صفحة المعاينة HTML لكل القوالب العامة (يشمل القوالب التي
  /// حُفظت قبل إضافة نظام المعاينة الدائمة ولا تملك صفحة أصلاً). يُستخدم
  /// من لوحة الأدمن كعملية دفعة واحدة، ويرجع عدد الناجح والفاشل.
  Future<({int success, int failed})> regenerateAllPreviews({
    void Function(String templateName)? onProgress,
  }) async {
    int success = 0, failed = 0;
    for (final t in systemTemplates()) {
      onProgress?.call(t.name);
      try {
        // draftSnapshot ما يكون معبّى بالضرورة (القائمة مُقلَّصة عمداً) -
        // نجلبه صراحة هنا لكل قالب بالدفعة.
        final draft = await fetchDraftFor(t.id);
        // نفس سبب PlanLimits.professional() أعلاه بـ saveDraftAsTemplate -
        // صفحات معاينة عامة، مو مرتبطة بباقة مستخدم فعلية.
        final html = await generateInvitationHtml(draft, limits: PlanLimits.professional());
        final bytes = Uint8List.fromList(utf8.encode(html));
        await StorageService.uploadHtmlBySlug(bytes, _previewSlugFor(t.id));
        success++;
      } catch (_) {
        failed++;
      }
    }
    return (success: success, failed: failed);
  }

  /// يعالج القوالب العامة المحفوظة **قبل** إضافة توليد المصغّرات (تحمل
  /// حالياً رابط الغلاف الأصلي كامل الحجم بـ thumbnailImagePath) ويستبدله
  /// بمصغّرة فعلية مضغوطة، بنفس نمط regenerateAllPreviews تماماً. يُستخدم
  /// من لوحة الأدمن كعملية دفعة واحدة، ويرجع عدد الناجح والفاشل.
  Future<({int success, int failed})> backfillThumbnails({
    void Function(String templateName)? onProgress,
  }) async {
    int success = 0, failed = 0;
    for (final t in systemTemplates()) {
      onProgress?.call(t.name);
      try {
        final draft = await fetchDraftFor(t.id);
        final coverUrl = draft.coverImagePath ?? '';
        if (coverUrl.isEmpty) {
          failed++;
          continue;
        }
        final thumbUrl = await StorageService.generateAndUploadThumbnail(coverUrl);
        await supabase.from('templates').update({'thumbnail_image_path': thumbUrl}).eq('id', t.id);
        final index = _templates.indexWhere((x) => x.id == t.id);
        if (index != -1) {
          _templates[index] = _templates[index].copyWith(thumbnailImagePath: thumbUrl);
        }
        success++;
      } catch (_) {
        failed++;
      }
    }
    notifyListeners();
    return (success: success, failed: failed);
  }

  void seedIfEmpty() {
    if (_templates.isNotEmpty) return;

    TemplateModel makeSeed({
      required String name,
      required EventCategory category,
      required String cover,
      required int primary,
      required int secondary,
    }) {
      final draft = InvitationDraft(
        titleText: 'فلان و فلانة',
        category: category,
        coverImagePath: cover,
        welcomeNoteText: 'بسم الله نبدأ، وعلى بركة الله نجتمع لنشاركم أجمل لحظاتنا.',
        hostFamilyLine1: 'عائلة فلان الفلاني',
        hostFamilyLine2: 'عائلة فلان الفلانية',
        primaryColorValue: primary,
        secondaryColorValue: secondary,
        backgroundColorValue: AppColors.beige.value,
      );
      return TemplateModel(
        id: _uuid.v4(),
        name: name,
        category: category,
        thumbnailImagePath: cover,
        draftSnapshot: draft,
        isSystemTemplate: true,
        createdAt: DateTime.now(),
      );
    }

    _templates.addAll([
      makeSeed(
        name: 'قالب زفاف كلاسيكي',
        category: EventCategory.wedding,
        cover: 'assets/images/placeholder_wedding.jpg',
        primary: 0xFF3F6A91,
        secondary: 0xFFD98CA0,
      ),
      makeSeed(
        name: 'قالب مولود',
        category: EventCategory.newborn,
        cover: 'assets/images/placeholder_newborn.jpg',
        primary: 0xFF6E9FC7,
        secondary: 0xFFE8B4C0,
      ),
      makeSeed(
        name: 'قالب خطوبة',
        category: EventCategory.engagement,
        cover: 'assets/images/placeholder_engagement.jpg',
        primary: 0xFFD98CA0,
        secondary: 0xFF6E9FC7,
      ),
    ]);
    notifyListeners();
  }
}
