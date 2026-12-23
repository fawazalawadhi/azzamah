import 'package:flutter/material.dart';

import '../models/order_plan.dart';
import '../models/plan_catalog.dart';
import '../services/plan_prices.dart';
import '../theme/app_theme.dart';

/// نافذة "أي باقة تبي؟" بعد ما يختار العميل القالب: بطاقتين (البسيطة
/// والزفاف) بسعرها وأهم ثلاث مزايا، وتحتهم مفتاح "أضف بوابة الحارس
/// والتذاكر". نفس النافذة تُستخدم لتغيير الباقة من المحرر، وللترقية بعد
/// الدفع ([minimum] = الباقة الحالية، واللي أقل منها ما ينختار).
/// ترجّع الاختيار، أو null لو قفلها.
Future<OrderChoice?> showOrderPlanSheet(
  BuildContext context, {
  OrderChoice initial = OrderChoice.wedding,
  OrderChoice? minimum,
  String title = 'أي باقة تبي لدعوتك؟',
  String? subtitle,
  String confirmLabel = 'ابدأ التصميم',
}) {
  return showModalBottomSheet<OrderChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _OrderPlanSheet(
      initial: initial,
      minimum: minimum,
      title: title,
      subtitle: subtitle,
      confirmLabel: confirmLabel,
    ),
  );
}

class _OrderPlanSheet extends StatefulWidget {
  final OrderChoice initial;
  final OrderChoice? minimum;
  final String title;
  final String? subtitle;
  final String confirmLabel;
  const _OrderPlanSheet({required this.initial, required this.minimum, required this.title, required this.subtitle, required this.confirmLabel});

  @override
  State<_OrderPlanSheet> createState() => _OrderPlanSheetState();
}

class _OrderPlanSheetState extends State<_OrderPlanSheet> {
  late OrderChoice _choice = _allowed(widget.initial) ? widget.initial : _firstAllowed();
  bool _helping = false;

  bool _allowed(OrderChoice c) => widget.minimum == null || c.covers(widget.minimum!);

  OrderChoice _firstAllowed() {
    for (final c in const [OrderChoice('standard'), OrderChoice('standard', gate: true), OrderChoice('plus'), OrderChoice('plus', gate: true)]) {
      if (_allowed(c)) return c;
    }
    return const OrderChoice('plus', gate: true);
  }

