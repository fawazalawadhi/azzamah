import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// الصفحة اللي يفتحها الضيف من رابطه الخاص (azzamah.com/g/TOKEN - رابط
/// قصير نظيف بدون /app/، يعتمد على rewrite بـ firebase.json يوجّهه
/// لـ /app/index.html، عشان أصول Flutter المبنية بـ --base-href=/app/
/// تشتغل صح حتى لو الصفحة انفتحت من مسار /g/ مباشرة).
/// تعرض له باركوده الشخصي، وتسمح له فقط بتقليل عدد المرافقين (ولا يمكن زيادته).
class GuestTicketScreen extends StatefulWidget {
  final String token;

  const GuestTicketScreen({
    super.key,
    required this.token,
  });

  @override
  State<GuestTicketScreen> createState() => _GuestTicketScreenState();
}

class _GuestTicketScreenState extends State<GuestTicketScreen> {
  bool _loading = true;
  bool _notFound = false;

  Map<String, dynamic>? _guest;

  int _selectedCount = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // دالة guest_get_ticket (المرحلة 2 من إصلاحات الأمان): ترجع بيانات
      // هذي التذكرة بس، بدل قراءة جدول الضيوف مباشرة.
      final rows = await supabase.rpc('guest_get_ticket', params: {'p_token': widget.token}) as List;
      final row = rows.isEmpty ? null : rows.first as Map<String, dynamic>;

      if (!mounted) return;

      if (row == null) {
        setState(() {
          _notFound = true;
          _loading = false;
        });
        return;
      }

      setState(() {
        _guest = row;
        _selectedCount = row['remaining_count'] as int;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _notFound = true;
        _loading = false;
      });
    }
  }

  Future<void> _confirmReduce() async {
    // صفر = اعتذار، والتذكرة ما ترجع بعده: نتأكد أول (نفس صفحة /g).
    if (_selectedCount == 0) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('ما راح تحضرون؟'),
          content: const Text('التذكرة بتوقف وما ترجع.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _saving = true);

    try {
      await supabase.rpc(
        'guest_reduce_remaining',
        params: {
          'p_token': widget.token,
          'p_new_count': _selectedCount,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم التحديث ✓'),
          ),
        );
      }

      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّر الحفظ، حاول مرة أخرى'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// خلفية موحّدة مع بقية شاشات التطبيق (تسجيل الدخول / معرض القوالب) -
  /// نفس الصورة، بلا أي تحميل إضافي، مع طبقة تعتيم بيضاء خفيفة فوقها
  /// تضمن تباين كافٍ للنص والباركود بدون ما تخفي الخلفية تمامًا.
  Widget _background() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/images/homescreen.jpg', fit: BoxFit.cover),
        Container(color: Colors.white.withOpacity(0.55)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            _background(),
            const Center(child: CircularProgressIndicator(color: AppColors.gold)),
          ],
        ),
      );
    }

    if (_notFound) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            _background(),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _GlassCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link_off_rounded, size: 40, color: AppColors.maroon.withOpacity(0.5)),
                      const SizedBox(height: 12),
                      const Text(
                        'هذا الرابط غير صحيح أو منتهي.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final guest = _guest!;
    final allowed = guest['allowed_count'] as int;
    final remaining = guest['remaining_count'] as int;
    final usedUp = remaining == 0;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _background(),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: _GlassCard(
                    child: Column(
                      children: [
                        // شارة صغيرة فوق الاسم - تفصيلة ترحيبية بسيطة
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [AppColors.gold, AppColors.goldDeep]),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: const Text(
                            'بطاقة دعوة',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          guest['guest_name'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: usedUp ? AppColors.mulberryDeep.withOpacity(0.1) : AppColors.gold.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            usedUp ? 'تم استخدام هذا الباركود بالكامل' : 'الحد الأقصى المسموح: $allowed',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: usedUp ? AppColors.mulberryDeep : AppColors.maroon,
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        Opacity(
                          opacity: usedUp ? 0.35 : 1,
                          child: Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.gold.withOpacity(0.35)),
                              boxShadow: [
                                BoxShadow(color: AppColors.maroon.withOpacity(0.12), blurRadius: 18, offset: const Offset(0, 8)),
                              ],
                            ),
                            child: QrImageView(
                              data: widget.token,
                              size: 210,
                              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF1C1C1C)),
                              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF1C1C1C)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.qr_code_scanner_rounded, size: 15, color: Colors.black.withOpacity(0.4)),
                            const SizedBox(width: 6),
                            Text(
                              'أظهر هذا الباركود عند البوابة',
                              style: TextStyle(fontSize: 12, color: Colors.black.withOpacity(0.45)),
                            ),
                          ],
                        ),
                        if (!usedUp) ...[
                          const SizedBox(height: 28),
                          Divider(color: Colors.black.withOpacity(0.06)),
                          const SizedBox(height: 18),
                          Text(
                            'كم عدد الحضور فعلياً؟',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black.withOpacity(0.7)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '(يمكنك التقليل فقط)',
                            style: TextStyle(fontSize: 11.5, color: Colors.black.withOpacity(0.4)),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _StepperButton(
                                icon: Icons.remove_rounded,
                                onPressed: _selectedCount > 0 ? () => setState(() => _selectedCount--) : null,
                              ),
                              Container(
                                width: 64,
                                alignment: Alignment.center,
                                child: Text(
                                  '$_selectedCount',
                                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.maroon),
                                ),
                              ),
                              _StepperButton(
                                icon: Icons.add_rounded,
                                onPressed: _selectedCount < remaining ? () => setState(() => _selectedCount++) : null,
                              ),
                            ],
                          ),
                          if (_selectedCount != remaining) ...[
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [AppColors.goldDeep, AppColors.gold]),
                                  borderRadius: BorderRadius.circular(100),
                                  boxShadow: [
                                    BoxShadow(color: AppColors.gold.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 5)),
                                  ],
                                ),
                                child: ElevatedButton(
                                  onPressed: _saving ? null : _confirmReduce,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    elevation: 0,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                                  ),
                                  child: _saving
                                      ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                      : const Text('تأكيد العدد', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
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

/// كارد شبه-زجاجي موحّد لكل حالات الشاشة (تحميل/غير موجود/محتوى) - شفافية
/// بيضاء + حدّ ذهبي + ظل، بدون BackdropFilter عشان يبقى خفيف وسريع.
class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.gold.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.14), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: child,
    );
  }
}

/// زر دائري لتعديل العدد (+/-) بنفس لغة الأزرار الدائرية المستخدمة بكرت
/// القالب - حدّ ذهبي، تعطيل واضح لما يوصل الحد.
class _StepperButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  const _StepperButton({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return SizedBox(
      width: 42,
      height: 42,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
          backgroundColor: enabled ? Colors.white : Colors.black.withOpacity(0.03),
          side: BorderSide(color: enabled ? AppColors.gold.withOpacity(0.6) : Colors.black.withOpacity(0.08)),
          foregroundColor: enabled ? AppColors.maroon : Colors.black26,
        ),
        child: Icon(icon, size: 20),
      ),
    );
  }
}