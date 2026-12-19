import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_catalog.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/social_link.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/widgets/plan_watermark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('every plan price shows both currencies', () {
    expect(kPlanCatalog.map((p) => p.dualPriceText).toList(), [
      '3,000 ريال يمني قديم · 25 ريال سعودي',
      '8,000 ريال يمني قديم · 60 ريال سعودي',
      '15,000 ريال يمني قديم · 110 ريال سعودي',
    ]);
    expect(formatYer(5000), '5,000 ريال يمني قديم');
  });

  test('admin override raises tickets and opens the gate', () {
    final plus = PlanLimits.fromJson({'tier': 'plus', 'max_guests': 300, 'max_qr_tickets': 0, 'allow_guard_gate': false});
    expect(plus.withOverridesFromRow(null), same(plus));
    expect(plus.withOverridesFromRow({'max_qr_tickets_override': null, 'hide_watermark': false}), same(plus));

    final gate = PlanLimits.professional().withOverridesFromRow({'max_qr_tickets_override': 600, 'hide_watermark': true});
    expect(gate.guestListCap, 600);
    expect(gate.maxQrTickets, 600);
    expect(gate.hasQrTickets, isTrue);
    expect(gate.allowGuardGate, isTrue);
    expect(gate.hideWatermark, isTrue);
    expect(gate.allowVideo, isTrue);

    final plusWithTickets = plus.withInvitationOverrides(qrTickets: 50);
    expect(plusWithTickets.hasQrTickets, isTrue);
    expect(plusWithTickets.allowGuardGate, isTrue);
    expect(plusWithTickets.hideWatermark, isFalse);
  });

  InvitationDraft draft() => InvitationDraft.fromJson({
        'titleText': 'محمد & فاطمة',
        'eventDate': '2027-02-12T20:00:00.000',
        'category': 'wedding',
        'slug': 'test-slug',
        'primaryColorValue': 0xFF8E2A6B,
        'secondaryColorValue': 0xFFF2C35B,
        'backgroundColorValue': 0xFFF8F2F6,
      });

  test('guest page footer link has the tracking address, and admin can hide it', () async {
    final shown = await generateInvitationHtml(draft(), limits: PlanLimits.professional());
    expect(shown, contains('href="https://azzamah.com/?utm_source=invite&amp;utm_medium=footer"'));
    expect(shown, contains('صنع بواسطة عزّامة'));
    expect(shown, isNot(contains('href="https://azzamah.com"')));

    final hidden = await generateInvitationHtml(
      draft(),
      limits: PlanLimits.professional().withInvitationOverrides(hideWatermark: true),
    );
    expect(hidden, isNot(contains('<div class="azzamah-footer">')));
    expect(kMadeByAzzamahUrl, 'https://azzamah.com/?utm_source=invite&utm_medium=footer');
  });

  testWidgets('in-app watermark follows the admin override', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: buildPlanWatermark(PlanLimits.professional()))));
    expect(find.text('صنع بواسطة عزّامة'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: buildPlanWatermark(PlanLimits.professional().withInvitationOverrides(hideWatermark: true))),
    ));
    expect(find.text('صنع بواسطة عزّامة'), findsNothing);
  });

  test('social links accept https only', () {
    expect(isValidSocialUrl('https://instagram.com/azzamah'), isTrue);
    expect(isValidSocialUrl('http://instagram.com/azzamah'), isFalse);
    expect(isValidSocialUrl('javascript:alert(1)'), isFalse);
    expect(isValidSocialUrl('https://insta gram.com'), isFalse);
    expect(isValidSocialUrl('https://'), isFalse);
    expect(const SocialLink(platform: 'tiktok', url: 'https://t.co').displayName, 'تيك توك');
    expect(const SocialLink(platform: 'x', label: ' حسابنا ', url: 'https://x.com').displayName, 'حسابنا');
  });
}
