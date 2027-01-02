import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/plan_limits.dart';
import '../services/invitation_overrides.dart';
import '../services/csv_export.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_plan_bar.dart';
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
  /// أعداد القائمة من owner_guest_summary (phase19). لو with_client = true
  /// القائمة صارت عند العميل على رابطه، وهنا الأعداد بس.
  Map<String, dynamic>? _summary;
  bool get _withClient => _summary?['with_client'] == true;
  bool get _isClient => _summary?['is_client'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    // دعوة عميل استلم رابطه؟ نعرض الأعداد بس. قاعدة قبل phase19 ما فيها
    // الدالة، فنكمل بالطريقة القديمة.
    Map<String, dynamic>? summary;
    try {
      final sum = await supabase.rpc('owner_guest_summary', params: {
        'p_invitation_ids': [widget.invitationId],
      }) as List;
      if (sum.isNotEmpty) summary = sum.first as Map<String, dynamic>;
    } catch (e) {
      debugPrint('owner_guest_summary: $e');
    }
    if (summary?['with_client'] == true) {
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _guests = [];
        _loading = false;
      });
      return;
    }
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
        if (limitsRow != null) {
          // تخصيص الأدمن لهذي الدعوة (عدد تذاكر أكبر من الباقة، phase22)
          limits = PlanLimits.fromJson(limitsRow)
              .withOverridesFromRow(await fetchInvitationOverrides(widget.invitationId));
        }
      } catch (_) {
        // فشل جلب الباقة لا يمنع عرض القائمة أبداً - بس يفقدنا الفحص
        // المسبق، ونرجع للاعتماد على رسالة قاعدة البيانات وقت الإضافة.
      }

      if (!mounted) return;
      setState(() {
        _summary = summary;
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
      final cap = limits.guestListCap;
      if (cap != null && cap <= 0) {
        _showUpgradeDialog(
          title: 'قائمة الضيوف تنفتح مع الباقة',
          body: 'قائمة الضيوف وتصديرها متاحة بكل الباقات: البسيطة حتى 50 ضيف، والزفاف والبوابة حتى 300. تذاكر الباركود والحارس بباقة البوابة.',
        );
        return;
      }
      if (cap != null && _guests.length >= cap) {
        _showCapReachedDialog(cap);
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

    if (result != true) return;
    if (nameController.text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب اسم الضيف عشان ينضاف')));
      }
      return;
    }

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
      final cap = _planLimits?.guestListCap;
      final atLimit = cap != null && _guests.length >= cap;
      if (e.message.contains('plan_upgrade_required') || (cap != null && cap <= 0)) {
        _showUpgradeDialog(
          title: 'قائمة الضيوف تنفتح مع الباقة',
          body: 'قائمة الضيوف وتصديرها متاحة بكل الباقات: البسيطة حتى 50 ضيف، والزفاف والبوابة حتى 300. تذاكر الباركود والحارس بباقة البوابة.',
        );
      } else if (e.message.contains('plan_limit_exceeded') || atLimit) {
        _showCapReachedDialog(cap);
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

  /// وصلت القائمة لحد الباقة: البسيطة ترقّي للزفاف، والزفاف والبوابة
  /// (300) أعلى حد، فنعرض "تواصل معنا" بدل الترقية.
  void _showCapReachedDialog(int? cap) {
    final top = _planTier == 'plus' || _planTier == 'professional';
    _showUpgradeDialog(
      title: 'وصلت لحد باقتك',
      body: top
          ? 'قائمتك وصلت ${cap ?? 300} ضيف، وهذا أعلى حد بالباقات. لو حفلك أكبر، تواصل معنا ونرتّب لك.'
          : 'قائمتك وصلت ${cap ?? 50} ضيف، حد باقة البسيطة. باقة الزفاف ترفع الحد إلى 300 ضيف.',
      showUpgradeButton: !top,
    );
  }

  void _showUpgradeDialog({required String title, required String body, bool showUpgradeButton = true}) {
    // ودجت القفل الموحّد (plan_lock_widget.dart) - يفتح شاشة الدفع اليدوي
    // معبّأة برقم هذي الدعوة المرجعي مباشرة بدل رسالة نصية بلا ربط فعلي.
    PlanLockedAction.show(
      context,
      title: title,
      body: body,
      referenceCode: _referenceCode,
      // ترقية هذي الدعوة بالذات: المدفوعة تدفع الفرق مو السعر كامل.
      onUpgrade: () async {
        await openPayOrUpgrade(context, widget.invitationId);
        if (mounted) _load();
      },
      showUpgradeButton: showUpgradeButton,
    );
  }

  /// هل تذكرة هذا الضيف شغالة؟ باقة فيها باركود، أو تذكرة قديمة انعملت
  /// قبل التسعيرة الجديدة (عمود legacy_ticket، المرحلة 13). لو تعذّر
  /// تحميل الحدود نعرض الرابط كالسابق.
  bool _ticketActive(Map<String, dynamic> guest) => _planLimits == null || _planLimits!.hasQrTickets || guest['legacy_ticket'] == true;

  bool get _anyTickets => _guests.any(_ticketActive);

  Future<void> _deleteGuest(Map<String, dynamic> guest) async {
    final name = (guest['guest_name'] as String?)?.trim() ?? '';
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الضيف؟'),
        content: Text('${name.isEmpty ? 'هذا الضيف' : name} ينحذف من القائمة${_ticketActive(guest) ? '، وتذكرته توقف عند البوابة' : ''}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final guestId = guest['id'] as String;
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
          if (_anyTickets) (g['checkin_token'] == null || !_ticketActive(g)) ? '' : 'https://azzamah.com/g/${g['checkin_token']}',
        ],
    ];
    await CsvExport.share(
      buttonContext,
      bytes: CsvExport.build(['الاسم', 'المسموح', 'دخلوا', 'المتبقي', if (_anyTickets) 'رابط الباركود'], rows),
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
      floatingActionButton: _withClient ? null : FloatingActionButton.extended(
        onPressed: _addGuestDialog,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة ضيف'),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                      ],
                    ),
                  )
                : _withClient
                ? _ClientGuestCounts(summary: _summary!)
                : Column(
                    children: [
                      if (_isClient) const _HandoverNotice(),
                      if (_planLimits?.guestListCap != null) _QrQuotaBanner(planLimits: _planLimits!, used: _guests.length),
                      if (_guests.isEmpty)
                        const Expanded(
                          child: Center(
                            child: Text('ما فيه ضيوف مضافين بعد.\nاضغط "إضافة ضيف" بالأسفل.', textAlign: TextAlign.center),
                          ),
                        )
                      else ...[
                        _SummaryBar(guests: _guests, withTickets: _anyTickets),
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            itemCount: _guests.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) => _GuestTile(
                              guest: _guests[i],
                              withTicket: _ticketActive(_guests[i]),
                              onDelete: () => _deleteGuest(_guests[i]),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
      ),
    );
  }
}

/// دعوة عميل قبل ما يستلم رابطه: القائمة تنتقل له بعد ما يختار كلمة مروره.
class _HandoverNotice extends StatelessWidget {
  const _HandoverNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.pinkDeep.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppColors.pinkDeep, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'هذي دعوة عميل. تقدر تضيف الضيوف اللي يعطيك إياهم الحين، وأول ما يفتح العميل رابط الردود ويختار كلمة مروره، القائمة ورمز البوابة ينتقلون له وتشوف أنت الأعداد بس.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// القائمة عند العميل: أعداد بس، بدون أسماء.
class _ClientGuestCounts extends StatelessWidget {
  final Map<String, dynamic> summary;
  const _ClientGuestCounts({required this.summary});

  int _n(String key) => (summary[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    Widget card(String label, int value) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: Column(
                children: [
                  Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.pinkDeep)),
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          card('ضيف بالقائمة', _n('guests')),
          const SizedBox(width: 10),
          card('شخص مسموح', _n('allowed_people')),
          const SizedBox(width: 10),
          card('دخلوا', _n('checked_in')),
        ]),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.pinkDeep.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline, color: AppColors.pinkDeep, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'العميل استلم رابطه، فقائمة الضيوف صارت عنده: يضيف ويحذف ويرسل التذاكر من رابط الردود. هنا الأعداد بس عشان تساعده لو احتاج.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600, height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// شريط صغير أعلى الشاشة يعرض عدد الضيوف من حد الباقة (البسيطة 50،
/// الزفاف والبوابة 300)، ومعه هل الباقة فيها تذاكر باركود.
class _QrQuotaBanner extends StatelessWidget {
  final PlanLimits planLimits;
  final int used;
  const _QrQuotaBanner({required this.planLimits, required this.used});

  @override
  Widget build(BuildContext context) {
    final max = planLimits.guestListCap!;
    final atLimit = used >= max;
    final withQr = planLimits.hasQrTickets;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: atLimit ? AppColors.warningBg : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: atLimit ? AppColors.warning.withValues(alpha: .3) : AppColors.line),
      ),
      child: Row(
        children: [
          Icon(withQr ? Icons.confirmation_number_outlined : Icons.groups_2_outlined, size: 18, color: atLimit ? AppColors.warning : AppColors.blueDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              withQr
                  ? 'باقة ${planLimits.arabicLabel}: $used من $max ضيف، لكل ضيف تذكرة باركود'
                  : 'باقة ${planLimits.arabicLabel}: $used من $max ضيف. القائمة للتنظيم والتصدير، والتذاكر بباقة البوابة',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: atLimit ? AppColors.warning : AppColors.textDark),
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
  final bool withTickets;
  const _SummaryBar({required this.guests, this.withTickets = true});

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
          _SummaryStat(label: withTickets ? 'بطاقات صدرت' : 'الضيوف', value: '${guests.length}'),
          _divider(),
          _SummaryStat(label: withTickets ? 'الحد الأقصى الكلي' : 'العدد مع المرافقين', value: '$totalAllowed'),
          if (withTickets) ...[
            _divider(),
            _SummaryStat(label: 'دخلوا فعلياً', value: '$totalCheckedIn', highlight: true),
            _divider(),
            _SummaryStat(label: 'بطاقات مكتملة', value: '$fullyArrived'),
          ],
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 32, color: AppColors.line);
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
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

class _GuestTile extends StatelessWidget {
  final Map<String, dynamic> guest;
  final bool withTicket;
  final VoidCallback onDelete;
  const _GuestTile({required this.guest, required this.onDelete, this.withTicket = true});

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
          !withTicket
              ? 'العدد مع المرافقين: $allowed'
              : totalCheckedIn == 0
                  ? 'ما دخل أحد بعد — الحد الأقصى: $allowed'
                  : remaining == 0
                      ? 'دخل الجميع فعلياً ($totalCheckedIn/$allowed) ✓'
                      : 'دخل فعلياً: $totalCheckedIn من $allowed — متبقي: $remaining',
          style: TextStyle(color: totalCheckedIn > 0 ? AppColors.blueDeep : AppColors.textMuted, fontWeight: totalCheckedIn > 0 ? FontWeight.w600 : FontWeight.normal),
        ),
        leading: CircleAvatar(
          backgroundColor: remaining == 0 ? AppColors.textMuted : AppColors.blueDeep,
          child: Text('$remaining', style: const TextStyle(color: Colors.white)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (withTicket)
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
              icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
