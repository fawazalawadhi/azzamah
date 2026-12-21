import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _others = ['sectionB', 'sectionC', 'sectionD', 'sectionE', 'sectionF', 'rules', 'location', 'gallery', 'hostNames', 'dateTime', 'whatsappContact', 'countdown', 'gifts'];

InvitationDraft _draft(Map<String, dynamic> extra) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'eventDate': '2027-12-20T20:00:00.000',
      'whatsappNumber': '967783092182',
      'primaryColorValue': 0xFF8E5BA8,
      'secondaryColorValue': 0xFFE45AA8,
      'backgroundColorValue': 0xFFF3F2F2,
      'sections': [
        {'type': 'sectionA', 'enabled': true, 'order': 0},
        {'type': 'rsvp', 'enabled': true, 'order': 1},
        for (final t in _others) {'type': t, 'enabled': false, 'order': 99},
      ],
      ...extra,
    });

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('آخر قسم بصورة: الشارة ومسافة الأزرار داخل صورته (ما فيه شريط فاضي تحت)', () async {
    final html = await generateInvitationHtml(
      _draft({'sectionBackgroundImage': {'rsvp': 'bg.jpg'}}),
      limits: PlanLimits.professional(),
    );
    final wrapper = html.lastIndexOf('<div class="section-bg-wrapper">');
    final end = html.indexOf('<div class="page-end">');
    expect(wrapper, greaterThan(0));
    expect(end, greaterThan(wrapper));
    expect(html.indexOf('id="rsvp"'), lessThan(end));
    expect(html, contains('صنع بواسطة عزّامة'));
    expect('<div class="page-end">'.allMatches(html).length, 1);
  });

  test('بدون صور أقسام: الشارة بعد الأقسام وتبقى ظاهرة', () async {
    final html = await generateInvitationHtml(_draft({}), limits: PlanLimits.professional());
    expect(html, isNot(contains('<div class="section-bg-wrapper">')));
    expect(html, contains('<div class="page-end">'));
    expect(html, contains('صنع بواسطة عزّامة'));
    expect(html, contains('body.has-fab-bar .page-end { padding-bottom: calc(124px'));
  });

  test('الكاميرا: لو ما اشتغلت تظهر رسالة وزر، وما يفتح اختيار الصورة لحاله', () async {
    final html = await generateInvitationHtml(_draft({'filterCamera': true}), limits: PlanLimits.professional());
    expect(html, contains('id="fc-deny"'));
    expect(html, contains('صوّر أو اختر صورة'));
    expect(html, contains('.catch(showDeny)'));
    expect(html, isNot(contains('.catch(function () { file.click(); })')));
    expect(html, contains("postMessage('photo:'"));
    // متصفح واتساب وغيره: نص يطلب فتح الدعوة بالمتصفح، والتعبير مكتوب صح.
    expect(html, contains(r'musical_ly|Line\/|; wv\)/i'));
    expect(html, contains('افتح الدعوة بالمتصفح'));
  });
}
