import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/order_plan.dart';
import '../../models/template_model.dart' show kRejectedKeepDays;
import '../../services/invitation_overrides.dart';
import '../../services/order_service.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_order_picker.dart';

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
      final rows = (await supabase.rpc('admin_list_awaiting_payment') as List).cast<Map<String, dynamic>>();
      // البوابة على البسيطة وطلبات الترقية (أعمدة phase25). لو الملف ما
      // انشغّل، القائمة تطلع مثل قبل.
      final extra = <String, Map<String, dynamic>>{};
      final upgrades = <Map<String, dynamic>>[];
      try {
        final ids = rows.map((r) => r['invitation_id']).whereType<String>().toList();
        if (ids.isNotEmpty) {
          final x = await supabase.from('invitations').select('id, requested_gate').inFilter('id', ids);
          for (final r in (x as List).cast<Map<String, dynamic>>()) {
            extra[r['id'] as String] = r;
          }
        }
        final u = await supabase
            .from('invitations')
            .select('id, reference_code, slug, plan_tier, requested_plan_tier, requested_gate, max_qr_tickets_override, upgrade_requested_at, title:draft_json->>titleText, names:draft_json->>closingNamesText')
            .not('upgrade_requested_at', 'is', null)
            .order('upgrade_requested_at', ascending: false)
            .limit(200);
        for (final r in (u as List).cast<Map<String, dynamic>>()) {
          final name = '${r['names'] ?? ''}'.trim().isNotEmpty ? r['names'] : ('${r['title'] ?? ''}'.trim().isNotEmpty ? r['title'] : r['slug']);
          upgrades.add({
            'kind': 'upgrade',
            'invitation_id': r['id'],
            'reference_code': r['reference_code'],
            'invitation_name': name,
            'requested_plan_tier': r['requested_plan_tier'],
            'requested_gate': r['requested_gate'],
            'plan_tier': r['plan_tier'],
            'max_qr_tickets_override': r['max_qr_tickets_override'],
            'saved_at': r['upgrade_requested_at'],
          });
        }
      } catch (_) {}
      for (final r in rows) {
        final e = extra[r['invitation_id']];
        if (e != null) r['requested_gate'] = e['requested_gate'];
      }
      if (!mounted) return;
      setState(() {
        _rows = [...upgrades, ...rows];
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
    final id = row['invitation_id'] as String?;
    final upgrade = row['kind'] == 'upgrade';
    final requested = OrderChoice.requestedFromRow(row);
    final current = upgrade ? OrderChoice.activeFromRow(row) : null;
    final picked = await pickAdminOrder(
      context,
      title: upgrade ? 'ترقية الدعوة' : 'فتح الدعوة للنشر',
      subtitle: '"${row['invitation_name'] ?? ref}" · رقم مرجعي $ref',
      requested: requested,
      current: current,
      confirmLabel: upgrade ? 'رقّها' : 'افتحها',
    );
    if (picked == null || id == null || !mounted) return;

    setState(() => _openingId = id);
    try {
      await adminActivateOrder(referenceCode: ref, invitationId: id, order: picked);
      // دعوة منشورة (ترقية): نعيد صفحة الضيف بحدود الباقة الجديدة.
      var republished = false;
      if (upgrade) {
        try {
          republished = await republishInvitationPage(id);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _rows.remove(row);
        _openingId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(upgrade
            ? 'صارت ${picked.label}${republished ? '، وانحدّثت صفحة الضيوف' : ''}.'
            : 'انفتحت بباقة ${picked.label}. صاحبها يقدر ينشرها الحين.'),
      ));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _openingId = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ما تفعّلت: ${e.message}')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _openingId = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما تفعّلت، تأكد من الاتصال.')));
    }
  }

  /// رفض طلب دعوة ما اندفعت: تطلع من القائمة، وتصميمها يبقى عند صاحبها
  /// [kRejectedKeepDays] أيام وبعدها ينحذف تلقائياً (phase32).
  Future<void> _reject(Map<String, dynamic> row) async {
    final ref = row['reference_code'] as String? ?? '';
    final id = row['invitation_id'] as String?;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض الدعوة؟'),
        content: Text(
          '"${row['invitation_name'] ?? ref}" · رقم مرجعي $ref\n\n'
          'ينلغي طلبها وتطلع من هالقائمة. التصميم يبقى عند العميل $kRejectedKeepDays أيام، وبعدها ينحذف نهائياً.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('رفض'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _openingId = id);
    try {
      await adminRejectInvitation(id);
      if (!mounted) return;
      setState(() {
        _rows.remove(row);
        _openingId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('انرفضت، وتصميمها ينحذف بعد $kRejectedKeepDays أيام.'),
      ));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _openingId = null);
      final missing = e.code == 'PGRST202' || e.message.contains('admin_reject_invitation');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(missing ? 'شغّل ملف phase32_reject_invitation.sql في Supabase أول.' : 'ما انرفضت: ${e.message}'),
      ));
    } catch (_) {
      if (!mounted) return;
      setState(() => _openingId = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما انرفضت، تأكد من الاتصال.')));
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
        title: const Text('بانتظار الدفع والترقيات'),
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
                              ? const Center(child: Text('ما فيه دعوات تنتظر الدفع أو الترقية'))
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
    final upgrade = row['kind'] == 'upgrade';
    final order = OrderChoice.requestedFromRow(row);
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
                          child: Text(
                            upgrade ? 'ترقية من ${OrderChoice.activeFromRow(row).label} إلى ${order.label}' : 'طلب ${order.label}',
                            style: TextStyle(fontSize: 11.5, color: AppColors.mulberry, fontWeight: upgrade ? FontWeight.w800 : FontWeight.w500),
                          ),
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
                      Text(upgrade ? 'ترقية' : 'فتح للنشر', style: const TextStyle(fontSize: 11)),
                      // طلبات الترقية دعوات مدفوعة، فما فيها رفض يحذفها.
                      if (!upgrade)
                        TextButton(
                          onPressed: _openingId == null ? () => _reject(row) : null,
                          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                          child: const Text('رفض'),
                        ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}
