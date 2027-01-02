import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/services/public_endpoints.dart';
import 'package:azzamah/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  InvitationDraft draft() => InvitationDraft.fromJson({
        'titleText': 'محمد & فاطمة',
        'locationText': 'قاعة الياسمين',
        'eventDate': '2027-02-12T20:00:00.000',
        'category': 'wedding',
        'slug': 'test-slug',
        'primaryColorValue': 0xFF8E2A6B,
        'secondaryColorValue': 0xFFF2C35B,
        'backgroundColorValue': 0xFFF8F2F6,
      });

  test('generates a full guest page with names, hall and Arabic date', () async {
    final html = await generateInvitationHtml(draft(), limits: PlanLimits.free());
    expect(html, contains('<!DOCTYPE html>'));
    expect(html, contains('فاطمة'));
    expect(html, contains('قاعة الياسمين'));
    expect(html, contains('فبراير'));
    expect(html, contains(PublicEndpoints.guestUrlForSlug('test-slug')));
  });

  test('app and web read the same public addresses', () {
    expect(StorageService.guestUrlForSlug('a'), PublicEndpoints.guestUrlForSlug('a'));
    expect(StorageService.publicFileUrl('b', 'c.png'), PublicEndpoints.publicFileUrl('b', 'c.png'));
  });

  test('map button: keeps the link, fixes a bare address, and is dropped when there is no link', () async {
    Future<String> page(String map) => generateInvitationHtml(draft()..locationMapUrl = map, limits: PlanLimits.free());
    const button = 'class="map-button" href="';
    expect(await page('https://maps.app.goo.gl/abc'), contains('${button}https://maps.app.goo.gl/abc"'));
    expect(await page('القاعة هنا https://maps.app.goo.gl/abc'), contains('${button}https://maps.app.goo.gl/abc"'));
    expect(await page('maps.app.goo.gl/abc'), contains('${button}https://maps.app.goo.gl/abc"'));
    expect(await page('خلف المسجد الكبير'), isNot(contains(button)));
  });

  test('WhatsApp number typed in a local or Arabic form opens the international number', () async {
    Future<String> page(String number) => generateInvitationHtml(draft()..whatsappNumber = number, limits: PlanLimits.free());
    expect(await page('0551234567'), contains('wa.me/966551234567'));
    expect(await page('٠٥٥١٢٣٤٥٦٧'), contains('wa.me/966551234567'));
    expect(await page('00967771234567'), contains('wa.me/967771234567'));
    expect(await page('771234567'), contains('wa.me/967771234567'));
    expect(await page('+966 55 123 4567'), contains('wa.me/966551234567'));
  });

  test('declining the invitation is not answered as if attending', () async {
    final html = await generateInvitationHtml(draft(), limits: PlanLimits.free());
    expect(html, contains('وصلنا اعتذاركم'));
    expect(html, contains('إرسال الاعتذار'));
  });

}
