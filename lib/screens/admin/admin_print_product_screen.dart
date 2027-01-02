import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../models/print_models.dart';
import '../../services/storage_service.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/smart_image.dart';
import 'admin_print_groups_screen.dart';
import 'print_admin_common.dart';

const _uuid = Uuid();

/// إضافة أو تعديل منتج مطبوعات. يرجع true لو انحفظ أو انحذف.
class AdminPrintProductScreen extends StatefulWidget {
  final PrintProduct? product;
  const AdminPrintProductScreen({super.key, this.product});

  @override
  State<AdminPrintProductScreen> createState() => _AdminPrintProductScreenState();
}

class _TierRow {
  final TextEditingController min;
  final TextEditingController price;
  _TierRow([PrintTier? t])
      : min = TextEditingController(text: t?.min.toString() ?? ''),
        price = TextEditingController(text: t?.price.toString() ?? '');
  void dispose() {
    min.dispose();
    price.dispose();
  }
}

class _AddonRow {
  final String id;
  final TextEditingController name;
  final TextEditingController price;
  bool perUnit;
  String? digital;
  _AddonRow([PrintAddon? a])
      : id = a?.id.isNotEmpty == true ? a!.id : _uuid.v4(),
        name = TextEditingController(text: a?.name ?? ''),
        price = TextEditingController(text: a?.price.toString() ?? ''),
        perUnit = a?.perUnit ?? false,
        digital = a?.digital;
  void dispose() {
    name.dispose();
    price.dispose();
  }
}

class _GiftRow {
  final String id;
  final TextEditingController name;
  final TextEditingController count;
  String? image;
  String? digital;
  _GiftRow([PrintGift? g])
      : id = g?.id.isNotEmpty == true ? g!.id : _uuid.v4(),
        name = TextEditingController(text: g?.name ?? ''),
        count = TextEditingController(text: g?.count.toString() ?? ''),
        image = g?.image,
        digital = g?.digital;
  void dispose() {
    name.dispose();
    count.dispose();
  }
}

class _AdminPrintProductScreenState extends State<AdminPrintProductScreen> {
  late final PrintProduct _initial = widget.product ?? const PrintProduct();

  late final _name = TextEditingController(text: _initial.name);
  late final _description = TextEditingController(text: _initial.description);
  late final _price = TextEditingController(text: _initial.priceYer?.toString() ?? '');
  late final _minQty = TextEditingController(text: _initial.minQty.toString());
  late final _designFee = TextEditingController(text: _initial.designFeeYer?.toString() ?? '');
  late final _contents = TextEditingController(text: _initial.packageContents);
  late final _offerFrom = TextEditingController(text: _initial.offer.from.toString());

  late final List<String> _images = List.of(_initial.images);
  late final List<_TierRow> _tiers = _initial.tiers.map(_TierRow.new).toList();
  late final List<_AddonRow> _addons = _initial.addons.map(_AddonRow.new).toList();
  late final List<_GiftRow> _gifts = _initial.offer.gifts.map(_GiftRow.new).toList();
  late final Set<String> _occasions = _initial.occasions.toSet();
  late String? _categoryId = _initial.categoryId;
  late bool _isPackage = _initial.isPackage;
  late bool _offerActive = _initial.offer.active;
  late bool _visible = _initial.visible;
  late String? _digital = _initial.digital;

