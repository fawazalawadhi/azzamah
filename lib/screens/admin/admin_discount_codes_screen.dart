import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/template_model.dart' show kPlanTierOrder, planTierLabel;
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';

/// شاشة الأدمن لإدارة أكواد الخصم (كوبونات عامة يقدر أي زائر يستخدمها
/// بشاشة الدفع اليدوي). كل كود مستقل بخياراته: نوع الخصم (نسبة/مبلغ ثابت)،
/// الباقات اللي يطبّق عليها، عدد الاستخدامات المسموح (أو بلا حد)، وتاريخ
/// انتهاء اختياري. كل التحقق من صلاحية الأدمن يصير فعلياً بقاعدة البيانات
/// (admin_list_discount_codes و admin_create_discount_code و
/// admin_set_discount_code_active)، نفس نمط admin_plans_screen تماماً.
class AdminDiscountCodesScreen extends StatefulWidget {
  const AdminDiscountCodesScreen({super.key});

  @override
  State<AdminDiscountCodesScreen> createState() => _AdminDiscountCodesScreenState();
}

// أكواد الخصم لا تُطبَّق على الباقة المجانية أصلاً (ما فيه شيء يُخصَم
// عليها) - لذلك تُستثنى 'free' عمداً هنا، بخلاف kPlanTierOrder الكاملة.
// التسميات نفسها الآن تُقرأ من planTierLabel الموحّدة بدل نسخة محلية.
final List<String> _discountableTiers = kPlanTierOrder.where((t) => t != 'free').toList();

class _AdminDiscountCodesScreenState extends State<AdminDiscountCodesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _codes = [];
  // يتتبّع أي كود حالياً قيد تفعيل/إيقاف عشان نعطّل مفتاحه هو بس
  String? _togglingCode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await supabase.rpc('admin_list_discount_codes') as List;
      if (!mounted) return;
      setState(() {
        _codes = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message.contains('غير مصرّح')
            ? 'هذا الحساب ما عنده صلاحية أدمن فعلياً بقاعدة البيانات'
            : 'تعذّر التحميل: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذّر التحميل، تأكد من الاتصال'; });
    }
  }

  Future<void> _toggleActive(Map<String, dynamic> row) async {
    final code = row['code'] as String;
    final newActive = !(row['is_active'] as bool);
    setState(() => _togglingCode = code);
    try {
      await supabase.rpc('admin_set_discount_code_active', params: {
        'p_code': code,
        'p_active': newActive,
      });
      if (!mounted) return;
      setState(() {
        final idx = _codes.indexWhere((c) => c['code'] == code);
        if (idx >= 0) _codes[idx] = {..._codes[idx], 'is_active': newActive};
        _togglingCode = null;
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _togglingCode = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر التحديث: ${e.message}')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _togglingCode = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر التحديث')));
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> row) async {
    final code = row['code'] as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الكود'),
        content: Text('حذف الكود "$code" نهائياً؟ ما ينرجع بعدها.'),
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
    if (confirmed != true) return;

    try {
      await supabase.rpc('admin_delete_discount_code', params: {'p_code': code});
      if (!mounted) return;
      setState(() => _codes.removeWhere((c) => c['code'] == code));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحذف: ${e.message}')));
    }
  }

  Future<void> _openCreateSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateCodeSheet(),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أكواد الخصم')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, style: const TextStyle(color: AppColors.danger), textAlign: TextAlign.center),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _codes.isEmpty
                        ? ListView(
                            children: const [
                              Padding(
                                padding: EdgeInsets.all(32),
                                child: Text(
                                  'ما فيه أكواد خصم حالياً. اضغط + لإنشاء أول كود.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.textMuted),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                            itemCount: _codes.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) => _CodeTile(
                              row: _codes[i],
                              isToggling: _togglingCode == _codes[i]['code'],
                              onToggle: () => _toggleActive(_codes[i]),
                              onDelete: () => _confirmDelete(_codes[i]),
                            ),
                          ),
                  ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateSheet,
        icon: const Icon(Icons.add),
        label: const Text('كود جديد'),
      ),
    );
  }
}

