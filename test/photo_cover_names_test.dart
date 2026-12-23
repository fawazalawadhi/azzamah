import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

// غلاف الصورة مع اسماء متحركة فوق الفيديو (مثل قالب فل الشامبين):
// الأسماء تطلع مرة وحدة، والأزرار الجانبية ما تغطي الأسطر على الجوال.
Map<String, dynamic> _draft({String overlayText = 'مريم & يوسف', String title = 'مريم & يوسف'}) => {
      'titleText': title,
      'slug': 'demo',
      'coverImagePath': 'https://example.com/cover.jpg',
      'primaryColorValue': 0xFF8A6A3B,
      'secondaryColorValue': 0xFFE9D8B8,
      'backgroundColorValue': 0xFFFBF6EE,
      'photoCover': true,
      'photoCoverLines': [
        {'icon': 'place', 'text': 'قاعة الياسمين'},
      ],
      'overlayElements': [
        {'id': 'ov1', 'type': 'text', 'text': overlayText, 'fontFamily': 'Tajawal'},
      ],
      'sectionStyles': {'buttons': 'classic'},
      'whatsappNumber': '967700000000',
      'giftAccountsText': 'حساب',
    };

Future<String> _html(Map<String, dynamic> j) =>
    generateInvitationHtml(InvitationDraft.fromJson(j), limits: PlanLimits.professional());

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  test('الأسماء فوق الفيديو ما تتكرر تحت بالغلاف', () async {
    final html = await _html(_draft());
    expect(html.contains('class="pcv-names"'), isFalse);
    expect(html.contains('قاعة الياسمين'), isTrue);
  });

  test('بدون أسماء متحركة مطابقة، الأسماء تطلع بالغلاف مثل قبل', () async {
    final html = await _html(_draft(overlayText: 'اللهم بارك'));
    expect(html.contains('<h1 class="pcv-names">مريم &amp; يوسف</h1>'), isTrue);
  });

  test('الجوال: أزرار العمود أصغر والأسطر تبعد عنها', () async {
    final html = await _html(_draft());
    expect(html.contains('.fab-container:not(.fab-bar):not(.fab-single) { left: 12px; gap: 10px; }'), isTrue);
    expect(html.contains('body.has-fab-col .pcv-lines { padding-inline: 42px; }'), isTrue);
  });
}
