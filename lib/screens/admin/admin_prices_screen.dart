import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/plan_catalog.dart';
import '../../models/order_plan.dart';
import '../../services/plan_prices.dart';
import '../../services/server_error.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';

/// الأسعار وعرض الإطلاق (للأدمن بس): السعر الرسمي لكل باقة بالعملتين،
/// وعرض السعر يشغّله ويطفيه. الحفظ عبر admin_set_plan_price (phase23)،
/// والموقع والدعوة السريعة والتطبيق كلهم يقرون نفس الأرقام من plan_limits.
class AdminPricesScreen extends StatefulWidget {
  const AdminPricesScreen({super.key});

  @override
  State<AdminPricesScreen> createState() => _AdminPricesScreenState();
}

class _AdminPricesScreenState extends State<AdminPricesScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await loadPlanPrices(force: true);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأسعار وعرض الإطلاق')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'أي تعديل هنا يطلع بنفس اللحظة في الموقع وصفحة الدعوة السريعة والتطبيق. '
                    'لما تطفي العرض يرجع السعر الرسمي في كل مكان.',
                    style: TextStyle(fontSize: 13, color: AppColors.textSoft, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  for (final plan in kPlanCatalog) ...[
                    _PlanPriceCard(key: ValueKey('price-${plan.tier}-${planPricesRevision.value}'), plan: plan, onSaved: _load),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
    );
  }
}

class _PlanPriceCard extends StatefulWidget {
  final PlanInfo plan;
  final Future<void> Function() onSaved;
  const _PlanPriceCard({super.key, required this.plan, required this.onSaved});

  @override
  State<_PlanPriceCard> createState() => _PlanPriceCardState();
}

class _PlanPriceCardState extends State<_PlanPriceCard> {
  late final _yer = TextEditingController(text: '${widget.plan.price}');
  late final _sar = TextEditingController(text: '${widget.plan.priceSaudi}');
  late final _offerYer = TextEditingController(text: widget.plan.offerPrice?.toString() ?? '');
  late final _offerSar = TextEditingController(text: widget.plan.offerPriceSaudi?.toString() ?? '');
  late bool _offer = widget.plan.offerActive;
  bool _saving = false;
  String? _status;
  bool _ok = false;

  @override
  void dispose() {
    _yer.dispose();
    _sar.dispose();
    _offerYer.dispose();
    _offerSar.dispose();
    super.dispose();
  }

  int? _n(TextEditingController c) => int.tryParse(c.text.trim().replaceAll(',', ''));

  Future<void> _save() async {
    final yer = _n(_yer), sar = _n(_sar), oy = _n(_offerYer), os = _n(_offerSar);
    String? problem;
    if (yer == null || yer < 1 || sar == null || sar < 1) {
      problem = 'اكتب السعر الرسمي بالعملتين';
    } else if (_offer && (oy == null || oy < 1 || os == null || os < 1)) {
      problem = 'اكتب سعر العرض بالعملتين';
    } else if (_offer && oy! >= yer) {
      problem = 'سعر العرض لازم أقل من السعر الرسمي';
    }
    if (problem != null) {
      setState(() {
        _status = problem;
        _ok = false;
      });
      return;
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await supabase.rpc('admin_set_plan_price', params: {
        'p_tier': widget.plan.tier,
        'p_price_yer': yer,
        'p_price_saudi': sar,
        'p_offer_active': _offer,
        'p_offer_price_yer': oy,
        'p_offer_price_saudi': os,
      });
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = true;
        _status = _offer ? 'انحفظ. العرض شغّال الحين في كل مكان.' : 'انحفظ. السعر الرسمي يطلع الحين في كل مكان.';
      });
      await widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = false;
        final missing = e.toString().contains('admin_set_plan_price');
        _status = missing
            ? 'ما انحفظ: شغّل ملف phase23_launch_offer_stats.sql في Supabase أول.'
            : 'ما انحفظ. ${ServerError.reason(e)}';
      });
    }
  }

  Widget _field(TextEditingController c, String label, {bool enabled = true}) => Expanded(
        child: TextField(
          controller: c,
          enabled: enabled,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('باقة ${p.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                if (p.hasOffer)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: AppColors.goldAccent, borderRadius: BorderRadius.circular(999)),
                    child: const Text('العرض شغّال', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF3B2A06))),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text('يطلع للعميل الحين: ${p.dualPriceText}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
            if (p.tier == 'professional') ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'هذا سعر الزفاف مع البوابة كامل. سعر إضافة البوابة = هذا ناقص سعر الزفاف، '
                  'والحين $gateAddonText. نفس الإضافة تنضاف على البسيطة (مع 50 تذكرة).',
                  style: const TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.mulberryDeep),
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text('السعر الرسمي', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(children: [_field(_yer, 'ريال يمني قديم'), const SizedBox(width: 10), _field(_sar, 'ريال سعودي')]),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _offer,
              onChanged: (v) => setState(() => _offer = v),
              title: const Text(kOfferLabel, style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('يطلع السعر الرسمي مشطوب وجنبه سعر العرض', style: TextStyle(fontSize: 12)),
            ),
            Row(children: [
              _field(_offerYer, 'سعر العرض (يمني قديم)', enabled: _offer),
              const SizedBox(width: 10),
              _field(_offerSar, 'سعر العرض (سعودي)', enabled: _offer),
            ]),
            const SizedBox(height: 12),
            if (_status != null) ...[
              Text(_status!, style: TextStyle(fontSize: 12.5, color: _ok ? AppColors.success : AppColors.danger)),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('حفظ أسعار ${p.name}'),
            ),
          ],
        ),
      ),
    );
  }
}
