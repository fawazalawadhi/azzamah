import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('publishing does not need the main title', () {
    final design = DesignProvider();
    design.setTitleText('');
    design.setCoverImage('https://media.azzamah.com/covers/x.jpg');
    expect(design.validate(), isNull);
  });

  test('cover is still required', () {
    final design = DesignProvider();
    design.setTitleText('');
    expect(design.validate(), contains('صورة الغلاف'));
  });

  test('guest page builds without a title', () async {
    final draft = InvitationDraft.fromJson({
      'titleText': '',
      'slug': 'demo',
      'coverImagePath': 'https://media.azzamah.com/covers/x.jpg',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
    });
    final h = await generateInvitationHtml(draft, limits: PlanLimits.professional());
    expect(h, isNot(contains('class="title-plain"')));
    expect(h, contains('<title>'));
  });
}