class _CodeTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool isToggling;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _CodeTile({
    required this.row,
    required this.isToggling,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = row['is_active'] as bool;
    final discountType = row['discount_type'] as String;
    final discountValue = row['discount_value'];
    final maxUses = row['max_uses'];
    final usedCount = row['used_count'] as int? ?? 0;
    final tiers = (row['applicable_tiers'] as List?)?.cast<String>();
    final expiresAt = row['expires_at'] as String?;
    final note = row['note'] as String?;

    final valueLabel = discountType == 'percent' ? '${discountValue}٪' : '$discountValue ريال يمني قديم';
    final usesLabel = maxUses == null ? '$usedCount / بلا حد' : '$usedCount / $maxUses';
    final tiersLabel = tiers == null || tiers.isEmpty
        ? 'كل الباقات'
        : tiers.map((t) => planTierLabel(t)).join('، ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    row['code'] as String,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: 1.2),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(valueLabel, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.maroon)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _InfoChip(icon: Icons.workspace_premium_outlined, label: tiersLabel),
                _InfoChip(icon: Icons.confirmation_num_outlined, label: 'استُخدم $usesLabel'),
                if (expiresAt != null)
                  _InfoChip(icon: Icons.event_busy_outlined, label: 'ينتهي ${expiresAt.split('T').first}'),
              ],
            ),
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(note, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
            const Divider(height: 20),
            Row(
              children: [
                Switch(
                  value: isActive,
                  onChanged: isToggling ? null : (_) => onToggle(),
                  activeColor: AppColors.goldDeep,
                ),
                Text(isActive ? 'نشط' : 'متوقف', style: TextStyle(color: isActive ? AppColors.goldDeep : AppColors.textMuted)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  tooltip: 'حذف',
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ],
    );
  }
}

class _CreateCodeSheet extends StatefulWidget {
  const _CreateCodeSheet();

  @override
  State<_CreateCodeSheet> createState() => _CreateCodeSheetState();
}

class _CreateCodeSheetState extends State<_CreateCodeSheet> {
  final _codeController = TextEditingController();
  final _valueController = TextEditingController();
  final _maxUsesController = TextEditingController();
  final _noteController = TextEditingController();
  String _discountType = 'percent';
  final Set<String> _selectedTiers = {}; // فاضية = كل الباقات
  DateTime? _expiresAt;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    _valueController.dispose();
    _maxUsesController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (picked != null) setState(() => _expiresAt = picked);
  }

  Future<void> _save() async {
    final code = _codeController.text.trim();
    final value = double.tryParse(_valueController.text.trim());
    if (code.isEmpty) {
      setState(() => _error = 'اكتب الكود');
      return;
    }
    if (value == null || value <= 0) {
      setState(() => _error = 'قيمة الخصم غير صحيحة');
      return;
    }
    final maxUsesText = _maxUsesController.text.trim();
    final maxUses = maxUsesText.isEmpty ? null : int.tryParse(maxUsesText);
    if (maxUsesText.isNotEmpty && (maxUses == null || maxUses < 1)) {
      setState(() => _error = 'عدد الاستخدامات غير صحيح');
      return;
    }

    setState(() { _saving = true; _error = null; });
    try {
      await supabase.rpc('admin_create_discount_code', params: {
        'p_code': code,
        'p_discount_type': _discountType,
        'p_discount_value': value,
        'p_applicable_tiers': _selectedTiers.isEmpty ? null : _selectedTiers.toList(),
        'p_max_uses': maxUses,
        'p_expires_at': _expiresAt?.toIso8601String(),
        'p_note': _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message.contains('duplicate') ? 'هذا الكود موجود مسبقاً' : 'تعذّر الحفظ: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذّر الحفظ'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('كود خصم جديد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 16),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'الكود (مثال: EID2025)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _discountType,
                      decoration: const InputDecoration(labelText: 'نوع الخصم'),
                      items: const [
                        DropdownMenuItem(value: 'percent', child: Text('نسبة ٪')),
                        DropdownMenuItem(value: 'fixed', child: Text('مبلغ ثابت (ريال يمني قديم)')),
                      ],
                      onChanged: (v) => setState(() => _discountType = v ?? 'percent'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _valueController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: _discountType == 'percent' ? 'النسبة' : 'المبلغ'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Align(alignment: Alignment.centerRight, child: Text('الباقات المخصص لها (فاضي = الكل)')),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: _discountableTiers.map((tier) {
                  final selected = _selectedTiers.contains(tier);
                  return FilterChip(
                    label: Text(planTierLabel(tier)),
                    selected: selected,
                    onSelected: (v) => setState(() => v ? _selectedTiers.add(tier) : _selectedTiers.remove(tier)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _maxUsesController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الحد الأقصى للاستخدامات (فاضي = بلا حد، 1 = مرة وحدة)'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickExpiry,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'تاريخ الانتهاء (اختياري)'),
                  child: Text(
                    _expiresAt == null ? 'بلا تاريخ انتهاء' : _expiresAt!.toIso8601String().split('T').first,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(labelText: 'ملاحظة داخلية (اختياري)'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('حفظ الكود'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
