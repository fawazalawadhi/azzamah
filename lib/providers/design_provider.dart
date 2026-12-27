import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../models/event_category.dart';
import '../models/gallery_layout.dart';
import '../models/invitation_draft.dart';
import '../models/letter_art.dart';
import '../models/particle_shapes.dart';
import '../models/invitation_section.dart';
import '../models/overlay_element.dart';
import '../models/order_plan.dart';
import '../models/plan_limits.dart';
import '../models/section_styles.dart';
import '../services/invitation_overrides.dart';
import '../services/order_service.dart';
import '../models/program_item.dart';
import '../models/template_model.dart';
import '../models/theme_preset.dart';
import '../services/html_export/invitation_html_generator.dart';
import '../services/pending_upload_cache.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// هذا الـ Provider هو قلب شاشة "تصميم الدعوة".
/// أي تعديل يسويه المستخدم يمر من هنا، وبفضل ChangeNotifier، تنعكس
/// المعاينة اليسرى فوراً بدون أي إعادة بناء يدوية.
class DesignProvider extends ChangeNotifier {
  InvitationDraft _draft = InvitationDraft(
    primaryColorValue: AppColors.blueDeep.value,
    secondaryColorValue: AppColors.pinkDeep.value,
    backgroundColorValue: AppColors.beige.value,
  );

  InvitationDraft get draft => _draft;

  String? editingInvitationId;
  bool get isEditing => editingInvitationId != null;

  /// القالب اللي فاتحه الحين للتعديل (من "فتح للتعديل" بشاشة القوالب، أو
  /// زر التعديل على قوالبي الخاصة). وقتها زر النشر يصير "تحديث القالب"
  /// والحفظ يكتب فوق نفس القالب بدل ما ينشئ قالب أو دعوة جديدة.
  /// null = تصميم دعوة عادي.
  TemplateModel? editingTemplate;
  bool get isEditingTemplate => editingTemplate != null;

  // ============================================================
  // نظام الباقات (باقة لكل دعوة) - انظر خطة تنفيذ نظام الباقات
  // ============================================================

  /// باقة الدعوة الحالية - تُقرأ من invitations.plan_tier عند تحميل دعوة
  /// موجودة للتعديل/العرض، وتبقى 'free' لأي دعوة جديدة لسه ما نُشرت (نفس
  /// القيمة الافتراضية بقاعدة البيانات).
  String planTier = 'free';

  /// باقة الشريك المتفق عليها (null للحساب العادي). تُمرَّر من AuthProvider
  /// (راجع main.dart). الدعوة الجديدة للشريك تبدأ بهذي الباقة بدل المجانية،
  /// والسيرفر نفسه يثبّتها وقت الإدراج (trigger بملف phase9_partners.sql).
  String? partnerPlanTier;

  /// الباقة المدفوعة اللي بتنطلب للدعوة الجديدة وقت النشر (ما فيه نشر
  /// مجاني). تبدأ من باقة القالب (أقلها الأساسية)، وحدود التصميم تمشي
  /// عليها عشان العميل يصمم باللي بيدفع عليه.
  String requestedPlanTier = 'standard';

  /// العميل أضاف بوابة الحارس والتذاكر. على الزفاف تنحفظ الباقة نفسها
  /// 'professional'، وعلى البسيطة تنحفظ هنا (invitations.requested_gate،
  /// ملف phase25) والأدمن يعطيها تذاكر وقت التفعيل.
  bool requestedGate = false;

  /// الطلب اللي العميل يصمم عليه: الباقة + البوابة.
  OrderChoice get order {
    if (awaitingPayment || editingInvitationId == null) {
      return OrderChoice.fromTier(requestedPlanTier, requestedGate: requestedGate);
    }
    final q = _invitationOverrides?['max_qr_tickets_override'];
    return OrderChoice.fromTier(planTier, qrOverride: q is num ? q.toInt() : null);
  }

  /// العميل يقدر يغيّر باقته بحرية (بدون دفع) لحد ما يتأكد الدفع. بعدها
  /// التغيير يصير طلب ترقية يدفع فرقه.
  bool get canChangeOrderFreely =>
      !isAdmin && partnerPlanTier == null && (editingInvitationId == null || awaitingPayment);

  /// يغيّر باقة التصميم الحالي (قبل الدفع). التصميم نفسه ما يتغيّر: اللي
  /// فوق الباقة ينحفظ ويختفي من الصفحة بس، ويرجع لو رجع للباقة الأعلى.
  Future<void> setOrder(OrderChoice choice) async {
    if (!canChangeOrderFreely) return;
    requestedPlanTier = choice.tier;
    requestedGate = choice.gate;
    planTier = awaitingPayment ? requestedPlanTier : _newInvitationTier;
    notifyListeners();
    final id = editingInvitationId;
    if (awaitingPayment && id != null) {
      try {
        await saveRequestedOrder(id, choice);
      } catch (e) {
        debugPrint('setOrder save failed: $e');
      }
    }
    await loadPlanLimits();
    notifyListeners();
  }

  /// الدعوة محفوظة وبانتظار الدفع: التصميم ينحفظ بس ما ينرفع رابط للضيوف
  /// لحد ما الأدمن يأكد الدفع.
  bool awaitingPayment = false;

  /// الدعوة المفتوحة للتعديل طلبها مرفوض: متى ينحذف تصميمها، أو null.
  DateTime? rejectedDeleteAt;

  /// حساب الأدمن: يصمم بكل المميزات (أعلى باقة)، ودعوته تنفتح بنفس الباقة
  /// وقت النشر (راجع publish). يُمرَّر من AuthProvider عبر main.dart.
  bool isAdmin = false;

  String get _newInvitationTier => isAdmin
      ? (adminTemplatePlan ?? 'professional')
      : (partnerPlanTier ?? requestedPlanTier);

  /// للأدمن بس: باقة القالب اللي يصممه الحين (البسيطة/الزفاف/البوابة).
  /// المحرر يشتغل بحدود هذي الباقة، والقالب ينحفظ عليها. null = تصميم
  /// عادي (دعوة لعميل) بكل المميزات مثل قبل. الشريك والعميل ما يوصلون له.
  String? adminTemplatePlan;

  /// يبدأ/يغيّر وضع "تصميم قالب لباقة" (للأدمن بس، غيره يتجاهل).
  void setAdminTemplatePlan(String? tier) {
    if (!isAdmin) {
      adminTemplatePlan = null;
      return;
    }
    adminTemplatePlan = tier == null ? null : paidTierAtLeast(tier);
    if (editingInvitationId == null && viewingInvitationId == null) {
      planTier = _newInvitationTier;
      loadPlanLimits();
    }
    notifyListeners();
  }

  /// يُستدعى من main.dart مع updatePartnerPlanTier.
  void updateAdmin(bool value) {
    if (value == isAdmin) return;
    isAdmin = value;
    if (!value) adminTemplatePlan = null;
    if (editingInvitationId == null && viewingInvitationId == null) {
      planTier = _newInvitationTier;
      loadPlanLimits();
    }
  }

  /// يُستدعى من main.dart كل ما تغيّرت حالة الحساب. لو المستخدم فاتح
  /// تصميم جديد (ما نُشر بعد) نحدّث باقته وحدودها فوراً.
  void updatePartnerPlanTier(String? tier) {
    if (tier == partnerPlanTier) return;
    partnerPlanTier = tier;
    if (editingInvitationId == null && viewingInvitationId == null) {
      planTier = _newInvitationTier;
      loadPlanLimits(); // ينبّه الشاشة بعد ما توصل الحدود (مو وقت البناء)
    }
  }

  /// حدود الباقة الحالية - تبدأ بحدود المجانية (أكثر تقييداً، آمنة كخط
  /// دفاع أول) لحين ما يوصل الرد الفعلي من plan_limits.
  PlanLimits planLimits = PlanLimits.free();

