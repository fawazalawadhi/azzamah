import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_config.dart';

/// يدير حالة تسجيل الدخول (بريد إلكتروني وكلمة مرور عبر Supabase Auth).
/// أي شاشة تحتاج تعرف هل يوجد مستخدم مسجّل دخول، معرّفه، أو هل هو أدمن،
/// تستخدم هذا الـ Provider بدل التعامل مع Supabase مباشرة.
class AuthProvider extends ChangeNotifier {
  AuthProvider() {
    _authSub = supabase.auth.onAuthStateChange.listen((_) => _loadProfileRole());
    _loadProfileRole();
  }

  late final StreamSubscription<AuthState> _authSub;

  String _role = 'user';
  bool isLoading = false;

  /// بيانات الشراكة لو هذا الحساب شريك (محل متفق معه)، null للحساب العادي.
  /// تُقرأ من دالة partner_my_status (ملف security-fix/phase9_partners.sql).
  PartnerStatus? partner;
  bool get isPartner => partner != null;
  String? errorMessage;

  /// وجهة الرجوع بعد تسجيل الدخول عبر جوجل/آبل.
  /// - ويب: نفس السلوك القديم بالضبط (https://azzamah.com/app/).
  /// - أندرويد/iOS: Uri.base.origin ما يصلح (مو رابط ويب)، فنستخدم رابط
  ///   عميق (Custom URL Scheme) يفتح التطبيق نفسه بعد الموافقة - مسجّل
  ///   بـ AndroidManifest.xml، ولازم يُضاف بنفس الشكل بقائمة Redirect URLs
  ///   بلوحة Supabase (Authentication > URL Configuration).
  static const String _mobileRedirect = 'azzamah://login-callback/';
  String get _oauthRedirect => kIsWeb ? '${Uri.base.origin}/app/' : _mobileRedirect;

  User? get currentUser => supabase.auth.currentUser;
  String? get userId => currentUser?.id;
  bool get isLoggedIn => currentUser != null;
  bool get isAdmin => isLoggedIn && _role == 'admin';

  /// يقرأ صلاحية المستخدم (user/admin) من جدول profiles بعد كل تغيّر بحالة الدخول.
  /// لو الصف غير موجود (مثلاً فشل الـ trigger التلقائي وقت التسجيل)، ننشئه بأنفسنا
  /// كحل احتياطي بدل ما نعتمد بالكامل على الـ trigger.
  Future<void> _loadProfileRole() async {
    if (currentUser == null) {
      _role = 'user';
      partner = null;
      notifyListeners();
      return;
    }
    await refreshPartnerStatus(notify: false);
    try {
      final row = await supabase
          .from('profiles')
          .select('role')
          .eq('id', currentUser!.id)
          .maybeSingle();
      if (row == null) {
        // الصف مفقود (فشل الـ trigger التلقائي) - ننشئه بأنفسنا كحل احتياطي
        await supabase.from('profiles').insert({'id': currentUser!.id, 'email': currentUser!.email});
        _role = 'user';
      } else {
        _role = row['role'] as String? ?? 'user';
      }
    } catch (_) {
      _role = 'user';
    }
    notifyListeners();
  }

  /// يعيد قراءة حالة الشراكة (العدد المستخدم يتغيّر بعد كل نشر). لو ملف
  /// SQL الخاص بالشركاء لسه ما انشغّل، الدالة غير موجودة فنعتبر الحساب عادي.
  Future<void> refreshPartnerStatus({bool notify = true}) async {
    if (currentUser == null) {
      partner = null;
    } else {
      try {
        final rows = await supabase.rpc('partner_my_status');
        final list = (rows as List).cast<Map<String, dynamic>>();
        partner = list.isEmpty ? null : PartnerStatus.fromJson(list.first);
      } catch (_) {
        partner = null;
      }
    }
    if (notify) notifyListeners();
  }

  Future<bool> signIn({required String email, required String password}) {
    return _run(() async {
      await supabase.auth.signInWithPassword(email: email, password: password);
    });
  }

  Future<bool> signUp({required String email, required String password}) {
    return _run(() async {
      await supabase.auth.signUp(email: email, password: password);
    });
  }

