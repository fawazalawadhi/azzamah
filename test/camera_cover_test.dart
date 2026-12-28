import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

InvitationDraft _draft(Map<String, dynamic> extra) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'eventDate': '2027-12-20T20:00:00.000',
      'primaryColorValue': 0xFF8E5BA8,
      'secondaryColorValue': 0xFFE45AA8,
      'backgroundColorValue': 0xFFF3F2F2,
      'filterCamera': true,
      ...extra,
    });

Future<String> _html(Map<String, dynamic> extra) =>
    generateInvitationHtml(_draft(extra), limits: PlanLimits.professional());

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('الكاميرا تاخذ غلاف الدعوة وكتابته', () async {
    final html = await _html({
      'coverImagePath': 'https://media.azzamah.com/c.jpg',
      'photoCover': true,
      'photoCoverLines': [
        {'text': 'قاعة الماسة', 'icon': 'place'},
      ],
    });
    expect(html, contains('var COVER = {base:{"src":"https://media.azzamah.com/c.jpg","edge":0.9,"centre":0.2'));
    expect(html, contains('"lines":["قاعة الماسة"]'));
    expect(html, contains('function azCameraCover'));
    expect(html, contains("img.crossOrigin = 'anonymous'"));
  });

  test('بدون صورة غلاف: الإطار العادي', () async {
    expect(await _html({}), contains('var COVER = null;'));
  });

  test('كتابة العميل ما تكسر السكربت', () async {
    final html = await _html({
      'titleText': '</script><b>',
      'coverImagePath': 'c.jpg',
      'photoCover': true,
    });
    final cover = html.split('var COVER = ')[1].split('\n').first;
    expect(cover, isNot(contains('</script>')));
  });
}
