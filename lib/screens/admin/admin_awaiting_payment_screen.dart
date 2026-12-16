import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/template_model.dart' show planTierLabel;
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';

// الباقات اللي تنعطى عند الفتح (ما فيه مجانية).
const _paidTiers = ['standard', 'plus', 'professional'];

/// الدعوات المحفوظة اللي تنتظر الدفع، مع مفتاح "فتح للنشر" لكل وحدة.
/// الفتح يعطيها باقة مدفوعة ويفعّلها من السيرفر (admin_open_invitation)،
/// وبعدها صاحبها يضغط نشر وينفتح رابطها. يحتاج ملف
/// security-fix/phase12_open_switch.sql.
class AdminAwaitingPaymentScreen extends StatefulWidget {
  const AdminAwaitingPaymentScreen({super.key});

  @override
  State<AdminAwaitingPaymentScreen> createState() => _AdminAwaitingPaymentScreenState();
}

class _AdminAwaitingPaymentScreenState extends State<AdminAwaitingPaymentScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String? _openingId;
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await supabase.rpc('admin_list_awaiting_payment') as List;
      if (!mounted) return;
      setState(() {
        _rows = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.code == 'PGRST202' || e.message.contains('admin_list_awaiting_payment')
            ? 'شغّل ملف phase12_open_switch.sql في Supabase أول.'
            : e.message.contains('غير مصرّح')
                ? 'هذا الحساب ما عنده صلاحية أدمن بقاعدة البيانات.'
                : 'تعذّر التحميل: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر التحميل، تأكد من الاتصال.';
      });
    }
  }

  List<Map<String, dynamic>> get _visible {
    final q = _filter.text.trim().toLowerCase();
    if (q.isEmpty) return _rows;
    return _rows.where((r) {
      return '${r['reference_code'] ?? ''}'.contains(q) ||
          '${r['owner_email'] ?? ''}'.toLowerCase().contains(q) ||
          '${r['invitation_name'] ?? ''}'.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final ref = row['reference_code'] as String? ?? '';
    final requested = row['requested_plan_tier'] as String?;
    String tier = _paidTiers.contains(requested) ? requested! : 'standard';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('فتح الدعوة للنشر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('"${row['invitation_name'] ?? ref}" · رقم مرجعي $ref'),
              const SizedBox(height: 6),
              const Text('تأكد إن المبلغ وصل قبل الفتح.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              const SizedBox(height: 14),
              const Text('الباقة اللي دفع عليها:', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in _paidTiers)
                    ChoiceChip(
                      label: Text(planTierLabel(t) + (t == requested ? ' (طلبها)' : '')),
                      selected: tier == t,
                      onSelected: (_) => setDialogState(() => tier = t),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('افتحها')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _openingId = row['invitation_id'] as String?);
    try {
      await supabase.rpc('admin_open_invitation', params: {'p_reference_code': ref, 'p_plan_tier': tier});
      if (!mounted) return;
      setState(() {
        _rows.remove(row);
        _openingId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('انفتحت بالباقة ${planTierLabel(tier)}. صاحبها يقدر ينشرها الحين.'),
      ));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _openingId = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ما انفتحت: ${e.message}')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _openingId = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما انفتحت، تأكد من الاتصال.')));
    }
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '');
    if (t == null) return '';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 60) return 'قبل ${d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'قبل ${d.inHours} ساعة';
    return 'قبل ${d.inDays} يوم';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('بانتظار الدفع'),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث')],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    controller: _filter,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'الرقم المرجعي، الإيميل أو الاسم',
                    ),
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
                          : rows.isEmpty
                              ? const Center(child: Text('ما فيه دعوات تنتظر الدفع'))
                              : RefreshIndicator(
                                  onRefresh: _load,
                                  child: ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                    itemCount: rows.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (_, i) => _row(rows[i]),
                                  ),
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> row) {
    final ref = row['reference_code'] as String? ?? '—';
    final requested = row['requested_plan_tier'] as String?;
    final opening = _openingId != null && _openingId == row['invitation_id'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${row['invitation_name'] ?? ref}', style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text('${row['owner_email'] ?? ''}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted), overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: ref));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرقم المرجعي')));
                        },
                        child: Text('رقم مرجعي $ref', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ),
                      if (requested != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(999)),
                          child: Text('طلب ${planTierLabel(requested)}', style: const TextStyle(fontSize: 11.5, color: AppColors.mulberry)),
                        ),
                      Text(_ago(row['saved_at'] as String?), style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            opening
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(value: false, onChanged: (_) => _open(row)),
                      const Text('فتح للنشر', style: TextStyle(fontSize: 11)),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}