  /// الرقم المرجعي القصير (6 أرقام) لإثبات الدفع - يُولَّد تلقائياً بقاعدة
  /// البيانات (trigger) لحظة إنشاء الدعوة (أول نشر)، منفصل تماماً عن
  /// guard_access_code الأمني. null قبل أول نشر لأن الدعوة لسه ما انعملت
  /// لها صف بجدول invitations. يُعرض للمستخدم بشاشة التصميم بعد النشر
  /// وبنافذة "تم النشر" عشان يرفقه بإيصال واتساب وقت طلب الترقية (راجع
  /// المرحلة 5 بخطة تنفيذ نظام الباقات).
  String? referenceCode;

  /// للأدمن والشركاء: اسم العميل لو هذا التصميم مسوّى لعميل (null = التصميم
  /// لصاحب الحساب نفسه). ينحفظ بعمود منفصل invitations.client_name (ملف
  /// security-fix/phase8_client_name.sql)، مو داخل draft_json، لأن محتوى
  /// draft_json يوصل لأي أحد عنده رابط الدعوة.
  String? clientName;

  void setClientName(String? value) {
    final v = value?.trim();
    clientName = (v == null || v.isEmpty) ? null : v;
    notifyListeners();
  }

  /// يحفظ [clientName] للدعوة الحالية. يرجّع false لو ما انحفظ (مثلاً قبل
  /// تشغيل ملف SQL اللي يضيف العمود) بدون ما يوقف النشر.
  Future<bool> saveClientName() async {
    final id = editingInvitationId;
    if (id == null) return false;
    try {
      await supabase.from('invitations').update({'client_name': clientName}).eq('id', id);
      return true;
    } catch (e) {
      debugPrint('saveClientName failed: $e');
      return false;
    }
  }

  /// يجلب حدود [planTier] الحالية من جدول public.plan_limits (بيانات عامة
  /// غير حساسة، مقروءة للجميع - انظر RLS بملف SQL المرحلة 1). يُستدعى من
  /// شاشة التصميم عند فتحها ("didChangeDependencies"/initState)، وبعد أي
  /// تحميل لدعوة (loadInvitationForEdit/loadDraftForViewing/loadFromTemplate/
  /// resetBlank) لأن الباقة قد تختلف من دعوة لأخرى.
  /// تخصيص الأدمن للدعوة المفتوحة حالياً (phase22): صف فيه
  /// max_qr_tickets_override و hide_watermark، أو null = حسب الباقة.
  Map<String, dynamic>? _invitationOverrides;

  /// يقرأ تخصيص الأدمن للدعوة المفتوحة من السيرفر (قد يتغيّر بعد فتحها).
  Future<void> _refreshInvitationOverrides() async {
    final id = editingInvitationId;
    _invitationOverrides = id == null ? null : await fetchInvitationOverrides(id);
  }

  /// حدود باقة معيّنة (لفحص القالب قبل حفظه). null لو ما انقرت.
  Future<PlanLimits?> fetchLimitsFor(String tier) async {
    try {
      final row = await supabase.from('plan_limits').select().eq('tier', tier).maybeSingle();
      return row == null ? null : PlanLimits.fromJson(row);
    } catch (_) {
      return null;
    }
  }

  // --- غطاء الفتح ---
  void setOpeningGate(bool value) {
    _draft.openingGate = value;
    notifyListeners();
  }

  void setGateShape(String shape) {
    _draft.gateShape = shape;
    notifyListeners();
  }

  void setFilterCamera(bool value) {
    _draft.filterCamera = value;
    notifyListeners();
  }

  void setGateImage(String? path) {
    _draft.gateImagePath = (path == null || path.isEmpty) ? null : path;
    notifyListeners();
  }

  /// البسيطة مع البوابة قبل الدفع: نفس حدود البسيطة ومعها تذاكرها (نفس
  /// اللي يعطيه الأدمن وقت التفعيل).
  PlanLimits _withRequestedGate(PlanLimits l) {
    final pending = awaitingPayment || (editingInvitationId == null && viewingInvitationId == null);
    if (!pending || isAdmin || partnerPlanTier != null) return l;
    final o = OrderChoice.fromTier(requestedPlanTier, requestedGate: requestedGate);
    if (!o.needsTicketOverride || l.tier != 'standard' || l.hasQrTickets) return l;
    return l.withInvitationOverrides(qrTickets: o.gateTickets);
  }

  Future<void> loadPlanLimits() async {
    try {
      final tier = planTier;
      final row = await supabase.from('plan_limits').select().eq('tier', tier).maybeSingle();
      // لو تغيّرت الباقة وإحنا ننتظر (مثلاً الأدمن غيّر باقة القالب)، نترك
      // الرد القديم عشان ما يغطي على حدود الباقة الجديدة.
      if (row != null && tier == planTier) {
        planLimits = _withRequestedGate(PlanLimits.fromJson(row).withOverridesFromRow(_invitationOverrides));
        notifyListeners();
      }
    } catch (_) {
      // فشل الشبكة/الاتصال: نبقى على آخر حدود معروفة (أو حدود المجانية
      // الافتراضية) بدل ما تنكسر الشاشة - أكثر تقييداً أسلم من الأقل.
    }
  }



  /// معرّف الدعوة (من جدول public.invitations) وقت عرض دعوة منشورة للزوار،
  /// null دائماً أثناء وضع "تصميم/تعديل" العادي. يُستخدم فقط لمعرفة أين
  /// تُحفظ ردود تأكيد الحضور (RSVP).
  String? viewingInvitationId;

  /// يحمّل دعوة منشورة (بيانات جاهزة قادمة من جدول public.invitations) لعرضها
  /// للزوار بشكل للقراءة فقط، بدون التأثير على أي دعوة يعدّلها المستخدم حالياً.
  void loadDraftForViewing(InvitationDraft draft, {required String invitationId, String? planTier}) {
    _draft = draft;
    viewingInvitationId = invitationId;
    awaitingPayment = false;
    rejectedDeleteAt = null;
    this.planTier = planTier ?? 'free';
    referenceCode = null; // وضع عرض للزوار - لا علاقة له بترقية أي أحد
    adminTemplatePlan = null;
    editingTemplate = null;
    _invitationOverrides = null;
    loadPlanLimits();
    notifyListeners();
  }

  /// **لازم يكون [template] معبّى باللقطة الكاملة** (draftSnapshot != null)
  /// قبل الاستدعاء - القوائم المحمّلة من TemplateProvider.loadTemplates()
  /// مختصرة عمداً لتسريع فتح المعرض ولا تحمل draftSnapshot تلقائياً.
  /// المتصل مسؤول عن جلبها أولاً عبر TemplateProvider.fetchDraftFor().
  /// [order]: الباقة اللي اختارها العميل (من نافذة الباقات). القالب نفسه
  /// ما يحدد باقة: أي قالب يشتغل مع أي باقة.
  void loadFromTemplate(TemplateModel template, {OrderChoice order = OrderChoice.wedding}) {
    _draft = template.draftSnapshot!.copy()
      ..baseTemplateId = template.id
      ..isPublished = false
      ..slug = null
      // دعوة جديدة: غطاء الفتح دايم (حتى لو القالب أقدم منه)
      ..openingGate = true
      ..filterCamera = true;
    // دعوة جديدة من قالب: لازم ننسى أي دعوة كنا نعدّلها قبل، وإلا النشر
    // يكتب فوق تلك الدعوة القديمة بدل ما ينشئ دعوة جديدة.
    editingInvitationId = null;
    editingTemplate = null;
    adminTemplatePlan = null;
    viewingInvitationId = null;
    // دعوة جديدة: الباقة اللي اختارها العميل (الشريك ياخذ باقته المتفق عليها)
    requestedPlanTier = order.tier;
    requestedGate = order.gate;
    awaitingPayment = false;
    rejectedDeleteAt = null;
    planTier = _newInvitationTier;
    referenceCode = null; // ما فيه رقم مرجعي لحد أول نشر فعلي
    clientName = null;
    _invitationOverrides = null;
    planLimits = PlanLimits.free(); // لا نحمل حدود باقة الدعوة السابقة
    loadPlanLimits();
    notifyListeners();
  }

