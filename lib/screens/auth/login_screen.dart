import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent, AuthState;
import '../../providers/auth_provider.dart';
import '../../providers/template_provider.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/shimmer_gold_button.dart';
import '../main_shell.dart';

/// شاشة تسجيل الدخول وإنشاء حساب جديد (بريد إلكتروني وكلمة مرور عبر Supabase).
/// تُستخدم قبل أي عملية تتطلب مستخدم مسجّل: حفظ قالب، نشر دعوة، أو دخول لوحة الأدمن.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignUpMode = false;
  bool _obscurePassword = true;

  StreamSubscription<AuthState>? _oauthAuthSub;
  // يمنع محاولة الانتقال مرتين (مرة من _submit ومرة من هذا المستمع) لو
  // الاثنين لاحظا نفس تسجيل الدخول بفارق أجزاء من الثانية.
  bool _hasNavigatedAfterAuth = false;

  @override
  void initState() {
    super.initState();
    // على الويب، الرجوع من صفحة موافقة جوجل/آبل يعيد تحميل الصفحة كاملة
    // (Uri.base يتغيّر لـ /app/) فالتطبيق يُقلع من الصفر مباشرة بالشاشة
    // الرئيسية - ما يحتاج أي كود إضافي هنا.
    // على أندرويد/iOS ما فيه "إعادة إقلاع": التطبيق يرجع من الخلفية عبر
    // رابط عميق (Deep Link) بنفس حالته القديمة، وشاشة تسجيل الدخول تبقى
    // مفتوحة فوق كل شي رغم إن الجلسة نجحت فعلياً. بدون هذا المستمع،
    // المستخدم يكوّن جلسة حقيقية لكن يبقى ظاهرياً "عالق" بشاشة الدخول.
    _oauthAuthSub = supabase.auth.onAuthStateChange.listen((state) {
      if (!mounted || _hasNavigatedAfterAuth) return;
      // حدث تغيير كلمة المرور تتكفّل فيه PasswordRecoveryListener (تفتح
      // شاشة الكلمة الجديدة)، فما نسكّر شاشة الدخول هنا عشانه.
      if (state.event == AuthChangeEvent.passwordRecovery) return;
      if (state.session != null) {
        _hasNavigatedAfterAuth = true;
        _leaveAfterLogin();
      }
    }, onError: (_) {});
  }

  /// بعد نجاح الدخول: نعيد تحميل القوالب (عشان تظهر "قوالبي الخاصة")، ثم
  /// نرجع للشاشة اللي فتحت شاشة الدخول لو فيه وحدة (مثلاً شاشة التصميم وقت
  /// "نشر الدعوة" - تكمل النشر مباشرة بدل ما يضيع التصميم). لو ما فيه شاشة
  /// قبلها نفتح معرض القوالب.
  void _leaveAfterLogin() {
    context.read<TemplateProvider>().loadTemplates();
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MainShell()),
          (route) => false,
    );
  }

  /// يبدأ الدخول عبر جوجل، ولو فشل يعرض السبب بدل ما يبان الزر وكأنه ما يسوي شي.
  Future<void> _startGoogleSignIn(AuthProvider auth) async {
    await auth.signInWithGoogle();
    if (!mounted) return;
    final message = auth.errorMessage;
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// «نسيت كلمة المرور»: نافذة صغيرة تاخذ البريد وترسل رابط التغيير.
  Future<void> _openForgotPassword() async {
    final auth = context.read<AuthProvider>();
    auth.errorMessage = null;
    final emailController = TextEditingController(text: _emailController.text.trim());
    final formKey = GlobalKey<FormState>();
    final sent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final busy = auth.isLoading;
            Future<void> send() async {
              if (!formKey.currentState!.validate()) return;
              setDialogState(() {});
              final ok = await auth.sendPasswordReset(emailController.text);
              if (!dialogContext.mounted) return;
              if (ok) {
                Navigator.of(dialogContext).pop(true);
              } else {
                setDialogState(() {});
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('نسيت كلمة المرور؟', textAlign: TextAlign.center),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'اكتب بريدك ونرسل لك رابط تختار منه كلمة مرور جديدة.',
                      style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autofocus: emailController.text.isEmpty,
                      decoration: _fieldDecoration(label: 'البريد الإلكتروني', icon: Icons.alternate_email_rounded),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'أدخل البريد الإلكتروني';
                        if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(t)) return 'بريد إلكتروني غير صالح';
                        return null;
                      },
                      onFieldSubmitted: (_) => busy ? null : send(),
                    ),
                    if (!busy && auth.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        auth.errorMessage!,
                        style: const TextStyle(color: AppColors.mulberryDeep, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
              actionsAlignment: MainAxisAlignment.center,
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.mulberry),
                  onPressed: busy ? null : send,
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('أرسل الرابط'),
                ),
              ],
            );
          },
        );
      },
    );
    // نمسح أي رسالة خطأ من النافذة عشان ما تظهر بمكان ثاني.
    auth.errorMessage = null;
    emailController.dispose();
    if (!mounted || sent != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'إذا البريد مسجّل عندنا بيوصلك رابط تغيير كلمة المرور خلال دقائق. '
          'لو ما لقيته شيّك على الرسائل غير المرغوبة (Spam)',
        ),
        duration: Duration(seconds: 7),
      ),
    );
  }

  @override
  void dispose() {
    _oauthAuthSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final success = _isSignUpMode
        ? await auth.signUp(email: email, password: password)
        : await auth.signIn(email: email, password: password);

    if (!context.mounted) return;

    if (success) {
      // إذا اتنشأ الحساب لكن ما فيه جلسة دخول فعلية بعد، يعني Supabase يتطلب
      // تأكيد البريد الإلكتروني أولاً - ننبّه المستخدم بدل ما نغلق الشاشة بصمت
      if (_isSignUpMode && supabase.auth.currentSession == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إنشاء الحساب. تحقق من بريدك الإلكتروني واضغط رابط التفعيل قبل تسجيل الدخول'),
            duration: Duration(seconds: 5),
          ),
        );
        return;
      }
      // بعد نجاح تسجيل الدخول نروح دايمًا لمعرض القوالب مباشرة، ونمسح أي
      // شاشات سابقة من الـ stack (بما فيها شاشة الدخول نفسها) عشان زر
      // الرجوع ما يرجّع المستخدم لشاشة تسجيل الدخول بالغلط.
      // الفحص هنا يمنع محاولة انتقال ثانية لو المستمع بـ initState (فوق)
      // كان أسرع وانتقل أصلاً لنفس السبب (onAuthStateChange تُطلق لكل
      // أنواع تسجيل الدخول، مو بس جوجل/آبل).
      if (_hasNavigatedAfterAuth) return;
      _hasNavigatedAfterAuth = true;
      _leaveAfterLogin();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? 'تعذّر تسجيل الدخول')),
      );
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final radius = BorderRadius.circular(14);
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.blueDeep.withOpacity(0.55), size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.pageBg,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.mulberry, width: 1.6), 
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.mulberryDeep, width: 1.2), 
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/homescreen.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        width: double.infinity,
        height: double.infinity,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
                  decoration: BoxDecoration(
                    // شبه-زجاجي خفيف: شفافية + ظل بس بدون BackdropFilter
                    // عشان ما نثقّل السحب أثناء التمرير أو فتح الكيبورد
                    color: Colors.white.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.mulberry.withOpacity(0.35)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.mulberryDeep.withOpacity(0.14),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // شعار مصغّر بدل ما تفتح الشاشة على نص مباشرة
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [AppColors.mulberry, AppColors.mulberryDeep],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.mulberry.withOpacity(0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.mail_lock_rounded, color: Colors.white, size: 26),
                          ),
                        ),
                        const SizedBox(height: 18),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Text(
                            _isSignUpMode ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                            key: ValueKey(_isSignUpMode),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.blueDeep,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isSignUpMode
                              ? 'خطوة وحدة تفصلك عن دعواتك'
                              : 'حيّاك الله من جديد، أدخل بياناتك ونكمل',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                        ),
                        const SizedBox(height: 26),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textDirection: TextDirection.ltr,
                          decoration: _fieldDecoration(label: 'البريد الإلكتروني', icon: Icons.alternate_email_rounded),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'أدخل البريد الإلكتروني';
                            if (!v.contains('@')) return 'بريد إلكتروني غير صالح';
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          // مهم: key مرتبط بحالة الإخفاء عشان فلاتر يعيد بناء
                          // EditableText من الصفر بدل ما يحاول يحدّثه حيّ - في
                          // Flutter Web فيه Bug معروف يطيح بالتطبيق (null is not
                          // a subtype of bool) لما obscureText يتغيّر على نفس
                          // الـ instance وهو مركّز عليه المستخدم.
                          key: ValueKey('password_field_$_obscurePassword'),
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textDirection: TextDirection.ltr,
                          decoration: _fieldDecoration(
                            label: 'كلمة المرور',
                            icon: Icons.lock_outline_rounded,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.length < 6) return 'كلمة المرور 6 أحرف على الأقل';
                            return null;
                          },
                        ),
                        if (!_isSignUpMode)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: auth.isLoading ? null : _openForgotPassword,
                              child: const Text(
                                'نسيت كلمة المرور؟',
                                style: TextStyle(fontSize: 13, color: AppColors.mulberryDeep, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        SizedBox(height: _isSignUpMode ? 22 : 10),
                        ShimmerGoldButton(
                          label: _isSignUpMode ? 'إنشاء الحساب' : 'دخول',
                          loading: auth.isLoading,
                          expand: true,
                          onPressed: auth.isLoading ? null : () => _submit(context),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: auth.isLoading
                              ? null
                              : () => setState(() => _isSignUpMode = !_isSignUpMode),
                          child: Text(
                            _isSignUpMode
                                ? 'لديك حساب بالفعل؟ سجّل الدخول'
                                : 'ما عندك حساب؟ أنشئ واحد الآن',
                            style: const TextStyle(color: AppColors.mulberryDeep, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(child: Divider(color: AppColors.line)),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Text('أو', style: TextStyle(color: AppColors.textMuted)),
                            ),
                            Expanded(child: Divider(color: AppColors.line)),
                          ],
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            side: const BorderSide(color: AppColors.line, width: 1.2),
                            foregroundColor: AppColors.ink,
                          ),
                          onPressed: auth.isLoading ? null : () => _startGoogleSignIn(auth),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // حرف G ملوّن بسيط بدل الأيقونة الافتراضية الكبيرة - بدون أي أصول إضافية
                              const Text(
                                'G',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF4285F4),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text('المتابعة عبر جوجل', style: TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                        // زر آبل مخفي (يحتاج اشتراك Apple Developer). لإرجاعه:
                        // AuthProvider.appleSignInEnabled = true.
                        if (AuthProvider.appleSignInEnabled) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              side: const BorderSide(color: AppColors.line, width: 1.2),
                              foregroundColor: AppColors.ink,
                            ),
                            onPressed: auth.isLoading ? null : () => auth.signInWithApple(),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.apple_rounded, size: 21, color: Colors.black),
                                SizedBox(width: 10),
                                Text('المتابعة عبر آبل', style: TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        // مخرج من الشاشة: بعد تسجيل الخروج ما كان فيه طريقة للرجوع للقوالب.
                        TextButton(
                          onPressed: () {
                            if (Navigator.canPop(context)) {
                              Navigator.pop(context);
                              return;
                            }
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(builder: (_) => const MainShell()),
                              (route) => false,
                            );
                          },
                          child: Text(
                            Navigator.canPop(context) ? 'رجوع' : 'تصفّح القوالب بدون حساب',
                            style: const TextStyle(color: AppColors.textSoft, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}