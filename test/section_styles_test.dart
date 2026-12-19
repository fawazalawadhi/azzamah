import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/section_styles.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  InvitationDraft draft([Map<String, String> styles = const {}]) => InvitationDraft.fromJson({
        'titleText': 'محمد & فاطمة',
        'welcomeNoteText': 'أهلاً بكم',
        'locationText': 'قاعة الياسمين',
        'locationMapUrl': 'https://maps.google.com/?q=1',
        'eventDate': '2027-02-12T20:00:00.000',
        'slug': 'test-slug',
        'whatsappNumber': '966500000000',
        'giftAccountsText': 'IBAN',
        'programItems': [
          {'id': 'p1', 'time': '8:00', 'label': 'استقبال'},
          {'id': 'p2', 'time': '10:00', 'label': 'العشاء'},
        ],
        'rulesList': ['يمنع التدخين', 'يرجى عدم اصطحاب الأطفال'],
        'primaryColorValue': 0xFF8E2A6B,
        'secondaryColorValue': 0xFFF2C35B,
        'backgroundColorValue': 0xFFF8F2F6,
        'sectionStyles': styles,
        'sections': [
          for (final (i, t) in ['sectionA', 'sectionB', 'sectionC', 'sectionD', 'sectionF', 'rsvp'].indexed)
            {'type': t, 'order': i, 'enabled': true},
        ],
      });

  const plus = PlanLimits(
    tier: 'plus',
    allowGifts: true,
    allowLiveCountdown: true,
    allowSectionStyles: true,
  );
  const standard = PlanLimits(
    tier: 'standard',
    allowGifts: true,
    allowLiveCountdown: true,
    allowSectionStyles: false,
  );

  test('every style option in the editor list renders something different', () async {
    final base = await generateInvitationHtml(draft(), limits: plus);
    for (final group in SectionStyles.groups) {
      for (final option in group.options.skip(1)) {
        final html = await generateInvitationHtml(draft({group.key: option.id}), limits: plus);
        expect(html == base, isFalse, reason: '${group.key}/${option.id} changed nothing');
      }
    }
  });

  test('chosen styles render their markup', () async {
    final html = await generateInvitationHtml(
      draft({
        'welcome': 'framed',
        'venue': 'ticket',
        'countdown': 'rings',
        'program': 'rail',
        'rules': 'grid',
        'rsvp': 'cards',
        'buttons': 'single',
        'icons': 'emoji',
      }),
      limits: plus,
    );
    expect(html, contains('sty-framed'));
    expect(html, contains('class="venue-ticket"'));
    expect(html, contains('id="cd-r-days"'));
    expect(html, contains('class="program-rail"'));
    expect(html, contains('class="rules-grid"'));
    expect(html, contains('rsvp-s-cards'));
    expect(html, contains('fab-single'));
    // الإيموجي انشالت: حتى الدعوة المحفوظة على "إيموجي" تطلع بأيقونات مرسومة
    expect(html, isNot(contains('🚭')));
    expect(html, isNot(contains('class="emo"')));
    expect(html, contains('<div class="rg-icon"><svg'));
    // نفس عناصر ودوال تأكيد الحضور بكل الأشكال
    expect(html, contains('id="rsvp-choices"'));
    expect(html, contains('__rsvpChoose(true)'));
    expect(html, contains('id="cd-days"'));
  });

  test('basic plan always gets the default design', () async {
    final chosen = draft({'venue': 'ticket', 'rsvp': 'question', 'icons': 'emoji', 'buttons': 'classic'});
    final gated = await generateInvitationHtml(chosen, limits: standard);
    final defaults = await generateInvitationHtml(draft(), limits: standard);
    expect(gated, defaults);
    expect(gated, isNot(contains('class="venue-ticket"')));
  });

  test('default floating buttons sit in a bottom bar with page padding', () async {
    final html = await generateInvitationHtml(draft(), limits: plus);
    expect(html, contains('class="fab-container fab-bar"'));
    expect(html, contains('<body class="has-fab-bar">'));
  });

  test('old invitations without saved styles keep the old sections', () async {
    final html = await generateInvitationHtml(draft(), limits: plus);
    expect(html, contains('data-animate="timeline"'));
    expect(html, contains('class="rules-list"'));
    expect(html, contains('class="section-shell rsvp-s-classic" id="rsvp"'));
  });

  test('plan limits without the new column lock styles on the basic plan only', () {
    expect(PlanLimits.fromJson({'tier': 'standard'}).allowSectionStyles, isFalse);
    expect(PlanLimits.fromJson({'tier': 'plus'}).allowSectionStyles, isTrue);
    expect(PlanLimits.fromJson({'tier': 'plus', 'allow_section_styles': false}).allowSectionStyles, isFalse);
  });
}
