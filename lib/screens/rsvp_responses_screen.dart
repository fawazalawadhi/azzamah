import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/csv_export.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_plan_bar.dart';
import '../widgets/plan_lock_widget.dart';

/// شاشة "الردود" — يفتحها صاحب الدعوة (بعد النشر) ليشوف مين أكّد حضوره ومين
/// اعتذر، وعدد المرافقين الإجمالي. تعتمد على سياسة RLS "owner can view rsvp"
/// الموجودة أصلاً بـ schema.sql، فما فيه حاجة لأي تعديل بقاعدة البيانات.
class RsvpResponsesScreen extends StatefulWidget {
  final String slug;
  const RsvpResponsesScreen({super.key, required this.slug});

  @override
  State<RsvpResponsesScreen> createState() => _RsvpResponsesScreenState();
}

class _RsvpResponsesScreenState extends State<RsvpResponsesScreen> {
  bool _loading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _responses = [];
  int _totalResponses = 0; // العدد الحقيقي الكامل (كل الردود تُقبل دائماً بدون حد)
  String? _invitationTitle; // أسماء الدعوة، لاسم ملف التصدير فقط
  String? _invitationId; // لزر الترقية بشريط الردود المخفية
  /// دعوة صممها الأدمن لعميل: ردودها للعميل على رابطه، وهنا الأعداد بس
  /// (owner_rsvp_summary في security-fix/phase18_client_privacy.sql).
  Map<String, dynamic>? _clientSummary;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      // أول شي نجيب معرّف الدعوة (id) من الـ slug، لأن جدول الردود مربوط بـ
      // invitation_id (uuid) مو بالـ slug مباشرة.
      final invitationRow = await supabase
          .from('invitations')
          .select('id, names:draft_json->>closingNamesText')
          .eq('slug', widget.slug)
          .maybeSingle();

      if (invitationRow == null) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'ما لقينا هذي الدعوة (تأكد إن الرابط صحيح).';
          _loading = false;
        });
        return;
      }

      final invitationId = invitationRow['id'] as String;

      // دعوة عميل؟ نعرض الأعداد بس. قاعدة بيانات قبل phase18 ما فيها
      // الدالة، فنكمل بالطريقة القديمة.
      Map<String, dynamic>? clientSummary;
      try {
        final sum = await supabase.rpc('owner_rsvp_summary', params: {
          'p_invitation_ids': [invitationId],
        }) as List;
        final row = sum.isNotEmpty ? sum.first as Map<String, dynamic> : null;
        if (row != null && row['is_client'] == true) clientSummary = row;
      } catch (e) {
        debugPrint('owner_rsvp_summary: $e');
      }
      if (clientSummary != null) {
        if (!mounted) return;
        setState(() {
          _clientSummary = clientSummary;
          _responses = [];
          _totalResponses = (clientSummary!['responses'] as num?)?.toInt() ?? 0;
          _loading = false;
        });
        return;
      }

      // 🆕 نستخدم دالة تحترم حد باقة صاحب الحساب (بند 5.1/5.6) بدل
      // القراءة المباشرة - كل الردود مخزّنة دائماً بدون حد، هذي فقط
      // تتحكم بكم رد يظهر بلوحة العميل حسب باقته.
      final rows = await supabase.rpc('get_rsvp_responses_for_owner', params: {
        'p_invitation_id': invitationId,
      }) as List;

      if (!mounted) return;
      final cast = rows.cast<Map<String, dynamic>>();
      setState(() {
        _clientSummary = null;
        _invitationTitle = invitationRow['names'] as String?;
        _invitationId = invitationId;
        _responses = cast;
        // لو الدالة ما ترجع عمود total_responses (نسخة أقدم بقاعدة البيانات)
        // نستخدم عدد الصفوف بدل ما تطيح الشاشة.
        _totalResponses = cast.isNotEmpty ? ((cast.first['total_responses'] as num?)?.toInt() ?? cast.length) : 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // نعرض تفاصيل الخطأ الفعلية (بدل رسالة عامة) عشان تقدر تشخّص السبب
        // بسرعة لو تكرر المشكلة مستقبلاً (غالباً صلاحيات RLS بقاعدة البيانات).
        _errorMessage = 'تعذّر تحميل الردود:\n$e';
        _loading = false;
      });
    }
  }

  /// يصدّر الردود الظاهرة كملف يفتحه Excel.
  Future<void> _export(BuildContext buttonContext) async {
    final rows = <List<Object?>>[
      for (final r in _responses)
        [
          r['guest_name'],
          r['guest_phone'],
          r['attending'] == true ? 'سيحضر' : 'اعتذر',
          r['attending'] == true ? ((r['guest_count'] as num?)?.toInt() ?? 1) : 0,
          r['note'],
          _formatTime(r['created_at']),
        ],
    ];
    await CsvExport.share(
      buttonContext,
      bytes: CsvExport.build(['الاسم', 'الجوال', 'الحالة', 'العدد', 'التهنئة', 'وقت الرد'], rows),
      fileName: CsvExport.fileName('ردود الحضور', _invitationTitle),
    );
  }

  static String _formatTime(Object? raw) {
    final t = DateTime.tryParse(raw?.toString() ?? '');
    if (t == null) return '';
    return DateFormat('yyyy-MM-dd HH:mm').format(t.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final attendingCount = _responses.where((r) => r['attending'] == true).length;
    final declinedCount = _responses.where((r) => r['attending'] == false).length;
    final totalGuests = _responses
        .where((r) => r['attending'] == true)
        .fold<int>(0, (sum, r) => sum + ((r['guest_count'] as int?) ?? 1));

    return Scaffold(
      appBar: AppBar(
        title: const Text('ردود الحضور'),
        actions: [
          if (!_loading && _errorMessage == null && _responses.isNotEmpty)
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'تصدير Excel',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: () => _export(buttonContext),
              ),
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
            ? Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ],
            ),
          ),
        )
            : _clientSummary != null
            ? RefreshIndicator(onRefresh: _load, child: _ClientCountsView(summary: _clientSummary!))
            : RefreshIndicator(
          onRefresh: _load,
          child: _responses.isEmpty
              ? ListView(
            children: const [
              SizedBox(height: 120),
              Center(child: Text('ما وصلت أي ردود لسه.')),
            ],
          )
              : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SummaryRow(attending: attendingCount, declined: declinedCount, totalGuests: totalGuests),
              if (_totalResponses > _responses.length) ...[
                const SizedBox(height: 12),
                _HiddenResponsesBanner(
                  hiddenCount: _totalResponses - _responses.length,
                  onUpgrade: () async {
                    if (isPartnerAccount(context)) {
                      await showPartnerContactDialog(context, body: kPartnerFeatureLockedMessage);
                      return;
                    }
                    await openPayOrUpgrade(context, _invitationId!);
                    if (mounted) _load();
                  },
                ),
              ],
              const SizedBox(height: 16),
              for (final r in _responses) _ResponseTile(response: r),
            ],
          ),
        ),
      ),
    );
  }
}

