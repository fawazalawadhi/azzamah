import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/auth/reset_password_screen.dart';
import '../services/supabase_config.dart';

/// مفاتيح عامة للتنقّل وإظهار الرسائل من خارج الشاشات (يستخدمها
/// PasswordRecoveryListener لأنه يعيش فوق الـ Navigator نفسه).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> appMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// هل فُتح التطبيق من رابط بريد (تفعيل حساب أو تغيير كلمة مرور)؟
/// نقرأ الرابط وقت الإقلاع فقط، قبل ما يمسحه supabase_flutter.
bool openedFromAuthLink(Uri uri) {
  final keys = <String>{
    ...uri.queryParameters.keys,
    ...Uri.splitQueryString(uri.fragment.startsWith('/') ? '' : uri.fragment).keys,
  };
  return keys.contains('code') ||
      keys.contains('access_token') ||
      keys.contains('error') ||
      keys.contains('error_code');
}

/// يلفّ التطبيق كامل ويراقب حالة الدخول:
/// - لما العميل يفتح رابط «تغيير كلمة المرور» من بريده، Supabase يدخّله
///   ويطلق حدث passwordRecovery، فنفتح له شاشة كلمة المرور الجديدة فوراً،
///   أياً كانت الشاشة اللي فتح عليها التطبيق.
/// - لو الرابط منتهي أو مستخدم من قبل، نعرض رسالة واضحة بدل ما يفتح
///   التطبيق وكأن شي ما صار.
class PasswordRecoveryListener extends StatefulWidget {
  final Widget child;
  final bool launchedFromAuthLink;
  const PasswordRecoveryListener({
    super.key,
    required this.child,
    this.launchedFromAuthLink = false,
  });

  @override
  State<PasswordRecoveryListener> createState() => _PasswordRecoveryListenerState();
}

class _PasswordRecoveryListenerState extends State<PasswordRecoveryListener> {
  StreamSubscription<AuthState>? _sub;
  bool _resetScreenOpen = false;
  bool _linkErrorShown = false;

  @override
  void initState() {
    super.initState();
    _sub = supabase.auth.onAuthStateChange.listen(_onAuthState, onError: _onAuthError);
  }

  void _onAuthState(AuthState state) {
    if (state.event != AuthChangeEvent.passwordRecovery || _resetScreenOpen) return;
    _resetScreenOpen = true;
    // ننتظر أول إطار عشان الـ Navigator يكون جاهز لو الحدث وصل وقت الإقلاع.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final nav = appNavigatorKey.currentState;
      if (nav == null) {
        _resetScreenOpen = false;
        return;
      }
      await nav.push(MaterialPageRoute(builder: (_) => const ResetPasswordScreen()));
      _resetScreenOpen = false;
    });
  }

  void _onAuthError(Object error) {
    // نعرض الرسالة فقط لما التطبيق انفتح من رابط بريد (ويب)، عشان أخطاء
    // ثانية بالخلفية (تجديد جلسة مثلاً) ما تطلع للعميل كرسائل مربكة.
    if (!kIsWeb || !widget.launchedFromAuthLink || _linkErrorShown) return;
    if (error is AuthRetryableFetchException) return;
    _linkErrorShown = true;
    final expired = error is AuthException &&
        ('${error.statusCode} ${error.code} ${error.message}').toLowerCase().contains('expired');
    final text = expired
        ? 'الرابط انتهت صلاحيته أو انستخدم قبل. سجّل دخولك، ولو نسيت كلمة المرور اطلب رابط جديد'
        : 'ما قدرنا نكمل من الرابط. سجّل دخولك، ولو نسيت كلمة المرور اطلب رابط جديد';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 7)),
      );
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
