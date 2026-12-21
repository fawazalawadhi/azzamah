import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/template_model.dart' show planTierLabel;
import '../../models/order_plan.dart';
import '../../services/order_service.dart';
import '../../widgets/admin_order_picker.dart';
import '../../services/invitation_overrides.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';

/// شاشة الأدمن لإدارة باقات الدعوات (المرحلة 4 من خطة نظام الباقات).
///
/// بعد الانتقال من نموذج "باقة على الحساب" إلى "باقة لكل دعوة"، الأدمن
/// يبحث عن **دعوة** (بالبريد الإلكتروني لصاحبها أو بالرقم المرجعي القصير
/// المرفق بإيصال الدفع)، يشوف باقتها الحالية، ويغيّرها بضغطة. الضغط على
/// أي دعوة بالقائمة يفتح بطاقة استهلاكها الفعلي (ردود RSVP، تذاكر QR،
/// القالب المستخدم) مقابل حدود باقتها.
///
/// كل التحقق من صلاحية الأدمن يصير فعلياً بقاعدة البيانات (admin_search_users
/// و admin_set_invitation_plan و admin_get_invitation_usage)، مو بس بالواجهة
/// - حتى لو حد لعب بالكود محلياً ما يقدر يغيّر باقة دعوة بدون صلاحية أدمن
/// حقيقية.
class AdminPlansScreen extends StatefulWidget {
  const AdminPlansScreen({super.key});

  @override
  State<AdminPlansScreen> createState() => _AdminPlansScreenState();
}