  List<PrintGroup> _groups = [];
  bool _saving = false;
  bool _uploading = false;
  late final String _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = _encode(); // حالة المنتج قبل أي تعديل، عشان نسأل قبل الخروج
    _loadGroups();
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _price, _minQty, _designFee, _contents, _offerFrom]) {
      c.dispose();
    }
    for (final r in _tiers) {
      r.dispose();
    }
    for (final r in _addons) {
      r.dispose();
    }
    for (final r in _gifts) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _loadGroups() async {
    try {
      final rows = await supabase.from('print_categories').select().order('sort_order').order('created_at');
      if (!mounted) return;
      setState(() => _groups = rows.map(PrintGroup.fromJson).toList());
    } catch (e) {
      if (mounted) printSnack(context, 'ما تحمّلت الأقسام: ${printAdminError(e)}');
    }
  }

  PrintProduct _build() => PrintProduct(
        id: _initial.id,
        categoryId: _categoryId,
        name: _name.text,
        description: _description.text,
        images: _images,
        priceYer: parsePrintNumber(_price.text),
        tiers: [
          for (final r in _tiers)
            if (parsePrintNumber(r.min.text) != null || parsePrintNumber(r.price.text) != null)
              PrintTier(min: parsePrintNumber(r.min.text) ?? 0, price: parsePrintNumber(r.price.text) ?? 0),
        ],
        minQty: parsePrintNumber(_minQty.text) ?? 1,
        designFeeYer: parsePrintNumber(_designFee.text),
        addons: [
          for (final r in _addons)
            if (r.name.text.trim().isNotEmpty || parsePrintNumber(r.price.text) != null)
              PrintAddon(
                  id: r.id,
                  name: r.name.text.trim(),
                  price: parsePrintNumber(r.price.text) ?? 0,
                  perUnit: r.perUnit && r.digital == null,
                  digital: r.digital),
        ],
        offer: PrintOffer(
          active: _offerActive,
          from: parsePrintNumber(_offerFrom.text) ?? 0,
          gifts: [
            for (final r in _gifts)
              if (r.name.text.trim().isNotEmpty || parsePrintNumber(r.count.text) != null || r.digital != null)
                PrintGift(
                    id: r.id,
                    name: r.name.text.trim(),
                    count: r.digital != null ? 1 : parsePrintNumber(r.count.text) ?? 0,
                    image: r.image,
                    digital: r.digital),
          ],
        ),
        occasions: _occasions.toList(),
        isPackage: _isPackage,
        packageContents: _isPackage ? _contents.text : '',
        visible: _visible,
        sortOrder: _initial.sortOrder,
        digital: _digital,
      );

  String _encode() => jsonEncode(_build().toRow());

  String? _validate(PrintProduct p) {
    if (p.name.trim().isEmpty) return 'اكتب اسم المنتج.';
    if (p.priceYer == 0) return 'السعر ما ينفع يكون صفر. اتركه فاضي لو السعر حسب الطلب.';
    if (p.minQty < 1 || p.minQty > 5000) return 'أقل عدد بين 1 و 5000.';
    if (p.tiers.isNotEmpty && p.priceYer == null) return 'اكتب سعر الحبة قبل أسعار الكميات.';
    if (p.tiers.any((t) => t.min < 2 || t.price < 1)) return 'أكمل أسعار الكميات (العدد والسعر).';
    if (p.tiers.map((t) => t.min).toSet().length != p.tiers.length) return 'فيه عدد مكرر في أسعار الكميات.';
    if (p.addons.any((a) => a.name.isEmpty || a.price < 1)) return 'أكمل الإضافات (الاسم والسعر).';
    if (p.offer.active) {
      if (p.offer.from < 1) return 'اكتب من أي عدد يبدأ العرض.';
      if (p.offer.gifts.isEmpty) return 'أضف هدية وحدة على الأقل، أو طفّي العرض.';
    }
    if (p.offer.gifts.any((g) => g.name.isEmpty || g.count < 1)) return 'أكمل الهدايا (الاسم والعدد).';
    return null;
  }

  Future<void> _save() async {
    final p = _build();
    final problem = _validate(p);
    if (problem != null) {
      printSnack(context, problem);
      return;
    }
    setState(() => _saving = true);
    try {
      final row = p.toRow()..['updated_at'] = DateTime.now().toUtc().toIso8601String();
      if (p.id == null) {
        await supabase.from('print_products').insert(row);
      } else {
        await supabase.from('print_products').update(row).eq('id', p.id!);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      printSnack(context, 'ما انحفظ: ${printAdminError(e)}');
    }
  }

  Future<void> _delete() async {
    final ok = await printConfirm(
      context,
      title: 'حذف المنتج؟',
      body: 'يختفي من الموقع ومن القائمة. طلباته السابقة تبقى. لو تشتي تخفيه مؤقتاً طفّي «ظاهر في الموقع».',
    );
    if (!ok) return;
    setState(() => _saving = true);
    try {
      await supabase.from('print_products').delete().eq('id', _initial.id!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      printSnack(context, 'ما انحذف: ${printAdminError(e)}');
    }
  }

  Future<String?> _upload(XFile file) async {
    try {
      return await StorageService.uploadXFile(file, bucket: 'covers');
    } catch (e) {
      if (mounted) printSnack(context, StorageService.userMessage(e) ?? 'ما انرفعت الصورة. حاول مرة ثانية.');
      return null;
    }
  }

  Future<void> _addImages() async {
    final files = await ImagePicker().pickMultiImage(imageQuality: 88, maxWidth: 1600);
    if (files.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    for (final f in files.take(8 - _images.length)) {
      final url = await _upload(f);
      if (!mounted) return;
      if (url != null) setState(() => _images.add(url));
    }
    setState(() => _uploading = false);
  }

  Future<void> _giftImage(_GiftRow row) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 800);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    final url = await _upload(file);
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (url != null) row.image = url;
    });
  }

  Future<void> _newSection() async {
    final name = await askPrintGroupName(context, title: 'قسم جديد');
    if (name == null) return;
    final sections = _groups.where((g) => g.isSection);
    final order = sections.isEmpty ? 1 : sections.last.sortOrder + 1;
    try {
      final row = await supabase
          .from('print_categories')
          .insert(PrintGroup(kind: 'section', name: name, sortOrder: order).toRow())
          .select()
          .single();
      if (!mounted) return;
      setState(() => _categoryId = row['id'] as String?);
      await _loadGroups();
    } catch (e) {
      if (mounted) printSnack(context, 'ما انضاف القسم: ${printAdminError(e)}');
    }
  }

  Future<void> _confirmLeave() async {
    if (_saving) return;
    final leave = _encode() == _snapshot ||
        await printConfirm(context, title: 'تطلع بدون حفظ؟', body: 'التعديلات ما انحفظت.', action: 'اطلع');
    if (leave && mounted) Navigator.pop(context, false);
  }

  Widget _number(TextEditingController c, String label, {String? helper}) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
      );

  /// «هل هذا دعوة إلكترونية؟» وأي باقة. لو الاسم فاضي أو اسم دعوة سابق،
  /// نكتبه لحاله.
  Widget _digitalPicker(String? value, TextEditingController name, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String>(
        initialValue: value ?? '',
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'دعوة إلكترونية؟'),
        items: [
          const DropdownMenuItem(value: '', child: Text('لا، شي مطبوع')),
          for (final plan in kDigitalPlans.entries)
            DropdownMenuItem(value: plan.key, child: Text('باقة ${plan.value}')),
        ],
        onChanged: (v) {
          final plan = v == null || v.isEmpty ? null : v;
          final auto = name.text.trim().isEmpty || name.text.startsWith('دعوة إلكترونية');
          if (auto) name.text = plan == null ? '' : 'دعوة إلكترونية (${digitalPlanLabel(plan)})';
          setState(() => onChanged(plan));
        },
      );

  Widget _remove(VoidCallback onPressed) => IconButton(
        tooltip: 'شيل',
        icon: const Icon(Icons.close_rounded, color: AppColors.danger),
        onPressed: onPressed,
      );

  Widget _addButton(String label, VoidCallback onPressed) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(onPressed: onPressed, icon: const Icon(Icons.add_rounded), label: Text(label)),
      );

  Widget _imagesRow() => SizedBox(
        height: 112,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (var i = 0; i < _images.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Stack(
                  children: [
                    GestureDetector(
                      // ضغطة تخليها الصورة الرئيسية
                      onTap: i == 0 ? null : () => setState(() => _images.insert(0, _images.removeAt(i))),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SmartImage(path: _images[i], width: 90, height: 112),
                      ),
                    ),
                    if (i == 0)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.mulberryDeep, borderRadius: BorderRadius.circular(999)),
                          child: const Text('الرئيسية',
                              style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: InkWell(
                        onTap: () => setState(() => _images.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.white,
                          child: Icon(Icons.close_rounded, size: 16, color: AppColors.danger),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_images.length < 8)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _uploading ? null : _addImages,
                child: Container(
                  width: 90,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppColors.mulberrySoft),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: _uploading
                      ? const Center(child: CircularProgressIndicator())
                      : const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, color: AppColors.mulberry),
                            SizedBox(height: 4),
                            Text('صورة',
                                style: TextStyle(color: AppColors.mulberry, fontWeight: FontWeight.w700, fontSize: 12.5)),
                          ],
                        ),
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sections = _groups.where((g) => g.isSection).toList();
    final occasions = _groups.where((g) => !g.isSection).toList();
    final unit = _isPackage ? 'الباكج' : 'الحبة';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: AppColors.pageBg,
        appBar: AppBar(title: Text(_initial.id == null ? 'إضافة منتج' : 'تعديل المنتج')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            PrintFormSection(
              title: 'الصور (صور حقيقية من الشغل)',
              children: [
                _imagesRow(),
                if (_images.length > 1)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('اضغط على صورة عشان تصير الرئيسية.',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ),
              ],
            ),
            PrintFormSection(
              title: 'المنتج',
              children: [
                TextField(controller: _name, maxLength: 80, decoration: const InputDecoration(labelText: 'اسم المنتج')),
                const SizedBox(height: 6),
                TextField(
                  controller: _description,
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'الوصف'),
                ),
                const Text('القسم', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in sections)
                      ChoiceChip(
                        label: Text(g.name),
                        selected: _categoryId == g.id,
                        onSelected: (v) => setState(() => _categoryId = v ? g.id : null),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('قسم جديد'),
                      onPressed: _newSection,
                    ),
                  ],
                ),
                if (occasions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('المناسبات (لو ما اخترت شي يطلع للكل)', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in occasions)
                        FilterChip(
                          label: Text(g.name),
                          selected: _occasions.contains(g.id),
                          // الشريحة المختارة خلفيتها توتي، وثيم FilterChip ما يبيّض النص لحاله
                          labelStyle: TextStyle(
                              fontFamily: 'Tajawal',
                              fontWeight: FontWeight.w700,
                              color: _occasions.contains(g.id) ? Colors.white : AppColors.mulberryDeep),
                          onSelected: (v) => setState(() => v ? _occasions.add(g.id!) : _occasions.remove(g.id)),
                        ),
                    ],
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('باكج (أكثر من شي بسعر واحد)'),
                  value: _isPackage,
                  onChanged: (v) => setState(() => _isPackage = v),
                ),
                if (_isPackage)
                  TextField(
                    controller: _contents,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'وش داخل الباكج', hintText: '50 دعوة + 50 تعليقة'),
                  ),
              ],
            ),
            PrintFormSection(
              title: 'دعوة إلكترونية ضمن السعر (عرض ورقية + إلكترونية)',
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final code in <String?>[null, ...kDigitalPlans.keys])
                      ChoiceChip(
                        label: Text(code == null ? 'بدون' : digitalPlanLabel(code)),
                        selected: _digital == code,
                        onSelected: (_) => setState(() => _digital = code),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'مرة وحدة لكل طلب. تقدر بدالها تحطها إضافة بفلوس أو هدية تحت.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            PrintFormSection(
              title: 'السعر (ريال قديم)',
              children: [
                _number(_price, 'سعر $unit', helper: 'اختياري. لو تركته فاضي يطلع «السعر حسب الطلب».'),
                const SizedBox(height: 14),
                const Text('سعر أرخص للكميات', style: TextStyle(fontWeight: FontWeight.w800)),
                for (var i = 0; i < _tiers.length; i++)
                  Padding(
                    key: ObjectKey(_tiers[i]),
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Expanded(child: _number(_tiers[i].min, 'من عدد')),
                        const SizedBox(width: 8),
                        Expanded(child: _number(_tiers[i].price, 'سعر $unit')),
                        _remove(() => setState(() => _tiers.removeAt(i).dispose())),
                      ],
                    ),
                  ),
                _addButton('أضف سعر لكمية', () => setState(() => _tiers.add(_TierRow()))),
                const SizedBox(height: 6),
                _number(_minQty, 'أقل عدد ينطلب'),
                const SizedBox(height: 12),
                _number(_designFee, 'سعر التصميم الخاص', helper: 'اختياري. ينضاف لو العميل طلب تصميم خاص.'),
              ],
            ),
            PrintFormSection(
              title: 'إضافات بفلوس',
              children: [
                for (var i = 0; i < _addons.length; i++) ...[
                  Row(
                    key: ObjectKey(_addons[i]),
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _addons[i].name,
                          maxLength: 60,
                          decoration: const InputDecoration(labelText: 'اسم الإضافة', counterText: ''),
                        ),
                      ),
                      _remove(() => setState(() => _addons.removeAt(i).dispose())),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _number(_addons[i].price, 'سعرها'),
                  const SizedBox(height: 10),
                  _digitalPicker(_addons[i].digital, _addons[i].name, (v) => _addons[i].digital = v),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final perUnit in _addons[i].digital == null ? [false, true] : <bool>[])
                        ChoiceChip(
                          label: Text(perUnit ? 'لكل حبة' : 'على الطلبية كلها'),
                          selected: _addons[i].perUnit == perUnit,
                          onSelected: (_) => setState(() => _addons[i].perUnit = perUnit),
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                ],
                _addButton('أضف إضافة', () => setState(() => _addons.add(_AddonRow()))),
              ],
            ),
            PrintFormSection(
              title: 'العرض المجاني',
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.card_giftcard_rounded, color: AppColors.mulberry),
                  title: const Text('شغّل العرض', style: TextStyle(fontWeight: FontWeight.w800)),
                  value: _offerActive,
                  onChanged: (v) => setState(() {
                    _offerActive = v;
                    if (v && _gifts.isEmpty) _gifts.add(_GiftRow());
                  }),
                ),
                if (_offerActive) ...[
                  _number(_offerFrom, 'يبدأ من عدد'),
                  const SizedBox(height: 14),
                  const Text('الهدايا (العميل يختار وحدة)', style: TextStyle(fontWeight: FontWeight.w800)),
                  for (var i = 0; i < _gifts.length; i++)
                    Padding(
                      key: ObjectKey(_gifts[i]),
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _uploading ? null : () => _giftImage(_gifts[i]),
                            child: _gifts[i].image == null
                                ? Container(
                                    width: 46,
                                    height: 52,
                                    decoration: BoxDecoration(
                                        color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(10)),
                                    child: const Icon(Icons.add_a_photo_outlined, size: 20, color: AppColors.mulberry),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SmartImage(path: _gifts[i].image, width: 46, height: 52),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              children: [
                                TextField(
                                  controller: _gifts[i].name,
                                  maxLength: 60,
                                  decoration: const InputDecoration(labelText: 'اسم الهدية', counterText: ''),
                                ),
                                const SizedBox(height: 8),
                                _digitalPicker(_gifts[i].digital, _gifts[i].name, (v) => _gifts[i].digital = v),
                                if (_gifts[i].digital == null) ...[
                                  const SizedBox(height: 8),
                                  _number(_gifts[i].count, 'عددها'),
                                ],
                              ],
                            ),
                          ),
                          _remove(() => setState(() => _gifts.removeAt(i).dispose())),
                        ],
                      ),
                    ),
                  _addButton('أضف هدية', () => setState(() => _gifts.add(_GiftRow()))),
                  const Text('عدد الهدية ثابت، ما يزيد مع الطلب. اضغط المربع جنبها لو تشتي صورة لها.',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: SwitchListTile(
                title: const Text('ظاهر في الموقع', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('طفّيه عشان تخفيه بدون ما تحذفه', style: TextStyle(fontSize: 12)),
                value: _visible,
                onChanged: (v) => setState(() => _visible = v),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving || _uploading ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('حفظ المنتج'),
            ),
            if (_initial.id != null)
              TextButton(
                onPressed: _saving ? null : _delete,
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                child: const Text('حذف المنتج'),
              ),
          ],
        ),
      ),
    );
  }
}
