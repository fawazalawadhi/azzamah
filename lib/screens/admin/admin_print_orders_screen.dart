import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/print_models.dart';
import '../../services/storage_service.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/smart_image.dart';
import 'admin_awaiting_payment_screen.dart';
import 'print_admin_common.dart';

const _site = 'https://azzamah.com/prints/';

String _date(DateTime? d) => d == null ? '' : '${d.day}/${d.month}/${d.year}';

/// طلبات المطبوعات: القائمة مع فلتر بالحالة.
class AdminPrintOrdersScreen extends StatefulWidget {
  const AdminPrintOrdersScreen({super.key});

  @override
  State<AdminPrintOrdersScreen> createState() => _AdminPrintOrdersScreenState();
}

class _AdminPrintOrdersScreenState extends State<AdminPrintOrdersScreen> {
  bool _loading = true;
  String? _error;
  String? _filter; // null = الكل
  List<PrintOrder> _orders = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.from('print_orders').select().order('created_at', ascending: false).limit(300);
      if (!mounted) return;
      setState(() {
        _orders = rows.map(PrintOrder.fromJson).toList();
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

  Future<void> _open(PrintOrder order) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => _OrderScreen(orderId: order.id)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _filter == null ? _orders : _orders.where((o) => o.status == _filter).toList();
    final counts = <String, int>{};
    for (final o in _orders) {
      counts[o.status] = (counts[o.status] ?? 0) + 1;
    }
    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppBar(
        title: const Text('طلبات المطبوعات'),
        actions: [IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PrintLoadError(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(
                        children: [
                          for (final s in <String?>[null, ...kPrintOrderStatuses.keys])
                            if (s == null || counts.containsKey(s) || s == _filter)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(
                                      s == null ? 'الكل (${_orders.length})' : '${printStatusLabel(s)} (${counts[s] ?? 0})'),
                                  selected: _filter == s,
                                  onSelected: (_) => setState(() => _filter = s),
                                ),
                              ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: shown.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 60),
                                  PrintEmpty(icon: Icons.shopping_bag_outlined, message: 'ما فيه طلبات هنا.'),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                itemCount: shown.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final o = shown[i];
                                  return Card(
                                    margin: EdgeInsets.zero,
                                    child: ListTile(
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                      onTap: () => _open(o),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text('#${o.id} · ${o.customerName}',
                                                style: const TextStyle(fontWeight: FontWeight.w800)),
                                          ),
                                          PrintStatusPill(status: o.status, label: printStatusLabel(o.status)),
                                        ],
                                      ),
                                      subtitle: Text(
                                        '${o.productName} · ${o.quantity} ${o.unitLabel}\nيحتاجها ${_date(o.neededOn)}',
                                        style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _OrderScreen extends StatefulWidget {
  final int orderId;
  const _OrderScreen({required this.orderId});

  @override
  State<_OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<_OrderScreen> {
  PrintOrder? _order;
  String? _error;
  bool _busy = false;
  final _agreed = TextEditingController();
  final _deposit = TextEditingController();
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load(fillFields: true);
  }

  @override
  void dispose() {
    _agreed.dispose();
    _deposit.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load({bool fillFields = false}) async {
    try {
      final row = await supabase.from('print_orders').select().eq('id', widget.orderId).single();
      if (!mounted) return;
      final order = PrintOrder.fromJson(row);
      setState(() {
        _order = order;
        _error = null;
        if (fillFields) {
          _agreed.text = (order.agreedTotalYer ?? order.quotedTotal)?.toString() ?? '';
          _deposit.text = order.depositYer?.toString() ?? '';
          _note.text = order.adminNote;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = printAdminError(e));
    }
  }

  Future<void> _update(Map<String, dynamic> changes, {String done = 'انحفظ'}) async {
    setState(() => _busy = true);
    try {
      await supabase.from('print_orders').update(changes).eq('id', widget.orderId);
      await _load();
      if (mounted) printSnack(context, done);
    } catch (e) {
      if (mounted) printSnack(context, 'ما انحفظ: ${printAdminError(e)}');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// السعر المتفق ينحفظ بس لو غيّرته عن المحسوب (أو كان محفوظ من قبل).
  Future<void> _saveMoney() {
    final o = _order!;
    final agreed = parsePrintNumber(_agreed.text);
    return _update({
      'agreed_total_yer': agreed == o.quotedTotal && o.agreedTotalYer == null ? null : agreed,
      'deposit_yer': parsePrintNumber(_deposit.text),
      'admin_note': _note.text.trim(),
    });
  }

  Future<void> _setStatus(String status) async {
    if (status == _order!.status) return;
    if (status == 'cancelled') {
      final ok = await printConfirm(context, title: 'إلغاء الطلب؟', body: 'العميل يشوفه «ملغي».', action: 'ألغِ الطلب');
      if (!ok) return;
    }
    if (status == 'proof' && _order!.proofUrl == null) {
      if (mounted) printSnack(context, 'ارفع صورة التصميم أول.');
      return;
    }
    await _update({'status': status});
  }

  Future<void> _uploadProof() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90, maxWidth: 1600);
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final url = await StorageService.uploadXFile(file, bucket: 'covers');
      await _update({'proof_url': url, 'status': 'proof'}, done: 'انرفع التصميم. أرسل للعميل رابط المتابعة.');
    } catch (e) {
      if (mounted) {
        printSnack(context, StorageService.userMessage(e) ?? 'ما انرفعت الصورة. حاول مرة ثانية.');
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openAttachment() async {
    try {
      final url = await supabase.storage.from('print-uploads').createSignedUrl(_order!.attachmentPath!, 3600);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) printSnack(context, 'ما انفتح الملف.');
    }
  }

  Future<void> _whatsapp() async {
    final o = _order!;
    final message = o.status == 'proof'
        ? 'السلام عليكم ${o.customerName}، تصميم طلبك رقم ${o.id} جاهز. شوفه ووافق عليه من هنا:\n$_site#o=${o.token}'
        : 'السلام عليكم ${o.customerName}، بخصوص طلب المطبوعات رقم ${o.id}. تابع طلبك من هنا:\n$_site#o=${o.token}';
    await launchUrl(
      Uri.parse('https://wa.me/${o.whatsappNumber}?text=${Uri.encodeComponent(message)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: '$_site#o=${_order!.token}'));
    if (mounted) printSnack(context, 'انتسخ رابط المتابعة');
  }

  Future<void> _delete() async {
    final ok = await printConfirm(context, title: 'حذف الطلب؟', body: 'ينحذف نهائياً وما يقدر العميل يتابعه.');
    if (!ok) return;
    try {
      final path = _order!.attachmentPath;
      if (path != null) await supabase.storage.from('print-uploads').remove([path]);
      await supabase.from('print_orders').delete().eq('id', widget.orderId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) printSnack(context, 'ما انحذف: ${printAdminError(e)}');
    }
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 84, child: Text(label, style: const TextStyle(color: AppColors.textSoft, fontSize: 13))),
            Expanded(child: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final o = _order;
    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppBar(
        title: Text('طلب #${widget.orderId}'),
        bottom: _busy
            ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      body: o == null
          ? (_error != null
              ? PrintLoadError(message: _error!, onRetry: () => _load(fillFields: true))
              : const Center(child: CircularProgressIndicator()))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (o.status == 'changes' && (o.customerNote ?? '').isNotEmpty)
                  Card(
                    color: AppColors.warningBg,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text('العميل يشتي تعديل:\n${o.customerNote}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.warning, height: 1.7)),
                    ),
                  ),
                PrintFormSection(
                  title: 'الطلب',
                  children: [
                    Row(
                      children: [
                        if (o.productImage != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SmartImage(path: o.productImage, width: 56, height: 68),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(child: Text(o.itemsSummary, style: const TextStyle(fontWeight: FontWeight.w800))),
                      ],
                    ),
                    if (o.digitalPlans.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration:
                            BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'الطلب فيه دعوة إلكترونية: ${o.digitalPlans.map(digitalPlanLabel).join('، ')}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.mulberryDeep),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'لما يرسل لك رقمها المرجعي، فعّلها من «بانتظار الدفع» بنفس الباقة.',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSoft),
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const AdminAwaitingPaymentScreen()),
                              ),
                              icon: const Icon(Icons.lock_open_rounded),
                              label: const Text('افتح «بانتظار الدفع»'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 22),
                    _line('العميل', o.customerName),
                    _line('الواتساب', o.phone),
                    _line('المناسبة', o.occasion),
                    _line('يحتاجها', _date(o.neededOn)),
                    _line('التصميم', o.designLabel),
                    if (o.cardText.isNotEmpty) _line('الكلام', o.cardText),
                    _line(
                      'المحسوب',
                      o.totalYer == null
                          ? 'السعر حسب الطلب'
                          : '${formatPrintNumber(o.quotedTotal!)} ريال'
                              '${o.deliveryFeeYer == null ? ' (بدون التوصيل)' : ' مع التوصيل'}',
                    ),
                    if (o.attachmentPath != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: OutlinedButton.icon(
                          onPressed: _openAttachment,
                          icon: const Icon(Icons.attach_file_rounded),
                          label: const Text('ملف العميل'),
                        ),
                      ),
                  ],
                ),
                PrintFormSection(
                  title: 'المتابعة',
                  children: [
                    TextField(
                      controller: _agreed,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'السعر المتفق عليه (مع التوصيل)',
                        helperText: 'العميل يشوفه في صفحة طلبه.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _deposit,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'العربون اللي وصل'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _note,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'ملاحظة لك (ما يشوفها العميل)'),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(onPressed: _busy ? null : _saveMoney, child: const Text('حفظ المبالغ والملاحظة')),
                  ],
                ),
                PrintFormSection(
                  title: 'حالة الطلب (العميل يشوفها)',
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in kPrintOrderStatuses.entries)
                          ChoiceChip(
                            label: Text(s.value),
                            selected: o.status == s.key,
                            onSelected: _busy ? null : (_) => _setStatus(s.key),
                          ),
                      ],
                    ),
                  ],
                ),
                PrintFormSection(
                  title: 'التصميم والتواصل',
                  children: [
                    if (o.proofUrl != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SmartImage(path: o.proofUrl, height: 220, fit: BoxFit.contain),
                      ),
                      const SizedBox(height: 10),
                    ],
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _uploadProof,
                      icon: const Icon(Icons.upload_rounded),
                      label: Text(o.proofUrl == null ? 'ارفع التصميم للموافقة' : 'ارفع تصميم جديد'),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: _whatsapp,
                      icon: const Icon(Icons.chat_rounded),
                      label: const Text('واتساب العميل مع رابط طلبه'),
                    ),
                    TextButton.icon(
                      onPressed: _copyLink,
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('انسخ رابط المتابعة'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _busy ? null : _delete,
                  style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  child: const Text('حذف الطلب'),
                ),
              ],
            ),
    );
  }
}