class _AdminPlansScreenState extends State<AdminPlansScreen> {
  final _searchController = TextEditingController();
  bool _searching = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  // يتتبّع أي دعوة حالياً قيد تحديث الباقة عشان نعطّل زرها بس هي (مو كل القائمة)
  String? _updatingInvitationId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() { _searching = true; _error = null; });

    try {
      final rows = (await supabase.rpc('admin_search_users', params: {'p_query': query}) as List).cast<Map<String, dynamic>>();
      await _addOrderColumns(rows);
      if (!mounted) return;
      setState(() {
        _results = rows;
        _searching = false;
        if (_results.isEmpty) _error = 'ما فيه دعوة بالبريد أو الرقم المرجعي "$query"';
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e.message.contains('غير مصرّح')
            ? 'هذا الحساب ما عنده صلاحية أدمن فعلياً بقاعدة البيانات'
            : 'تعذّر البحث: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _searching = false; _error = 'تعذّر البحث، تأكد من الاتصال'; });
    }
  }

  /// يضيف لكل نتيجة الباقة المطلوبة والبوابة وتخصيص التذاكر (البحث ما
  /// يرجّعها). أعمدة phase25 لو موجودة، وإلا الأساسية بس.
  Future<void> _addOrderColumns(List<Map<String, dynamic>> rows) async {
    final ids = rows.map((r) => r['invitation_id']).whereType<String>().toList();
    if (ids.isEmpty) return;
    for (final cols in const [
      'id, payment_status, requested_plan_tier, requested_gate, max_qr_tickets_override, upgrade_requested_at, published:draft_json->>isPublished',
      'id, payment_status, requested_plan_tier, max_qr_tickets_override, published:draft_json->>isPublished',
      'id, payment_status, requested_plan_tier',
    ]) {
      try {
        final x = await supabase.from('invitations').select(cols).inFilter('id', ids);
        final byId = {for (final r in (x as List).cast<Map<String, dynamic>>()) r['id']: r};
        for (final r in rows) {
          final e = byId[r['invitation_id']];
          if (e != null) r.addAll(Map<String, dynamic>.from(e)..remove('id'));
        }
        return;
      } catch (_) {}
    }
  }

  Future<void> _pickOrder(Map<String, dynamic> invitation) async {
    final paid = (invitation['plan_tier'] as String? ?? 'free') != 'free';
    final picked = await pickAdminOrder(
      context,
      title: paid ? 'تغيير باقة الدعوة' : 'تفعيل الدعوة',
      subtitle: '"${invitation['invitation_name'] ?? invitation['reference_code']}" · رقم مرجعي ${invitation['reference_code']}',
      requested: invitation['requested_plan_tier'] != null ? OrderChoice.requestedFromRow(invitation) : null,
      current: paid ? OrderChoice.activeFromRow(invitation) : null,
      confirmLabel: 'التالي',
    );
    if (picked == null || !mounted) return;
    await _changePlan(invitation, picked);
  }

  Future<void> _changePlan(Map<String, dynamic> invitation, OrderChoice order) async {
    final referenceCode = invitation['reference_code'] as String;
    final invitationId = invitation['invitation_id'] as String;
    final invitationName = invitation['invitation_name'] as String? ?? referenceCode;
    final currentTier = invitation['plan_tier'] as String? ?? 'free';
    final paid = currentTier != 'free';
    final currentLabel = paid ? OrderChoice.activeFromRow(invitation).label : planTierLabel(currentTier);
    final newTier = order.tier;
    if (paid && order == OrderChoice.activeFromRow(invitation)) return;

    final discountCodeController = TextEditingController();
    bool checkingCode = false;
    String? codeCheckResult; // null = لسه ما تحقق، غير null = نص النتيجة (صحيح أو سبب الرفض)
    bool codeIsValid = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> checkCode() async {
            final code = discountCodeController.text.trim();
            if (code.isEmpty) return;
            setDialogState(() { checkingCode = true; codeCheckResult = null; });
            try {
              final rows = await supabase.rpc('validate_discount_code', params: {
                'p_code': code,
                'p_tier': newTier,
              }) as List;
              final row = rows.first as Map<String, dynamic>;
              final reasons = {
                'not_found': 'الكود غير موجود',
                'inactive': 'الكود متوقف حالياً',
                'expired': 'انتهت صلاحية الكود',
                'max_uses_reached': 'استُنفد عدد استخدامات الكود',
                'tier_not_applicable': 'الكود لا يطبّق على باقة "${planTierLabel(newTier)}"',
              };
              setDialogState(() {
                checkingCode = false;
                codeIsValid = row['valid'] == true;
                codeCheckResult = codeIsValid
                    ? '✓ صحيح - خصم ${row['discount_value']}${row['discount_type'] == 'percent' ? '٪' : ' ريال يمني قديم'}'
                    : (reasons[row['reason']] ?? 'كود غير صالح');
              });
            } catch (_) {
              setDialogState(() { checkingCode = false; codeCheckResult = 'تعذّر التحقق، تأكد من الاتصال'; });
            }
          }

          return AlertDialog(
            title: const Text('تأكيد تغيير الباقة'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تغيير باقة دعوة "$invitationName" (رقم مرجعي: $referenceCode)\n'
                  'من "$currentLabel" إلى "${order.label}"؟',
                ),
                if (invitation['requested_plan_tier'] != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'العميل طلب: ${OrderChoice.requestedFromRow(invitation).label}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.goldDeep, fontWeight: FontWeight.w600),
                  ),
                ],
                // كود الخصم: كل الباقات مدفوعة.
                ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: discountCodeController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'كود خصم استخدمه العميل؟ (اختياري)',
                      hintText: 'اتركه فاضي لو ما فيه كود',
                    ),
                    onChanged: (_) => setDialogState(() => codeCheckResult = null),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: checkingCode ? null : checkCode,
                      child: checkingCode
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('تحقق من الكود'),
                    ),
                  ),
                  if (codeCheckResult != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      codeCheckResult!,
                      style: TextStyle(color: codeIsValid ? AppColors.success : AppColors.danger, fontSize: 13),
                    ),
                  ],
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
            ],
          );
        },
      ),
    );
    if (confirmed != true) return;

    final discountCode = discountCodeController.text.trim();

    setState(() => _updatingInvitationId = invitationId);

    try {
      if (discountCode.isNotEmpty) {
        final redeemed = await supabase.rpc('redeem_discount_code', params: {'p_code': discountCode}) as bool;
        if (!redeemed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('الكود "$discountCode" غير صالح أو استُنفد - راح تكمل ترقية الباقة بدونه')),
          );
        }
      }

      await adminActivateOrder(referenceCode: referenceCode, invitationId: invitationId, order: order);
      // صفحة الضيف المنشورة تنعاد بحدود الباقة الجديدة (والتذاكر والحارس).
      var republished = false;
      try {
        republished = await republishInvitationPage(invitationId);
      } catch (_) {}
      final fresh = await fetchInvitationOverrides(invitationId);
      if (!mounted) return;
      setState(() {
        final idx = _results.indexWhere((r) => r['invitation_id'] == invitationId);
        if (idx >= 0) {
          _results[idx] = {
            ..._results[idx],
            'plan_tier': newTier,
            'payment_status': 'active',
            'max_qr_tickets_override': fresh?['max_qr_tickets_override'],
            'upgrade_requested_at': null,
          };
        }
        _updatingInvitationId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم: "$invitationName" صارت ${order.label}${republished ? '، وانحدّثت صفحة الضيوف' : ''}')),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _updatingInvitationId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر التحديث: ${e.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _updatingInvitationId = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر التحديث')));
    }
  }

  Future<void> _openUsage(Map<String, dynamic> invitation) async {
    final referenceCode = invitation['reference_code'] as String;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UsageSheet(
        referenceCode: referenceCode,
        invitationId: invitation['invitation_id'] as String,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة باقات الدعوات')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'ابحث بالبريد الإلكتروني أو الرقم المرجعي...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _searching ? null : _search,
                    child: _searching
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('بحث'),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
              ),
            Expanded(
              child: _results.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'ابحث ببريد صاحب الدعوة أو بالرقم المرجعي عشان تشوف باقة الدعوة الحالية وتغيّرها.\n'
                          'اضغط على أي دعوة لعرض استهلاكها الفعلي (ردود، تذاكر QR، القالب المستخدم).\n'
                          'مفيد خصوصاً لتفعيل الترقية اليدوية (تحويل بنكي/محفظة) لحد ما تُربط بوابة الدفع.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _InvitationPlanTile(
                        invitation: _results[i],
                        isUpdating: _updatingInvitationId == _results[i]['invitation_id'],
                        onChangePlan: () => _pickOrder(_results[i]),
                        onTap: () => _openUsage(_results[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitationPlanTile extends StatelessWidget {
  final Map<String, dynamic> invitation;
  final bool isUpdating;
  final VoidCallback onChangePlan;
  final VoidCallback onTap;

  const _InvitationPlanTile({
    required this.invitation,
    required this.isUpdating,
    required this.onChangePlan,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = invitation['invitation_name'] as String? ?? '(بدون اسم)';
    final ownerEmail = invitation['owner_email'] as String? ?? '(بدون بريد)';
    final referenceCode = invitation['reference_code'] as String? ?? '—';
    final currentTier = invitation['plan_tier'] as String? ?? 'free';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: _tierColor(currentTier),
                child: Icon(_tierIcon(currentTier), color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                    Text(ownerEmail, style: const TextStyle(fontSize: 11, color: AppColors.textMuted), overflow: TextOverflow.ellipsis),
                    Text('رقم مرجعي: $referenceCode', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              isUpdating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: onChangePlan,
                          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, shape: const StadiumBorder()),
                          child: Text(currentTier == 'free' ? 'تفعيل' : OrderChoice.activeFromRow(invitation).label),
                        ),
                        if (invitation['upgrade_requested_at'] != null && invitation['requested_plan_tier'] != null)
                          Text('طلب ترقية: ${OrderChoice.requestedFromRow(invitation).label}',
                              style: const TextStyle(fontSize: 11, color: AppColors.mulberry, fontWeight: FontWeight.w700))
                        else if (currentTier == 'free' && invitation['requested_plan_tier'] != null)
                          Text('طلب ${OrderChoice.requestedFromRow(invitation).label}',
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                      ],
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Color _tierColor(String tier) {
    switch (tier) {
      case 'professional':
        return AppColors.pinkDeep;
      case 'plus':
        return AppColors.pink;
      case 'standard':
        return AppColors.blueDeep;
      default:
        return AppColors.textMuted;
    }
  }

  IconData _tierIcon(String tier) {
    switch (tier) {
      case 'professional':
        return Icons.workspace_premium;
      case 'plus':
        return Icons.auto_awesome;
      case 'standard':
        return Icons.star;
      default:
        return Icons.person_outline;
    }
  }
}

/// بطاقة استهلاك دعوة واحدة فعلياً مقابل حدود باقتها الحالية (بند 4 من
/// المرحلة 4): عدد ردود RSVP من الحد، عدد تذاكر QR من الحد، والقالب
/// المستخدم وباقته المطلوبة. تُحمَّل عند فتح الدعوة (admin_get_invitation_usage)
/// كي تبقى الشاشة الرئيسية خفيفة ولا تجيب استهلاك كل دعوة مسبقاً.
class _UsageSheet extends StatefulWidget {
  final String referenceCode;
  final String invitationId;
  const _UsageSheet({required this.referenceCode, required this.invitationId});

  @override
  State<_UsageSheet> createState() => _UsageSheetState();
}

class _UsageSheetState extends State<_UsageSheet> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _usage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.rpc('admin_get_invitation_usage', params: {
        'p_reference_code': widget.referenceCode,
      }) as List;
      if (!mounted) return;
      setState(() {
        _usage = rows.isNotEmpty ? Map<String, dynamic>.from(rows.first as Map) : null;
        _loading = false;
        if (_usage == null) _error = 'تعذّر إيجاد بيانات استهلاك لهذه الدعوة';
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذّر تحميل الاستهلاك: ${e.message}'; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذّر تحميل الاستهلاك، تأكد من الاتصال'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.3,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, style: const TextStyle(color: AppColors.danger), textAlign: TextAlign.center),
                    ),
                  )
                : ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      Text(
                        _usage!['invitation_name'] as String? ?? widget.referenceCode,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'الباقة الحالية: ${planTierLabel(_usage!['plan_tier'] as String? ?? 'free')}',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 20),
                      _UsageRow(
                        icon: Icons.mark_email_read_outlined,
                        label: 'ردود RSVP',
                        used: (_usage!['rsvp_used'] as num?)?.toInt() ?? 0,
                        limit: (_usage!['rsvp_limit'] as num?)?.toInt(),
                      ),
                      const SizedBox(height: 12),
                      _UsageRow(
                        icon: Icons.qr_code_2,
                        label: 'تذاكر QR',
                        used: (_usage!['qr_used'] as num?)?.toInt() ?? 0,
                        limit: (_usage!['qr_limit'] as num?)?.toInt(),
                      ),
                      const SizedBox(height: 20),
                      _InvitationOverridesCard(
                        invitationId: widget.invitationId,
                        planQrLimit: (_usage!['qr_limit'] as num?)?.toInt(),
                        onSaved: _load,
                      ),
                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.palette_outlined, size: 20, color: AppColors.textMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _usage!['template_name'] != null
                                  ? 'القالب المستخدم: ${_usage!['template_name']}'
                                      '${_usage!['template_required_plan'] != null ? ' (${planTierLabel(_usage!['template_required_plan'] as String? ?? 'free')})' : ''}'
                                  : 'ما فيه قالب نظام مرتبط بهذه الدعوة',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int used;
  final int? limit;

  const _UsageRow({required this.icon, required this.label, required this.used, required this.limit});

  @override
  Widget build(BuildContext context) {
    final isOverOrAt = limit != null && used >= limit!;
    final progress = limit != null && limit! > 0 ? (used / limit!).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: AppColors.textMuted),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontSize: 13)),
            const Spacer(),
            Text(
              limit != null ? '$used من $limit' : '$used (غير محدود)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isOverOrAt ? AppColors.danger : AppColors.textDark,
              ),
            ),
          ],
        ),
        if (limit != null) ...[
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.line,
              color: isOverOrAt ? AppColors.danger : AppColors.blueDeep,
            ),
          ),
        ],
      ],
    );
  }
}

