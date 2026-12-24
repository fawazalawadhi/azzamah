import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _types = ['sectionA', 'sectionB', 'sectionC', 'sectionD', 'sectionE', 'sectionF', 'rsvp'];

/// بطاقة الطباعة: زر PDF يطبع بطاقة وحدة بصفحة وحدة بدل الصفحة الطويلة.
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  InvitationDraft draft({bool pdf = true, int programs = 2, int rules = 2, bool programShown = true}) =>
      InvitationDraft.fromJson({
        'sections': [
          for (var i = 0; i < _types.length; i++)
            {'type': _types[i], 'enabled': _types[i] == 'sectionD' ? programShown : _types[i] != 'sectionE', 'order': i},
        ],
        'titleText': 'دعوة',
        'slug': 'print-card',
        'showPdfButton': pdf,
        'eventDate': '2026-09-03T21:00:00.000',
        'locationText': 'القاعة الزرقاء',
        'locationMapUrl': 'https://maps.example.com/x',
        'welcomeNoteText': 'بسم الله\nنتشرف بدعوتكم',
        'hostFamilyLine1': 'ام البراء',
        'closingNamesText': 'فاطمة',
        'primaryColorValue': 0xFF8E2A6B,
        'secondaryColorValue': 0xFFF2C35B,
        'backgroundColorValue': 0xFFF8F2F6,
        'giftAccountsText': 'حساب 123',
        'programItems': [
          for (var i = 0; i < programs; i++) {'id': 'p$i', 'time': '${9 + i}:00', 'label': 'فقرة رقم $i'},
        ],
        'rulesList': [for (var i = 0; i < rules; i++) 'تعليمة رقم $i'],
      });

  const plus = PlanLimits(tier: 'plus', allowPdf: true, allowSectionStyles: true);
  const standard = PlanLimits(tier: 'standard', allowPdf: false);

  String card(String html) {
    final start = html.indexOf('<div id="print-card"');
    expect(start, greaterThan(-1));
    // البطاقة تنتهي بأول سطر يقفلها.
    final end = html.indexOf('\n  </div>', start);
    return html.substring(start, end < 0 ? html.length : end);
  }

  test('البطاقة تطلع بس لما الزر مفعّل والباقة تسمح', () async {
    expect(await generateInvitationHtml(draft(), limits: plus), contains('id="print-card"'));
    expect(await generateInvitationHtml(draft(), limits: standard), isNot(contains('id="print-card"')));
    expect(await generateInvitationHtml(draft(pdf: false), limits: plus), isNot(contains('id="print-card"')));
  });

  test('محتوى البطاقة', () async {
    final c = card(await generateInvitationHtml(draft(), limits: plus));
    for (final s in ['ام البراء', 'فاطمة', 'القاعة الزرقاء', '2026', 'برنامج الحفل', 'فقرة رقم 0', 'التعليمات', 'تعليمة رقم 1']) {
      expect(c, contains(s), reason: s);
    }
    for (final s in ['countdown', 'rsvp', 'map-button', 'qr', 'gift']) {
      expect(c.toLowerCase(), isNot(contains(s)), reason: s);
    }
  });

  test('البرنامج والتعليمات ما ينطبعون لو صاحب الدعوة مخفيهم', () async {
    final c = card(await generateInvitationHtml(draft(programShown: false), limits: plus));
    for (final s in ['برنامج الحفل', 'فقرة رقم 0', 'التعليمات', 'تعليمة رقم 1']) {
      expect(c, isNot(contains(s)), reason: s);
    }
    // باقي البطاقة يبقى.
    for (final s in ['ام البراء', 'فاطمة', 'القاعة الزرقاء']) {
      expect(c, contains(s), reason: s);
    }
  });

  test('شارة عزّامة داخل البطاقة وتختفي بس مع hideWatermark', () async {
    expect(card(await generateInvitationHtml(draft(), limits: plus)), contains('صنع بواسطة عزّامة'));
    final hidden = plus.withInvitationOverrides(hideWatermark: true);
    expect(card(await generateInvitationHtml(draft(), limits: hidden)), isNot(contains('صنع بواسطة عزّامة')));
  });

  test('حد فقرات البرنامج والتعليمات حسب الباقة', () async {
    const limited = PlanLimits(tier: 'plus', allowPdf: true, maxProgramItems: 2, maxRulesLines: 3);
    final c = card(await generateInvitationHtml(draft(programs: 5, rules: 6), limits: limited));
    expect(c, contains('فقرة رقم 1'));
    expect(c, isNot(contains('فقرة رقم 2')));
    expect(c, contains('تعليمة رقم 2'));
    expect(c, isNot(contains('تعليمة رقم 3')));
  });

  test('CSS الطباعة', () async {
    final h = await generateInvitationHtml(draft(), limits: plus);
    expect(h, contains('#print-card { display: none; }'));
    expect(h, contains('size: A4'));
    expect(h, contains('body > *:not(#print-card)'));
  });
}