  @override
  Widget build(BuildContext context) {
    final upgrading = widget.minimum != null;
    final diff = upgrading ? upgradeDifference(widget.minimum!, _choice) : null;
    final unchanged = upgrading && _choice == widget.minimum;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(9)),
                ),
              ),
              const SizedBox(height: 14),
              Text(widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
              const SizedBox(height: 4),
              Text(
                widget.subtitle ?? 'كل القوالب تشتغل مع الباقتين، والباقة تحدد وش يطلع في دعوتك. تقدر تغيّرها قبل الدفع.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft, height: 1.5),
              ),
              if (!upgrading) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton.icon(
                    onPressed: () => setState(() => _helping = !_helping),
                    icon: Icon(_helping ? Icons.expand_less : Icons.help_outline_rounded, size: 18),
                    label: const Text('ساعدني أختار'),
                    style: TextButton.styleFrom(foregroundColor: AppColors.mulberry),
                  ),
                ),
                if (_helping) _HelpMeChoose(onSuggest: (c) => setState(() { _choice = c; _helping = false; })),
              ],
              const SizedBox(height: 8),
              OrderPlanChooser(
                value: _choice,
                minimum: widget.minimum,
                onChanged: (c) => setState(() => _choice = c),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(_choice.label, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.mulberryDeep, fontSize: 15)),
                    ),
                    Flexible(
                      child: Text(
                        diff != null ? 'الفرق ${formatDualPrice(diff.yer, diff.sar)}' : _choice.dualPriceText,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.mulberryDeep, fontSize: 12.5, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.mulberry,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: unchanged ? null : () => Navigator.pop(context, _choice),
                child: Text(widget.confirmLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقتين الباقات ومفتاح البوابة. يُستخدم بالنافذة وبشاشة الدفع.
class OrderPlanChooser extends StatefulWidget {
  final OrderChoice value;
  final ValueChanged<OrderChoice> onChanged;
  final OrderChoice? minimum;
  const OrderPlanChooser({super.key, required this.value, required this.onChanged, this.minimum});

  @override
  State<OrderPlanChooser> createState() => _OrderPlanChooserState();
}

class _OrderPlanChooserState extends State<OrderPlanChooser> {
  @override
  void initState() {
    super.initState();
    planPricesRevision.addListener(_onPrices);
    loadPlanPrices();
  }

  void _onPrices() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    planPricesRevision.removeListener(_onPrices);
    super.dispose();
  }

  bool _allowed(OrderChoice c) => widget.minimum == null || c.covers(widget.minimum!);

  void _pickBase(String base) {
    var next = widget.value.copyWith(base: base);
    if (!_allowed(next)) next = next.copyWith(gate: true);
    if (_allowed(next)) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final gateOff = v.copyWith(gate: false);
    final canTurnGateOff = _allowed(gateOff);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final base in kOrderBases) ...[
                if (base != kOrderBases.first) const SizedBox(width: 10),
                Expanded(
                  child: _BaseCard(
                    plan: planInfo(base),
                    selected: v.base == base,
                    enabled: _allowed(OrderChoice(base, gate: true)),
                    onTap: () => _pickBase(base),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _GateSwitch(
          base: v.base,
          value: v.gate,
          canTurnOff: canTurnGateOff,
          onChanged: (g) {
            final next = v.copyWith(gate: g);
            if (_allowed(next)) widget.onChanged(next);
          },
        ),
      ],
    );
  }
}

class _BaseCard extends StatefulWidget {
  final PlanInfo plan;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  const _BaseCard({required this.plan, required this.selected, required this.enabled, required this.onTap});

  @override
  State<_BaseCard> createState() => _BaseCardState();
}

class _BaseCardState extends State<_BaseCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final dark = p.featured;
    final fg = dark ? Colors.white : AppColors.mulberryDeep;
    final soft = dark ? Colors.white.withOpacity(0.74) : AppColors.textSoft;
    final gold = dark ? AppColors.goldAccent : AppColors.goldOnLight;
    final key = kOrderKeyFeatures[p.tier] ?? const <String>[];
    return Opacity(
      opacity: widget.enabled ? 1 : 0.45,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: dark
              ? const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF5A1745), AppColors.mulberryDeep, Color(0xFF2E0B23)],
                )
              : null,
          color: dark ? null : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            width: widget.selected ? 2 : 1,
            color: widget.selected ? AppColors.goldLogo : AppColors.mulberry.withOpacity(dark ? 0.0 : 0.14),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.mulberryDeep.withOpacity(widget.selected ? 0.24 : 0.08),
              blurRadius: widget.selected ? 22 : 12,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.enabled ? widget.onTap : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(widget.selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18, color: widget.selected ? gold : soft),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(p.name, style: TextStyle(fontFamily: 'Aref Ruqaa Swashes', fontSize: 22, fontWeight: FontWeight.w700, height: 1.1, color: fg)),
                        ),
                      ),
                    ],
                  ),
                  if (p.featured) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [AppColors.goldLogo, AppColors.goldAccent]),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Text('الأكثر طلباً', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(formatPrice(p.effectivePrice), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: fg, height: 1)),
                  ),
                  Text(kYerLabel, style: TextStyle(fontSize: 10.5, color: soft, fontWeight: FontWeight.w600)),
                  Text('أو ${formatPrice(p.effectivePriceSaudi)} $kSarLabel', style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w700)),
                  if (p.hasOffer)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('$kOfferLabel، بدل ${formatPrice(p.price)}',
                          style: TextStyle(fontSize: 10.5, color: gold, fontWeight: FontWeight.w700)),
                    ),
                  const SizedBox(height: 8),
                  for (final f in key) _FeatureLine(text: f, color: fg, mark: gold),
                  if (_all)
                    for (final f in p.features)
                      if (!key.contains(f.label)) _FeatureLine(text: f.label, color: fg, mark: gold, off: !f.included, soft: soft),
                  InkWell(
                    onTap: () => setState(() => _all = !_all),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_all ? 'أقل' : 'شوف كل المزايا',
                          style: TextStyle(fontSize: 11.5, color: gold, fontWeight: FontWeight.w800, decoration: TextDecoration.underline, decorationColor: gold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  final String text;
  final Color color;
  final Color mark;
  final Color? soft;
  final bool off;
  const _FeatureLine({required this.text, required this.color, required this.mark, this.off = false, this.soft});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(off ? Icons.remove_rounded : Icons.check_rounded, size: 13, color: off ? soft : mark),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: off ? soft : color.withOpacity(0.92),
                decoration: off ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GateSwitch extends StatelessWidget {
  final String base;
  final bool value;
  final bool canTurnOff;
  final ValueChanged<bool> onChanged;
  const _GateSwitch({required this.base, required this.value, required this.canTurnOff, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: value ? AppColors.goldLogo.withOpacity(0.12) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: value ? AppColors.goldLogo : AppColors.line, width: value ? 1.6 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: value && !canTurnOff ? null : () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(11)),
                      child: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.mulberry, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('أضف بوابة الحارس والتذاكر',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.mulberryDeep)),
                          const SizedBox(height: 2),
                          Text(gateAddonTextFor(base), style: const TextStyle(fontSize: 12, color: AppColors.goldOnLight, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    Switch(
                      value: value,
                      thumbColor: const WidgetStatePropertyAll(Colors.white),
                      trackColor: WidgetStateProperty.resolveWith(
                          (s) => s.contains(WidgetState.selected) ? AppColors.mulberry : AppColors.line),
                      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                      onChanged: value && !canTurnOff ? null : onChanged,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final f in gateFeatures(base))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: [
                        const Icon(Icons.check_rounded, size: 13, color: AppColors.goldOnLight),
                        const SizedBox(width: 5),
                        Expanded(child: Text(f, style: const TextStyle(fontSize: 11.5, color: AppColors.textSoft))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "ساعدني أختار": ثلاث أسئلة سريعة تقترح الباقة والبوابة.
class _HelpMeChoose extends StatefulWidget {
  final ValueChanged<OrderChoice> onSuggest;
  const _HelpMeChoose({required this.onSuggest});

  @override
  State<_HelpMeChoose> createState() => _HelpMeChooseState();
}

class _HelpMeChooseState extends State<_HelpMeChoose> {
  bool? _big;
  bool? _media;
  bool? _gate;

  Widget _q(String text, bool? value, ValueChanged<bool> set, {String yes = 'نعم', String no = 'لا'}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink))),
          ChoiceChip(label: Text(yes), selected: value == true, onSelected: (_) => setState(() => set(true))),
          const SizedBox(width: 6),
          ChoiceChip(label: Text(no), selected: value == false, onSelected: (_) => setState(() => set(false))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = _big != null && _media != null && _gate != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _q('ضيوفك أكثر من 50؟', _big, (v) => _big = v),
          _q('تبي فيديو أو عرض صور؟', _media, (v) => _media = v),
          _q('تبي تذاكر وحارس على الباب؟', _gate, (v) => _gate = v),
          TextButton(
            onPressed: done
                ? () => widget.onSuggest(OrderChoice(_big! || _media! ? 'plus' : 'standard', gate: _gate!))
                : null,
            child: const Text('اقترح لي'),
          ),
        ],
      ),
    );
  }
}
