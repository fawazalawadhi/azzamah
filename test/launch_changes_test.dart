import 'dart:typed_data';

import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_catalog.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _basic = PlanLimits.fromJson({
  'tier': 'standard', 'max_rsvp': 50, 'max_guests': 50, 'max_gallery_images': 4, 'allow_gifts': true,
  'allow_music': true, 'allow_pdf': false, 'allow_video': false, 'allow_section_styles': false,
});

InvitationDraft _draft([Map<String, dynamic> extra = const {}]) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'closingNamesText': 'سالم وريم',
      'slug': 'demo',
      'whatsappNumber': '967783092182',
      'showPdfButton': true,
      'locationText': 'قاعة النخيل',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
      ...extra,
    });

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('سعر البسيطة وعرض الإطلاق', () {
    test('الافتراضي: الرسمي 5,000 / 40 والعرض 3,500 / 25', () {
      final p = planInfo('standard');
      expect(p.hasOffer, isTrue);
      expect(p.effectivePrice, 3500);
      expect(p.effectivePriceSaudi, 25);
      expect(p.officialDualPriceText, '5,000 ريال يمني قديم · 40 ريال سعودي');
      expect(p.dualPriceText, '3,500 ريال يمني قديم · 25 ريال سعودي');
    });

    test('الأدمن يطفي العرض: يرجع الرسمي في كل مكان', () {
      applyPlanPriceRows([
        {'tier': 'standard', 'price_sar': 5000, 'price_saudi': 40, 'offer_active': false, 'offer_price_yer': 3500, 'offer_price_saudi': 25},
      ]);
      final p = planInfo('standard');
      expect(p.hasOffer, isFalse);
      expect(p.dualPriceText, '5,000 ريال يمني قديم · 40 ريال سعودي');
      // نرجّعه لبقية الاختبارات
      applyPlanPriceRows([
        {'tier': 'standard', 'price_sar': 5000, 'price_saudi': 40, 'offer_active': true, 'offer_price_yer': 3500, 'offer_price_saudi': 25},
      ]);
      expect(planInfo('standard').effectivePrice, 3500);
    });

    test('سعر عرض أعلى من الرسمي ما ينحسب عرض', () {
      final p = planInfo('standard').withPrices(price: 5000, priceSaudi: 40, offerActive: true, offerPrice: 6000, offerPriceSaudi: 50);
      expect(p.hasOffer, isFalse);
      expect(p.effectivePrice, 5000);
    });
  });

  group('أزرار الدعوة وكاميرا الفلتر', () {
    test('الباقات الكبيرة: الشريط، وزر الحضور بالنص، وزر الصورة', () async {
      final h = await generateInvitationHtml(_draft({'filterCamera': true}), limits: PlanLimits.professional());
      expect(h, contains('fab-container fab-bar'));
      final bar = h.substring(h.indexOf('fab-container fab-bar'));
      final end = bar.indexOf('</div>');
      final row = bar.substring(0, end);
      expect(row, contains('fb-item fb-hero fb-camera'), reason: 'الكاميرا هي الزر الذهبي البارز');
      final items = RegExp(r'class="fb-item ([a-z -]+)"').allMatches(row).map((m) => m.group(1)!).toList();
      final heroAt = items.indexWhere((c) => c.contains('fb-hero'));
      expect(heroAt, (items.length - 1) ~/ 2 + ((items.length - 1).isOdd ? 1 : 0), reason: 'بالنص');
      expect(row, contains('fb-rsvp'));
      expect(h, contains('__openCamera()'));
      expect(h, contains('id="fc-canvas"'));
    });

    test('البسيطة: أزرار على الجنب بدون شريط وبدون كاميرا', () async {
      final h = await generateInvitationHtml(_draft({'filterCamera': true}), limits: _basic);
      expect(h, isNot(contains('fab-container fab-bar')));
      expect(h, contains('class="fab fab-whatsapp"'));
      expect(h, isNot(contains('__openCamera()')));
    });

    test('الكاميرا ما ترفع شي: ما فيها رفع ولا طلب للسيرفر', () async {
      final h = await generateInvitationHtml(_draft({'filterCamera': true}), limits: PlanLimits.professional());
      final cam = h.substring(h.indexOf('<div class="fc" id="fc"'), h.indexOf('</script>', h.indexOf('<div class="fc" id="fc"')));
      expect(cam, isNot(contains('fetch(')));
      expect(cam, isNot(contains('XMLHttpRequest')));
      expect(cam, isNot(contains('supabase')));
    });

    test('دعوة قديمة بدون المفتاح: بدون كاميرا', () async {
      final h = await generateInvitationHtml(_draft(), limits: PlanLimits.professional());
      expect(h, isNot(contains('__openCamera()')));
    });
  });

  test('صورة الخلفية العامة تطلع للبسيطة', () async {
    final h = await generateInvitationHtml(_draft({'backgroundImagePath': 'https://example.com/bg.jpg'}), limits: _basic);
    expect(h, contains('<div class="page-bg"><img src="https://example.com/bg.jpg"'));
  });

  test('نوع الصورة من محتواها (PNG باسم jpg ما يرجع 400)', () {
    expect(StorageService.sniffImageExt(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a])), 'png');
    expect(StorageService.sniffImageExt(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])), 'jpg');
    expect(StorageService.sniffImageExt(Uint8List.fromList('GIF89a'.codeUnits)), 'gif');
    expect(StorageService.sniffImageExt(Uint8List.fromList([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits])), 'webp');
    expect(StorageService.sniffImageExt(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('ثلاث نصوص متحركة، والرابع يرفض', () {
    final d = DesignProvider();
    expect(d.addTextOverlay(), isNotNull);
    expect(d.addTextOverlay(), isNotNull);
    expect(d.addTextOverlay(), isNotNull);
    expect(d.addTextOverlay(), isNull);
    expect(d.draft.overlayElements.length, 3);
  });

  test('معرض الصور والشرائح: 4 صور حد أقصى', () {
    expect(kMaxGalleryImages, 4);
    expect(kMaxSlideshowImages, 4);
  });
}