  /// يفتح قالب موجود عشان يتعدّل هو نفسه (مو دعوة جديدة منه). التصميم
  /// يبقى مثل ما هو بالقالب بالضبط (ما نفرض غطاء الفتح أو الكاميرا)،
  /// والحفظ يصير عبر TemplateProvider.updateTemplateDraft بنفس المعرّف.
  /// **لازم يكون [template] معبّى باللقطة الكاملة** (draftSnapshot != null).
  void loadTemplateForEditing(TemplateModel template) {
    loadFromTemplate(template);
    _draft = template.draftSnapshot!.copy()
      ..baseTemplateId = template.id
      ..isPublished = false
      ..slug = null;
    editingTemplate = template.copyWith();
    notifyListeners();
  }

  /// بعد ما ينحفظ القالب: نحدّث نسختنا (الاسم/الباقة) عشان الشريط يبين
  /// القيم الجديدة، ونكمّل بنفس وضع التعديل.
  void markTemplateUpdated(TemplateModel updated) {
    if (editingTemplate?.id != updated.id) return;
    editingTemplate = updated;
    notifyListeners();
  }

  void loadInvitationForEditing({
    required String invitationId,
    required InvitationDraft draft,
  }) {
    _draft = draft;
    editingInvitationId = invitationId;
    editingTemplate = null;
    viewingInvitationId = null;
    notifyListeners();
  }

  void resetBlank() {
    _draft = InvitationDraft(
      primaryColorValue: AppColors.blueDeep.value,
      secondaryColorValue: AppColors.pinkDeep.value,
      backgroundColorValue: AppColors.beige.value,
    );

    editingInvitationId = null;
    editingTemplate = null;
    viewingInvitationId = null;
    adminTemplatePlan = null;
    requestedPlanTier = 'plus';
    requestedGate = false;
    awaitingPayment = false;
    rejectedDeleteAt = null;
    planTier = _newInvitationTier;
    referenceCode = null;
    clientName = null;
    _invitationOverrides = null;
    planLimits = PlanLimits.free();
    loadPlanLimits();

    notifyListeners();
  }

  InvitationDraft exportSnapshot() => _draft.copy();

  // --- الغلاف والنصوص الأساسية ---
  void setTitleText(String value) {
    _draft.titleText = value;
    notifyListeners();
  }

  /// يختار تصميم زخرفي جاهز للعنوان الرئيسي (من معرض "اختر تصميم للعنوان")
  /// - هذا يحل محل النص المكتوب يدوياً بالعرض النهائي (انظر titleDesignFontFamily
  /// بـ InvitationDraft)، بدون ما يمسح النص المكتوب فعلياً (يرجع يظهر لو
  /// المستخدم أزال التصميم لاحقاً بـ clearTitleDesign).
  void setTitleDesign(String fontFamily, String char) {
    _draft.titleDesignFontFamily = fontFamily;
    _draft.titleDesignChar = char;
    notifyListeners();
  }

  void clearTitleDesign() {
    _draft.titleDesignFontFamily = null;
    _draft.titleDesignChar = null;
    notifyListeners();
  }

  /// يتحكم بحجم خط تصميم العنوان الزخرفي (بعض تصاميم معرض "اختر تصميم
  /// للعنوان" تطلع أصغر من غيرها بنفس الحجم الافتراضي).
  void setTitleDesignFontSize(double size) {
    _draft.titleDesignFontSize = size.clamp(16, 180);
    notifyListeners();
  }

  void setCategory(EventCategory category) {
    _draft.category = category;
    notifyListeners();
  }

  void setCoverImage(String path) {
    _draft.coverImagePath = path;
    notifyListeners();
  }

  void clearCoverImage() {
    PendingUploadCache.discard(_draft.coverImagePath);
    _draft.coverImagePath = null;
    notifyListeners();
  }

  void clearRevealVideo() {
    PendingUploadCache.discard(_draft.revealVideoPath);
    _draft.revealVideoPath = null;
    notifyListeners();
  }

  void setBackgroundImage(String path) {
    _draft.backgroundImagePath = path;
    notifyListeners();
  }

  void clearBackgroundImage() {
    PendingUploadCache.discard(_draft.backgroundImagePath);
    _draft.backgroundImagePath = null;
    notifyListeners();
  }

  void setExtraNoteText(String value) {
    _draft.extraNoteText = value;
    notifyListeners();
  }

  void setExtraNoteFontSize(double size) {
    _draft.extraNoteFontSize = size.clamp(12, 40);
    notifyListeners();
  }

  void setClosingNamesText(String value) {
    _draft.closingNamesText = value;
    notifyListeners();
  }

  void setTitleFontSize(double size) {
    _draft.titleFontSize = size.clamp(18, 96);
    notifyListeners();
  }

  void setPhotoCover(bool v) {
    _draft.photoCover = v;
    // أول مرة: السطر الأول اسم القاعة من بيانات الدعوة، يعدّله أو يحذفه.
    final venue = (_draft.locationText ?? '').trim();
    if (v && _draft.photoCoverLines.isEmpty && venue.isNotEmpty) {
      _draft.photoCoverLines = [
        {'text': venue, 'icon': 'place'}
      ];
    }
    notifyListeners();
  }

  void addPhotoCoverLine() {
    if (_draft.photoCoverLines.length >= 3) return;
    _draft.photoCoverLines = [..._draft.photoCoverLines, {'text': '', 'icon': ''}];
    notifyListeners();
  }

  void updatePhotoCoverLine(int i, {String? text, String? icon}) {
    if (i < 0 || i >= _draft.photoCoverLines.length) return;
    final l = Map<String, String>.from(_draft.photoCoverLines[i]);
    if (text != null) l['text'] = text;
    if (icon != null) l['icon'] = icon;
    _draft.photoCoverLines = [..._draft.photoCoverLines]..[i] = l;
    notifyListeners();
  }

  void removePhotoCoverLine(int i) {
    if (i < 0 || i >= _draft.photoCoverLines.length) return;
    _draft.photoCoverLines = [..._draft.photoCoverLines]..removeAt(i);
    notifyListeners();
  }

  void setClosingNamesFontSize(double size) {
    _draft.closingNamesFontSize = size.clamp(16, 84);
    notifyListeners();
  }

  void setHostIntroText(String value) {
    _draft.hostIntroText = value;
    notifyListeners();
  }

  void setHostIntroFontSize(double size) {
    _draft.hostIntroFontSize = size.clamp(12, 40);
    notifyListeners();
  }

  void setAttendanceNoteText(String value) {
    _draft.attendanceNoteText = value;
    notifyListeners();
  }

  void setAttendanceNoteFontSize(double size) {
    _draft.attendanceNoteFontSize = size.clamp(12, 36);
    notifyListeners();
  }

  void setVenueSectionNoteText(String value) {
    _draft.venueSectionNoteText = value;
    notifyListeners();
  }

  void setRevealVideo(String path) {
    if (!planLimits.allowVideo) return;
    _draft.revealVideoPath = path;
    notifyListeners();
  }

  // --- شعر / آية / عبارة ---
  void setWelcomeNoteText(String value) {
    _draft.welcomeNoteText = value;
    notifyListeners();
  }

  // محاذاة نص الشعر/الآية/العبارة - 'right' | 'center' | 'left' | 'justify'
  void setWelcomeNoteAlign(String align) {
    _draft.welcomeNoteAlign = align;
    notifyListeners();
  }

  void setWelcomeNoteFontSize(double size) {
    _draft.welcomeNoteFontSize = size.clamp(12, 44);
    notifyListeners();
  }

