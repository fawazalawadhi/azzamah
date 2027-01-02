import 'package:flutter/material.dart';

import '../../models/print_models.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/smart_image.dart';
import 'admin_print_groups_screen.dart';
import 'admin_print_product_screen.dart';
import 'print_admin_common.dart';

/// «مطبوعات المناسبات» للأدمن: المنتجات (إضافة، تعديل، إظهار وإخفاء)،
/// والأقسام والمناسبات، ورسوم التوصيل. كل شي هنا يطلع في azzamah.com/prints.
class AdminPrintsScreen extends StatefulWidget {
  const AdminPrintsScreen({super.key});

  @override
  State<AdminPrintsScreen> createState() => _AdminPrintsScreenState();
}

class _AdminPrintsScreenState extends State<AdminPrintsScreen> {
  bool _loading = true;
  String? _error;
  List<PrintProduct> _products = [];
  List<PrintGroup> _groups = [];
  int? _deliveryFee;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final groups = await supabase.from('print_categories').select().order('sort_order').order('created_at');
      final products =
          await supabase.from('print_products').select().order('sort_order').order('created_at', ascending: false);
      final settings = await supabase.from('print_settings').select('delivery_fee_yer').maybeSingle();
      if (!mounted) return;
      setState(() {
        _groups = groups.map(PrintGroup.fromJson).toList();
        _products = products.map(PrintProduct.fromJson).toList();
        _deliveryFee = (settings?['delivery_fee_yer'] as num?)?.toInt();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = printAdminError(e);
      });
    }
  }

  Future<void> _edit([PrintProduct? product]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AdminPrintProductScreen(product: product)),
    );
    if (changed == true) _load();
  }

  Future<void> _openGroups() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPrintGroupsScreen()));
    _load();
  }

  Future<void> _toggleVisible(PrintProduct p, bool visible) async {
    try {
      await supabase.from('print_products').update({'visible': visible}).eq('id', p.id!);
      await _load();
    } catch (e) {
      if (mounted) printSnack(context, 'ما انحفظ: ${printAdminError(e)}');
    }
  }

  Future<void> _editDelivery() async {
    final result = await showDialog<({int? fee})>(
      context: context,
      builder: (_) => _DeliveryDialog(fee: _deliveryFee),
    );
    if (result == null) return;
    try {
      await supabase
          .from('print_settings')
          .update({'delivery_fee_yer': result.fee, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1);
      await _load();
    } catch (e) {
      if (mounted) printSnack(context, 'ما انحفظ: ${printAdminError(e)}');
    }
  }

  String _sectionName(String? id) {
    for (final g in _groups) {
      if (g.id == id) return g.visible ? g.name : '${g.name} (القسم مخفي)';
    }
    return 'بدون قسم';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppBar(title: const Text('مطبوعات المناسبات')),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة منتج'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PrintLoadError(
                  message: _error!,
                  onRetry: () {
                    setState(() => _loading = true);
                    _load();
                  },
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    children: [
                      _ShortcutCard(
                        icon: Icons.category_outlined,
                        title: 'الأقسام والمناسبات',
                        subtitle: 'أضف وعدّل ورتّب',
                        onTap: _openGroups,
                      ),
                      const SizedBox(height: 8),
                      _ShortcutCard(
                        icon: Icons.local_shipping_outlined,
                        title: 'رسوم التوصيل',
                        subtitle: _deliveryFee == null
                            ? 'فاضية: «يتحدد بالواتساب»'
                            : _deliveryFee == 0
                                ? 'مجاني'
                                : '${formatPrintNumber(_deliveryFee!)} ريال قديم داخل صنعاء',
                        onTap: _editDelivery,
                      ),
                      const SizedBox(height: 8),
                      _ShortcutCard(
                        icon: Icons.auto_awesome_outlined,
                        title: 'عرض جديد: ورقية + إلكترونية',
                        subtitle: 'مطبوعات ومعها دعوة إلكترونية بسعر واحد',
                        onTap: () => _edit(const PrintProduct(isPackage: true, digital: 'plus')),
                      ),
                      const SizedBox(height: 16),
                      if (_products.isEmpty)
                        const PrintEmpty(
                          icon: Icons.add_photo_alternate_outlined,
                          message: 'ما فيه منتجات للحين.\nقسم المطبوعات ما يطلع في الموقع إلا بعد أول منتج بصورة.',
                        )
                      else
                        for (final p in _products)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _ProductCard(
                              product: p,
                              section: _sectionName(p.categoryId),
                              onTap: () => _edit(p),
                              onVisible: (v) => _toggleVisible(p, v),
                            ),
                          ),
                    ],
                  ),
                ),
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ShortcutCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          leading: CircleAvatar(backgroundColor: AppColors.mulberryTint, child: Icon(icon, color: AppColors.mulberry)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: onTap,
        ),
      );
}

class _ProductCard extends StatelessWidget {
  final PrintProduct product;
  final String section;
  final VoidCallback onTap;
  final ValueChanged<bool> onVisible;
  const _ProductCard({required this.product, required this.section, required this.onTap, required this.onVisible});

  @override
  Widget build(BuildContext context) {
    final image = product.images.isEmpty ? null : product.images.first;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Opacity(
                opacity: product.visible ? 1 : .45,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: image == null
                      ? Container(
                          width: 60,
                          height: 72,
                          color: AppColors.mulberryTint,
                          child: const Icon(Icons.image_outlined, color: AppColors.mulberry),
                        )
                      : SmartImage(path: image, width: 60, height: 72),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(product.priceSummary, style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
                    Text(section, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              Tooltip(
                message: product.visible ? 'ظاهر في الموقع' : 'مخفي',
                child: Switch(value: product.visible, onChanged: onVisible),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliveryDialog extends StatefulWidget {
  final int? fee;
  const _DeliveryDialog({required this.fee});

  @override
  State<_DeliveryDialog> createState() => _DeliveryDialogState();
}

class _DeliveryDialogState extends State<_DeliveryDialog> {
  late final _fee = TextEditingController(text: widget.fee?.toString() ?? '');

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('رسوم التوصيل داخل صنعاء'),
        content: TextField(
          controller: _fee,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'المبلغ (ريال قديم)',
            helperText: 'فاضي = «يتحدد بالواتساب». 0 = مجاني.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, (fee: parsePrintNumber(_fee.text))),
            child: const Text('حفظ'),
          ),
        ],
      );
}
