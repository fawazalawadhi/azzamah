import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/shimmer_gold_button.dart';

/// شاشة «كلمة مرور جديدة»: تنفتح تلقائياً لما العميل يضغط رابط تغيير كلمة
/// المرور من بريده (راجع PasswordRecoveryListener). الرابط نفسه يدخّله
/// حسابه مؤقتاً، وهنا يختار كلمة جديدة تنحفظ للحساب.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.updatePassword(_passwordController.text);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('تم تغيير كلمة المرور، وأنت الحين داخل حسابك')),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? 'تعذّر حفظ كلمة المرور، حاول مرة أخرى')),
      );
    }
  }

  InputDecoration _decoration(String label, {Widget? suffix}) {
    final radius = BorderRadius.circular(14);
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(Icons.lock_outline_rounded, color: AppColors.blueDeep.withOpacity(0.55), size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.pageBg,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: AppColors.line)),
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
    final eye = IconButton(
      icon: Icon(
        _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
        size: 20,
        color: AppColors.textMuted,
      ),
      onPressed: () => setState(() => _obscure = !_obscure),
    );

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(image: AssetImage('assets/images/homescreen.jpg'), fit: BoxFit.cover),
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
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
                  decoration: BoxDecoration(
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
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [AppColors.mulberry, AppColors.mulberryDeep],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: const Icon(Icons.key_rounded, color: Colors.white, size: 26),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'كلمة مرور جديدة',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.blueDeep),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'اختر كلمة مرور جديدة لحسابك، وبعدها تدخل فيها من أي جهاز',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          // نفس سبب key بشاشة الدخول: تبديل obscureText على نفس
                          // الحقل يطيّح Flutter Web.
                          key: ValueKey('new_password_$_obscure'),
                          controller: _passwordController,
                          obscureText: _obscure,
                          textDirection: TextDirection.ltr,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: _decoration('كلمة المرور الجديدة', suffix: eye),
                          validator: (v) {
                            if (v == null || v.length < 6) return 'كلمة المرور 6 أحرف على الأقل';
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: ValueKey('confirm_password_$_obscure'),
                          controller: _confirmController,
                          obscureText: _obscure,
                          textDirection: TextDirection.ltr,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: _decoration('أعد كتابة كلمة المرور'),
                          validator: (v) {
                            if (v != _passwordController.text) return 'الكلمتين مو متطابقتين';
                            return null;
                          },
                          onFieldSubmitted: (_) => auth.isLoading ? null : _save(),
                        ),
                        const SizedBox(height: 22),
                        ShimmerGoldButton(
                          label: 'حفظ كلمة المرور',
                          loading: auth.isLoading,
                          expand: true,
                          onPressed: auth.isLoading ? null : _save,
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: auth.isLoading ? null : () => Navigator.of(context).pop(),
                          child: const Text(
                            'لاحقاً',
                            style: TextStyle(color: AppColors.mulberryDeep, fontWeight: FontWeight.w600),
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
