import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/plan_catalog.dart';
import '../services/plan_prices.dart';
import '../theme/app_theme.dart';

/// منتقي الباقات الفخم: بطاقات تنسحب أفقياً على الجوال (البطاقة بالوسط
/// تكبر وتبرز)، وتنعرض جنب بعض على الشاشات العريضة. باقة الزفاف (الرئيسية)
/// بخلفية توتي غامقة وشارة ذهبية. الضغط على بطاقة يختارها.
class PlanPicker extends StatefulWidget {
  final String selectedTier;
  final ValueChanged<String> onChanged;
  const PlanPicker({super.key, required this.selectedTier, required this.onChanged});

  @override
  State<PlanPicker> createState() => _PlanPickerState();
}

class _PlanPickerState extends State<PlanPicker> {
  late final PageController _controller;
  double _page = 0;

  int get _selectedIndex {
    final i = kPlanCatalog.indexWhere((p) => p.tier == widget.selectedTier);
    return i < 0 ? 1 : i;
  }

  @override
  void initState() {
    super.initState();
    _page = _selectedIndex.toDouble();
    _controller = PageController(viewportFraction: 0.82, initialPage: _selectedIndex)
      ..addListener(() => setState(() => _page = _controller.page ?? _page));
    planPricesRevision.addListener(_onPrices);
    loadPlanPrices();
  }

