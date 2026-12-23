import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _others = ['sectionC', 'sectionD', 'sectionE', 'sectionF', 'rules', 'location', 'gallery', 'hostNames', 'dateTime', 'whatsappContact', 'countdown', 'gifts'];

InvitationDraft _draft(Map<String, dynamic> extra) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'eventDate': '2027-12-20T20:00:00.000',
      'whatsappNumber': '967783092182',
      'locationText': 'قاعة الأفراح',
      'closingNamesText': 'سالم & ريم',
      'primaryColorValue': 0xFF8E5BA8,
      'secondaryColorValue': 0xFFE45AA8,
      'backgroundColorValue': 0xFFF3F2F2,
      'sections': [
        {'type': 'sectionA', 'enabled': true, 'order': 0},
        {'type': 'sectionB', 'enabled': true, 'order': 1},
        {'type': 'rsvp', 'enabled': true, 'order': 2},
        for (final t in _others) {'type': t, 'enabled': false, 'order': 99},
      ],
      ...extra,
    });

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('خلفية قسم متكررة: بعرض القسم وتتكرر طولياً بدل ما تتمدد', () async {
    final html = await generateInvitationHtml(
      _draft({
        'sectionBackgroundImage': {'sectionA': 'pillars.jpg', 'sectionB': 'pillars.jpg'},
      }),
      limits: PlanLimits.professional(),
    );
    expect('class="section-bg-img sbg-rep"'.allMatches(html).length, 2);
    expect(html, contains('background-image: url(&quot;pillars.jpg&quot;)'));
    expect(html, contains('background-repeat: repeat-y; background-size: 100% auto'));
    expect(html, isNot(contains('<img src="pillars.jpg"')));
    // السكربت اللي يخلّي النقش يكمل بين الأقسام.
    expect(html, contains("querySelectorAll('.sbg-rep')"));
  });

  test('الخيار مطفي (cover): الخلفية القديمة (تغطية القسم) وما فيه سكربت التكرار', () async {
    final html = await generateInvitationHtml(
      _draft({
        'sectionBackgroundImage': {'sectionA': 'photo.jpg'},
        'sectionBackgroundFit': {'sectionA': 'cover'},
      }),
      limits: PlanLimits.professional(),
    );
    expect(html, contains('<div class="section-bg-img"><img src="photo.jpg"'));
    expect(html, isNot(contains('class="section-bg-img sbg-rep"')));
    expect(html, isNot(contains("querySelectorAll('.sbg-rep')")));
  });

  test('شغّال افتراضياً للقوالب القديمة، والإطفاء يُحفظ ويرجع مع المسودة', () {
    expect(_draft({'sectionBackgroundImage': {'sectionA': 'pillars.jpg'}}).sectionBackgroundRepeats('sectionA'), isTrue);
    final d = _draft({
      'sectionBackgroundImage': {'sectionA': 'photo.jpg', 'sectionB': 'pillars.jpg'},
      'sectionBackgroundFit': {'sectionA': 'cover'},
    });
    final back = InvitationDraft.fromJson(d.toJson());
    expect(back.sectionBackgroundRepeats('sectionA'), isFalse);
    expect(back.sectionBackgroundRepeats('sectionB'), isTrue);
  });
}
