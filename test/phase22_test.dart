import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_catalog.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/program_rule_icons.dart';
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
      '3,500 ريال يمني قديم · 25 ريال سعودي',
      '8,000 ريال يمني قديم · 60 ريال سعودي',
      '13,000 ريال يمني قديم · 110 ريال سعودي',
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

  test('add to calendar uses the phone calendar, not Google Calendar on the web', () async {
    final d = draft()..locationText = 'قاعة النخيل';
    final html = await generateInvitationHtml(d, limits: PlanLimits.professional());
    expect(html, isNot(contains('calendar.google.com')));
    expect(html, contains('href="data:text/calendar;charset=utf-8,'));
    expect(html, contains('download="azzamah-invitation.ics"'));
    expect(html, contains('android.intent.action.INSERT'));
    expect(html, contains('BEGIN:VEVENT'));
  });

  test('no emoji anywhere on the guest page, whatever style was saved', () async {
    final emoji = RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}\u{2B50}\u{231A}-\u{23FF}]', unicode: true);
    for (final rsvp in ['classic', 'cards', 'wide', 'question']) {
      for (final venue in ['classic', 'ticket', 'tiles']) {
        final d = InvitationDraft.fromJson({
          'titleText': 'محمد & فاطمة',
          'eventDate': '2027-02-12T20:00:00.000',
          'category': 'wedding',
          'slug': 'test-slug',
          'locationText': 'قاعة النخيل',
          'locationMapUrl': 'https://maps.google.com/?q=1',
          'giftAccountsText': 'كريمي 123',
          'showPdfButton': true,
          'programItems': [
            {'id': 'a', 'time': '8:00', 'label': 'الاستقبال'},
            {'id': 'b', 'time': '9:00', 'label': 'العشاء'},
          ],
          'rulesList': ['يمنع التدخين', 'يمنع اصطحاب الأطفال'],
          'sectionStyles': {'icons': 'emoji', 'rsvp': rsvp, 'venue': venue, 'buttons': 'bar'},
          'primaryColorValue': 0xFF8E2A6B,
          'secondaryColorValue': 0xFFF2C35B,
          'backgroundColorValue': 0xFFF8F2F6,
        });
        final html = await generateInvitationHtml(d, limits: PlanLimits.professional());
        // نتجاهل التعليقات بالـ CSS/JS: نفحص النص اللي يشوفه الضيف
        final visible = html.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '').replaceAll(RegExp(r'(^|\s)//[^\n]*'), '');
        expect(emoji.allMatches(visible).map((m) => m.group(0)).toList(), isEmpty, reason: 'rsvp=$rsvp venue=$venue');
      }
    }
  });

  test('every editor suggestion has its own icon, same as the guest page', () {
    for (final p in kProgramSuggestions) {
      expect(programIconKind(p), isNotNull, reason: p);
    }
    expect(kProgramSuggestions.map(programIconKind).toSet().length, kProgramSuggestions.length);
    for (final r in kRuleSuggestions) {
      expect(ruleIconKind(r).kind, isNot(RuleIconKind.general), reason: r);
    }
    expect(ruleIconKind('يمنع التدخين').no, isTrue);
    expect(ruleIconKind('المواقف متوفرة').no, isFalse);
    expect(matchingSuggestions(kProgramSuggestions, 'كيك'), ['قطع الكيك']);
    expect(matchingSuggestions(kRuleSuggestions, '', exclude: ['يمنع التدخين']), isNot(contains('يمنع التدخين')));
    expect(matchingSuggestions(kRuleSuggestions, 'التصوير'), ['يمنع التصوير']);
  });
}
