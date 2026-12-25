// رحلة الطلب الموحّدة: القالب ما له باقة، والعميل يختار البسيطة أو الزفاف
// ويضيف بوابة الحارس. الباقة تحدد شكل الدعوة، واللي فوقها يختفي بس ما ينحذف.
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/invitation_section.dart';
import 'package:azzamah/models/order_plan.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/program_item.dart';
import 'package:azzamah/models/template_plan_check.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/widgets/order_plan_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const simple = PlanLimits(
  tier: 'standard',
  maxGuests: 50,
  maxRsvp: 50,
  maxQrTickets: 0,
  maxProgramItems: 4,
  maxRulesLines: 5,
  maxGalleryImages: 4,
  allowGifts: true,
  allowMusic: true,
  allowParticles: false,
  allowLiveCountdown: true,
  allowVideo: false,
  allowSectionStyles: false,
);

InvitationDraft draft({int color = 0xFF8E2A6B}) => InvitationDraft.fromJson({
      'titleText': 'محمد & فاطمة',
      'eventDate': '2027-02-12T20:00:00.000',
      'category': 'wedding',
      'slug': 'test-slug',
      'primaryColorValue': color,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFF3A0A14,
      'whatsappNumber': '967700000000',
      'filterCamera': true,
      'showPdfButton': true,
    });

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('falling effect is for the wedding plan only', () async {
    final d = draft()
      ..fallingAnimationEnabled = true
      ..fallingParticles = ['petal'];
    final basic = await generateInvitationHtml(d, limits: simple);
    expect(basic.contains('id="falling-layer"'), isFalse);
    // المسودة تحتفظ بالتأثير، فيطلع بعد الترقية للزفاف
    expect(d.fallingAnimationEnabled, isTrue);
    final wedding = await generateInvitationHtml(d, limits: PlanLimits.professional());
    expect(wedding.contains('id="falling-layer"'), isTrue);
    expect(featuresAbovePlan(d, simple), contains('التأثيرات المتساقطة'));
    expect(lockedFeatures(simple).firstWhere((f) => f.label == 'التأثيرات المتساقطة').unlockTier, 'plus');
  });

  test('order maps to the stored tier', () {
    expect(const OrderChoice('standard').tier, 'standard');
    expect(const OrderChoice('standard', gate: true).tier, 'standard');
    expect(const OrderChoice('standard', gate: true).needsTicketOverride, isTrue);
    expect(const OrderChoice('plus').tier, 'plus');
    expect(const OrderChoice('plus', gate: true).tier, 'professional');
    expect(OrderChoice.fromTier('professional'), const OrderChoice('plus', gate: true));
    expect(OrderChoice.fromTier('standard', qrOverride: 50), const OrderChoice('standard', gate: true));
    expect(OrderChoice.requestedFromRow({'requested_plan_tier': 'standard', 'requested_gate': true}).label, 'البسيطة + البوابة');
    expect(const OrderChoice('plus', gate: true).label, 'الزفاف + البوابة');
  });

  test('gate add-on price depends on the plan', () {
    // البسيطة 3,500 (عرض) + 2,500 / 25 + 20، الزفاف 8,000 + 5,000 / 60 + 40
    expect(gateAddonYerFor('standard'), 2500);
    expect(gateAddonSarFor('standard'), 20);
    expect(gateAddonYerFor('plus'), 5000);
    expect(gateAddonSarFor('plus'), 40);
    expect(gateAddonTextFor('standard'), '+2,500 ريال يمني قديم · 20 ريال سعودي');
    expect(const OrderChoice('plus', gate: true).priceYer, 13000);
    expect(const OrderChoice('plus', gate: true).priceSar, 100);
    expect(const OrderChoice('standard', gate: true).priceYer, 6000);
    expect(const OrderChoice('standard', gate: true).priceSar, 45);
    expect(const OrderChoice('standard', gate: true).gateTickets, 50);
    expect(const OrderChoice('plus', gate: true).gateTickets, 300);
  });

  test('upgrade pays the difference only', () {
    final d = upgradeDifference(const OrderChoice('standard'), const OrderChoice('plus'));
    expect(d.yer, 4500);
    expect(d.sar, 35);
    expect(const OrderChoice('plus', gate: true).covers(const OrderChoice('standard', gate: true)), isTrue);
    expect(const OrderChoice('plus').covers(const OrderChoice('standard', gate: true)), isFalse);
  });

  test('simple + gate gets tickets and the guard through the override', () {
    final l = simple.withInvitationOverrides(qrTickets: const OrderChoice('standard', gate: true).gateTickets);
    expect(l.allowGuardGate, isTrue);
    expect(l.maxQrTickets, 50);
    expect(l.allowVideo, isFalse);
  });

  test('simple trims program and rules on the page, the design keeps them', () async {
    final d = draft()
      ..programItems = [for (var i = 1; i <= 7; i++) ProgramItem(id: 'p$i', time: '$i:00', label: 'فقرة رقم $i')]
      ..rulesList = [for (var i = 1; i <= 8; i++) 'تعليمة رقم $i'];
    for (final sec in d.sections) {
      if (sec.type == SectionType.sectionD) sec.enabled = true;
    }
    final s = await generateInvitationHtml(d, limits: simple);
    expect(s, contains('فقرة رقم 4'));
    expect(s, isNot(contains('فقرة رقم 5')));
    expect(s, contains('تعليمة رقم 5'));
    expect(s, isNot(contains('تعليمة رقم 6')));
    final w = await generateInvitationHtml(d, limits: PlanLimits.professional());
    expect(w, contains('فقرة رقم 7'));
    expect(w, contains('تعليمة رقم 8'));
    expect(d.programItems.length, 7);
  });

  test('simple page has no camera, wedding has it', () async {
    final s = await generateInvitationHtml(draft(), limits: simple);
    final w = await generateInvitationHtml(draft(), limits: PlanLimits.professional());
    expect(s, isNot(contains('__openCamera()"')));
    expect(w, contains('__openCamera()'));
  });

  test('decline button follows the invitation color, not a fixed grey', () async {
    final s = await generateInvitationHtml(draft(), limits: PlanLimits.professional());
    expect(s, isNot(contains('#8A8190')));
    expect(s, isNot(contains('#616161')));
    expect(RegExp(r'\.rsvp-choice\[data-value="no"\] \{\s*color: var\(--accent\)').hasMatch(s), isTrue);
  });

  test('camera on the gold button stays visible on a gold invitation', () async {
    final gold = await generateInvitationHtml(draft(color: 0xFFD4A64A), limits: PlanLimits.professional());
    final dark = await generateInvitationHtml(draft(color: 0xFF6B1A2A), limits: PlanLimits.professional());
    final heroColor = RegExp(r'\.fab-bar \.fb-hero \.fb-ic \{\s*width: 64px; height: 64px; border-radius: 999px; color: (#[0-9a-fA-F]{6})');
    // قالب ذهبي: الأيقونة غامقة (مو نفس لون الذهبي)
    expect(heroColor.firstMatch(gold)!.group(1), isNot('#d4a64a'));
    // قالب عنابي: الأيقونة بلون الدعوة
    expect(heroColor.firstMatch(dark)!.group(1), '#6b1a2a');
  });

  for (final width in [360.0, 1200.0]) {
    testWidgets('plan chooser lays out without overflow at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var picked = OrderChoice.wedding;
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, set) => OrderPlanChooser(value: picked, onChanged: (c) => set(() => picked = c)),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('أضف بوابة الحارس والتذاكر'), findsOneWidget);
      await tester.tap(find.text('البسيطة').first);
      await tester.pumpAndSettle();
      expect(picked, const OrderChoice('standard'));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(picked, const OrderChoice('standard', gate: true));
      await tester.tap(find.text('شوف كل المزايا').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('upgrade sheet cannot go below the current plan', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    OrderChoice? result;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async => result = await showOrderPlanSheet(
                  context,
                  initial: const OrderChoice('plus', gate: true),
                  minimum: const OrderChoice('plus'),
                  confirmLabel: 'كمّل للدفع',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('الفرق'), findsOneWidget);
    await tester.tap(find.text('البسيطة').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('كمّل للدفع'));
    await tester.pumpAndSettle();
    expect(result, const OrderChoice('plus', gate: true));
  });
}
