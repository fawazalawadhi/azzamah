import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';
import '../../models/event_category.dart';
import '../../models/invitation_draft.dart';
import '../../models/template_model.dart' show TemplateModel, kPlanTierOrder, planTierLabel;
import '../../services/storage_service.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/smart_image.dart';
import '../../widgets/template_transfer_actions.dart';

/// إدارة حسابات الشركاء (المحلات المتفق معها): تحويل حساب لشريك، باقته،
/// عدد الدعوات المسموح، الإيقاف المؤقت، والظهور بقسم "شركاؤنا" بالموقع.
/// كل العمليات تمر عبر دوال admin_* بملف security-fix/phase9_partners.sql
/// (تتأكد إن المستدعي أدمن)، والجدول نفسه مقفول عن التطبيق مباشرة.
class AdminPartnersScreen extends StatefulWidget {
  const AdminPartnersScreen({super.key});

  @override
  State<AdminPartnersScreen> createState() => _AdminPartnersScreenState();
}

class _AdminPartnersScreenState extends State<AdminPartnersScreen> {
  bool _loading = true;
  String? _error;
  List<_Partner> _partners = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await supabase.rpc('admin_list_partners');
      final list = (rows as List).cast<Map<String, dynamic>>().map(_Partner.fromJson).toList();
      if (!mounted) return;
      setState(() {
        _partners = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = adminPartnerError(e);
      });
    }
  }

  Future<void> _openEditor([_Partner? partner]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _PartnerEditor(partner: partner),
    );
    if (saved == true) _load();
  }

  Future<void> _remove(_Partner p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إزالة الشريك؟'),
        content: Text('حساب ${p.email} يرجع حساب عادي. دعواته المنشورة تبقى كما هي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('admin_remove_partner', params: {'p_user_id': p.userId});
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminPartnerError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppBar(title: const Text('الشركاء')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.mulberry,
        foregroundColor: Colors.white,
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('إضافة شريك'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.mulberry))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                      ],
                    ),
                  ),
                )
              : _partners.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'ما فيه شركاء بعد. اضغط "إضافة شريك" واكتب بريد حسابه.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        itemCount: _partners.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _PartnerCard(
                          partner: _partners[i],
                          onEdit: () => _openEditor(_partners[i]),
                          onRemove: () => _remove(_partners[i]),
                          onShowInvitations: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => _PartnerContentScreen(partner: _partners[i])),
                          ),
                        ),
                      ),
                    ),
    );
  }
}

/// يحوّل أخطاء السيرفر لرسائل عربية واضحة.
String adminPartnerError(Object e) {
  final t = e.toString();
  if (t.contains('user_not_found')) return 'ما لقينا حساب بهذا البريد. لازم الشريك يسجّل بالتطبيق أول.';
  if (t.contains('bad_plan')) return 'الباقة المختارة غير موجودة.';
  if (t.contains('not_admin')) return 'هذي الصفحة للأدمن فقط.';
  if (t.contains('partners_logo_url_https')) return 'رابط الشعار لازم يبدأ بـ https://';
  if (t.contains('PGRST202') || t.contains('Could not find the function') || t.contains('does not exist')) {
    return 'ميزة الشركاء تحتاج تشغيل ملف phase9_partners.sql في Supabase أول.';
  }
  return 'صار خطأ، تأكد من الاتصال وحاول مرة ثانية.';
}

class _Partner {
  final String userId;
  final String email;
  final String displayName;
  final String? logoUrl;
  final String planTier;
  final int limit;
  final int used;
  final int published;
  final bool active;
  final bool showOnSite;

  const _Partner({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.logoUrl,
    required this.planTier,
    required this.limit,
    required this.used,
    required this.published,
    required this.active,
    required this.showOnSite,
  });

  factory _Partner.fromJson(Map<String, dynamic> j) => _Partner(
        userId: j['user_id'] as String,
        email: (j['email'] as String?) ?? '',
        displayName: (j['display_name'] as String?) ?? '',
        logoUrl: j['logo_url'] as String?,
        planTier: (j['plan_tier'] as String?) ?? 'standard',
        limit: ((j['invitation_limit'] as num?) ?? 0).toInt(),
        used: ((j['used_count'] as num?) ?? 0).toInt(),
        published: ((j['published_count'] as num?) ?? 0).toInt(),
        active: (j['active'] as bool?) ?? true,
        showOnSite: (j['show_on_site'] as bool?) ?? false,
      );
}