  // --- برنامج الحفل (خط زمني: وقت + وصف لكل عنصر) ---
  void addProgramItem(String time, String label) {
    final max = planLimits.maxProgramItems;
    if (max != null && _draft.programItems.length >= max) return;
    final id = _newId('prog');
    _draft.programItems.add(ProgramItem(id: id, time: time, label: label));
    // القسم D (برنامج الحفل) معطّل افتراضياً (enabled: false) لكل دعوة
    // جديدة - لو ما فعّلنا هنا تلقائياً، المستخدم يعبّي البرنامج كامل
    // وينشر الدعوة وهو ناسي يفعّل السويتش يدوياً، فيختفي القسم كله من
    // الدعوة المنشورة رغم إنه معبّى بيانات صحيحة.
    _ensureSectionEnabled(SectionType.sectionD);
    notifyListeners();
  }

  void removeProgramItem(String id) {
    _draft.programItems.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  void updateProgramItem(String id, {String? time, String? label}) {
    final idx = _draft.programItems.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    if (time != null) _draft.programItems[idx].time = time;
    if (label != null) _draft.programItems[idx].label = label;
    notifyListeners();
  }

  // --- أسماء الطرفين (كل عائلة سطر لحالها) ---
  void setHostFamilyLine1(String value) {
    _draft.hostFamilyLine1 = value;
    notifyListeners();
  }

  void setHostFamilyLine1FontSize(double size) {
    _draft.hostFamilyLine1FontSize = size.clamp(14, 56);
    notifyListeners();
  }

  void setHostFamilyLine2(String value) {
    _draft.hostFamilyLine2 = value;
    notifyListeners();
  }

  void setHostFamilyLine2FontSize(double size) {
    _draft.hostFamilyLine2FontSize = size.clamp(14, 56);
    notifyListeners();
  }

  // --- التاريخ والوقت ---
  void setEventDate(DateTime date) {
    _draft.eventDate = date;
    notifyListeners();
  }

  // --- الموقع ---
  void setLocationText(String value) {
    _draft.locationText = value;
    notifyListeners();
  }

  void setLocationMapUrl(String value) {
    _draft.locationMapUrl = value;
    notifyListeners();
  }

  // --- معرض الصور (حتى حد الباقة) ---
  void addGalleryImage(String path) {
    final max = planLimits.maxGalleryImages;
    if (max != null && _draft.galleryImagePaths.length >= max) return;
    if (_draft.galleryImagePaths.length >= kMaxGalleryImages) return;
    _draft.galleryImagePaths.add(path);
    notifyListeners();
  }

  void removeGalleryImage(String path) {
    PendingUploadCache.discard(path);
    _draft.galleryImagePaths.remove(path);
    notifyListeners();
  }

  // --- عرض شرائح صور متحركة (صور مستقلة عن معرض الصور) ---
  void addSlideshowImage(String path) {
    if (!planLimits.allowSlideshow) return;
    if (_draft.slideshowImagePaths.length >= kMaxSlideshowImages) return;
    _draft.slideshowImagePaths.add(path);
    notifyListeners();
  }

  void removeSlideshowImage(String path) {
    PendingUploadCache.discard(path);
    _draft.slideshowImagePaths.remove(path);
    notifyListeners();
  }

  void setSlideshowCaptionText(String value) {
    _draft.slideshowCaptionText = value;
    notifyListeners();
  }

  /// شكل جزء من صفحة الدعوة (انظر lib/models/section_styles.dart). مقفول
  /// على الباقة البسيطة: ما يتغير شي لو الباقة ما تسمح.
  void setSectionStyle(String key, String id) {
    if (key == SectionStyles.buttons) {
      // البسيطة تقدر تختار العمود الجانبي أو الزر الواحد، والشريط للزفاف وأعلى.
      if (!SectionStyles.buttonIdsFor(barAllowed: planLimits.allowSectionStyles).contains(id)) return;
    } else if (!planLimits.allowSectionStyles) {
      return;
    }
    _draft.sectionStyles[key] = id;
    notifyListeners();
  }

  void setGalleryLayout(GalleryLayout layout) {
    _draft.galleryLayout = layout;
    _draft.galleryLayoutChosen = true;
    notifyListeners();
  }

  // --- قواعد وتعليمات الحفل: كل شرط عنصر مستقل بالقائمة ---
  void addRule(String value) {
    final v = value.trim();
    if (v.isEmpty) return;
    final max = planLimits.maxRulesLines;
    if (max != null && _draft.rulesList.length >= max) return;
    _draft.rulesList.add(v);
    // نفس سبب addProgramItem بالأعلى - القواعد جزء من قسم D نفسه.
    _ensureSectionEnabled(SectionType.sectionD);
    notifyListeners();
  }

  /// يتأكد إن القسم المحدد مفعّل (enabled = true) بقائمة draft.sections.
  /// لو القسم غير موجود أصلاً بالقائمة (دعوة قديمة انحفظت قبل إضافة هذا
  /// القسم لبنية الدعوة) نضيفه بنفسه بدل ما نتجاهله بصمت.
  void _ensureSectionEnabled(SectionType type) {
    final idx = _draft.sections.indexWhere((s) => s.type == type);
    if (idx == -1) {
      _draft.sections.add(SectionConfig(type: type, order: _draft.sections.length));
      return;
    }
    _draft.sections[idx].enabled = true;
  }

  void updateRule(int index, String value) {
    if (index < 0 || index >= _draft.rulesList.length) return;
    _draft.rulesList[index] = value;
    notifyListeners();
  }

  void removeRule(int index) {
    if (index < 0 || index >= _draft.rulesList.length) return;
    _draft.rulesList.removeAt(index);
    notifyListeners();
  }

  void reorderRules(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex -= 1;
    final item = _draft.rulesList.removeAt(oldIndex);
    _draft.rulesList.insert(newIndex, item);
    notifyListeners();
  }

  // --- الهدايا (نص حر) ---
  void setGiftAccountsText(String value) {
    if (!planLimits.allowGifts) return;
    _draft.giftAccountsText = value;
    notifyListeners();
  }

  // --- تواصل واتساب ---
  void setWhatsappNumber(String value) {
    _draft.whatsappNumber = value;
    notifyListeners();
  }

  // --- تأكيد الحضور RSVP ---
  void setRsvpAllowGuestCount(bool value) {
    _draft.rsvpAllowGuestCount = value;
    notifyListeners();
  }

  void setRsvpNote(String value) {
    _draft.rsvpNote = value;
    notifyListeners();
  }

  void setRsvpAllowWish(bool value) {
    _draft.rsvpAllowWish = value;
    notifyListeners();
  }

  // --- الصوت الخلفي ---
  void setBackgroundAudio(String path) {
    if (!planLimits.allowMusic) return;
    _draft.backgroundAudioPath = path;
    _draft.backgroundAudioEnabled = true;
    notifyListeners();
  }

  void setBackgroundAudioEnabled(bool value) {
    if (!planLimits.allowMusic) return;
    _draft.backgroundAudioEnabled = value;
    notifyListeners();
  }

  // --- تأثير العناصر المتساقطة ---
  void setFallingAnimationEnabled(bool value) {
    // التأثير لباقة الزفاف وما فوقها. الإطفاء مسموح دايم، عشان الأدمن يقدر
    // يشيله من قالب يصممه للبسيطة.
    if (value && !planLimits.allowParticles) return;
    _draft.fallingAnimationEnabled = value;
    notifyListeners();
  }

  /// يختار شكل تساقط أو يشيله. الإيموجي القديمة بالدعوة تتحوّل لمعرّفات
  /// الأشكال الجديدة أول ما يعدّل عليها.
  void toggleFallingParticle(String id) {
    final ids = normalizeParticleIds(_draft.fallingParticles);
    if (ids.contains(id)) {
      ids.remove(id);
    } else {
      ids.add(id);
    }
    _draft.fallingParticles = ids;
    notifyListeners();
  }

  void setFallingParticleImage(String path) {
    _draft.fallingParticleImagePath = path;
    notifyListeners();
  }

  void clearFallingParticleImage() {
    PendingUploadCache.discard(_draft.fallingParticleImagePath);
    _draft.fallingParticleImagePath = null;
    notifyListeners();
  }

  void setFallingAnimationDuration(int seconds) {
    _draft.fallingAnimationDurationSeconds = seconds;
    notifyListeners();
  }

  // --- التحكم بالأقسام: تفعيل/إخفاء وإعادة ترتيب ---
  void toggleSection(SectionType type, bool enabled) {
    final section = _draft.sections.firstWhere((s) => s.type == type);
    section.enabled = enabled;
    notifyListeners();
  }

  void reorderSections(int oldIndex, int newIndex) {
    final sorted = List<SectionConfig>.from(_draft.sections)..sort((a, b) => a.order.compareTo(b.order));
    if (newIndex > oldIndex) newIndex -= 1;
    final item = sorted.removeAt(oldIndex);
    sorted.insert(newIndex, item);
    for (var i = 0; i < sorted.length; i++) {
      sorted[i].order = i;
    }
    _draft.sections = sorted;
    notifyListeners();
  }

  // --- العناصر المتحركة فوق الفيديو ---
  // مولّد IDs موحّد لكل شيء بالمسودة (عناصر متحركة، عناصر برنامج الحفل...).
  // **لماذا فيه عدّاد مع الوقت مو بس الوقت لحاله؟** لأن DateTime.now() على
  // فلاتر ويب بالذات دقّته ميلي ثانية بس فعلياً (JS Date.now()) رغم إن
  // الاسم microsecondsSinceEpoch يوحي بدقة أعلى - فلو استدعيناها مرتين
  // متتاليتين بنفس دورة التنفيذ المتزامنة (زي حلقة for بإضافة حرفين
  // دفعة وحدة بـ addLettersOverlay) ترجع نفس الرقم بالضبط مرتين، فيصير
  // العنصرين بنفس الـ id تماماً - والنتيجة: تعديل أي وحد منهم يعدّل نفس
  // العنصر الأول دايماً (firstWhere يوقف عند أول تطابق)، وعرض "العنصر
  // الآخر" كشبح مرجعي يختفي لأن الفلترة (id != elementId) تستبعدهم
  // الاثنين. العدّاد يضمن رقم مختلف تماماً بكل استدعاء بغض النظر عن دقة
  // الساعة.
  int _idCounter = 0;
  String _newId(String prefix) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  String _newOverlayId() => _newId('ov');

  // مسموح بعنصر متحرك واحد بس فوق الفيديو (نص أو صورة، مش الاثنين سوا).
  // الاستثناء الوحيد هو نوع "أحرف" (شوف addLettersOverlay/lettersMaxCount
  // بالأسفل) اللي يسمح باثنين. لو فيه عنصر موجود مسبقاً، الإضافة تُرفض هنا
  // كخط دفاع أخير حتى لو واجهة المستخدم سمحت بالضغط بأي طريقة.
  /// حتى [kMaxTextOverlays] نصوص متحركة، وصورة PNG وحدة معها. نوع "أحرف"
  /// يبقى لحاله (ما يختلط بالنصوص أو الصورة).
  static const kMaxTextOverlays = 3;
  int get _textOverlayCount => _draft.overlayElements.where((e) => e.type == OverlayElementType.text).length;
  bool get _hasLettersOverlay => _draft.overlayElements.any((e) => e.type == OverlayElementType.letters);
  bool get canAddTextOverlay => !_hasLettersOverlay && _textOverlayCount < kMaxTextOverlays;
  bool get canAddImageOverlay =>
      !_hasLettersOverlay && !_draft.overlayElements.any((e) => e.type == OverlayElementType.image);

  OverlayElement? addTextOverlay() {
    if (!canAddTextOverlay) return null;
    // كل نص جديد ينزل شوي تحت اللي قبله عشان ما يطلعون فوق بعض.
    final slot = _textOverlayCount;
    final element = OverlayElement(
      id: _newOverlayId(),
      type: OverlayElementType.text,
      text: 'نص جديد',
      positionY: const [0.0, 0.25, -0.25][slot % 3],
    );
    _draft.overlayElements.add(element);
    notifyListeners();
    return element;
  }

  OverlayElement? addImageOverlay(String path) {
    if (!canAddImageOverlay) return null;
    final element = OverlayElement(id: _newOverlayId(), type: OverlayElementType.image, imagePath: path, widthFraction: 0.4);
    _draft.overlayElements.add(element);
    notifyListeners();
    return element;
  }

  // عنصر/عناصر "أحرف" (مونوغرام العروس/العريس) - استثناء الوحيد لقيد
  // "عنصر متحرك واحد بس" أعلاه: مسموح بعنصرين مستقلّين تماماً (كل حرف
  // لحاله بكل خصائصه: موقع، حركة، توقيت، قلب، ظل، ميلان، وخطه الخاص من
  // lettersFontFamilies)، طالما كل العناصر الحالية من نوع "أحرف" فقط.
  bool get canAddMoreLettersOverlay {
    if (_draft.overlayElements.isEmpty) return true;
    return _draft.overlayElements.length < lettersMaxCount &&
        _draft.overlayElements.every((e) => e.type == OverlayElementType.letters);
  }

  // إعدادات افتراضية بسيطة لكل عنصر أحرف جديد بحسب ترتيبه (الأول/الثاني) -
  // بس نقطة انطلاق يعدّلها المستخدم بحرية بعدين، بموقعين متباعدين شوي
  // حتى ما يطلعوا فوق بعض تماماً أول ما يُضافوا.
  static const List<String> _defaultLetterChars = ['ح', 'ع'];
  static const List<double> _defaultLetterOffsetX = [-0.18, 0.18];

  /// يضيف عنصر/عنصري "أحرف" الناقصين للوصول لسقف [lettersMaxCount] (اثنين):
  /// لو ما فيه عناصر إطلاقاً يضيف الاثنين دفعة وحدة، ولو فيه عنصر أحرف
  /// واحد بس (بعد حذف الثاني مثلاً) يضيف الناقص فقط. يرجّع العناصر
  /// المُضافة (فاضية لو الإضافة مرفوضة - سقف وصل أو فيه نوع ثاني موجود).
  List<OverlayElement> addLettersOverlay() {
    if (!canAddMoreLettersOverlay) return const [];
    final startIndex = _draft.overlayElements.length; // 0 أو 1
    final slotsToAdd = lettersMaxCount - startIndex;
    final added = <OverlayElement>[];
    for (var i = 0; i < slotsToAdd; i++) {
      final slot = startIndex + i;
      final element = OverlayElement(
        id: _newOverlayId(),
        type: OverlayElementType.letters,
        text: _defaultLetterChars[slot % _defaultLetterChars.length],
        fontFamily: lettersFontFamily,
        letterArt: kDefaultLetterArt,
        fontSize: 40,
        widthFraction: 0.28,
        positionX: slotsToAdd > 1 ? _defaultLetterOffsetX[slot % _defaultLetterOffsetX.length] : 0,
      );
      _draft.overlayElements.add(element);
      added.add(element);
    }
    notifyListeners();
    return added;
  }

  void updateOverlay(String id, void Function(OverlayElement el) update) {
    final el = _draft.overlayElements.firstWhere((e) => e.id == id);
    update(el);
    notifyListeners();
  }

  void removeOverlay(String id) {
    _draft.overlayElements.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  // --- صورة خلفية مخصصة لكل قسم ---
  void setSectionBackgroundImage(SectionType type, String path) {
    _draft.sectionBackgroundImage[type.name] = path;
    notifyListeners();
  }

  void clearSectionBackgroundImage(SectionType type) {
    PendingUploadCache.discard(_draft.sectionBackgroundImage[type.name]);
    _draft.sectionBackgroundImage.remove(type.name);
    _draft.sectionBackgroundFit.remove(type.name);
    notifyListeners();
  }

  /// تشغيل/إطفاء تكرار صورة خلفية القسم طولياً بعرض ثابت (شغّال افتراضياً).
  /// يتطبق على كل الأقسام اللي عندها نفس الصورة، عشان تضل متصلة بينها.
  void setSectionBackgroundRepeat(SectionType type, bool repeat) {
    final image = _draft.sectionBackgroundImage[type.name];
    final targets = <String>{type.name};
    if (image != null && image.isNotEmpty) {
      _draft.sectionBackgroundImage.forEach((k, v) {
        if (v == image) targets.add(k);
      });
    }
    for (final k in targets) {
      if (repeat) {
        _draft.sectionBackgroundFit.remove(k);
      } else {
        _draft.sectionBackgroundFit[k] = 'cover';
      }
    }
    notifyListeners();
  }

  // --- الألوان ---
  void setPrimaryColor(Color color) {
    _draft.primaryColorValue = color.value;
    notifyListeners();
  }

  void setSecondaryColor(Color color) {
    _draft.secondaryColorValue = color.value;
    _draft.secondaryColorChosen = true;
    notifyListeners();
  }

  void setBackgroundColor(Color color) {
    _draft.backgroundColorValue = color.value;
    notifyListeners();
  }

  /// لون عام لكل النصوص اللي ما إلها لون مخصص أصلاً (وصف، تفاصيل قاعة،
  /// برنامج حفل، ملاحظة تأكيد حضور...).
  void setTextColor(Color color) {
    _draft.textColorValue = color.value;
    notifyListeners();
  }

  /// لون التسميات الصغيرة/الثانوية (تسميات العد التنازلي، "عدد الحضور
  /// المتوقع"...).
  /// يطبّق مجموعة ألوان جاهزة بضغطة.
  void applyPalette({required int primary, required int secondary, required int background, required int text}) {
    _draft
      ..primaryColorValue = primary
      ..secondaryColorValue = secondary
      ..secondaryColorChosen = true
      ..backgroundColorValue = background
      ..textColorValue = text;
    notifyListeners();
  }

  /// للأدمن: ينسخ الألوان والخطوط وأشكال الأقسام والتأثيرات من دعوة/قالب
  /// ثاني، بدون ما يلمس النصوص والصور والمواعيد.
  void applyStyleFrom(InvitationDraft src) {
    _draft
      ..primaryColorValue = src.primaryColorValue
      ..secondaryColorValue = src.secondaryColorValue
      ..secondaryColorChosen = src.secondaryColorChosen
      ..backgroundColorValue = src.backgroundColorValue
      ..textColorValue = src.textColorValue
      ..namesFontFamily = src.namesFontFamily
      ..titlesFontFamily = src.titlesFontFamily
      ..bodyFontFamily = src.bodyFontFamily
      ..sectionStyles = Map<String, String>.from(src.sectionStyles)
      ..gateShape = src.gateShape
      ..fallingAnimationEnabled = src.fallingAnimationEnabled
      ..fallingParticles = List<String>.from(src.fallingParticles)
      ..fallingAnimationDurationSeconds = src.fallingAnimationDurationSeconds;
    notifyListeners();
  }

  void setMutedTextColor(Color color) {
    _draft.mutedTextColorValue = color.value;
    notifyListeners();
  }

  void setShowPdfButton(bool value) {
    if (!planLimits.allowPdf) return;
    _draft.showPdfButton = value;
    notifyListeners();
  }

  /// يطبّق مجموعة ألوان جاهزة (الأساسي/الثانوي/الخلفية) دفعة وحدة.
  /// اختياري بالكامل - المستخدم يقدر يعدّل أي لون يدوياً بعدها زي المعتاد.
  void applyThemePreset(ThemePreset preset) {
    _draft.primaryColorValue = preset.primary.value;
    _draft.secondaryColorValue = preset.secondary.value;
    _draft.secondaryColorChosen = true;
    _draft.backgroundColorValue = preset.background.value;
    notifyListeners();
  }

  // --- الخطوط: كل نوع نص مستقل ---
  void setNamesFont(String font) {
    _draft.namesFontFamily = font;
    notifyListeners();
  }

  void setTitlesFont(String font) {
    _draft.titlesFontFamily = font;
    notifyListeners();
  }

  void setBodyFont(String font) {
    _draft.bodyFontFamily = font;
    notifyListeners();
  }

  // --- التحقق قبل النشر ---
  /// يرجع رسالة خطأ لو ناقص شي أساسي، أو null لو كل شي تمام
  /// العنوان الرئيسي (الأسماء) اختياري: لو فاضي، الدعوة تنشر بدونه
  /// والغلاف ما يعرض سطر الأسماء.
  String? validate() {
    if (_draft.coverImagePath == null || _draft.coverImagePath!.isEmpty) {
      return 'أضف صورة الغلاف قبل النشر';
    }
    return null;
  }
  Future<void> loadInvitationForEdit(Map invitation) async {
    _draft = InvitationDraft.fromJson(invitation['draft_json']);
    adminTemplatePlan = null;

    editingInvitationId = invitation['id'];
    editingTemplate = null;

    _draft.slug = invitation['slug'];
    // دعوة شريك انحفظت وما انرفعت صفحتها (نشر من الموقع أو رفع فشل): نتركها
    // غير منشورة عشان ما يظهر لها رابط ميت. باقي الدعوات مثل قبل.
    _draft.isPublished = !(invitation['issued_by_partner'] == true && !_draft.isPublished);

    awaitingPayment = invitationAwaitingPayment(invitation);
    rejectedDeleteAt = rejectedDeletionTime(invitation);
    if (awaitingPayment) {
      // محفوظة وبانتظار الدفع: نصمم بحدود الباقة المطلوبة، والرابط ما ينفتح
      // للضيوف لحد ما الأدمن يأكد الدفع.
      requestedPlanTier = paidTierAtLeast(invitation['requested_plan_tier'] as String?);
      requestedGate = invitation['requested_gate'] == true || requestedPlanTier == 'professional';
      planTier = requestedPlanTier;
      _draft.isPublished = false;
    } else {
      planTier = invitation['plan_tier'] as String? ?? 'free';
    }
    referenceCode = invitation['reference_code'] as String?;
    clientName = invitation['client_name'] as String?;
    _invitationOverrides = invitation.containsKey('hide_watermark')
        ? {
            'max_qr_tickets_override': invitation['max_qr_tickets_override'],
            'hide_watermark': invitation['hide_watermark'],
          }
        : await fetchInvitationOverrides(invitation['id'] as String);
    planLimits = PlanLimits.free();
    await loadPlanLimits();

    notifyListeners();
  }

  // --- النشر ---
  /// ينشر الدعوة ويحفظها بجدول public.invitations، ويولّد نسخة HTML ثابتة
  /// من التصميم الحالي ويرفعها لباكت invitations-html بنفس اسم الـ slug -
  /// هذا الملف الثابت هو اللي يفتحه الضيف فعلياً (عبر invite.azzamah.com)،
  /// مو تطبيق فلاتر. [ownerUserId] مطلوب لأن سياسة RLS بالجدول تسمح
  /// بالإدراج فقط لصاحب الدعوة (auth.uid() = owner_user_id).
  /// يولّد slug عشوائي فريد (10 محارف)، متأكد إنه غير مستخدم بجدول
  /// invitations قبل ما يرجّعه. مستخدمة من publish().
  Future<String> _generateUniqueSlug() async {
    String slug;
    do {
      final random = Random.secure();
      const chars =
          'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

      slug = List.generate(
        10,
            (_) => chars[random.nextInt(chars.length)],
      ).join();

      final taken = await supabase.rpc('is_slug_taken', params: {'p_slug': slug}) as bool;

      if (!taken) break;
    } while (true);
    return slug;
  }

  /// يحفظ الدعوة، ويرفع رابطها للضيوف لو كانت مدفوعة ومفتوحة.
  ///
  /// ما فيه نشر مجاني: الدعوة الجديدة للحساب العادي تنحفظ بحالة "بانتظار
  /// الدفع" بالباقة المطلوبة [requestedPlanTier] وبرقم مرجعي، بدون أي صفحة
  /// للضيوف. لما الأدمن يأكد الدفع ويعطيها الباقة، الضغط على نشر مرة ثانية
  /// يرفع الصفحة. السيرفر نفسه يفرض هذا (security-fix/phase11_no_free.sql).
  /// الشريك والأدمن يمشون مثل قبل: الشريك ياخذ باقته فوراً، والأدمن يحدد
  /// باقة العميل من شاشة الباقات.
  ///
  /// يرجّع الـ slug، و[awaitingPayment] = true لو الدعوة انحفظت بس وما
  /// انفتحت للضيوف.
  Future<({String slug, bool awaitingPayment})> publish({
    required String ownerUserId,
    bool asAdmin = false,
  }) async {
    // نرفع فعلياً لـ Supabase الآن أي ملف كان لسه محلي بس (blob:) - قبل هذي
    // اللحظة كل الصور/الفيديو/الصوت كانت تُعرض من المتصفح مباشرة بدون أي
    // رفع فعلي، فما تتراكم ملفات يتيمة لو المستخدم جرّب وتراجع قبل النشر.
    await resolvePendingUploads();


    // ======================
    // تعديل دعوة موجودة
    // ======================
    if (isEditing) {
      // ممكن الأدمن أكّد الدفع من آخر مرة فتحناها: نقرأ الحالة من السيرفر.
      if (awaitingPayment) {
        final row = await supabase
            .from('invitations')
            // كل الأعمدة: rejected_at (phase32) ممكن ما يكون موجود.
            .select()
            .eq('id', editingInvitationId!)
            .single();
        rejectedDeleteAt = rejectedDeletionTime(row);
        if (invitationAwaitingPayment(row)) {
          // لسه ما تأكد الدفع: نحفظ التصميم بس، بدون صفحة للضيوف.
          _draft.isPublished = false;
          await supabase.from('invitations').update({'draft_json': _draft.toJson()}).eq('id', editingInvitationId!);
          notifyListeners();
          return (slug: _draft.slug!, awaitingPayment: true);
        }
        awaitingPayment = false;
        planTier = row['plan_tier'] as String? ?? planTier;
        await loadPlanLimits();
      }

      // الأدمن ممكن غيّر تخصيص الدعوة (إخفاء العلامة/عدد التذاكر) من بعد
      // ما فتحناها: نقراه من جديد قبل توليد صفحة الضيف.
      await _refreshInvitationOverrides();
      await loadPlanLimits();

      // نحفظ التصميم أول. علامة «منشورة» تنكتب بعد ما ترتفع الصفحة، فلو
      // الرفع فشل ما تنعرض كأنها منشورة وهي بدون رابط.
      final wasPublished = _draft.isPublished;
      await supabase.from('invitations').update({'draft_json': _draft.toJson()}).eq('id', editingInvitationId!);

      // الـ slug ثابت من أول نشر، فنعيد توليد ورفع ملف الـ HTML بنفس
      // الاسم (upsert) عشان أي تعديل يظهر فوراً على رابط الضيف نفسه.
      await _publishHtmlSnapshot();
      await _markPublished(wasPublished);

      notifyListeners();

      return (slug: _draft.slug!, awaitingPayment: false);
    }

    // ======================
    // إنشاء دعوة جديدة
    // ======================

    final slug = await _generateUniqueSlug();
    _draft.isPublished = false;

    // .select().single() عشان نرجّع reference_code اللي يُولَّد تلقائياً
    // بـ trigger على قاعدة البيانات (لا يوجد بجسم الإدراج نفسه) - نحتاجه
    // فوراً لعرضه للمستخدم. الحساب العادي يطلب الباقة ويحجز بانتظار الدفع؛
    // الشريك يعدّل السيرفر دعوته لباقته المفعّلة.
    Future<Map<String, dynamic>> insert({required bool withGate}) => supabase
        .from('invitations')
        .insert({
          'slug': slug,
          'owner_user_id': ownerUserId,
          'draft_json': _draft.toJson(),
          if (!asAdmin) 'payment_status': 'pending',
          if (!asAdmin) 'requested_plan_tier': paidTierAtLeast(requestedPlanTier),
          if (!asAdmin && withGate) 'requested_gate': true,
        })
        .select('reference_code, id, plan_tier, payment_status, requested_plan_tier')
        .single();
    // البسيطة مع البوابة تنحفظ بعمود requested_gate (phase25). لو الملف ما
    // انشغّل، نحفظ بدونه والأدمن يعرف من رسالة الواتساب (فيها اسم الطلب).
    final wantsGate = !asAdmin && requestedGate && requestedPlanTier == 'standard';
    Map<String, dynamic> inserted;
    try {
      inserted = await insert(withGate: wantsGate);
    } catch (e) {
      if (!wantsGate || !isMissingOrderColumn(e)) rethrow;
      inserted = await insert(withGate: false);
    }

    referenceCode = inserted['reference_code'] as String?;
    // من الحين صارت دعوة موجودة: أي نشر ثاني بنفس الجلسة يحدّثها بنفس
    // الرابط بدل ما ينشئ دعوة جديدة برابط ثاني.
    editingInvitationId = inserted['id'] as String?;
    _draft.slug = slug;

    if (invitationAwaitingPayment(inserted)) {
      awaitingPayment = true;
      _draft.isPublished = false;
      notifyListeners();
      return (slug: slug, awaitingPayment: true);
    }

    // السيرفر هو اللي يحدد باقة الدعوة (باقة الشريك، أو اللي يحددها الأدمن)،
    // فنعتمد قيمته قبل توليد صفحة الضيف عشان تطلع بحدود الباقة الصحيحة.
    awaitingPayment = false;
    var serverTier = inserted['plan_tier'] as String?;
    // السيرفر يحط دعوة الأدمن الجديدة على المجانية (trigger الحماية)، فكانت
    // صفحتها تنرفع بحدود المجانية وتختفي منها مميزات مثل زر PDF وأشكال
    // الأقسام. نفتحها بأعلى باقة بنفس دالة شاشة "بانتظار الدفع" قبل التوليد.
    if (asAdmin && (serverTier == null || serverTier == 'free') && referenceCode != null) {
      await supabase.rpc('admin_open_invitation', params: {
        'p_reference_code': referenceCode,
        'p_plan_tier': 'professional',
      });
      serverTier = 'professional';
    }
    if (serverTier != null && serverTier != planTier) {
      planTier = serverTier;
    }
    await loadPlanLimits();

    // الصفحة أول، وبعدين علامة «منشورة» (ونحفظ معها روابط الوسائط المرفوعة).
    await _publishHtmlSnapshot();
    await _markPublished(false);

    notifyListeners();

    return (slug: slug, awaitingPayment: false);
  }

  /// يكتب علامة «منشورة» بعد ما ترتفع صفحة الضيف. [already] = مكتوبة من قبل.
  Future<void> _markPublished(bool already) async {
    _draft.isPublished = true;
    if (already) return;
    try {
      await supabase.from('invitations').update({'draft_json': _draft.toJson()}).eq('id', editingInvitationId!);
    } catch (_) {
      _draft.isPublished = false;
      rethrow;
    }
  }

  /// يولّد صفحة الـ HTML الثابتة من [_draft] الحالي ويرفعها لباكت
  /// invitations-html باسم `{slug}.html` (upsert - يستبدل القديم لو موجود).
  /// يتطلب إن [_draft.slug] معبّى مسبقاً (بعد الإدراج/عند التعديل).
  Future<void> _publishHtmlSnapshot() async {
    // planLimits هنا هي حدود باقة صاحب الدعوة الفعلية (محمّلة مسبقاً بهذا
    // الـ Provider) - هذا ما يفرض العلامة المائية/قيود المعرض/العداد
    // الثابت... إلخ فعلياً على صفحة الدعوة المنشورة اللي يفتحها الضيف.
    final html = await generateInvitationHtml(_draft, limits: planLimits);
    final bytes = Uint8List.fromList(utf8.encode(html));
    await StorageService.uploadHtmlBySlug(bytes, _draft.slug!);
  }

  /// يمرّ على كل حقول الوسائط بالدعوة، ويرفع فعلياً لـ Supabase أي ملف لسه
  /// محلي بس (blob:)، ويستبدل قيمته برابط Supabase الدائم. يُستدعى تلقائياً
  /// من [publish] ومن TemplateProvider.saveDraftAsTemplate قبل الحفظ الفعلي.
  Future<void> resolvePendingUploads() async {
    Future<void> resolveField(String? Function() get, void Function(String) set) async {
      final value = get();
      if (PendingUploadCache.isPending(value)) {
        set(await PendingUploadCache.resolve(value!));
      }
    }

    await resolveField(() => _draft.coverImagePath, (v) => _draft.coverImagePath = v);
    await resolveField(() => _draft.backgroundImagePath, (v) => _draft.backgroundImagePath = v);
    await resolveField(() => _draft.revealVideoPath, (v) => _draft.revealVideoPath = v);
    await resolveField(() => _draft.gateImagePath, (v) => _draft.gateImagePath = v);
    await resolveField(() => _draft.backgroundAudioPath, (v) => _draft.backgroundAudioPath = v);
    await resolveField(() => _draft.fallingParticleImagePath, (v) => _draft.fallingParticleImagePath = v);

    for (var i = 0; i < _draft.galleryImagePaths.length; i++) {
      final value = _draft.galleryImagePaths[i];
      if (PendingUploadCache.isPending(value)) {
        _draft.galleryImagePaths[i] = await PendingUploadCache.resolve(value);
      }
    }

    for (var i = 0; i < _draft.slideshowImagePaths.length; i++) {
      final value = _draft.slideshowImagePaths[i];
      if (PendingUploadCache.isPending(value)) {
        _draft.slideshowImagePaths[i] = await PendingUploadCache.resolve(value);
      }
    }

    for (final key in _draft.sectionBackgroundImage.keys.toList()) {
      final value = _draft.sectionBackgroundImage[key];
      if (PendingUploadCache.isPending(value)) {
        _draft.sectionBackgroundImage[key] = await PendingUploadCache.resolve(value!);
      }
    }

    for (final overlay in _draft.overlayElements) {
      if (PendingUploadCache.isPending(overlay.imagePath)) {
        overlay.imagePath = await PendingUploadCache.resolve(overlay.imagePath!);
      }
    }

    notifyListeners();
  }

  //حذف دعوه
  /// يحذف دعوة بكل أصولها المرفوعة (صور/فيديو/صوت) من التخزين، ثم صف
  /// الدعوة نفسه من قاعدة البيانات.
  ///
  /// **تصحيح خطأ جوهري:** كانت هذي الدالة تحذف أصول [_draft] الحالي
  /// المحمَّل بمزوّد التصميم (أياً كان وقتها - غالباً دعوة فاضية جديدة أو
  /// دعوة أخرى مختلفة تماماً)، مو أصول الدعوة [invitationId] المطلوب حذفها
  /// فعلاً. يعني حذف دعوة من شاشة "دعواتي" مباشرة (بدون فتحها بالتصميم
  /// أولاً) كان يحذف صف قاعدة البيانات بس، ويسيب كل صورها وفيديوهاتها
  /// وصوتها يتيمة بالتخزين للأبد (خصوصاً الدعوات المعلَّقة بانتظار تأكيد
  /// الدفع - أكثر حالة يُحذف منها بدون فتح المحرر أصلاً).
  ///
  /// الحل: يُمرَّر [invitationRow] (صف الدعوة كما يُقرأ من جدول
  /// invitations، وتحديداً عمود draft_json) من المستدعي، فتُحلَّل أصولها
  /// الحقيقية منه بغض النظر عمّا هو محمَّل حالياً بـ[_draft]. لو ما
  /// انمرَّر (أو فشل تحليله)، ترجع الدالة لسلوكها القديم (أصول [_draft])
  /// كخط دفاع أخير - أفضل من رمي استثناء يمنع حذف صف القاعدة بالكامل.
  Future<void> deleteInvitation(String invitationId, {Map<String, dynamic>? invitationRow}) async {
    Future<void> deleteIfExists(String? url, String bucket) async {
      if (url == null || url.isEmpty) return;

      try {
        await StorageService.deletePublicUrl(
          url,
          bucket: bucket,
        );
      } catch (_) {}
    }

    InvitationDraft assetsSource = _draft;
    final rawDraftJson = invitationRow?['draft_json'];
    if (rawDraftJson is Map) {
      try {
        assetsSource = InvitationDraft.fromJson(Map<String, dynamic>.from(rawDraftJson));
      } catch (_) {
        // فشل تحليل draft_json (بنية قديمة/معطوبة) - نكمل بأصول _draft
        // الحالية كخط دفاع أخير بدل إيقاف الحذف بالكامل.
      }
    }

    // الملفات اللي تخص هذي الدعوة بس (مو مستخدمة بقالب أو دعوة ثانية أو
    // من الأصوات الجاهزة) - تحددها قاعدة البيانات بعد تحديث الأمان. لازم
    // نسألها قبل حذف الصف. لو الدالة مو موجودة لسه، نرجع للطريقة القديمة.
    List<String>? privateMedia;
    try {
      final result = await supabase.rpc(
        'owner_invitation_private_media',
        params: {'p_invitation_id': invitationId},
      );
      if (result is List) {
        privateMedia = result.whereType<String>().toList();
      }
    } catch (_) {
      privateMedia = null;
    }

    // صفحة الدعوة نفسها: نحذفها قبل الصف عشان رابطها يوقف عند الضيوف
    // (صلاحية الحذف تتأكد إن الدعوة لك، فلازم الصف يكون لسه موجود).
    final slug = (invitationRow?['slug'] as String?) ??
        (editingInvitationId == invitationId ? _draft.slug : null);
    if (slug != null && slug.isNotEmpty) {
      try {
        await supabase.storage.from('invitations-html').remove(['$slug.html']);
      } catch (_) {}
    }

    await supabase
        .from('invitations')
        .delete()
        .eq('id', invitationId);

    if (privateMedia != null) {
      for (final url in privateMedia) {
        final bucket = _mediaBucketOf(url);
        if (bucket != null) await deleteIfExists(url, bucket);
      }
      return;
    }

    await deleteIfExists(assetsSource.coverImagePath, 'covers');
    await deleteIfExists(assetsSource.backgroundImagePath, 'covers');
    await deleteIfExists(assetsSource.revealVideoPath, 'videos');
    await deleteIfExists(assetsSource.backgroundAudioPath, 'audio');
    await deleteIfExists(assetsSource.fallingParticleImagePath, 'covers');

    for (final image in assetsSource.galleryImagePaths) {
      await deleteIfExists(image, 'covers');
    }

    for (final image in assetsSource.slideshowImagePaths) {
      await deleteIfExists(image, 'covers');
    }

    for (final image in assetsSource.sectionBackgroundImage.values) {
      await deleteIfExists(image, 'covers');
    }

    for (final overlay in assetsSource.overlayElements) {
      if (overlay.imagePath != null) {
        await deleteIfExists(overlay.imagePath!, 'covers');
      }
    }
  }

  /// اسم الـ bucket من رابط ملف (R2 أو Supabase)، أو null لو مو معروف.
  static String? _mediaBucketOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final segs = uri.pathSegments;
    String? bucket;
    final i = segs.indexOf('public');
    if (uri.host.endsWith('supabase.co') && i >= 0 && i + 1 < segs.length) {
      bucket = segs[i + 1];
    } else if (segs.isNotEmpty) {
      bucket = segs.first;
    }
    const allowed = {'covers', 'videos', 'audio'};
    return allowed.contains(bucket) ? bucket : null;
  }
}