/// تخصيص باقة دعوة وحدة (phase22): عدد تذاكر/ضيوف فوق حد الباقة، وإخفاء
/// "صنع بواسطة عزّامة". الحفظ عبر admin_set_invitation_overrides (للأدمن بس
/// بقاعدة البيانات)، وبعده نعيد توليد صفحة الضيف لو الدعوة منشورة عشان
/// التغيير يطلع فوراً.
class _InvitationOverridesCard extends StatefulWidget {
  final String invitationId;
  final int? planQrLimit;
  final Future<void> Function() onSaved;

  const _InvitationOverridesCard({required this.invitationId, required this.planQrLimit, required this.onSaved});

  @override
  State<_InvitationOverridesCard> createState() => _InvitationOverridesCardState();
}

class _InvitationOverridesCardState extends State<_InvitationOverridesCard> {
  final _qr = TextEditingController();
  bool _hideWatermark = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _qr.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final row = await fetchInvitationOverrides(widget.invitationId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (row == null) {
        _error = 'شغّل ملف phase22 في Supabase أول عشان يشتغل التخصيص.';
        return;
      }
      final q = row['max_qr_tickets_override'];
      _qr.text = q is num ? q.toInt().toString() : '';
      _hideWatermark = row['hide_watermark'] == true;
    });
  }

  Future<void> _save() async {
    final raw = _qr.text.trim();
    final qr = raw.isEmpty ? null : int.tryParse(raw);
    if (raw.isNotEmpty && (qr == null || qr < 1 || qr > 5000)) {
      setState(() => _status = 'اكتب رقم من 1 إلى 5000، أو خلّه فاضي عشان يرجع حسب الباقة.');
      return;
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await supabase.rpc('admin_set_invitation_overrides', params: {
        'p_invitation_id': widget.invitationId,
        'p_max_qr_tickets': qr,
        'p_hide_watermark': _hideWatermark,
      });
      final refreshed = await republishInvitationPage(widget.invitationId);
      if (!mounted) return;
      setState(() {
        _status = refreshed
            ? 'انحفظ التخصيص وتحدّثت صفحة الضيف.'
            : 'انحفظ التخصيص. صفحة الضيف تتحدّث لما تنفتح الدعوة وتنشر.';
      });
      await widget.onSaved();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _status = e.code == '42501' ? 'هذا الحساب ما عنده صلاحية أدمن فعلياً' : 'ما انحفظ: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'انحفظ التخصيص، بس ما قدرت أحدّث صفحة الضيف. افتح الدعوة وانشرها من جديد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final planText = widget.planQrLimit == null
        ? 'حسب الباقة'
        : widget.planQrLimit == 0
            ? 'الباقة ما فيها تذاكر'
            : 'حسب الباقة: ${widget.planQrLimit}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mulberryTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: _loading
          ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
          : _error != null
              ? Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 20, color: AppColors.mulberry),
                        SizedBox(width: 8),
                        Text('تخصيص باقة هذي الدعوة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _qr,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'عدد تذاكر الباركود (الضيوف)',
                        hintText: planText,
                        helperText: 'فاضي = حسب الباقة. الرقم يفتح التذاكر والحارس لهذي الدعوة.',
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('إخفاء «صنع بواسطة عزّامة»', style: TextStyle(fontSize: 14)),
                      subtitle: const Text('من صفحة الضيف وملف PDF لهذي الدعوة بس', style: TextStyle(fontSize: 12)),
                      value: _hideWatermark,
                      onChanged: _saving ? null : (v) => setState(() => _hideWatermark = v),
                    ),
                    if (_status != null) ...[
                      Text(_status!, style: const TextStyle(fontSize: 12.5, color: AppColors.ink, height: 1.5)),
                      const SizedBox(height: 8),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('حفظ التخصيص'),
                      ),
                    ),
                  ],
                ),
    );
  }
}
