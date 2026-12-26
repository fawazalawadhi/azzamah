import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/letter_art.dart';
import 'package:azzamah/models/overlay_element.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('رابط صورة الحرف: عربي وإنجليزي وأشكال الحرف', () {
    expect(letterArtUrl('gold', 'م'), '$kLetterArtBaseUrl/gold/0645.webp');
    expect(letterArtUrl('gold', 'a'), '$kLetterArtBaseUrl/gold/0041.webp');
    expect(letterArtUrl('gold', 'أ'), '$kLetterArtBaseUrl/gold/0623.webp');
    expect(letterArtUrl('gold', 'آ'), letterArtUrl('gold', 'ا'));
    expect(letterArtUrl('gold', 'م', tinted: true), '$kLetterArtBaseUrl/gold-tint/0645.webp');
    // الأسلوب اللي ألوانه جاهزة ما له نسخة تلوين
    expect(letterArtUrl('mihrab-navy', 'م', tinted: true), '$kLetterArtBaseUrl/mihrab-navy/0645.webp');
    expect(letterArtUrl('gold', '7'), isNull);
    expect(letterArtUrl('nope', 'م'), isNull);
  });

  test('الحروف القديمة والإنجليزي الإضافي: كل شكل بحرفه وبدون مجلد تلوين', () {
    expect(letterArtUrl('siraj3', 'a'), '$kLetterArtBaseUrl/siraj3/0061.webp');
    expect(letterArtUrl('siraj3', 'A'), '$kLetterArtBaseUrl/siraj3/0041.webp');
    expect(letterArtUrl('siraj1', 'ة', tinted: true), '$kLetterArtBaseUrl/siraj1/0629.webp');
    expect(letterArtUrl('en-25', 'q'), '$kLetterArtBaseUrl/en-25/0051.webp');
    expect(letterArtUrl('siraj1', 'A'), isNull);
    expect(letterArtUrl('en-25', 'م'), isNull);
    final siraj3 = letterArtStyleOf('siraj3')!;
    final gold = letterArtStyleOf('gold')!;
    final en = letterArtStyleOf('en-21')!;
    // الشكل اللي على مفتاح لاتيني حرف عربي، ما يصير A إنجليزي
    expect(letterArtTextFor('a', siraj3, gold), 'ح');
    expect(letterArtTextFor('م', siraj3, gold), 'م');
    expect(letterArtTextFor('A', gold, siraj3), 'ح');
    expect(letterArtTextFor('م', gold, en), 'A');
    expect(letterArtTextFor('K', gold, en), 'K');
  });

  test('كل أسلوب وحرف له ملف صورة على الموقع', () {
    final letters = [...kArabicArtLetters, ...kEnglishArtLetters];
    final missing = <String>[];
    for (final style in kLetterArtStyles) {
      if (style.plain) {
        for (final rune in style.glyphs.runes) {
          final path = letterArtUrl(style.id, String.fromCharCode(rune))!.replaceFirst(kLetterArtBaseUrl, 'public/letters');
          if (!File(path).existsSync()) missing.add(path);
        }
        continue;
      }
      final folders = style.variants.isEmpty ? [style.id] : style.variants.map((v) => v.id);
      for (final folder in folders) {
        for (final c in letters) {
          for (final tinted in [false, if (style.tintable) true]) {
            final path = letterArtUrl(folder, c, tinted: tinted)!.replaceFirst(kLetterArtBaseUrl, 'public/letters');
            if (!File(path).existsSync()) missing.add(path);
          }
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('العنصر يحفظ صورة الحرف ولونه، والقديم يبقى بخطه', () {
    final e = OverlayElement(id: '1', type: OverlayElementType.letters, text: 'م', letterArt: 'pearl', letterTint: 0xFF3FA37A);
    final copy = e.copy();
    expect(copy.letterArt, 'pearl');
    expect(copy.letterTint, 0xFF3FA37A);
    expect(copy.isLetterArt, isTrue);
    final old = OverlayElement.fromJson({'id': '2', 'type': 'letters', 'text': 'ع', 'fontFamily': 'SirajLetters'});
    expect(old.isLetterArt, isFalse);
  });

  test('صفحة الضيف ترسم صورة الحرف بدل الخط', () async {
    final draft = InvitationDraft(primaryColorValue: 0xFF8E2A6B, secondaryColorValue: 0xFFC9A24B, backgroundColorValue: 0xFFFFFFFF)
      ..coverImagePath = 'https://media.azzamah.com/covers/a.jpg'
      ..overlayElements.add(OverlayElement(id: '1', type: OverlayElementType.letters, text: 'م', letterArt: 'gold', letterTint: 0xFF4A6FD0));
    final html = await generateInvitationHtml(draft, limits: PlanLimits.professional());
    expect(html, contains('art:"$kLetterArtBaseUrl/gold-tint/0645.webp"'));
    expect(html, contains('tint:"#4a6fd0"'));
  });

  test('صفحة الضيف تلوّن الحرف القديم من صورته نفسها', () async {
    final draft = InvitationDraft(primaryColorValue: 0xFF8E2A6B, secondaryColorValue: 0xFFC9A24B, backgroundColorValue: 0xFFFFFFFF)
      ..coverImagePath = 'https://media.azzamah.com/covers/a.jpg'
      ..overlayElements.add(OverlayElement(id: '1', type: OverlayElementType.letters, text: 'b', letterArt: 'siraj3', letterTint: 0xFFCCA24E));
    final html = await generateInvitationHtml(draft, limits: PlanLimits.professional());
    expect(html, contains('art:"$kLetterArtBaseUrl/siraj3/0062.webp"'));
    expect(html, contains('tint:"#cca24e"'));
  });

  test('دعوة الشريك اللي ما انرفعت صفحتها تطلع «جاهزة للنشر»', () {
    final partner = {'payment_status': 'active', 'plan_tier': 'plus', 'issued_by_partner': true};
    expect(invitationReadyToPublish(partner, published: false), isTrue);
    expect(invitationReadyToPublish(partner, published: true), isFalse);
    // دعوة عادية قديمة بدون طلب باقة ما تتأثر
    expect(invitationReadyToPublish({'payment_status': 'active', 'plan_tier': 'plus'}, published: false), isFalse);
    // بانتظار الدفع مو جاهزة
    expect(invitationReadyToPublish({'payment_status': 'pending', 'plan_tier': 'free', 'requested_plan_tier': 'plus'}, published: false), isFalse);
  });
}