  void _onPrices() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant PlanPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedTier != widget.selectedTier && _controller.hasClients) {
      final target = _selectedIndex;
      if ((_controller.page ?? target).round() != target) {
        _controller.animateToPage(target, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  void dispose() {
    planPricesRevision.removeListener(_onPrices);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 860) {
          // شاشة عريضة: الثلاث جنب بعض، والمختارة مرفوعة شوي
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < kPlanCatalog.length; i++) ...[
                if (i > 0) const SizedBox(width: 18),
                Expanded(
                  child: _PlanCard(
                    plan: kPlanCatalog[i],
                    selected: kPlanCatalog[i].tier == widget.selectedTier,
                    onTap: () => widget.onChanged(kPlanCatalog[i].tier),
                  ),
                ),
              ],
            ],
          );
        }
        // عرض البطاقة على الجوال = 82% من العرض (نفس viewportFraction)،
        // والارتفاع = أطول بطاقة: نرسم الثلاث مخفية تحت الـPageView عشان
        // الإطار ياخذ طولها الطبيعي بدل رقم ثابت يقص النص على خطوط أكبر.
        final cardWidth = constraints.maxWidth * 0.82 - 12;
        return Column(
          children: [
            Stack(
              children: [
                for (final plan in kPlanCatalog)
                  IgnorePointer(
                    child: Opacity(
                      opacity: 0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Center(
                          child: SizedBox(width: cardWidth, child: _PlanCard(plan: plan, selected: true, onTap: () {})),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: kPlanCatalog.length,
                    onPageChanged: (i) => widget.onChanged(kPlanCatalog[i].tier),
                    itemBuilder: (context, i) {
                      final distance = (_page - i).abs().clamp(0.0, 1.0);
                      final scale = 1 - distance * 0.07;
                      return Transform.scale(
                        scale: scale,
                        child: Opacity(
                          opacity: 1 - distance * 0.35,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: _PlanCard(
                                plan: kPlanCatalog[i],
                                selected: kPlanCatalog[i].tier == widget.selectedTier,
                                onTap: () => _controller.animateToPage(i,
                                    duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _Dots(page: _page, count: kPlanCatalog.length),
          ],
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanInfo plan;
  final bool selected;
  final VoidCallback onTap;
  const _PlanCard({required this.plan, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = plan.featured;
    final fg = dark ? Colors.white : AppColors.mulberryDeep;
    final soft = dark ? Colors.white.withOpacity(0.72) : AppColors.textSoft;
    final gold = dark ? AppColors.goldAccent : AppColors.goldOnLight;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, selected ? -6 : 0, 0),
      decoration: BoxDecoration(
        gradient: dark
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF5A1745), AppColors.mulberryDeep, Color(0xFF2E0B23)],
              )
            : null,
        color: dark ? null : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          width: selected ? 1.6 : 1,
          color: selected ? AppColors.goldLogo : (dark ? AppColors.goldLogo.withOpacity(0.35) : AppColors.mulberry.withOpacity(0.12)),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.mulberryDeep.withOpacity(selected ? 0.28 : 0.10),
            blurRadius: selected ? 34 : 18,
            offset: Offset(0, selected ? 18 : 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Stack(
            children: [
              if (dark)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: CustomPaint(painter: _GoldArcsPainter()),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              plan.name,
                              style: TextStyle(fontFamily: 'Aref Ruqaa Swashes', fontSize: 28, fontWeight: FontWeight.w700, height: 1.1, color: fg),
                            ),
                          ),
                        ),
                        if (plan.featured) ...[const SizedBox(width: 8), const _GoldBadge('الأكثر طلباً')],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(plan.tagline, style: TextStyle(fontSize: 13, color: soft, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 16),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            plan.priceText,
                            style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, height: 1, color: fg, letterSpacing: -0.5),
                          ),
                          const SizedBox(width: 6),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text('$kYerLabel للدعوة', style: TextStyle(fontSize: 13, color: soft, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'أو ${formatPrice(plan.effectivePriceSaudi)} $kSarLabel',
                      style: TextStyle(fontSize: 14, color: fg, fontWeight: FontWeight.w700),
                    ),
                    if (plan.hasOffer) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(color: AppColors.goldAccent, borderRadius: BorderRadius.circular(999)),
                            child: const Text(kOfferLabel, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF3B2A06))),
                          ),
                          Text(
                            'بدل ${plan.officialDualPriceText}',
                            style: TextStyle(fontSize: 12, color: soft, decoration: TextDecoration.lineThrough, decorationColor: soft),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(height: 1, color: (dark ? Colors.white : AppColors.mulberry).withOpacity(0.10)),
                    const SizedBox(height: 14),
                    for (final f in plan.features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              margin: const EdgeInsets.only(top: 1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: f.included ? gold.withOpacity(dark ? 0.18 : 0.14) : Colors.transparent,
                                border: f.included ? null : Border.all(color: soft.withOpacity(0.45)),
                              ),
                              child: Icon(f.included ? Icons.check_rounded : Icons.remove_rounded,
                                  size: 13, color: f.included ? gold : soft.withOpacity(0.6)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                f.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.35,
                                  color: f.included ? fg.withOpacity(dark ? 0.95 : 0.9) : soft.withOpacity(0.75),
                                  decoration: f.included ? null : TextDecoration.lineThrough,
                                  decorationColor: soft.withOpacity(0.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: selected
                          ? Row(
                              key: const ValueKey('on'),
                              children: [
                                Icon(Icons.radio_button_checked, size: 18, color: gold),
                                const SizedBox(width: 8),
                                Flexible(child: Text('اخترت هذي الباقة', style: TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 13))),
                              ],
                            )
                          : Row(
                              key: const ValueKey('off'),
                              children: [
                                Icon(Icons.radio_button_unchecked, size: 18, color: soft),
                                const SizedBox(width: 8),
                                Flexible(child: Text('اضغط للاختيار', style: TextStyle(color: soft, fontSize: 13))),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoldBadge extends StatelessWidget {
  final String text;
  const _GoldBadge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.goldLogo, AppColors.goldAccent]),
        borderRadius: BorderRadius.circular(100),
        boxShadow: [BoxShadow(color: AppColors.goldLogo.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Text(text, style: const TextStyle(color: AppColors.mulberryDeep, fontWeight: FontWeight.w800, fontSize: 11.5)),
    );
  }
}

/// أقواس ذهبية خفيفة بزاوية بطاقة الزفاف: زخرفة هادئة بدل صورة.
class _GoldArcsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.goldAccent.withOpacity(0.14);
    final c = Offset(size.width * 0.05, size.height * 0.02);
    for (var r = 60.0; r < 260; r += 34) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), 0, math.pi / 2, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Dots extends StatelessWidget {
  final double page;
  final int count;
  const _Dots({required this.page, required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: (page - i).abs() < 0.5 ? 22 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: (page - i).abs() < 0.5 ? AppColors.mulberry : AppColors.mulberry.withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
      ],
    );
  }
}
