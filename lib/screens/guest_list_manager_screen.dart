import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/plan_limits.dart';
import '../services/csv_export.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../widgets/plan_lock_widget.dart';

/// شاشة "قائمة الضيوف" - يديرها صاحب الدعوة من "دعواتي". يضيف كل ضيف
/// بالاسم + الحد الأقصى المسموح لمرافقيه، ويشوف كم رصيد متبقي له.
class GuestListManagerScreen extends StatefulWidget {
  final String invitationId;
  final String invitationSlug;
  const GuestListManagerScreen({super.key, required this.invitationId, required this.invitationSlug});

  @override
  State<GuestListManagerScreen> createState() => _GuestListManagerScreenState();
}

class _GuestListManagerScreenState extends State<GuestListManagerScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _guests = [];

  // نظام الباقات (باقة لكل دعوة) - انظر بند 1 بالمرحلة 3 بخطة التنفيذ.
  // نجلب باقة هذي الدعوة تحديداً وحدودها عشان نعرف *مسبقاً* (قبل أي
  // محاولة إضافة) هل ميزة تذاكر QR متاحة أصلاً وكم الحد المتبقي، بدل
  // الاعتماد فقط على رسالة خطأ trg_enforce_guest_plan_limit بعد فوات
  // الأوان. تبقى null لو تعذّر التحميل، وحينها نعتمد على رسالة قاعدة
  // البيانات كخط دفاع ثاني (نفس السلوك القديم).
  String _planTier = 'free';
  PlanLimits? _planLimits;
  // الرقم المرجعي لهذي الدعوة تحديداً - يُستخدم لفتح شاشة الدفع اليدوي
  // معبّأة به مباشرة من حوار الترقية الموحّد (plan_lock_widget.dart).
  String? _referenceCode;
  String? _invitationTitle; // أسماء الدعوة، لاسم ملف التصدير فقط

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await supabase
          .from('invitation_guests')
          .select()
          .eq('invitation_id', widget.invitationId)
          .order('created_at');

      String tier = 'free';
      PlanLimits? limits;
      String? referenceCode;
      String? title;
      try {
        final invitationRow = await supabase
            .from('invitations')
            .select('plan_tier, reference_code, names:draft_json->>closingNamesText')
            .eq('id', widget.invitationId)
            .maybeSingle();
        tier = invitationRow?['plan_tier'] as String? ?? 'free';
        referenceCode = invitationRow?['reference_code'] as String?;
        title = invitationRow?['names'] as String?;
        final limitsRow = await supabase.from('plan_limits').select().eq('tier', tier).maybeSingle();
        if (limitsRow != null) limits = PlanLimits.fromJson(limitsRow);
      } catch (_) {
        // فشل جلب الباقة لا يمنع عرض القائمة أبداً - بس يفقدنا الفحص
        // المسبق، ونرجع للاعتماد على رسالة قاعدة البيانات وقت الإضافة.
      }

      if (!mounted) return;
      setState(() {
        _guests = (rows as List).cast<Map<String, dynamic>>();
        _planTier = tier;
        _planLimits = limits;
        _referenceCode = referenceCode;
        _invitationTitle = title;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'تعذّر تحميل قائمة الضيوف'; _loading = false; });
    }
  }

  Future<void> _addGuestDialog() async {
    // فحص مسبق بحدود الباقة (بند 1+2 - المرحلة 3): لو ميزة تذاكر QR
    // غير متاحة أصلاً بهذي الباقة، أو وصلنا لحدها، نعرض الرسالة المناسبة
    // فوراً بدل ما نفتح نموذج الإضافة أصلاً ثم نفشل بالحفظ.
    final limits = _planLimits;
    if (limits != null) {
      final maxQr = limits.maxQrTickets;
      if (maxQr != null && maxQr <= 0) {
        _showUpgradeDialog(
          title: 'تذاكر QR ميزة بالباقتين بلس والاحترافية',
          body: 'قائمة الضيوف وتذاكر QR وبوابة الحارس متاحة بالباقة بلس (بحد 5 تذاكر) أو الباقة الاحترافية (بحد 250 تذكرة). رابط الدعوة العام نفسه يبقى شغّال بدون أي حد بأي باقة.',
        );
        return;
      }
      if (maxQr != null && _guests.length >= maxQr) {
        if (_planTier == 'professional') {
          // أعلى باقة، ما فيه ترقية تالية - "تواصل معنا" بدل رسالة الترقية
          _showUpgradeDialog(
            title: 'وصلت لحد باقتك الاحترافية',
            body: 'وصلت للحد الأقصى لعدد تذاكر QR بالباقة الاحترافية (250 تذكرة). لو تحتاج عدد أكبر لحفلك، تواصل معنا مباشرة.',
          );
        } else {
          _showUpgradeDialog(
            title: 'وصلت لحد باقتك الحالية',
            body: 'عدد تذاكر QR وصل لحد باقتك الحالية (بلس: 5 تذاكر). رقّي للباقة الاحترافية للحصول على حد أعلى (250 تذكرة).',
          );
        }
        return;
      }
    }

    final nameController = TextEditingController();
    int allowedCount = 1;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إضافة ضيف'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, decoration: const InputDecoration(labelText: 'اسم الضيف')),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('الحد الأقصى للمرافقين (شامل الضيف): '),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => setDialogState(() => allowedCount = (allowedCount - 1).clamp(1, 30)),
                  ),
                  Text('$allowedCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => setDialogState(() => allowedCount = (allowedCount + 1).clamp(1, 30)),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );

    if (result != true || nameController.text.trim().isEmpty) return;

    try {
      await supabase.from('invitation_guests').insert({
        'invitation_id': widget.invitationId,
        'guest_name': nameController.text.trim(),
        'allowed_count': allowedCount,
        'remaining_count': allowedCount,
      });
      _load();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      // خط دفاع ثاني: الفحص المسبق بالأعلى يمنع أغلب الحالات، لكن هذا
      // يغطي حالة تعذّر تحميل الحدود مسبقاً أو تغيّرها (تسابق بين
      // جهازين) - رسالة trg_enforce_guest_plan_limit الفعلية بقاعدة
      // البيانات نص عربي عام (راجع تعليق الدالة بالمرحلة 1)، فنعتمد هنا
      // على ما نعرفه من الباقة والعدد الحالي بدل نص الاستثناء نفسه.
      final atLimit = _planLimits?.maxQrTickets != null && _guests.length >= (_planLimits!.maxQrTickets ?? 0);
      if (e.message.contains('plan_upgrade_required') || (_planLimits?.maxQrTickets ?? 0) <= 0) {
        _showUpgradeDialog(
          title: 'تذاكر QR ميزة بالباقتين بلس والاحترافية',
          body: 'قائمة الضيوف وتذاكر QR وبوابة الحارس متاحة بالباقة بلس (بحد 5 تذاكر) أو الباقة الاحترافية (بحد 250 تذكرة). رابط الدعوة العام نفسه يبقى شغّال بدون أي حد بأي باقة.',
        );
      } else if (e.message.contains('plan_limit_exceeded') || atLimit) {
        if (_planTier == 'professional') {
          _showUpgradeDialog(
            title: 'وصلت لحد باقتك الاحترافية',
            body: 'وصلت للحد الأقصى لعدد تذاكر QR بالباقة الاحترافية (250 تذكرة). لو تحتاج عدد أكبر لحفلك، تواصل معنا مباشرة.',
          );
        } else {
          _showUpgradeDialog(
            title: 'وصلت لحد باقتك الحالية',
            body: 'عدد تذاكر QR وصل لحد باقتك الحالية. رقّي للباقة الاحترافية للحصول على حد أعلى. رفع الحد ما يؤثر على رابط دعوتك العام أبداً - بس على إدارة القائمة وتذاكر QR داخل حسابك.',
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر إضافة الضيف')));
      }
      // نعيد تحميل القائمة/الحدود بعد أي رفض - قد يكون العدد تغيّر من
      // جهاز ثاني بنفس اللحظة (نفس سبب فحص "التسابق" أعلاه).
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر إضافة الضيف')));
      }
    }
  }

  void _showUpgradeDialog({required String title, required String body, bool showUpgradeButton = true}) {
    // ودجت القفل الموحّد (plan_lock_widget.dart) - يفتح شاشة الدفع اليدوي
    // معبّأة برقم هذي الدعوة المرجعي مباشرة بدل رسالة نصية بلا ربط فعلي.
    PlanLockedAction.show(
      context,
      title: title,
      body: body,
      referenceCode: _referenceCode,
      showUpgradeButton: showUpgradeButton,
    );
  }

  Future<void> _deleteGuest(String guestId) async {
    try {
      await supabase.from('invitation_guests').delete().eq('id', guestId);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر حذف الضيف')));
      }
    }
  }

  /// يصدّر قائمة الضيوف (مع روابط الباركود وعدد من دخل) كملف يفتحه Excel.
  Future<void> _export(BuildContext buttonContext) async {
    final rows = <List<Object?>>[
      for (final g in _guests)
        [
          g['guest_name'],
          (g['allowed_count'] as num?)?.toInt() ?? 0,
          (g['total_checked_in'] as num?)?.toInt() ?? 0,
          (g['remaining_count'] as num?)?.toInt() ?? 0,
          g['checkin_token'] == null ? '' : 'https://azzamah.com/g/${g['checkin_token']}',
        ],
    ];
    await CsvExport.share(
      buttonContext,
      bytes: CsvExport.build(['الاسم', 'المسموح', 'دخلوا', 'المتبقي', 'رابط الباركود'], rows),
      fileName: CsvExport.fileName('قائمة الضيوف', _invitationTitle),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('قائمة الضيوف'),
        actions: [
          if (!_loading && _error == null && _guests.isNotEmpty)
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'تصدير Excel',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: () => _export(buttonContext),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addGuestDialog,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة ضيف'),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(child: Text(_error!))
            : Column(
          children: [
            if (_planLimits?.maxQrTickets != null) _QrQuotaBanner(planLimits: _planLimits!, used: _guests.length),
            if (_guests.isEmpty)
              const Expanded(
                child: Center(
                  child: Text('ما فيه ضيوف مضافين بعد.\nاضغط "إضافة ضيف" بالأسفل.', textAlign: TextAlign.center),
                ),
              )
            else ...[
              _SummaryBar(guests: _guests),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: _guests.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _GuestTile(guest: _guests[i], onDelete: () => _deleteGuest(_guests[i]['id'])),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// شريط صغير أعلى الشاشة يعرض استهلاك تذاكر QR من حد الباقة الحالية
/// (بلس: 5 - احترافية: 250) - يظهر بس لو الباقة محدودة أصلاً (المجانية
/// والأساسية ما توصل هذي الشاشة أساساً لأن الزر يوقفهم قبل الدخول).
class _QrQuotaBanner extends StatelessWidget {
  final PlanLimits planLimits;
  final int used;
  const _QrQuotaBanner({required this.planLimits, required this.used});

  @override
  Widget build(BuildContext context) {
    final max = planLimits.maxQrTickets!;
    final atLimit = used >= max;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: atLimit ? Colors.orange.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: atLimit ? Colors.orange.shade200 : Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.confirmation_number_outlined, size: 18, color: atLimit ? Colors.orange.shade800 : AppColors.blueDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'باقتك ${planLimits.arabicLabel}: $used من $max تذكرة QR مُصدرة',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: atLimit ? Colors.orange.shade800 : AppColors.textDark),
            ),
          ),
        ],
      ),
    );
  }
}

