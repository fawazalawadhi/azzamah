import 'package:flutter/material.dart';
import '../services/supabase_config.dart';
import '../services/guard_offline_cache.dart';
import '../theme/app_theme.dart';
import 'guard_scanner_screen.dart';

/// الصفحة اللي يفتحها حارس القاعة من الرابط اللي يرسله له صاحب الدعوة
/// (azzamah.com/guard أو azzamah.com/guard/CODE إذا كان الرابط يتضمن الرمز).
/// الحارس يدخل الرمز السري الخاص بالدعوة، وإذا كان صحيح يدخل مباشرة
/// لشاشة الماسح المخصصة لهذي الدعوة بس. لا يحتاج حساب أو تسجيل دخول إطلاقاً.
///
/// 🆕 بند 6.1 بالخطة: بعد التحقق من الرمز، نحمّل نسخة كاملة من قائمة
/// الضيوف محلياً على الجهاز (best-effort) عشان لو انقطع النت وقت
/// استقبال الضيوف فعلياً، الماسح يقدر يشتغل من النسخة المحلية. ننصح
/// الحارس يفتح هذي الصفحة ويضغط "تحديث القائمة" وهو متصل بالنت قبل
/// بداية الحفل بوقت كافي - مو لحظة وصول أول ضيف.
class GuardEntryScreen extends StatefulWidget {
  final String? prefilledCode;
  const GuardEntryScreen({super.key, this.prefilledCode});

  @override
  State<GuardEntryScreen> createState() => _GuardEntryScreenState();
}

class _GuardEntryScreenState extends State<GuardEntryScreen> {
  late final TextEditingController _codeController;
  bool _checking = false;
  bool _preloading = false;
  String? _error;
  String? _preloadInfo;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(text: widget.prefilledCode ?? '');
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _preloadOfflineSnapshot(String code) async {
    setState(() { _preloading = true; _preloadInfo = null; });
    final cache = GuardOfflineCache(code);
    try {
      final rows = await supabase.rpc('guard_load_guest_list', params: {'p_guard_code': code}) as List;
      final guests = rows
          .map((r) => GuardGuestSnapshot.fromJson(r as Map<String, dynamic>))
          .toList();
      await cache.replaceSnapshot(guests);
      if (!mounted) return;
      setState(() {
        _preloading = false;
        _preloadInfo = '✓ تم تحميل نسخة الطوارئ (${guests.length} ضيف) — جاهزة حتى لو انقطع النت لاحقاً';
      });
    } catch (_) {
      if (!mounted) return;
      final existing = await cache.loadSnapshot();
      setState(() {
        _preloading = false;
        _preloadInfo = existing.isEmpty
            ? '⚠ تعذّر تحميل نسخة الطوارئ الآن (ولا فيه نسخة قديمة محفوظة)'
            : '⚠ تعذّر التحديث الآن، بس فيه نسخة سابقة محفوظة (${existing.length} ضيف)';
      });
    }
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;

    setState(() { _checking = true; _error = null; });

    try {
      final valid = await supabase.rpc('guard_verify_code', params: {'p_guard_code': code}) as bool;

      if (!mounted) return;

      if (!valid) {
        setState(() { _checking = false; _error = 'الرمز غير صحيح، تأكد منه مع صاحب الدعوة'; });
        return;
      }

      // نظام الباقات (باقة لكل دعوة) - بند 3 بالمرحلة 3 بخطة التنفيذ:
      // guard_verify_code يتحقق من صحة الرمز بس (بدون كشف أي بيانات عن
      // الدعوة، بتصميمه الأصلي بالمرحلة 1 - لا نلمسه). فحص allow_guard_gate
      // يصير هنا بالتطبيق قبل السماح بالدخول لشاشة الماسح أصلاً: نقرأ
      // باقة الدعوة صاحبة هذا الرمز مباشرة (RLS تسمح بقراءة عامة على
      // invitations)، ثم نتحقق من حدود تلك الباقة بجدول plan_limits
      // العام. لو الباقة الحالية ما تسمح ببوابة الحارس (مجانية/أساسية)،
      // نوقف هنا حتى لو الرمز نفسه صحيح - رمز الحارس يبقى موجود دايماً
      // بقاعدة البيانات بغض النظر عن الباقة (قيمة افتراضية بالعمود).
      try {
        final invitationRow = await supabase
            .from('invitations')
            .select('plan_tier')
            .eq('guard_access_code', code)
            .maybeSingle();
        final tier = invitationRow?['plan_tier'] as String? ?? 'free';
        final limitsRow = await supabase.from('plan_limits').select('allow_guard_gate').eq('tier', tier).maybeSingle();
        final allowed = limitsRow?['allow_guard_gate'] as bool? ?? false;
        if (!allowed) {
          if (!mounted) return;
          setState(() {
            _checking = false;
            _error = 'بوابة الحارس غير مفعّلة لهذي الدعوة حالياً — تواصل مع صاحب الدعوة';
          });
          return;
        }
      } catch (_) {
        // فشل فحص الباقة (شبكة مؤقتة مثلاً): الرمز نفسه تحقق منه فعلاً
        // أعلاه بنجاح، فنكمل بدل ما نمنع الحارس من الدخول بسبب لا علاقة
        // له بصحة الرمز - هذا فحص إضافي مو الحماية الوحيدة.
      }

      setState(() => _checking = false);

      // نحمّل نسخة الطوارئ قبل ما ندخل شاشة الماسح (بدون ما نمنع
      // الحارس من الدخول لو فشل التحميل لأي سبب)
      await _preloadOfflineSnapshot(code);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => GuardScannerScreen(guardCode: code)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() { _checking = false; _error = 'تعذّر التحقق من الرمز، تأكد من الاتصال بالإنترنت'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shield_outlined, size: 64, color: AppColors.blueDeep),
                    const SizedBox(height: 16),
                    const Text(
                      'بوابة الحارس',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textDark),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أدخل الرمز السري اللي أرسله لك صاحب الدعوة',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'نصيحة: افتح هذي الصفحة وأنت متصل بالنت قبل الحفل بوقت كافي، '
                        'عشان تتحمّل نسخة احتياطية من قائمة الضيوف تشتغل حتى لو انقطع النت لحظة استقبال الضيوف.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textDark, height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _codeController,
                      textAlign: TextAlign.center,
                      autofocus: true,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 2),
                      decoration: InputDecoration(
                        hintText: 'الرمز السري',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        errorText: _error,
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: (_checking || _preloading) ? null : _submit,
                        child: (_checking || _preloading)
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                                  const SizedBox(width: 10),
                                  Text(_preloading ? 'جاري تحميل نسخة الطوارئ...' : 'جاري التحقق...', style: const TextStyle(fontSize: 14)),
                                ],
                              )
                            : const Text('دخول', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                    if (_preloadInfo != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _preloadInfo!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textDark),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
