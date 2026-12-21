import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/section_styles.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _basic = PlanLimits.fromJson({'tier': 'standard', 'allow_gifts': true, 'allow_pdf': false, 'allow_section_styles': false});

InvitationDraft _draft(String? buttons) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'whatsappNumber': '967783092182',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
      if (buttons != null) 'sectionStyles': {'buttons': buttons},
    });

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('القاعدة', () {
    expect(SectionStyles.buttonsFor(null, barAllowed: true), 'bar');
    expect(SectionStyles.buttonsFor(null, barAllowed: false), 'classic');
    expect(SectionStyles.buttonsFor('bar', barAllowed: false), 'classic');
    expect(SectionStyles.buttonsFor('single', barAllowed: false), 'single');
  });

  test('البسيطة: حتى لو محفوظ عليها الشريط، الصفحة تطلع عمود جانبي', () async {
    final h = await generateInvitationHtml(_draft('bar'), limits: _basic);
    expect(h, isNot(contains('fab-container fab-bar')));
    expect(h, contains('class="fab fab-whatsapp"'));
  });

  test('البسيطة تقدر تختار الزر الواحد', () async {
    final h = await generateInvitationHtml(_draft('single'), limits: _basic);
    expect(h, contains('fab-container fab-single'));
  });

  test('الزفاف وأعلى: الشريط افتراضي، والعمود والزر الواحد متاحين', () async {
    expect(await generateInvitationHtml(_draft(null), limits: PlanLimits.professional()), contains('fab-container fab-bar'));
    expect(await generateInvitationHtml(_draft('classic'), limits: PlanLimits.professional()), contains('class="fab fab-whatsapp"'));
    expect(await generateInvitationHtml(_draft('single'), limits: PlanLimits.professional()), contains('fab-container fab-single'));
  });
}