class _PartnerCard extends StatelessWidget {
  final _Partner partner;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback onShowInvitations;

  const _PartnerCard({
    required this.partner,
    required this.onEdit,
    required this.onRemove,
    required this.onShowInvitations,
  });

  @override
  Widget build(BuildContext context) {
    final p = partner;
    final progress = p.limit <= 0 ? 1.0 : (p.used / p.limit).clamp(0.0, 1.0);
    final full = p.used >= p.limit;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Logo(url: p.logoUrl, name: p.displayName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.displayName.isEmpty ? 'بدون اسم' : p.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.mulberryDeep),
                      ),
                      Text(
                        p.email,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? onEdit() : onRemove(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(value: 'remove', child: Text('إزالة الشريك')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Chip(text: 'باقة ${planTierLabel(p.planTier)}', bg: AppColors.successBg, fg: AppColors.success),
                if (!p.active) const _Chip(text: 'موقوف', bg: AppColors.dangerBg, fg: AppColors.danger),
                if (p.showOnSite)
                  const _Chip(text: 'ظاهر بالموقع', bg: AppColors.mulberryTint, fg: AppColors.mulberry),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'استخدم ${p.used} من ${p.limit} · المنشورة حالياً ${p.published}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: AppColors.mulberryTint,
                color: full ? AppColors.danger : AppColors.mulberry,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onShowInvitations,
                icon: const Icon(Icons.list_alt_outlined, size: 18),
                label: const Text('دعواته وقوالبه'),
                style: TextButton.styleFrom(foregroundColor: AppColors.mulberry),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const _Chip({required this.text, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class _Logo extends StatelessWidget {
  final String? url;
  final String name;
  const _Logo({required this.url, required this.name});

  @override
  Widget build(BuildContext context) {
    final hasLogo = (url ?? '').startsWith('https://');
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: hasLogo
          ? SmartImage(path: url, fit: BoxFit.cover, width: 48, height: 48)
          : Text(
              name.isEmpty ? '؟' : name.characters.first,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: AppColors.mulberry),
            ),
    );
  }
}

/// نموذج إضافة/تعديل شريك.
class _PartnerEditor extends StatefulWidget {
  final _Partner? partner;
  const _PartnerEditor({this.partner});

  @override
  State<_PartnerEditor> createState() => _PartnerEditorState();
}

class _PartnerEditorState extends State<_PartnerEditor> {
  late final TextEditingController _email;
  late final TextEditingController _name;
  late final TextEditingController _logo;
  late final TextEditingController _limit;
  late String _plan;
  late bool _active;
  late bool _showOnSite;
  bool _saving = false;
  bool _uploading = false;
  String? _error;

  static const _plans = ['standard', 'plus', 'professional'];

  @override
  void initState() {
    super.initState();
    final p = widget.partner;
    _email = TextEditingController(text: p?.email ?? '');
    _name = TextEditingController(text: p?.displayName ?? '');
    _logo = TextEditingController(text: p?.logoUrl ?? '');
    _limit = TextEditingController(text: '${p?.limit ?? 10}');
    _plan = p?.planTier ?? 'standard';
    _active = p?.active ?? true;
    _showOnSite = p?.showOnSite ?? false;
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _logo.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90, maxWidth: 600);
    if (file == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final url = await StorageService.uploadBytes(bytes, file.name, bucket: 'covers');
      if (!mounted) return;
      setState(() {
        _logo.text = url;
        _uploading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = StorageService.userMessage(e) ?? 'تعذّر رفع الشعار، حاول مرة ثانية.';
      });
    }
  }

  Future<void> _save() async {
    final email = _email.text.trim();
    final limit = int.tryParse(_limit.text.trim());
    final logo = _logo.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'اكتب بريد حساب الشريك.');
      return;
    }
    if (limit == null || limit < 0) {
      setState(() => _error = 'اكتب عدد الدعوات المسموح (رقم).');
      return;
    }
    if (logo.isNotEmpty && !logo.startsWith('https://')) {
      setState(() => _error = 'رابط الشعار لازم يبدأ بـ https://');
      return;
    }
    if (_showOnSite && _name.text.trim().isEmpty) {
      setState(() => _error = 'اكتب اسم الشريك عشان يظهر بالموقع.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await supabase.rpc('admin_upsert_partner', params: {
        'p_email': email,
        'p_display_name': _name.text.trim(),
        'p_logo_url': logo.isEmpty ? null : logo,
        'p_plan_tier': _plan,
        'p_invitation_limit': limit,
        'p_active': _active,
        'p_show_on_site': _showOnSite,
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = adminPartnerError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.partner != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isEdit ? 'تعديل الشريك' : 'إضافة شريك',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep),
            ),
            const SizedBox(height: 4),
            const Text(
              'الشريك لازم يكون مسجّل بالتطبيق. اكتب نفس البريد اللي سجّل فيه.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _email,
              enabled: !isEdit,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'بريد حساب الشريك'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'اسم المحل (يظهر بالموقع)'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _logo,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رابط الشعار (اختياري)'),
                  ),
                ),
                const SizedBox(width: 8),
                _uploading
                    ? const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton.filledTonal(
                        tooltip: 'رفع شعار',
                        onPressed: _pickLogo,
                        icon: const Icon(Icons.upload_outlined),
                      ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('الباقة المتفق عليها', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final t in _plans.where(kPlanTierOrder.contains))
                  ChoiceChip(
                    label: Text(planTierLabel(t)),
                    selected: _plan == t,
                    selectedColor: AppColors.mulberryTint,
                    onSelected: (_) => setState(() => _plan = t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _limit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'عدد الدعوات المسموح',
                helperText: 'الدعوة المحذوفة تبقى محسوبة من العدد.',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.mulberry,
              title: const Text('الحساب شغّال'),
              subtitle: const Text('لو أوقفته، ما يقدر ينشر دعوات جديدة.'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.mulberry,
              title: const Text('يظهر بقسم "شركاؤنا" بالموقع'),
              value: _showOnSite,
              onChanged: (v) => setState(() => _showOnSite = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.mulberry,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              onPressed: _saving || _uploading ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

/// دعوات الشريك المنشورة (الموجودة حالياً، بدون المحذوفة) وقوالبه الخاصة:
/// الأدمن يشوفها وينزّلها كملف ZIP، ويحدد حد قوالبه. الصلاحية تتحقق
/// بالسيرفر (admin_partner_invitations و phase31_partner_templates.sql).
class _PartnerContentScreen extends StatefulWidget {
  final _Partner partner;
  const _PartnerContentScreen({required this.partner});

  @override
  State<_PartnerContentScreen> createState() => _PartnerContentScreenState();
}

class _PartnerContentScreenState extends State<_PartnerContentScreen> {
  late Future<List<Map<String, dynamic>>> _invitations;
  late Future<Map<String, dynamic>> _templates;

  @override
  void initState() {
    super.initState();
    _invitations = _fetchInvitations();
    _templates = _fetchTemplates();
  }

  Future<List<Map<String, dynamic>>> _fetchInvitations() async {
    final rows = await supabase.rpc('admin_partner_invitations', params: {'p_user_id': widget.partner.userId});
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> _fetchTemplates() async {
    final data = await supabase.rpc('admin_partner_templates', params: {'p_user_id': widget.partner.userId});
    return Map<String, dynamic>.from(data as Map);
  }

  Future<InvitationDraft> _invitationDraft(String id) async {
    // سياسة القراءة تسمح للأدمن بس بقراءة دعوة غيره.
    final row = await supabase.from('invitations').select('draft_json').eq('id', id).single();
    return InvitationDraft.fromJson(Map<String, dynamic>.from(row['draft_json'] as Map));
  }

  Future<void> _editTemplateLimit(int current) async {
    final controller = TextEditingController(text: '$current');
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حد القوالب الخاصة'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'كم قالب خاص يقدر يحفظ؟', helperText: 'الافتراضي 3'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () {
              final n = int.tryParse(controller.text.trim());
              if (n != null && n >= 0 && n <= 1000) Navigator.pop(ctx, n);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    try {
      await supabase.rpc('admin_set_partner_template_limit', params: {'p_user_id': widget.partner.userId, 'p_limit': value});
      if (!mounted) return;
      setState(() {
        _templates = _fetchTemplates();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_contentError(e))));
    }
  }

  static String _contentError(Object e) {
    final t = e.toString();
    if (t.contains('admin_partner_templates') || t.contains('admin_set_partner_template_limit') || t.contains('PGRST202')) {
      return 'تحتاج تشغيل ملف phase31_partner_templates.sql في Supabase أول.';
    }
    return adminPartnerError(e);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partner;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.pageBg,
        appBar: AppBar(
          title: Text(p.displayName.isEmpty ? p.email : p.displayName),
          bottom: const TabBar(tabs: [Tab(text: 'دعواته'), Tab(text: 'قوالبه')]),
        ),
        body: TabBarView(children: [_invitationsTab(), _templatesTab()]),
      ),
    );
  }

  Widget _loaded<T>(Future<T> future, Widget Function(T data) builder) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(color: AppColors.mulberry));
        }
        if (snap.hasError) {
          return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_contentError(snap.error!), textAlign: TextAlign.center)));
        }
        return builder(snap.data as T);
      },
    );
  }

  Widget _invitationsTab() {
    return _loaded<List<Map<String, dynamic>>>(_invitations, (rows) {
      if (rows.isEmpty) {
        return const Center(child: Text('ما نشر أي دعوة بعد.', style: TextStyle(color: AppColors.textMuted)));
      }
      final fmt = DateFormat('d MMM y', 'ar');
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final r = rows[i];
          final published = DateTime.tryParse('${r['published_at'] ?? ''}');
          final title = '${r['title'] ?? ''}';
          final slug = '${r['slug'] ?? ''}';
          final tier = '${r['plan_tier'] ?? 'free'}';
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(['باقة ${planTierLabel(tier)}', if (published != null) fmt.format(published.toLocal())].join(' · ')),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'فتح الدعوة',
                    icon: const Icon(Icons.open_in_new_rounded, color: AppColors.mulberry),
                    onPressed: () => launchUrl(Uri.parse(StorageService.guestUrlForSlug(slug)), mode: LaunchMode.externalApplication),
                  ),
                  Builder(
                    builder: (btnContext) => IconButton(
                      tooltip: 'تنزيل',
                      icon: const Icon(Icons.download_rounded, color: AppColors.mulberry),
                      onPressed: () => exportDraftWithUi(
                        btnContext,
                        name: title.isEmpty ? slug : title,
                        requiredPlan: tier,
                        loadDraft: () => _invitationDraft('${r['id']}'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Widget _templatesTab() {
    return _loaded<Map<String, dynamic>>(_templates, (data) {
      final limit = (data['template_limit'] as num?)?.toInt() ?? 3;
      final rows = ((data['templates'] as List?) ?? const []).cast<Map<String, dynamic>>();
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              leading: const Icon(Icons.tune_rounded, color: AppColors.mulberry),
              title: Text('حد القوالب الخاصة: $limit', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('المحفوظ حالياً ${rows.length}'),
              trailing: TextButton(onPressed: () => _editTemplateLimit(limit), child: const Text('تغيير')),
            ),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('ما حفظ أي قالب خاص.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _templateTile(r),
            ),
        ],
      );
    });
  }

  Widget _templateTile(Map<String, dynamic> r) {
    final thumb = (r['thumbnail_image_path'] as String?) ?? '';
    final template = TemplateModel(
      id: '${r['id']}',
      name: '${r['name'] ?? ''}',
      category: EventCategoryLabel.fromKey('${r['category'] ?? 'general'}'),
      thumbnailImagePath: thumb,
      isSystemTemplate: false,
      ownerUserId: widget.partner.userId,
      createdAt: DateTime.tryParse('${r['created_at'] ?? ''}') ?? DateTime.now(),
      requiredPlan: '${r['required_plan'] ?? 'free'}',
    );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 44,
            height: 56,
            child: thumb.isEmpty
                ? const ColoredBox(color: AppColors.mulberryTint, child: Icon(Icons.image_outlined, color: AppColors.mulberry))
                : SmartImage(path: thumb, fit: BoxFit.cover),
          ),
        ),
        title: Text(template.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(template.category.arabicLabel),
        trailing: Builder(
          builder: (btnContext) => IconButton(
            tooltip: 'تنزيل',
            icon: const Icon(Icons.download_rounded, color: AppColors.mulberry),
            onPressed: () => exportTemplateWithUi(btnContext, template),
          ),
        ),
      ),
    );
  }
}
