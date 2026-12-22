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
                  for (final plan in kPlanCatalog.where((p) => p.tier != 'professional')) ...[
                    _PlanPriceCard(key: ValueKey('price-${plan.tier}-${planPricesRevision.value}'), plan: plan, onSaved: _load),
                    const SizedBox(height: 12),
                  ],
                  _GateAddonCard(key: ValueKey('gate-${planPricesRevision.value}'), onSaved: _load),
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

/// سعر إضافة البوابة لكل باقة (phase26). الزفاف مع البوابة = الزفاف + إضافته،
/// والسيرفر يحدّث صف professional لحاله.
class _GateAddonCard extends StatefulWidget {
  final Future<void> Function() onSaved;
  const _GateAddonCard({super.key, required this.onSaved});

  @override
  State<_GateAddonCard> createState() => _GateAddonCardState();
}

class _GateAddonCardState extends State<_GateAddonCard> {
  late final _c = {
    for (final b in kOrderBases) ...{
      '$b-yer': TextEditingController(text: '${gateAddonYerFor(b)}'),
      '$b-sar': TextEditingController(text: '${gateAddonSarFor(b)}'),
    },
  };
  bool _saving = false;
  String? _status;
  bool _ok = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _n(String k) => int.tryParse(_c[k]!.text.trim().replaceAll(',', ''));

  Future<void> _save() async {
    for (final b in kOrderBases) {
      final y = _n('$b-yer'), s = _n('$b-sar');
      if (y == null || y < 1 || s == null || s < 1) {
        setState(() {
          _status = 'اكتب سعر الإضافة بالعملتين للبسيطة والزفاف';
          _ok = false;
        });
        return;
      }
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      for (final b in kOrderBases) {
        await supabase.rpc('admin_set_gate_addon', params: {'p_base': b, 'p_yer': _n('$b-yer'), 'p_saudi': _n('$b-sar')});
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = true;
        _status = 'انحفظ. سعر البوابة الجديد يطلع الحين في كل مكان.';
      });
      await widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = false;
        _status = e.toString().contains('admin_set_gate_addon')
            ? 'ما انحفظ: شغّل ملف phase26_gate_addon_by_plan.sql في Supabase أول.'
            : 'ما انحفظ. ${ServerError.reason(e)}';
      });
    }
  }

  Widget _field(String k, String label) => Expanded(
        child: TextField(
          controller: _c[k],
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('إضافة بوابة الحارس والتذاكر', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'تنضاف على سعر الباقة وما يتأثر بعرض السعر. الحين: البسيطة + البوابة '
              '${const OrderChoice('standard', gate: true).dualPriceText}، '
              'والزفاف + البوابة ${const OrderChoice('plus', gate: true).dualPriceText}.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft, height: 1.5),
            ),
            for (final b in kOrderBases) ...[
              const SizedBox(height: 14),
              Text('مع ${orderLabel(b)} (${kGateTicketsByBase[b]} تذكرة)', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(children: [_field('$b-yer', 'ريال يمني قديم'), const SizedBox(width: 10), _field('$b-sar', 'ريال سعودي')]),
            ],
            const SizedBox(height: 12),
            if (_status != null) ...[
              Text(_status!, style: TextStyle(fontSize: 12.5, color: _ok ? AppColors.success : AppColors.danger)),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('حفظ أسعار البوابة'),
            ),
          ],
        ),
      ),
    );
  }
}
