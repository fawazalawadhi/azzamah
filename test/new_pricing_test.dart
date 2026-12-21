import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_catalog.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/widgets/plan_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('plan names and prices', () {
    expect(planTierLabel('standard'), 'البسيطة');
    expect(planTierLabel('plus'), 'الزفاف');
    expect(planTierLabel('professional'), 'الزفاف + البوابة');
    expect(kPlanCatalog.map((p) => p.price), [5000, 8000, 13000]);
    expect(kPlanCatalog.map((p) => p.effectivePrice), [3500, 8000, 13000]);
    expect(kPlanCatalog.where((p) => p.featured).single.tier, 'plus');
    expect(formatPrice(15000), '15,000');
    expect(formatPrice(800), '800');
  });

  test('guest list cap is separate from QR tickets', () {
    final simple = PlanLimits.fromJson({'tier': 'standard', 'max_guests': 50, 'max_qr_tickets': 0, 'allow_video': false});
    expect(simple.guestListCap, 50);
    expect(simple.hasQrTickets, isFalse);
    expect(simple.allowVideo, isFalse);
    // قاعدة بيانات قبل المرحلة 13: بدون max_guests ولا allow_video
    final old = PlanLimits.fromJson({'tier': 'plus', 'max_qr_tickets': 5});
    expect(old.guestListCap, 5);
    expect(old.allowVideo, isTrue);
  });

  test('reveal video is left out of the guest page when the plan has no video', () async {
    InvitationDraft draft() => InvitationDraft.fromJson({
          'titleText': 'محمد & فاطمة',
          'eventDate': '2027-02-12T20:00:00.000',
          'category': 'wedding',
          'slug': 'test-slug',
          'primaryColorValue': 0xFF8E2A6B,
          'secondaryColorValue': 0xFFF2C35B,
          'backgroundColorValue': 0xFFF8F2F6,
          'revealVideoPath': 'https://example.com/v.mp4',
        });
    final withVideo = await generateInvitationHtml(draft(), limits: PlanLimits.professional());
    final noVideo = await generateInvitationHtml(draft(), limits: const PlanLimits(tier: 'standard', allowVideo: false));
    expect(withVideo, contains('id="cover-video"'));
    expect(noVideo, isNot(contains('id="cover-video"')));
  });

  for (final width in [360.0, 1200.0]) {
    testWidgets('plan picker lays out without overflow at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var picked = 'plus';
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, set) => PlanPicker(selectedTier: picked, onChanged: (t) => set(() => picked = t)),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('الأكثر طلباً'), findsWidgets);
      if (width < 860) {
        // الجوال: سحب البطاقات يغيّر الباقة المختارة
        await tester.drag(find.byType(PageView), const Offset(300, 0));
        await tester.pumpAndSettle();
        expect(picked, isNot('plus'));
      } else {
        await tester.tap(find.text('الزفاف + البوابة').hitTestable().first);
        await tester.pumpAndSettle();
        expect(picked, 'professional');
      }
    });
  }
}