/// دعوة عميل: أعداد الردود بس للدعم، والأسماء والأرقام للعميل على رابطه.
class _ClientCountsView extends StatelessWidget {
  final Map<String, dynamic> summary;
  const _ClientCountsView({required this.summary});

  int _n(String key) => (summary[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final claimed = summary['client_claimed'] == true;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _SummaryRow(
          attending: _n('attending_responses'),
          declined: _n('declined_responses'),
          totalGuests: _n('attending_people'),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.pinkDeep.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline, color: AppColors.pinkDeep, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'هذي دعوة عميل، فأسماء الضيوف وأرقامهم وتهانيهم تظهر للعميل بس على رابطه. '
                  'هنا الأعداد عشان تساعده لو احتاج.\n'
                  '${claimed ? 'العميل اختار كلمة مرور خاصة فيه لرابط الردود.' : 'العميل ما فتح رابط الردود للحين.'}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600, height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// يظهر لما عدد الردود الحقيقي أكبر من حد باقة صاحب الحساب - كل الردود
/// مخزّنة وآمنة، بس ما تظهر هنا لحد ما يترقّى (بند 5.1: أقوى محفّز
/// ترقية بالمنتج، لأن العميل يشوف بعينه إنه عنده بيانات ضيوف حقيقية
/// ما يقدر يديرها).
class _HiddenResponsesBanner extends StatelessWidget {
  final int hiddenCount;
  final VoidCallback onUpgrade;
  const _HiddenResponsesBanner({required this.hiddenCount, required this.onUpgrade});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.pinkDeep.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.pinkDeep.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, color: AppColors.pinkDeep, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'عندك $hiddenCount رد إضافي وصلوا فعلاً ومحفوظين بأمان، بس محتاج ترقية الباقة عشان تشوفهم وتديرهم.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.pinkDeep),
            onPressed: onUpgrade,
            child: Text(isPartnerAccount(context) ? 'تواصل' : 'ترقية', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final int attending;
  final int declined;
  final int totalGuests;
  const _SummaryRow({required this.attending, required this.declined, required this.totalGuests});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _SummaryCard(label: 'سيحضرون', value: '$attending', color: AppColors.blueDeep)),
        const SizedBox(width: 10),
        Expanded(child: _SummaryCard(label: 'اعتذروا', value: '$declined', color: AppColors.textMuted)),
        const SizedBox(width: 10),
        Expanded(child: _SummaryCard(label: 'إجمالي الضيوف', value: '$totalGuests', color: AppColors.pinkDeep)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _SummaryCard({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}

class _ResponseTile extends StatelessWidget {
  final Map<String, dynamic> response;
  const _ResponseTile({required this.response});

  @override
  Widget build(BuildContext context) {
    final attending = response['attending'] == true;
    final guestCount = response['guest_count'] as int?;
    final guestName = (response['guest_name'] as String?)?.trim();
    final guestPhone = (response['guest_phone'] as String?)?.trim();
    final wish = (response['note'] as String?)?.trim();
    final createdAt = DateTime.tryParse(response['created_at']?.toString() ?? '');

    final statusText = attending ? 'سيحضر' : 'اعتذر';
    final hasName = guestName != null && guestName.isNotEmpty;
    final hasPhone = guestPhone != null && guestPhone.isNotEmpty;
    final statusLineParts = <String>[
      statusText,
      if (attending && guestCount != null) 'عدد المرافقين: $guestCount',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          attending ? Icons.check_circle_outline : Icons.cancel_outlined,
          color: attending ? AppColors.blueDeep : AppColors.textMuted,
        ),
        title: Text(hasName ? guestName : statusText),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(statusLineParts.join(' • ')),
            if (wish != null && wish.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.favorite_border_rounded, size: 13, color: AppColors.pinkDeep),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(wish, style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, height: 1.5)),
                    ),
                  ],
                ),
              ),
            if (hasPhone)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(guestPhone, style: const TextStyle(fontSize: 12)),
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: guestPhone));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ الرقم')),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.copy_rounded, size: 14, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        trailing: createdAt != null ? Text(DateFormat('d MMM، h:mm a', 'ar').format(createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textMuted)) : null,
      ),
    );
  }
}