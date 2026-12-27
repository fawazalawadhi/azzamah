import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:uuid/uuid.dart';
import '../models/event_category.dart';
import '../models/invitation_draft.dart';
import '../models/plan_limits.dart';
import '../models/template_model.dart';
import '../models/template_name.dart';
import '../services/html_export/invitation_html_generator.dart';
import '../services/server_error.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import '../services/template_transfer.dart';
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

const _listColumns =
    'id, name, category, thumbnail_image_path, is_system_template, owner_user_id, created_at, required_plan';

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

  // ---------------- المفضلة (security-fix/phase33_template_favorites.sql)
  final Set<String> _favorites = {};
  Map<String, int> _likeCounts = {};
  String? _favoritesKey;

  /// مفضلة المستخدم المسجّل انقرأت (الجدول موجود)، فنقدر نعرض القلوب.
  bool favoritesReady = false;

  bool isFavorite(String templateId) => _favorites.contains(templateId);

  /// عدد الإعجابات: ينعبّى للأدمن بس.
  int likeCount(String templateId) => _likeCounts[templateId] ?? 0;

  /// يقرأ مفضلة المستخدم الحالي (والأعداد للأدمن). ما يكرر القراءة إلا لو تغيّر
  /// الحساب أو انعاد تحميل القوالب.
  Future<void> syncFavorites({String? userId, bool isAdmin = false}) async {
    final key = '$userId/$isAdmin';
    if (key == _favoritesKey) return;
    _favoritesKey = key;
    _favorites.clear();
    _likeCounts = {};
    favoritesReady = false;
    if (userId != null) {
      try {
        final rows = await supabase.from('template_favorites').select('template_id').eq('user_id', userId);
        if (key != _favoritesKey) return; // تغيّر الحساب أثناء القراءة
        _favorites.addAll((rows as List).map((r) => (r as Map)['template_id'] as String));
        favoritesReady = true;
        if (isAdmin) {
          final counts = await supabase.rpc('admin_template_like_counts');
          if (key != _favoritesKey) return;
          _likeCounts = {for (final r in (counts as List).cast<Map>()) r['template_id'] as String: (r['likes'] as num).toInt()};
        }
      } catch (_) {
        // الجدول مو موجود للحين أو ما فيه اتصال: القلوب تبقى مخفية.
      }
    }
    notifyListeners();
  }

  /// يضيف القالب للمفضلة أو يشيله. يرجّع false لو ما انحفظ.
  Future<bool> toggleFavorite(String templateId, String userId) async {
    final adding = !_favorites.contains(templateId);
    void apply(bool add) {
      add ? _favorites.add(templateId) : _favorites.remove(templateId);
      if (_likeCounts.isNotEmpty || add) {
        final n = (_likeCounts[templateId] ?? 0) + (add ? 1 : -1);
        _likeCounts[templateId] = n < 0 ? 0 : n;
      }
      notifyListeners();
    }

    apply(adding);
    try {
      final table = supabase.from('template_favorites');
      if (adding) {
        await table.upsert({'user_id': userId, 'template_id': templateId}, onConflict: 'user_id,template_id', ignoreDuplicates: true);
      } else {
        await table.delete().eq('user_id', userId).eq('template_id', templateId);
      }
      return true;
    } catch (_) {
      apply(!adding);
      return false;
    }
  }

  @visibleForTesting
  void setFavoritesForTest(Set<String> ids, {Map<String, int> counts = const {}, String key = 'null/false'}) {
    _favorites
      ..clear()
      ..addAll(ids);
    _likeCounts = Map.of(counts);
    _favoritesKey = key;
    favoritesReady = true;
    notifyListeners();
  }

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
    _favoritesKey = null; // تنقرأ المفضلة والأعداد من جديد مع القوالب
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
          .select(_listColumns)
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
    // قبل أي رفع: الاسم المكرر ما ينحفظ.
    await ensureNameFree(templateName, userId: userId);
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
    // انلغت صورة الغلاف: ما تبقى مصغّرتها على بطاقة القالب.
    if (coverUrl.isEmpty && oldCover.isNotEmpty) thumbnailPath = '';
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

  // ================================================================
  // تصدير/استيراد القالب كملف ZIP (للأدمن). الصلاحية تتحقق بالسيرفر
  // (phase28_template_transfer.sql)، والواجهة تخفي الأزرار عن غير الأدمن.
  // ================================================================

  /// يبني ملف ZIP لقالب (عام أو خاص): template.json + مجلد media.
  Future<Uint8List> exportTemplateZip(TemplateModel template) async {
    final Map<String, dynamic> row;
    try {
      row = Map<String, dynamic>.from(
        await supabase.rpc('admin_template_export', params: {'p_id': template.id}) as Map,
      );
    } catch (e) {
      throw TemplateTransferError('', _rpcMessage(e));
    }
    final draft = InvitationDraft.fromJson(Map<String, dynamic>.from(row['draft_json'] as Map));
    return buildTemplateZip(
      info: TemplateExportInfo(
        name: row['name'] as String? ?? template.name,
        category: EventCategoryLabel.fromKey(row['category'] as String? ?? template.category.name),
        requiredPlan: row['required_plan'] as String? ?? template.requiredPlan,
      ),
      draft: draft,
      fetch: _downloadMedia,
    );
  }

  /// نفس ملف القالب، لكن من مسودة دعوة (للأدمن: تنزيل دعوة شريك).
  Future<Uint8List> exportDraftZip({
    required String name,
    required String requiredPlan,
    required InvitationDraft draft,
  }) =>
      buildTemplateZip(
        info: TemplateExportInfo(name: name, category: draft.category, requiredPlan: requiredPlan),
        draft: draft,
        fetch: _downloadMedia,
      );

  static Future<Uint8List> _downloadMedia(String url) async {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception('كود ${response.statusCode}');
    }
    return response.bodyBytes;
  }

  // ================================================================
  // أسماء القوالب ما تتكرر: الاسم محجوز لو فيه قالب عام، أو قالب خاص
  // لنفس المستخدم، بنفس الاسم. السيرفر يفرضها كمان (phase29).
  // ================================================================

  /// القوالب وأسماؤها الحين من السيرفر (ممكن تغيّرت من جهاز ثاني)، ولو
  /// تعذّر الاتصال نكتفي بالمحمّلة.
  Future<List<TemplateModel>> _latestTemplates() async {
    try {
      final rows = await supabase.from('templates').select(_listColumns);
      return (rows as List).map((r) => _templateFromRow(r as Map<String, dynamic>)).toList();
    } catch (_) {
      return List.of(_templates);
    }
  }

  /// القالب اللي حاجز [name]، أو null لو الاسم فاضي للاستخدام. لو فيه قالب
  /// خاص للمستخدم وقالب عام بنفس الاسم يرجّع الخاص. [exceptId]: القالب اللي
  /// نعيد تسميته.
  static TemplateModel? _holderOf(
    List<TemplateModel> list,
    String name, {
    String? userId,
    String? exceptId,
  }) {
    final wanted = templateNameKey(name);
    TemplateModel? public;
    for (final t in list) {
      if (t.id == exceptId || templateNameKey(t.name) != wanted) continue;
      if (t.isSystemTemplate) {
        public ??= t;
      } else if (userId != null && t.ownerUserId == userId) {
        return t;
      }
    }
    return public;
  }

  Future<TemplateModel?> findNameClash(String name, {String? userId, String? exceptId}) async =>
      _holderOf(await _latestTemplates(), name, userId: userId, exceptId: exceptId);

  /// يرمي [TemplateNameTaken] لو الاسم محجوز.
  Future<void> ensureNameFree(String name, {String? userId, String? exceptId}) async {
    if (await findNameClash(name, userId: userId, exceptId: exceptId) != null) {
      throw const TemplateNameTaken();
    }
  }

  /// اسم غير محجوز: «الاسم (2)»، «الاسم (3)»... (ما يزيد عن 80 حرف).
  Future<String> freeTemplateName(String userId, String name) async {
    final list = await _latestTemplates();
    var candidate = name.trim();
    for (var n = 2; _holderOf(list, candidate, userId: userId) != null; n++) {
      final suffix = ' ($n)';
      final base = name.trim();
      final room = 80 - suffix.length;
      candidate = '${base.length > room ? base.substring(0, room).trim() : base}$suffix';
    }
    return candidate;
  }

  /// يحفظ قالب مستورد (بعد التحقق منه بـ parseTemplateZip): يرفع الوسائط،
  /// يركّب المسودة، ويحفظ القالب خاص دائماً عبر دالة السيرفر. لو فشل أي
  /// شي ما ينحفظ قالب، ويحاول يمسح الملفات اللي انرفعت.
  /// [replace]: قالب خاص ينكتب فوقه، أو null لقالب جديد باسم [name].
  Future<TemplateModel> importTemplatePackage(
    TemplatePackage package, {
    required String userId,
    required String name,
    TemplateModel? replace,
    void Function(int done, int total)? onProgress,
  }) async {
    // الاستبدال يبقي اسم القالب القديم، فالفحص للقالب الجديد بس.
    if (replace == null) await ensureNameFree(name, userId: userId);
    final uploaded = <String, String>{};
    final files = package.media.values.toList();
    try {
      for (var i = 0; i < files.length; i++) {
        onProgress?.call(i, files.length);
        final f = files[i];
        try {
          uploaded[f.path] = await StorageService.uploadBytes(f.bytes, f.path.split('/').last, bucket: f.bucket);
        } catch (e) {
          throw TemplateTransferError(f.path, 'تعذّر رفع الملف (${e.toString().replaceFirst('Exception: ', '')}).');
        }
      }
      onProgress?.call(files.length, files.length);
      final draft = package.buildDraft(uploaded);

      var thumbnail = draft.coverImagePath ?? '';
      if (thumbnail.isNotEmpty) {
        try {
          thumbnail = await StorageService.generateAndUploadThumbnail(thumbnail);
        } catch (_) {}
      }

      final draftJson = draft.toJson();
      final Object? id;
      try {
        id = await supabase.rpc('admin_import_template', params: {
          'p_name': name,
          'p_category': package.category.name,
          'p_required_plan': package.requiredPlan,
          'p_draft': draftJson,
          'p_thumbnail': thumbnail,
          'p_replace_id': replace?.id,
        });
      } catch (e) {
        throw TemplateTransferError('', _rpcMessage(e));
      }

      final model = TemplateModel(
        id: id as String,
        name: replace?.name ?? name,
        category: package.category,
        thumbnailImagePath: thumbnail.isEmpty ? (replace?.thumbnailImagePath ?? '') : thumbnail,
        draftSnapshot: InvitationDraft.fromJson(draftJson),
        isSystemTemplate: false,
        ownerUserId: userId,
        createdAt: replace?.createdAt ?? DateTime.now(),
        requiredPlan: package.requiredPlan,
      );
      final index = _templates.indexWhere((t) => t.id == model.id);
      if (index == -1) {
        _templates.insert(0, model);
      } else {
        _templates[index] = model;
      }
      notifyListeners();
      return model;
    } catch (_) {
      // ما انحفظ القالب: نمسح الملفات اللي انرفعت عشان ما تبقى يتيمة. (عند
      // الاستبدال ما نمسح ملفات القالب القديم أبداً: ممكن دعوات تستخدمها.)
      for (final entry in uploaded.entries) {
        final bucket = package.media[entry.key]?.bucket ?? 'covers';
        try {
          await StorageService.deletePublicUrl(entry.value, bucket: bucket);
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// رسالة مفهومة من خطأ دالة السيرفر.
  static String _rpcMessage(Object e) {
    final text = e is PostgrestException ? '${e.code ?? ''} ${e.message}' : e.toString();
    if (text.contains('PGRST202') || text.contains('Could not find the function')) {
      return 'ميزة التصدير والاستيراد تحتاج تشغيل ملف phase28_template_transfer.sql في Supabase أول.';
    }
    if (text.contains('42501') && text.contains('أدمن')) return 'هذي الميزة للأدمن فقط.';
    if (e is PostgrestException) return e.message;
    return ServerError.reason(e);
  }

  /// [userId]: المستخدم الحالي، عشان الاسم ما يطابق قالب من قوالبه الخاصة.
  Future<void> renameTemplate(String id, String newName, {String? userId}) async {
    var index = _templates.indexWhere((t) => t.id == id);
    if (index == -1) return;
    // تعديل كتابة نفس الاسم (همزة، مسافة...) مسموح حتى لو فيه مكرر قديم.
    if (templateNameKey(newName) != templateNameKey(_templates[index].name)) {
      await ensureNameFree(newName, userId: _templates[index].ownerUserId ?? userId, exceptId: id);
      index = _templates.indexWhere((t) => t.id == id);
      if (index == -1) return;
    }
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