/// شريط ملخص أعلى القائمة: كم دعوة أرسلت (بالحد الأقصى) مقابل كم دخل فعلياً
/// لحد الآن حسب بوابة الحارس - يتحدّث تلقائياً كل ما رجعت لهذي الشاشة
class _SummaryBar extends StatelessWidget {
  final List<Map<String, dynamic>> guests;
  const _SummaryBar({required this.guests});

  @override
  Widget build(BuildContext context) {
    final totalAllowed = guests.fold<int>(0, (sum, g) => sum + (g['allowed_count'] as int));
    final totalCheckedIn = guests.fold<int>(0, (sum, g) => sum + (g['total_checked_in'] as int? ?? 0));
    final fullyArrived = guests.where((g) => (g['remaining_count'] as int) == 0).length;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Row(
        children: [
          _SummaryStat(label: 'بطاقات صدرت', value: '${guests.length}'),
          _divider(),
          _SummaryStat(label: 'الحد الأقصى الكلي', value: '$totalAllowed'),
          _divider(),
          _SummaryStat(label: 'دخلوا فعلياً', value: '$totalCheckedIn', highlight: true),
          _divider(),
          _SummaryStat(label: 'بطاقات مكتملة', value: '$fullyArrived'),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 32, color: Colors.grey.shade200);
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  const _SummaryStat({required this.label, required this.value, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: highlight ? AppColors.blueDeep : AppColors.textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      ),
    );
  }
}

class _GuestTile extends StatelessWidget {
  final Map<String, dynamic> guest;
  final VoidCallback onDelete;
  const _GuestTile({required this.guest, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final remaining = guest['remaining_count'] as int;
    final allowed = guest['allowed_count'] as int;
    final totalCheckedIn = guest['total_checked_in'] as int? ?? 0;
    final token = guest['checkin_token'] as String;

    return Card(
      child: ListTile(
        title: Text(guest['guest_name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          totalCheckedIn == 0
              ? 'ما دخل أحد بعد — الحد الأقصى: $allowed'
              : remaining == 0
              ? 'دخل الجميع فعلياً ($totalCheckedIn/$allowed) ✓'
              : 'دخل فعلياً: $totalCheckedIn من $allowed — متبقي: $remaining',
          style: TextStyle(color: totalCheckedIn > 0 ? AppColors.blueDeep : Colors.grey, fontWeight: totalCheckedIn > 0 ? FontWeight.w600 : FontWeight.normal),
        ),
        leading: CircleAvatar(
          backgroundColor: remaining == 0 ? Colors.grey : AppColors.blueDeep,
          child: Text('$remaining', style: const TextStyle(color: Colors.white)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'نسخ رابط الباركود',
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () {
                // الصيغة القصيرة هي المقصودة (بدون /app/) - المشكلة الحقيقية
                // كانت غياب rewrite لـ /g/** بـ firebase.json، مو الرابط نفسه.
                // راجع تعليق /g/** الجديد بالملف.
                Clipboard.setData(ClipboardData(text: 'https://azzamah.com/g/$token'));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ رابط الباركود - أرسله للضيف')));
              },
            ),
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}