  /// يبدأ تسجيل دخول عبر جوجل. على الويب هذا يوجّه المتصفح كامل لصفحة موافقة
  /// جوجل ثم يرجّعه للتطبيق تلقائياً - onAuthStateChange بالأعلى يلتقط
  /// الجلسة الجديدة ويحدّث الصلاحية بمجرد ما يرجع المستخدم.
  ///
  /// ⚠️ إصلاح مهم: تطبيق فلاتر مبني دائماً على base-href=/app/ (راجع
  /// build_hosting.sh) - يعني هو موجود فعلياً بس على azzamah.com/app/،
  /// والصفحة الرئيسية azzamah.com/ هي صفحة تسويقية ثابتة منفصلة تماماً
  /// (بدون أي عميل Supabase). كنا نستخدم Uri.base.origin وهذا يرجع
  /// "https://azzamah.com" فقط بدون "/app/" - فجوجل يرجّع المستخدم بعد
  /// الموافقة لصفحة الهوم التسويقية الثابتة بدل تطبيق فلاتر، فالجلسة
  /// الجديدة (access_token بالرابط) توصل مكان ما فيه أحد يقرأها، وتبدو
  /// للمستخدم إنها "ما سجّلت دخول" فعلياً رغم إن جوجل نفسها نجحت.
  /// الحل: نحدد الوجهة صراحة على /app/ دائماً - نفس نقطة الدخول الوحيدة
  /// للتطبيق بكل مساراته (تصميم، تذكرة ضيف، بوابة حارس، كلها تحت /app/).
  Future<void> signInWithGoogle() async {
    errorMessage = null;
    notifyListeners();
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _oauthRedirect,
      );
    } catch (e) {
      // نطبع تفاصيل الخطأ الفعلية بالكونسول (بدل تجاهلها بالكامل) عشان
      // يسهل تشخيص أي مشكلة إعداد لاحقة (مثلاً Redirect URL غير مضاف
      // بلوحة Supabase، أو Client ID خاطئ بجوجل).
      // ignore: avoid_print
      print('signInWithGoogle failed: $e');
      errorMessage = 'تعذّر بدء تسجيل الدخول عبر جوجل، حاول مرة أخرى';
      notifyListeners();
    }
  }

  /// يبدأ تسجيل دخول عبر آبل (Sign in with Apple)، بنفس منطق جوجل بالضبط:
  /// إعادة توجيه المتصفح لصفحة موافقة آبل ثم رجوعه لـ /app/ حيث يلتقط
  /// onAuthStateChange الجلسة الجديدة تلقائياً.
  ///
  /// ⚠️ يتطلب إعداد مسبق بلوحة Supabase (Authentication > Providers > Apple):
  /// Services ID + Team ID + Key ID + المفتاح الخاص (.p8) من حساب Apple
  /// Developer، بالإضافة لإضافة نفس رابط الـ Redirect المستخدم مع جوجل
  /// (https://azzamah.com/app/) ضمن "Return URLs" بإعدادات الـ Services ID
  /// بموقع Apple Developer. بدون هذا الإعداد، الزر سيظهر لكن سيفشل تسجيل
  /// الدخول برسالة خطأ من Supabase.
  Future<void> signInWithApple() async {
    errorMessage = null;
    notifyListeners();
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.apple,
        redirectTo: _oauthRedirect,
      );
    } catch (e) {
      // ignore: avoid_print
      print('signInWithApple failed: $e');
      errorMessage = 'تعذّر بدء تسجيل الدخول عبر آبل، حاول مرة أخرى';
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await supabase.auth.signOut();
    notifyListeners();
  }

  /// رسائل Supabase تجي بالإنجليزي، فنترجم الشائع منها ونعطي رسالة عامة
  /// للباقي بدل ما يشوف المستخدم نص إنجليزي.
  static String _arabicAuthMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    final code = (e.code ?? '').toLowerCase();
    if (code == 'invalid_credentials' || msg.contains('invalid login credentials')) {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة';
    }
    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return 'لم يتم تفعيل البريد بعد. افتح رسالة التفعيل في بريدك ثم سجّل الدخول';
    }
    if (code == 'user_already_exists' || code == 'email_exists' || msg.contains('already registered')) {
      return 'هذا البريد مسجّل من قبل. سجّل الدخول بدلاً من إنشاء حساب';
    }
    if (code == 'weak_password' || msg.contains('password should be')) {
      return 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل';
    }
    if (code == 'over_email_send_rate_limit' || code == 'over_request_rate_limit' || msg.contains('rate limit')) {
      return 'محاولات كثيرة خلال وقت قصير، انتظر قليلاً ثم حاول مرة أخرى';
    }
    if (code == 'validation_failed' || msg.contains('invalid format') || msg.contains('unable to validate email')) {
      return 'صيغة البريد الإلكتروني غير صحيحة';
    }
    return 'تعذّر تسجيل الدخول، تحقق من البيانات والاتصال وحاول مرة أخرى';
  }

  Future<bool> _run(Future<void> Function() action) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      await action();
      isLoading = false;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      isLoading = false;
      errorMessage = _arabicAuthMessage(e);
      notifyListeners();
      return false;
    } catch (_) {
      isLoading = false;
      errorMessage = 'حدث خطأ غير متوقع، حاول مرة أخرى';
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }
}

/// حالة حساب الشريك: الباقة المتفق عليها والحد والمستخدم منه.
class PartnerStatus {
  final String displayName;
  final String planTier;
  final int limit;
  final int used;
  final bool active;

  const PartnerStatus({
    required this.displayName,
    required this.planTier,
    required this.limit,
    required this.used,
    required this.active,
  });

  int get remaining => (limit - used).clamp(0, limit);
  bool get limitReached => used >= limit;

  factory PartnerStatus.fromJson(Map<String, dynamic> j) => PartnerStatus(
        displayName: (j['display_name'] as String?) ?? '',
        planTier: (j['plan_tier'] as String?) ?? 'standard',
        limit: ((j['invitation_limit'] as num?) ?? 0).toInt(),
        used: ((j['used_count'] as num?) ?? 0).toInt(),
        active: (j['active'] as bool?) ?? true,
      );
}
