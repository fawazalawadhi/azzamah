import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/particle_shapes.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/section_styles.dart';
import 'package:azzamah/screens/template_gallery_screen.dart' show normalizeArabicSearch;
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _emoji = RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true);

InvitationDraft _draft([Map<String, dynamic> extra = const {}]) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'locationText': 'قاعة النخيل',
      'eventDate': '2026-12-24T20:00:00.000',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
      'programItems': [
        {'id': 'a', 'time': '8:00 م', 'label': 'الاستقبال'},
        {'id': 'b', 'time': '9:00 م', 'label': 'الزفة'},
        {'id': 'c', 'time': '10:00 م', 'label': 'العشاء'},
      ],
      'rulesList': ['يمنع التدخين'],
      'sections': [
        for (final e in ['sectionA', 'sectionB', 'sectionC', 'sectionD', 'rsvp'].asMap().entries)
          {'type': e.value, 'enabled': true, 'order': e.key},
      ],
      ...extra,
    });

/// يشيل السكربتات والستايل عشان نفحص النص الظاهر بس.
String _body(String h) => h
    .replaceAll(RegExp(r'<script[\s\S]*?</script>'), '')
    .replaceAll(RegExp(r'<style[\s\S]*?</style>'), '');

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('برنامج الحفل', () {
    test('الأشكال الخمسة موجودة بالمحرر', () {
      final ids = SectionStyles.group(SectionStyles.program).options.map((o) => o.id);
      expect(ids, containsAll(['classic', 'rose', 'diamond', 'arch', 'star', 'wave']));
    });

    for (final st in ['rose', 'diamond', 'arch', 'star', 'wave']) {
      test('شكل $st: مسار بنقاط ونص بدون بطاقات', () async {
        final h = await generateInvitationHtml(_draft({'sectionStyles': {'program': st}}), limits: PlanLimits.professional());
        expect(h, contains('class="pp pp-$st"'));
        expect('class="pp-node"'.allMatches(h).length, 3);
        expect(h, isNot(contains('class="timeline-card')));
        expect(h, contains('getPointAtLength'));
      });
    }

    test('الباقة البسيطة ترجع للشكل الرسمي', () async {
      final basic = PlanLimits.fromJson({'tier': 'standard', 'allow_section_styles': false});
      final h = await generateInvitationHtml(_draft({'sectionStyles': {'program': 'rose'}}), limits: basic);
      expect(h, isNot(contains('class="pp pp-rose"')));
      expect(h, contains('class="timeline"'));
    });
  });

  group('التساقط بدون إيموجي', () {
    test('الإيموجي القديمة تتحوّل لأشكال', () {
      expect(normalizeParticleIds(['🌹', '✨', '🌹', 'petal']), ['flower', 'glitter', 'petal']);
      for (final s in kParticleShapes) {
        expect(particleShapeFor(s.id), isNotNull);
      }
    });

    test('صفحة الضيف ترسم SVG بدل الإيموجي', () async {
      final h = await generateInvitationHtml(
          _draft({'fallingAnimationEnabled': true, 'fallingParticles': ['🌸', '🎉']}),
          limits: PlanLimits.professional());
      final script = RegExp(r'var emojis = \[(.*?)\];').firstMatch(h)!.group(1)!;
      expect(script, contains('<svg'));
      expect(_emoji.hasMatch(script), isFalse);
    });
  });

  group('الغلاف بالصورة', () {
    test('الأسماء والأسطر الزجاجية تطلع، والفاضي ينشال', () async {
      final h = await generateInvitationHtml(
          _draft({
            'photoCover': true,
            'photoCoverLines': [
              {'text': 'قاعة النخيل', 'icon': 'place'},
              {'text': '  ', 'icon': 'heart'},
              {'text': 'نتشرف بحضوركم', 'icon': ''},
            ],
          }),
          limits: PlanLimits.professional());
      expect(h, contains('class="pcv-names">سالم &amp; ريم<'));
      expect('class="pcv-line"'.allMatches(h).length, 2);
    });

    test('مطفي: ما يطلع شي', () async {
      final h = await generateInvitationHtml(_draft(), limits: PlanLimits.professional());
      expect(h, isNot(contains('class="pcv"')));
    });

    test('أكثر من 3 أسطر محفوظة ما تنقرأ', () {
      final d = _draft({
        'photoCoverLines': List.generate(5, (i) => {'text': 'سطر $i', 'icon': ''})
      });
      expect(d.photoCoverLines.length, 3);
    });
  });

  test('حجم الاسم المكتوب يوصل لصفحة الضيف', () async {
    final h = await generateInvitationHtml(_draft({'titleFontSize': 80}), limits: PlanLimits.professional());
    expect(h, contains('font-size: min(80.0px, 18vw)'));
  });

  test('قاعدة المنع: أيقونة وحدة بدون الشارة الحمراء', () async {
    final h = await generateInvitationHtml(_draft(), limits: PlanLimits.professional());
    expect(h, contains('class="no-ic"'));
    expect(h, isNot(contains('no-badge')));
  });

  test('ما فيه إيموجي في نص الصفحة', () async {
    final h = await generateInvitationHtml(
        _draft({'fallingAnimationEnabled': true, 'fallingParticles': ['🌹'], 'photoCover': true, 'sectionStyles': {'program': 'star'}}),
        limits: PlanLimits.professional());
    expect(_emoji.hasMatch(_body(h)), isFalse);
  });

  test('بحث القوالب يتجاهل الهمزات والتاء المربوطة والتشكيل', () {
    expect(normalizeArabicSearch('زِفافٌ  ذهبيّ'), 'زفاف ذهبي');
    expect(normalizeArabicSearch('خطوبة'), normalizeArabicSearch('خطوبه'));
    expect(normalizeArabicSearch('أميرة').contains(normalizeArabicSearch('امير')), isTrue);
  });

  test('التاريخ ورقة رزنامة وتحتها «احفظ الموعد»', () async {
    final h = await generateInvitationHtml(_draft({'sectionStyles': {}}), limits: PlanLimits.professional());
    expect(h, contains('class="cal-page"'));
    expect(h, contains('class="cal-day">24<'));
    expect(h, contains('احفظ الموعد</a>'));
  });

  test('بدون كاميرا: الحضور هو الزر البارز بلون القالب', () async {
    final h = await generateInvitationHtml(_draft({'whatsappNumber': '967783092182', 'filterCamera': false}), limits: PlanLimits.professional());
    expect(h, contains('fb-item fb-hero fb-rsvp'));
  });
}
