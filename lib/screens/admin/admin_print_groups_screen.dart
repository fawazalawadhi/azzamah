import 'package:flutter/material.dart';

import '../../models/print_models.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import 'print_admin_common.dart';

/// أقسام المطبوعات (دعوات، توزيعات...) والمناسبات (زفاف، تخرج...):
/// إضافة، تعديل الاسم، ترتيب بالسحب، إظهار وإخفاء، وحذف.
class AdminPrintGroupsScreen extends StatelessWidget {
  const AdminPrintGroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.pageBg,
        appBar: AppBar(
          title: const Text('الأقسام والمناسبات'),
          bottom: const TabBar(
            labelColor: AppColors.mulberryDeep,
            indicatorColor: AppColors.mulberry,
            tabs: [Tab(text: 'الأقسام'), Tab(text: 'المناسبات')],
          ),
        ),
        body: const TabBarView(children: [_GroupList(kind: 'section'), _GroupList(kind: 'occasion')]),
      ),
    );
  }
}

/// مربع حوار اسم قسم أو مناسبة. يرجع null لو ألغى أو تركه فاضي.
Future<String?> askPrintGroupName(BuildContext context, {required String title, String initial = ''}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _NameDialog extends StatefulWidget {
  final String title;
  final String initial;
  const _NameDialog({required this.title, required this.initial});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'الاسم'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(context, _name.text), child: const Text('حفظ')),
        ],
      );
}

class _GroupList extends StatefulWidget {
  final String kind;
  const _GroupList({required this.kind});

  @override
  State<_GroupList> createState() => _GroupListState();
}

class _GroupListState extends State<_GroupList> with AutomaticKeepAliveClientMixin {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<PrintGroup> _items = [];

  bool get _isSection => widget.kind == 'section';
  String get _one => _isSection ? 'قسم' : 'مناسبة';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('print_categories')
          .select()
          .eq('kind', widget.kind)
          .order('sort_order')
          .order('created_at');
      if (!mounted) return;
      setState(() {
        _items = rows.map(PrintGroup.fromJson).toList();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = printAdminError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) printSnack(context, 'ما انحفظ: ${printAdminError(e)}');
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    final name = await askPrintGroupName(context, title: _isSection ? 'قسم جديد' : 'مناسبة جديدة');
    if (name == null) return;
    final order = _items.isEmpty ? 1 : _items.last.sortOrder + 1;
    await _run(() async {
      await supabase.from('print_categories').insert(PrintGroup(kind: widget.kind, name: name, sortOrder: order).toRow());
    });
  }

  Future<void> _rename(PrintGroup g) async {
    final name = await askPrintGroupName(context, title: 'تعديل ال$_one', initial: g.name);
    if (name == null || name == g.name) return;
    await _run(() async {
      await supabase.from('print_categories').update({'name': name}).eq('id', g.id!);
    });
  }

  Future<void> _delete(PrintGroup g) async {
    final ok = await printConfirm(
      context,
      title: 'حذف «${g.name}»؟',
      body: _isSection ? 'منتجاته ما تنحذف، تبقى بدون قسم.' : 'المنتجات ما تنحذف.',
    );
    if (!ok) return;
    await _run(() async {
      await supabase.from('print_categories').delete().eq('id', g.id!);
    });
  }

  Future<void> _reorder(int from, int to) async {
    final list = List<PrintGroup>.of(_items);
    final item = list.removeAt(from);
    list.insert(to > from ? to - 1 : to, item);
    setState(() => _items = list);
    await _run(() async {
      for (var i = 0; i < list.length; i++) {
        await supabase.from('print_categories').update({'sort_order': i + 1}).eq('id', list[i].id!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return PrintLoadError(message: _error!, onRetry: _load);
    return Column(
      children: [
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: _items.isEmpty
              ? PrintEmpty(icon: Icons.category_outlined, message: 'أضف أول $_one.')
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  buildDefaultDragHandles: false,
                  itemCount: _items.length,
                  onReorder: _busy ? (_, __) {} : _reorder,
                  itemBuilder: (_, i) {
                    final g = _items[i];
                    return Card(
                      key: ValueKey(g.id),
                      child: ListTile(
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_indicator, color: AppColors.textMuted),
                        ),
                        title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: g.visible ? null : const Text('مخفي من الموقع', style: TextStyle(fontSize: 12)),
                        onTap: _busy ? null : () => _rename(g),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: g.visible,
                              activeThumbColor: AppColors.mulberry,
                              onChanged: _busy
                                  ? null
                                  : (v) => _run(() async {
                                        await supabase.from('print_categories').update({'visible': v}).eq('id', g.id!);
                                      }),
                            ),
                            IconButton(
                              tooltip: 'حذف',
                              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                              onPressed: _busy ? null : () => _delete(g),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.add_rounded),
                label: Text(_isSection ? 'إضافة قسم' : 'إضافة مناسبة'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
