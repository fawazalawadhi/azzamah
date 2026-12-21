import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/models/gate_shapes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Map<String, dynamic> _base([Map<String, dynamic> extra = const {}]) => {
      'titleText': 'سالم & ريم',
      'closingNamesText': 'سالم وريم',
      'slug': 'demo',
      'coverImagePath': 'https://example.com/cover.jpg',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
      ...extra,
    };

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('غطاء الفتح: البيانات', () {
    test('دعوة جديدة تبدأ بالغطاء (قلب)', () {
      final d = InvitationDraft(primaryColorValue: 1, secondaryColorValue: 2, backgroundColorValue: 3);
      expect(d.openingGate, isTrue);
      expect(d.gateShape, 'heart');
    });

    test('دعوة قديمة بدون المفتاح تبقى على فتحها القديم', () {
      expect(InvitationDraft.fromJson(_base()).openingGate, isFalse);
    });

    test('الحفظ والقراءة يحفظون الشكل والصورة، وشكل غريب يرجع قلب', () {
      final d = InvitationDraft.fromJson(_base({'openingGate': true, 'gateShape': 'square', 'gateImagePath': 'g.jpg'}));
      final back = InvitationDraft.fromJson(d.toJson());
      expect(back.openingGate, isTrue);
      expect(back.gateShape, 'square');
      expect(back.gateImagePath, 'g.jpg');
      expect(InvitationDraft.fromJson(_base({'gateShape': '<x>'})).gateShape, 'heart');
    });

    test('الأشكال الجديدة تنقرى، وشكل غريب يرجع قلب', () {
      for (final id in ['arch', 'oval', 'seal', 'star']) {
        expect(InvitationDraft.fromJson(_base({'gateShape': id})).gateShape, id);
      }
      expect(kGateShapeList.length, 7);
    });
  });

  group('غطاء الفتح: صفحة الضيف', () {
    Future<String> html(Map<String, dynamic> extra, {bool preview = false, bool instant = false}) =>
        generateInvitationHtml(InvitationDraft.fromJson(_base(extra)),
            limits: PlanLimits.professional(), preview: preview, previewInstant: instant);

    test('مفعّل: الغطاء والزر ونص الضغط وصورة الشكل', () async {
      final h = await html({'openingGate': true, 'gateShape': 'circle', 'gateImagePath': 'https://example.com/g.jpg'});
      expect(h, contains('id="az-gate"'));
      expect(h, contains('id="az-gate-btn"'));
      expect(h, contains('اضغط لفتح الدعوة'));
      expect(h, contains('href="https://example.com/g.jpg"'));
      expect(h, contains("getElementById('cover-tap')"));
      expect(h, contains('.az-gate { display: none !important; }'));
      // ستارة: لوحين يسار ويمين، والشكل يختفي قبلهم
      expect(h, contains('class="az-gate-half az-gate-l"'));
      expect(h, contains('class="az-gate-half az-gate-r"'));
      expect(h, contains('.az-gate.opening .az-gate-l { transform: translate3d(-102%, 0, 0); }'));
      expect(h, contains('.az-gate.opening .az-gate-face { transform: scale(.82); opacity: 0; }'));
    });

    test('بدون صورة: أيقونة بدل الأسماء', () async {
      final h = await html({'openingGate': true});
      // بدون صورة: أيقونة ظرف، وما يطلع أي اسم داخل الغطاء
      expect(h, contains('<rect x="-15" y="-10" width="30" height="21" rx="3"/>'));
      final gate = h.substring(h.indexOf('id="az-gate"'), h.indexOf('id="az-gate-btn"'));
      expect(gate, isNot(contains('سالم')));
    });

    test('دعوة قديمة ومعاينة وقت الكتابة: بدون غطاء', () async {
      expect(await html({}), isNot(contains('id="az-gate"')));
      expect(await html({'openingGate': true}, preview: true, instant: true), isNot(contains('id="az-gate"')));
      expect(await html({'openingGate': true}, preview: true), contains('id="az-gate"'));
    });

    test('النصوص تنحمى من الحقن', () async {
      final h = await html({'openingGate': true, 'closingNamesText': '<script>x</script>', 'gateImagePath': '"><b>'});
      expect(h, isNot(contains('<script>x</script>')));
      expect(h, isNot(contains('"><b>')));
    });

    test('غلاف مضمّن (data:) ما يتكرر بالصفحة', () async {
      const data = 'data:image/jpeg;base64,QUJDREVGRw==';
      final h = await html({'openingGate': true, 'coverImagePath': data});
      expect(RegExp(RegExp.escape(data)).allMatches(h).length, 1);
      expect(h, isNot(contains('az-gate-bg')));
    });
  });
}
