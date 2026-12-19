import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/social_link.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';

/// شاشة الأدمن لروابط السوشيل ميديا: إضافة، تعديل، حذف، ترتيب، إظهار/إخفاء.
/// الروابط تطلع بفوتر الموقع وبقائمة التطبيق الجانبية. الكتابة على الجدول
/// للأدمن بس (RLS في phase22)، والقراءة للكل.
class AdminSocialLinksScreen extends StatefulWidget {
  const AdminSocialLinksScreen({super.key});

  @override
  State<AdminSocialLinksScreen> createState() => _AdminSocialLinksScreenState();
}

class _AdminSocialLinksScreenState extends State<AdminSocialLinksScreen> {
  static const _table = 'site_social_links';

  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<SocialLink> _links = [];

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
      final rows = await supabase.from(_table).select().order('sort_order').order('created_at');
      if (!mounted) return;
      setState(() {
        _links = (rows as List).map((r) => SocialLink.fromJson(Map<String, dynamic>.from(r as Map))).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الروابط. تأكد إن ملف phase22 انشغّل في Supabase.';
      });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _errorText(Object e) {
    if (e is PostgrestException) {
      if (e.code == '42501') return 'هذا الحساب ما عنده صلاحية أدمن فعلياً بقاعدة البيانات';
      return e.message;
    }
    return 'تأكد من الاتصال وحاول مرة ثانية';
  }

  Future<void> _edit([SocialLink? link]) async {
    final result = await showDialog<SocialLink>(
      context: context,
      builder: (_) => _SocialLinkDialog(link: link),
    );
    if (result == null) return;
    setState(() => _saving = true);
    try {
      final data = {
        'platform': result.platform,
        'label': (result.label ?? '').trim().isEmpty ? null : result.label!.trim(),
        'url': result.url.trim(),
        'visible': result.visible,
      };
      if (link?.id == null) {
        final nextOrder = _links.isEmpty ? 0 : _links.map((l) => l.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
        await supabase.from(_table).insert({...data, 'sort_order': nextOrder});
      } else {
        await supabase.from(_table).update(data).eq('id', link!.id!);
      }
      await _load();
      _snack('تم حفظ الرابط');
    } catch (e) {
      _snack('ما انحفظ الرابط: ${_errorText(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(SocialLink link) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الرابط'),
        content: Text('تحذف رابط ${link.displayName} من الموقع والتطبيق؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      await supabase.from(_table).delete().eq('id', link.id!);
      await _load();
    } catch (e) {
      _snack('ما انحذف الرابط: ${_errorText(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleVisible(SocialLink link, bool visible) async {
    setState(() => _saving = true);
    try {
      await supabase.from(_table).update({'visible': visible}).eq('id', link.id!);
      await _load();
    } catch (e) {
      _snack('ما انحفظ: ${_errorText(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final list = [..._links];
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    setState(() {
      _links = list;
      _saving = true;
    });
    try {
      for (var i = 0; i < list.length; i++) {
        if (list[i].sortOrder != i) {
          await supabase.from(_table).update({'sort_order': i}).eq('id', list[i].id!);
        }
      }
      await _load();
    } catch (e) {
      _snack('ما انحفظ الترتيب: ${_errorText(e)}');
      await _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('روابط السوشيل ميديا'),
        bottom: _saving
            ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving || _loading || _error != null ? null : () => _edit(),
        icon: const Icon(Icons.add_link),
        label: const Text('إضافة رابط'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('حاول مرة ثانية')),
                      ],
                    ),
                  ),
                )
              : _links.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Text(
                          'ما فيه روابط. أضف حسابات عزّامة (إنستغرام، تيك توك...) وتطلع بفوتر الموقع وبقائمة التطبيق.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSoft, height: 1.6),
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                      itemCount: _links.length,
                      onReorder: _saving ? (_, __) {} : _reorder,
                      itemBuilder: (_, i) {
                        final l = _links[i];
                        return Card(
                          key: ValueKey(l.id ?? i),
                          child: ListTile(
                            leading: ReorderableDragStartListener(
                              index: i,
                              child: const Icon(Icons.drag_indicator, color: AppColors.textMuted),
                            ),
                            title: Text(l.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              l.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onTap: _saving ? null : () => _edit(l),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Tooltip(
                                  message: l.visible ? 'ظاهر' : 'مخفي',
                                  child: Switch(
                                    value: l.visible,
                                    onChanged: _saving ? null : (v) => _toggleVisible(l, v),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'حذف',
                                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                  onPressed: _saving ? null : () => _delete(l),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}

class _SocialLinkDialog extends StatefulWidget {
  final SocialLink? link;
  const _SocialLinkDialog({this.link});

  @override
  State<_SocialLinkDialog> createState() => _SocialLinkDialogState();
}

class _SocialLinkDialogState extends State<_SocialLinkDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _platform = widget.link?.platform ?? 'instagram';
  late final _label = TextEditingController(text: widget.link?.label ?? '');
  late final _url = TextEditingController(text: widget.link?.url ?? 'https://');
  late bool _visible = widget.link?.visible ?? true;

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.link == null ? 'رابط جديد' : 'تعديل الرابط'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _platform,
                decoration: const InputDecoration(labelText: 'المنصة'),
                items: kSocialPlatforms.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _platform = v ?? 'other'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _url,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرابط', hintText: 'https://instagram.com/azzamah'),
                validator: (v) => isValidSocialUrl(v ?? '') ? null : 'الرابط لازم يبدأ بـ https:// وبدون مسافات',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _label,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: 'الاسم اللي يطلع (اختياري)',
                  hintText: socialPlatformName(_platform),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ظاهر بالموقع والتطبيق'),
                value: _visible,
                onChanged: (v) => setState(() => _visible = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.pop(
              context,
              SocialLink(
                id: widget.link?.id,
                platform: _platform,
                label: _label.text,
                url: _url.text.trim(),
                sortOrder: widget.link?.sortOrder ?? 0,
                visible: _visible,
              ),
            );
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
